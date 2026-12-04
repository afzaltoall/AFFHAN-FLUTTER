import 'package:flutter/material.dart';
import 'package:intl/intl.dart' show NumberFormat;
import 'package:phone_numbers_parser/phone_numbers_parser.dart';

import '../core/api.dart';
import '../core/inquiries.dart';
import '../core/session.dart';
import '../data/countries.dart';
import '../models.dart';
import '../theme.dart';
import '../widgets/push_offer.dart';
import '../widgets/ui.dart';
import 'shell.dart';

/// The MOQ tiers of the website's form; the tier's lower bound is what is sent.
const _moq = <(int, String)>[
  (20, '20 - 50 pcs'),
  (50, '50 - 100 pcs'),
  (100, '100 - 300 pcs'),
  (300, '300 - 500 pcs'),
  (500, '500 - 1,000 pcs'),
  (1000, '1,000 - 2,000 pcs'),
  (2000, '2,000 - 5,000 pcs'),
  (5000, '5,000 - 10,000 pcs'),
  (10000, '10,000 - 20,000 pcs'),
  (20000, '20,000 - 50,000 pcs'),
  (50000, '50,000+ pcs'),
];

/// A request's quantity as it was chosen: its tier on the form ("20 - 50 pcs"), or the number when it is no tier's.
String moqLabel(int quantity) {
  for (final m in _moq) {
    if (m.$1 == quantity) return m.$2;
  }
  return '${NumberFormat.decimalPattern('en_US').format(quantity)} pcs';
}

/// Inquire Now (the website's InquiryModal), or, with no product, a request for something not listed (the
/// website's Request for Quotation): the same form, the same /api/inquiry, the same confirmation.
Future<void> showQuote(BuildContext context, {Product? product, String? lookingFor, String? message}) => showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(24))),
      builder: (_) => _QuoteSheet(product: product, lookingFor: lookingFor, message: message),
    );

class _QuoteSheet extends StatefulWidget {
  const _QuoteSheet({this.product, this.lookingFor, this.message});
  final Product? product;
  final String? lookingFor;
  final String? message;
  @override
  State<_QuoteSheet> createState() => _QuoteSheetState();
}

class _QuoteSheetState extends State<_QuoteSheet> {
  int _quantity = 20;
  final _what = TextEditingController();
  final _name = TextEditingController();
  final _email = TextEditingController();
  final _company = TextEditingController();
  final _phone = TextEditingController();
  final _message = TextEditingController();
  Country? _country;
  Country _dial = countryByIso('in');
  bool _busy = false, _tried = false;
  String? _note;
  String? _sentName;

  @override
  void initState() {
    super.initState();
    _what.text = widget.lookingFor ?? '';
    _message.text = widget.message ?? '';
    _prefill();
  }

  void _addQuestion(String q) {
    if (_message.text.contains(q)) return;
    final t = _message.text.trimRight();
    _message.text = t.isEmpty ? q : '$t $q';
    _message.selection = TextSelection.collapsed(offset: _message.text.length);
  }

  /// What the account already knows, without overwriting anything typed.
  void _prefill() {
    final u = Session.I.user;
    if (u == null) return;
    if (_name.text.isEmpty) _name.text = u.name;
    if (_email.text.isEmpty) _email.text = u.email ?? '';
    if (_company.text.isEmpty) _company.text = u.companyName ?? '';
    final c = u.address.country;
    if (_country == null && c != null) _country = kCountries.where((k) => k.name.toLowerCase() == c.toLowerCase()).firstOrNull;
    if (_phone.text.isEmpty && u.phone != null) {
      try {
        final p = PhoneNumber.parse(u.phone!);
        _dial = kCountries.where((k) => k.dial == '+${p.countryCode}').firstOrNull ?? _dial;
        _phone.text = p.nsn;
      } catch (_) {}
    }
  }

  bool get _phoneOk {
    final digits = _phone.text.replaceAll(RegExp(r'\D'), '');
    if (digits.isEmpty) return false;
    try {
      final iso = IsoCode.values.byName(_dial.iso.toUpperCase());
      return PhoneNumber.parse(digits, callerCountry: iso, destinationCountry: iso).isValid(type: PhoneNumberType.mobile);
    } catch (_) {
      return digits.length >= 7 && digits.length <= 15;
    }
  }

  bool get _emailOk => RegExp(r'^[^\s@]+@[^\s@]+\.[^\s@]+$').hasMatch(_email.text.trim());
  bool get _valid => (widget.product != null || _what.text.trim().isNotEmpty) && _name.text.trim().isNotEmpty && _emailOk && _country != null && _phoneOk;

  Future<void> _submit() async {
    setState(() {
      _tried = true;
      _note = null;
    });
    if (!_valid) return;
    // Filling the form is open to everyone; the account is asked for here, when the request goes.
    if (!Session.I.signedIn) {
      final ok = await requireSignIn(context, 'Sign in to send your quote request');
      if (!mounted) return;
      if (!ok) return setState(() => _note = 'Sign in to send this request. Everything you typed is still here.');
      _prefill();
    }
    setState(() => _busy = true);
    try {
      final number = _phone.text.replaceAll(RegExp(r'\D'), '');
      final sent = await Api.post('/inquiry/', {
        'productId': widget.product?.id,
        'productName': widget.product?.name ?? _what.text.trim(),
        'quantity': _quantity,
        'customerName': _name.text.trim(),
        'email': _email.text.trim(),
        'companyName': _company.text.trim(),
        'country': _country!.name,
        'phone': '${_dial.dial} $number',
        'message': _message.text.trim(),
      });
      // In My Inquiries at once, as the website lists a new one (Received, "We have your request."), under the id it
      // was given, so the list read again right after finds the same row.
      final id = sent is Map ? sent['id'] : null;
      final typed = _message.text.trim();
      InquiryBook.I.sent(InquiryRow(
        id: 'WEBSITE-${id ?? DateTime.now().microsecondsSinceEpoch}',
        productId: widget.product?.id,
        productName: widget.product?.name ?? _what.text.trim(),
        productImage: widget.product?.imageUrl,
        quantity: _quantity,
        status: 'PENDING',
        label: 'Received',
        message: 'We have your request.',
        customerNote: typed.isEmpty ? null : typed,
        createdAt: DateTime.now(),
      ));
      if (mounted) setState(() => _sentName = _name.text.trim());
    } on ApiException catch (e) {
      if (mounted) setState(() => _note = e.status == 401 ? 'Your sign-in has ended. Sign in again to send it.' : e.message);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final bottom = MediaQuery.viewInsetsOf(context).bottom;
    return Padding(
      padding: EdgeInsets.only(bottom: bottom),
      child: ConstrainedBox(
        constraints: BoxConstraints(maxHeight: MediaQuery.sizeOf(context).height * 0.94),
        child: AnimatedSwitcher(
          duration: const Duration(milliseconds: 260),
          child: _sentName != null ? _Receipt(key: const ValueKey('sent'), product: widget.product, what: _what.text.trim(), name: _sentName!, moq: _moq.firstWhere((m) => m.$1 == _quantity).$2, message: _message.text.trim()) : _form(),
        ),
      ),
    );
  }

  Widget _form() {
    final p = widget.product;
    return Column(key: const ValueKey('form'), mainAxisSize: MainAxisSize.min, children: [
      const SheetHandle(),
      Padding(
        padding: const EdgeInsets.fromLTRB(18, 0, 8, 6),
        child: Row(children: [
          Expanded(child: Text(p == null ? 'Request for Quotation' : 'Request a Quote', style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w700, color: C.s900))),
          IconButton(onPressed: () => Navigator.pop(context), icon: const Icon(Icons.close_rounded, color: C.s500), tooltip: 'Close'),
        ]),
      ),
      Flexible(
        child: ListView(shrinkWrap: true, padding: EdgeInsets.fromLTRB(18, 4, 18, 18 + MediaQuery.viewPaddingOf(context).bottom), children: [
          if (p != null)
            Container(
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(color: C.s50, borderRadius: BorderRadius.circular(16), border: Border.all(color: C.s100)),
              child: Row(children: [
                SizedBox(width: 64, height: 64, child: NetImg(p.imageUrl, width: 64, radius: 12, blend: true)),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text(p.chip, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w500, color: C.receipt)),
                    const SizedBox(height: 3),
                    Text(p.name, maxLines: 2, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 14, height: 1.3, fontWeight: FontWeight.w700, color: C.s800)),
                  ]),
                ),
              ]),
            )
          else
            Field(label: 'What do you need?', required: true, controller: _what, hint: 'Product name, model or description', capital: TextCapitalization.sentences, error: _tried && _what.text.trim().isEmpty ? 'Tell us what to source.' : null),
          const SizedBox(height: 16),
          _label('MOQ', true),
          const SizedBox(height: 7),
          _picker(text: _moq.firstWhere((m) => m.$1 == _quantity).$2, onTap: _pickMoq),
          const SizedBox(height: 16),
          Field(label: 'Full Name', required: true, controller: _name, hint: 'John Doe', capital: TextCapitalization.words, autofill: const [AutofillHints.name], error: _tried && _name.text.trim().isEmpty ? 'Enter your name.' : null),
          const SizedBox(height: 16),
          Field(label: 'Email Address', required: true, controller: _email, hint: 'john@example.com', keyboard: TextInputType.emailAddress, autofill: const [AutofillHints.email], error: _tried && !_emailOk ? 'Enter a valid email address.' : null),
          const SizedBox(height: 16),
          Field(label: 'Company Name', controller: _company, hint: 'Optional', capital: TextCapitalization.words),
          const SizedBox(height: 16),
          _label('Country', true),
          const SizedBox(height: 7),
          _picker(text: _country == null ? 'Select country' : '${_country!.flag}  ${_country!.name}', muted: _country == null, onTap: () async {
            final c = await pickCountry(context);
            if (c != null) setState(() => _country = c);
          }, error: _tried && _country == null ? 'Choose your country.' : null),
          const SizedBox(height: 16),
          _label('Phone Number', true),
          const SizedBox(height: 7),
          Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            SizedBox(
              width: 112,
              child: _picker(text: '${_dial.flag} ${_dial.dial}', onTap: () async {
                final c = await pickCountry(context, dial: true);
                if (c != null) setState(() => _dial = c);
              }),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: TextField(
                controller: _phone,
                keyboardType: TextInputType.phone,
                autofillHints: const [AutofillHints.telephoneNumberNational],
                onChanged: (_) => setState(() {}),
                onTapOutside: closeKeyboard,
                style: const TextStyle(fontSize: 15),
                decoration: inputDecoration(hint: '9876543210', error: _tried && !_phoneOk ? 'Enter a valid mobile number for ${_dial.name}.' : null),
              ),
            ),
          ]),
          const SizedBox(height: 16),
          Field(label: 'Message / Requirements', controller: _message, lines: 3, hint: 'Any specific requirements, target price, or shipping preference?', capital: TextCapitalization.sentences),
          const SizedBox(height: 8),
          // Alibaba's quick questions on its inquiry form: a tap adds one to the message (they had been buttons on
          // the product page, which the owner found read as generated, 2026-10-16). Part of the message's field, so
          // a tap on one while typing keeps the keyboard up.
          TextFieldTapRegion(
            child: ListenableBuilder(
              listenable: _message,
              builder: (context, _) => Wrap(spacing: 6, runSpacing: 6, children: [
                for (final q in _quickQuestions) _Quick(label: q.$1, on: _message.text.contains(q.$2), onTap: () => _addQuestion(q.$2)),
              ]),
            ),
          ),
          if (_note != null) ...[
            const SizedBox(height: 14),
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(color: const Color(0xFFFFF7ED), borderRadius: BorderRadius.circular(12), border: Border.all(color: const Color(0xFFFED7AA))),
              child: Text(_note!, style: const TextStyle(fontSize: 13.5, color: Color(0xFF9A3412))),
            ),
          ],
          const SizedBox(height: 18),
          PrimaryButton(label: 'Submit Inquiry', busy: _busy, onPressed: _submit, icon: Icons.send_rounded),
          const SizedBox(height: 10),
          const Text('Our sourcing team replies with a quote, usually within 24 hours.', textAlign: TextAlign.center, style: TextStyle(fontSize: 12.5, color: C.s500)),
        ]),
      ),
    ]);
  }

  Widget _label(String t, bool required) => Text.rich(TextSpan(text: t, children: [if (required) const TextSpan(text: ' *', style: TextStyle(color: Color(0xFFEF4444)))]), style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700, color: C.s700));

  Widget _picker({required String text, required VoidCallback onTap, bool muted = false, String? error}) {
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(12),
        child: Container(
          height: 50,
          padding: const EdgeInsets.symmetric(horizontal: 14),
          decoration: BoxDecoration(color: C.s50, borderRadius: BorderRadius.circular(12), border: Border.all(color: error != null ? const Color(0xFFF87171) : C.s200)),
          child: Row(children: [
            Expanded(child: Text(text, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 15, color: muted ? C.s400 : C.s900))),
            const Icon(Icons.keyboard_arrow_down_rounded, color: C.s500),
          ]),
        ),
      ),
      if (error != null) Padding(padding: const EdgeInsets.only(left: 12, top: 6), child: Text(error, style: const TextStyle(fontSize: 12, color: Color(0xFFDC2626)))),
    ]);
  }

  Future<void> _pickMoq() async {
    final v = await showModalBottomSheet<int>(
      context: context,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(24))),
      builder: (context) => SafeArea(
        child: ListView(shrinkWrap: true, padding: const EdgeInsets.only(bottom: 12), children: [
          const SheetHandle(),
          for (final m in _moq)
            ListTile(
              title: Text(m.$2, style: TextStyle(fontWeight: m.$1 == _quantity ? FontWeight.w700 : FontWeight.w400)),
              trailing: m.$1 == _quantity ? const Icon(Icons.check_rounded, color: C.brandDark) : null,
              onTap: () => Navigator.pop(context, m.$1),
            ),
        ]),
      ),
    );
    if (v != null) setState(() => _quantity = v);
  }
}

/// A country, searched by name or dial code, flags beside.
Future<Country?> pickCountry(BuildContext context, {bool dial = false}) => showModalBottomSheet<Country>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(24))),
      builder: (context) => const _CountrySheet(),
    );

/// The quick questions: what each tag says, and the question it adds.
const _quickQuestions = [
  ('Best price', 'What is your best price for my quantity?'),
  ('Samples', 'Can I get a sample first?'),
  ('Custom logo', 'Can you add my logo or make custom packaging?'),
  ('Lead time', 'How long will production and delivery take?'),
  ('Shipping cost', 'What will shipping to my country cost?'),
];

class _Quick extends StatelessWidget {
  const _Quick({required this.label, required this.on, required this.onTap});
  final String label;
  final bool on;
  final VoidCallback onTap;
  @override
  Widget build(BuildContext context) => GestureDetector(
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
          decoration: BoxDecoration(color: on ? C.brand.withValues(alpha: 0.1) : C.tile, borderRadius: BorderRadius.circular(6)),
          child: Text(label, style: TextStyle(fontSize: 12.5, fontWeight: on ? FontWeight.w600 : FontWeight.w400, color: on ? C.brandDark : C.meInk)),
        ),
      );
}

class _CountrySheet extends StatefulWidget {
  const _CountrySheet();
  @override
  State<_CountrySheet> createState() => _CountrySheetState();
}

class _CountrySheetState extends State<_CountrySheet> {
  String _q = '';
  @override
  Widget build(BuildContext context) {
    final q = _q.toLowerCase();
    final list = kCountries.where((c) => q.isEmpty || c.name.toLowerCase().contains(q) || c.dial.contains(q)).toList();
    return SizedBox(
      height: MediaQuery.sizeOf(context).height * 0.8,
      child: Column(children: [
        const SheetHandle(),
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
          child: TextField(autofocus: true, onChanged: (v) => setState(() => _q = v.trim()), onTapOutside: closeKeyboard, decoration: inputDecoration(hint: 'Search country or code').copyWith(prefixIcon: const Icon(Icons.search_rounded))),
        ),
        Expanded(
          child: ListView.builder(
            padding: EdgeInsets.only(bottom: 8 + MediaQuery.viewPaddingOf(context).bottom),
            itemCount: list.length,
            itemBuilder: (context, i) => ListTile(
              leading: Text(list[i].flag, style: const TextStyle(fontSize: 22)),
              title: Text(list[i].name),
              trailing: Text(list[i].dial, style: const TextStyle(color: C.s500)),
              onTap: () => Navigator.pop(context, list[i]),
            ),
          ),
        ),
      ]),
    );
  }
}

/// What the website shows once a request has gone (InquiryReceipt): an order, with a word from the team by the
/// first name, and the way to My Inquiries.
class _Receipt extends StatelessWidget {
  const _Receipt({super.key, required this.product, required this.what, required this.name, required this.moq, required this.message});
  final Product? product;
  final String what, name, moq, message;
  @override
  Widget build(BuildContext context) {
    final first = name.split(RegExp(r'\s+')).first;
    return SingleChildScrollView(
      padding: EdgeInsets.fromLTRB(20, 8, 20, 20 + MediaQuery.paddingOf(context).bottom),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        const SheetHandle(),
        const SizedBox(height: 8),
        Container(width: 52, height: 52, decoration: const BoxDecoration(color: Color(0xFFDCFCE7), shape: BoxShape.circle), child: const Icon(Icons.check_rounded, size: 30, color: Color(0xFF16A34A))),
        const SizedBox(height: 14),
        const Text('Request sent', style: TextStyle(fontSize: 22, fontWeight: FontWeight.w700, color: C.s900, letterSpacing: -0.3)),
        const SizedBox(height: 2),
        const Text('Your request is with our sourcing team.', style: TextStyle(fontSize: 14.5, color: C.s500)),
        const SizedBox(height: 16),
        Container(
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(color: C.s50, borderRadius: BorderRadius.circular(16), border: Border.all(color: C.s100)),
          child: Row(children: [
            if (product != null) ...[SizedBox(width: 64, height: 64, child: NetImg(product!.imageUrl, width: 64, radius: 12, blend: true)), const SizedBox(width: 12)],
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                if (product != null) Text(product!.chip, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w500, color: C.receipt)),
                Text(product?.name ?? what, maxLines: 2, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 15, height: 1.3, fontWeight: FontWeight.w700, color: C.s800)),
                const SizedBox(height: 8),
                Container(padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4), decoration: BoxDecoration(color: C.s100, borderRadius: BorderRadius.circular(99)), child: Text(moq, style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: C.s600))),
              ]),
            ),
          ]),
        ),
        if (message.isNotEmpty) Padding(padding: const EdgeInsets.only(top: 10), child: Text('"$message"', maxLines: 2, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 13, color: C.s600))),
        const SizedBox(height: 18),
        Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          ClipOval(child: Image.asset('assets/images/logo.png', width: 36, height: 36)),
          const SizedBox(width: 10),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              const Text('AFFHAN Sourcing Team', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: C.s700)),
              const SizedBox(height: 4),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
                decoration: const BoxDecoration(color: Color(0x12336888), borderRadius: BorderRadius.only(topLeft: Radius.circular(6), topRight: Radius.circular(16), bottomLeft: Radius.circular(16), bottomRight: Radius.circular(16))),
                child: Text('Hi ${first.isEmpty ? 'there' : first}, thanks for your inquiry! We\'ll contact you with a quote, usually within 24 hours.', style: const TextStyle(fontSize: 14, height: 1.5, color: C.s700)),
              ),
            ]),
          ),
        ]),
        const PushOffer(),
        const SizedBox(height: 20),
        PrimaryButton(
          label: 'Track it in My Inquiries',
          color: C.receipt,
          icon: Icons.arrow_forward_rounded,
          onPressed: () {
            Navigator.of(context).popUntil((r) => r.isFirst);
            Shell.go(2);
          },
        ),
        const SizedBox(height: 10),
        SizedBox(
          height: 48,
          width: double.infinity,
          child: OutlinedButton(
            style: OutlinedButton.styleFrom(shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)), side: const BorderSide(color: C.s200), foregroundColor: C.s700, textStyle: const TextStyle(fontFamily: kFont, fontSize: 15, fontWeight: FontWeight.w700)),
            onPressed: () => Navigator.pop(context),
            child: const Text('Keep browsing'),
          ),
        ),
      ]),
    );
  }
}
