import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:intl/intl.dart';
import 'package:phone_numbers_parser/phone_numbers_parser.dart';

import '../core/api.dart';
import '../core/session.dart';
import '../data/company.dart';
import '../data/countries.dart';
import '../theme.dart';
import '../widgets/ui.dart';
import 'more.dart';
import 'quote.dart' show pickCountry;

/// AFFHAN Shipping as the app's own screen (2026-12-03). It had opened the website's /shipping/ in a browser view, which
/// does not share the app's sign-in, so asking for a freight quote meant signing in a second time, with the website's
/// bar and tabs round it. Now: what the shipping desk does, Track your cargo (the website's /api/track/, the same
/// stages and a row a day), the freight quote (the website's /api/shipping-inquiry/, with the app's own sign-in), and My
/// Shipments.
class ShippingScreen extends StatefulWidget {
  const ShippingScreen({super.key});
  @override
  State<ShippingScreen> createState() => _ShippingScreenState();
}

void openShipping(BuildContext context) => Navigator.push(context, MaterialPageRoute(builder: (_) => const ShippingScreen()));

class _ShippingScreenState extends State<ShippingScreen> {
  final _ref = TextEditingController();
  _Track? _found;
  String? _missing, _error, _asked;
  bool _looking = false;
  Timer? _again;

  @override
  void dispose() {
    _again?.cancel();
    _ref.dispose();
    super.dispose();
  }

  /// The number's own letters and digits, as the website matches it (cargoKey).
  static String _key(String s) => s.toUpperCase().replaceAll(RegExp(r'[^A-Z0-9]'), '');

  Future<void> _look({bool quiet = false}) async {
    final value = quiet ? (_asked ?? '') : _ref.text.trim();
    if (_key(value).length < 3) {
      setState(() {
        _error = 'Enter the console, FCL or LCL number from your booking.';
        _found = null;
        _missing = null;
      });
      return;
    }
    FocusManager.instance.primaryFocus?.unfocus();
    _asked = value;
    if (!quiet) {
      setState(() {
        _looking = true;
        _error = null;
        _missing = null;
      });
    }
    try {
      final j = await Api.get('/track/', query: {'ref': value}) as Map<String, dynamic>;
      if (!mounted || _asked != value) return;
      setState(() {
        _found = _Track.fromJson(j['cargo'] as Map<String, dynamic>);
        _missing = null;
        _error = null;
      });
      // Read again every minute while it is on screen, as the website's tracker does.
      _again ??= Timer.periodic(const Duration(minutes: 1), (_) => _look(quiet: true));
    } on ApiException catch (e) {
      if (!mounted || _asked != value || quiet) return;
      setState(() {
        _found = null;
        if (e.status == 404) {
          _missing = value;
        } else {
          _error = e.message;
        }
      });
    } finally {
      if (mounted && !quiet) setState(() => _looking = false);
    }
  }

  Future<void> _shipments() async {
    if (await requireSignIn(context, 'Sign in to see your shipments') && mounted) {
      Navigator.push(context, MaterialPageRoute(builder: (_) => const ShipmentsScreen()));
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: C.meBand,
      appBar: pageBar('AFFHAN Shipping'),
      body: ListView(
        padding: EdgeInsets.only(top: 8, bottom: 24 + MediaQuery.viewPaddingOf(context).bottom),
        children: [
          // What people come here for first, tracking and a quote, as the website puts its tracker under the title; what
          // the desk does comes after them.
          const _Band(
            children: [
              Text('Freight from China, to your door', style: _lead),
              SizedBox(height: 10),
              Text(
                'Sea and air freight from China and around the world: collected at the factory, cleared through customs at both ends, and delivered to your address.',
                style: _body,
              ),
            ],
          ),
          _Band(
            title: 'Track your cargo',
            children: [
              const Text('Enter the console, FCL or LCL number from your booking.', style: _note),
              const SizedBox(height: 10),
              Row(
                children: [
                  Expanded(
                    child: TextField(
                      controller: _ref,
                      textCapitalization: TextCapitalization.characters,
                      textInputAction: TextInputAction.search,
                      autocorrect: false,
                      onSubmitted: (_) => _look(),
                      onTapOutside: closeKeyboard,
                      style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w600, color: C.s900),
                      decoration: inputDecoration(hint: 'e.g. CO-26-000002'),
                    ),
                  ),
                  const SizedBox(width: 8),
                  SizedBox(
                    height: 48,
                    child: FilledButton(
                      style: FilledButton.styleFrom(
                        backgroundColor: C.brandDark,
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                        padding: const EdgeInsets.symmetric(horizontal: 20),
                        textStyle: const TextStyle(fontFamily: kFont, fontSize: 15, fontWeight: FontWeight.w700),
                      ),
                      onPressed: _looking ? null : _look,
                      child: _looking
                          ? const SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2.2, color: Colors.white))
                          : const Text('Track'),
                    ),
                  ),
                ],
              ),
              if (_error != null)
                Padding(
                  padding: const EdgeInsets.only(top: 10),
                  child: Text(_error!, style: const TextStyle(fontSize: 13.5, color: Color(0xFFDC2626))),
                ),
              if (_missing != null) ...[
                const SizedBox(height: 14),
                Text('We couldn\'t find cargo number $_missing.', style: _rowTitle),
                const SizedBox(height: 4),
                const Text('Check it against your booking. If it is right, our team can tell you where your cargo is.', style: _note),
              ],
              if (_found != null) ...[const SizedBox(height: 16), _TrackResult(cargo: _found!)],
            ],
          ),
          _Band(
            title: 'Get a freight quote',
            children: [
              const Text(
                'Tell us the cargo and the route. The shipping desk looks over the lane, the cargo and the terms, and comes back to you with a rate and a routing.',
                style: _body,
              ),
              const SizedBox(height: 14),
              SizedBox(
                width: double.infinity,
                child: PrimaryButton(label: 'Request a freight quote', icon: Icons.arrow_forward_rounded, onPressed: () => showFreightQuote(context)),
              ),
            ],
          ),
          _Band(
            title: 'What the shipping desk does',
            children: [for (var i = 2; i < kServices.length; i++) _Line(title: kServices[i].$1, text: kServices[i].$2, last: i == kServices.length - 1)],
          ),
          _Band(
            children: [
              _Row(label: 'My Shipments', onTap: _shipments),
              _Row(
                label: 'Talk to the shipping desk',
                last: true,
                onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const ContactScreen())),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

/// The stages a consignment goes through, in order: the website's CARGO_STATUSES (lib/cargo-shared.ts), seven since
/// 2026-11-04. A stage is its name, never a colour of its own.
const _stages = <(String, String)>[
  ('CARGO_LOADED', 'Cargo loaded'),
  ('VESSEL_LOADING', 'Vessel loading'),
  ('VESSEL_SAILING', 'Vessel sailing'),
  ('VESSEL_DISCHARGED', 'Vessel discharged'),
  ('IN_CUSTOMS', 'In customs clearance'),
  ('IN_WAREHOUSE', 'In warehouse'),
  ('DELIVERED', 'Delivered'),
];

String _stageName(String code) => _stages.where((s) => s.$1 == code).firstOrNull?.$2 ?? code;

/// "24-Oct-2026", as the website's tracker writes an event's date (fmtTrackDay).
String _day(String? iso) {
  if (iso == null || iso.length < 10) return '';
  final d = DateTime.tryParse('${iso.substring(0, 10)}T00:00:00Z');
  return d == null ? '' : DateFormat('dd-MMM-yyyy').format(d);
}

class _Event {
  const _Event(this.date, this.name, this.status);
  final String date, name, status;
}

/// What /api/track/ answers: the number, the stage, ETD and ETA, and the updates, oldest first.
class _Track {
  const _Track({required this.reference, required this.status, this.etd, this.eta, this.events = const []});
  final String reference, status;
  final String? etd, eta;
  final List<_Event> events;

  factory _Track.fromJson(Map<String, dynamic> j) => _Track(
    reference: '${j['reference'] ?? ''}',
    status: '${j['status'] ?? 'CARGO_LOADED'}',
    etd: j['etd'] as String?,
    eta: j['eta'] as String?,
    events: ((j['events'] as List?) ?? const []).map((e) {
      final m = e as Map<String, dynamic>;
      return _Event('${m['date'] ?? ''}', '${m['name'] ?? ''}', '${m['status'] ?? ''}');
    }).toList(),
  );

  /// A row a day, as the website's trackDays: each date once, every name posted that day (the old first, each once),
  /// and the stage the day ended on.
  List<(String, List<String>, String)> get days {
    final out = <(String, List<String>, String)>[];
    String same(String s) => s.replaceAll(RegExp(r'\s+'), ' ').trim().toLowerCase();
    for (final e in events) {
      if (out.isNotEmpty && out.last.$1 == e.date) {
        final last = out.removeLast();
        final names = [...last.$2, if (!last.$2.any((n) => same(n) == same(e.name))) e.name];
        out.add((last.$1, names, e.status));
      } else {
        out.add((e.date, [e.name], e.status));
      }
    }
    return out;
  }
}

class _TrackResult extends StatelessWidget {
  const _TrackResult({required this.cargo});
  final _Track cargo;
  @override
  Widget build(BuildContext context) {
    final at = _stages.indexWhere((s) => s.$1 == cargo.status).clamp(0, _stages.length - 1);
    final next = at < _stages.length - 1 ? _stages[at + 1].$2 : null;
    final days = cargo.days.reversed.toList();
    return Container(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: const Color(0xFFE5E7EB)),
      ),
      clipBehavior: Clip.antiAlias,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
            child: Text.rich(
              TextSpan(
                text: 'Cargo # ',
                children: [
                  TextSpan(
                    text: cargo.reference,
                    style: const TextStyle(fontWeight: FontWeight.w700),
                  ),
                ],
              ),
              style: const TextStyle(fontSize: 15, color: Color(0xFF222222)),
            ),
          ),
          const Divider(height: 1, color: Color(0xFFEEEEEE)),
          Padding(
            padding: const EdgeInsets.fromLTRB(14, 8, 14, 8),
            child: Column(
              children: [
                _Fact(label: 'Status', value: _stageName(cargo.status)),
                _Fact(label: 'ETD', value: _day(cargo.etd).isEmpty ? 'To be confirmed' : _day(cargo.etd)),
                _Fact(label: 'ETA', value: _day(cargo.eta).isEmpty ? 'To be confirmed' : _day(cargo.eta)),
              ],
            ),
          ),
          const Divider(height: 1, color: Color(0xFFEEEEEE)),
          Padding(
            padding: const EdgeInsets.fromLTRB(14, 12, 14, 14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('Step ${at + 1} of ${_stages.length}', style: _note),
                const SizedBox(height: 2),
                Text(
                  _stages[at].$2,
                  style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700, color: Color(0xFF222222)),
                ),
                const SizedBox(height: 10),
                Row(
                  children: [
                    for (var i = 0; i < _stages.length; i++) ...[
                      if (i > 0) const SizedBox(width: 4),
                      Expanded(
                        child: Container(
                          height: 6,
                          decoration: BoxDecoration(
                            borderRadius: BorderRadius.circular(99),
                            color: i < at ? C.brandDark : (i == at ? C.ink : const Color(0x1A081F2A)),
                          ),
                        ),
                      ),
                    ],
                  ],
                ),
                if (next != null) ...[
                  const SizedBox(height: 8),
                  Text.rich(
                    TextSpan(
                      text: 'Next: ',
                      children: [
                        TextSpan(
                          text: next,
                          style: const TextStyle(fontWeight: FontWeight.w600, color: Color(0xFF222222)),
                        ),
                      ],
                    ),
                    style: _note,
                  ),
                ],
              ],
            ),
          ),
          if (days.isNotEmpty) ...[
            const Divider(height: 1, color: Color(0xFFEEEEEE)),
            Padding(
              padding: const EdgeInsets.fromLTRB(14, 12, 14, 4),
              child: Text('Updates', style: _rowTitle.copyWith(fontSize: 15)),
            ),
            for (var i = 0; i < days.length; i++)
              Container(
                padding: const EdgeInsets.fromLTRB(14, 10, 14, 10),
                decoration: BoxDecoration(
                  border: i == days.length - 1 ? null : const Border(bottom: BorderSide(color: Color(0xFFF2F2F2))),
                ),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    SizedBox(
                      width: 104,
                      child: Text(
                        _day(days[i].$1),
                        style: const TextStyle(fontSize: 13, height: 1.4, fontWeight: FontWeight.w600, color: Color(0xFF222222)),
                      ),
                    ),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          for (final n in days[i].$2) Text(n, style: const TextStyle(fontSize: 13.5, height: 1.4, color: Color(0xFF333333))),
                          const SizedBox(height: 2),
                          Text(_stageName(days[i].$3), style: _note),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            const SizedBox(height: 4),
          ],
        ],
      ),
    );
  }
}

class _Fact extends StatelessWidget {
  const _Fact({required this.label, required this.value});
  final String label, value;
  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 5),
    child: Row(
      children: [
        SizedBox(width: 72, child: Text(label, style: _note)),
        Expanded(
          child: Text(
            value,
            style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600, color: Color(0xFF222222)),
          ),
        ),
      ],
    ),
  );
}

// ---- The freight quote ---------------------------------------------------------------------------------------------

/// The website's vocabulary for a freight request (lib/shipment-inquiry.ts): the values it stores, the words it shows.
const _cargoTypes = <(String, String)>[
  ('GENERAL_CARGO', 'General Cargo'),
  ('HAZARDOUS', 'Hazardous'),
  ('PERISHABLE', 'Perishable'),
  ('FRAGILE', 'Fragile'),
  ('OTHER', 'Other'),
];
const _modes = <(String, String, String, IconData)>[
  ('SEA', 'Sea freight', 'Full or shared container', Icons.directions_boat_outlined),
  ('AIR', 'Air freight', 'Airport to airport', Icons.flight_outlined),
];
const _methods = <(String, String, String, String)>[
  ('FCL', 'FCL', 'Full Container Load', 'SEA'),
  ('LCL', 'LCL', 'Less than Container Load', 'SEA'),
  ('AIR_FREIGHT', 'Air Freight', 'Airport to airport', 'AIR'),
];
const _terms = <(String, String, String)>[
  ('EXW', 'EXW', 'Ex Works'),
  ('FOB', 'FOB', 'Free On Board'),
  ('CIF', 'CIF', 'Cost, Insurance & Freight'),
  ('DDP', 'DDP', 'Delivered Duty Paid'),
  ('OTHER', 'Other', 'Something else'),
];
const _cargoHints = {
  'HAZARDOUS': 'If you have the safety data sheet (MSDS) or the UN number, add it in the notes.',
  'PERISHABLE': 'Add the temperature it has to travel at in the notes.',
};

/// The freight quote, as a sheet over the screen it is asked from, like the quote form.
Future<void> showFreightQuote(BuildContext context) => showModalBottomSheet(
  context: context,
  isScrollControlled: true,
  useSafeArea: true,
  backgroundColor: Colors.white,
  shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(24))),
  builder: (_) => const _FreightSheet(),
);

class _FreightSheet extends StatefulWidget {
  const _FreightSheet();
  @override
  State<_FreightSheet> createState() => _FreightSheetState();
}

class _FreightSheetState extends State<_FreightSheet> {
  final _name = TextEditingController();
  final _phone = TextEditingController();
  final _email = TextEditingController();
  final _commodity = TextEditingController();
  final _pol = TextEditingController();
  final _pod = TextEditingController();
  final _cbm = TextEditingController();
  final _weight = TextEditingController();
  final _cartons = TextEditingController();
  final _notes = TextEditingController();
  Country _dial = countryByIso('in');
  Country? _country;
  String? _type, _mode, _method, _term;
  bool _tried = false, _busy = false;
  String? _note, _sent;
  Map<String, String> _server = {};

  /// Each part of the form by its field's name, so a press on Send can bring the first problem into view.
  final _at = <String, GlobalKey>{};
  static const _order = [
    'customerName',
    'phone',
    'email',
    'country',
    'commodity',
    'commodityType',
    'mode',
    'method',
    'portOfLoading',
    'portOfDischarge',
    'terms',
    'cbm',
    'weightKg',
    'cartonBoxes',
    'notes',
  ];

  Widget _keyed(String field, Widget child) => KeyedSubtree(key: _at.putIfAbsent(field, GlobalKey.new), child: child);

  /// The first field with a problem, scrolled into view after the frame that shows its message, as the website's form
  /// takes the customer to it.
  void _showFirstProblem() {
    final first = _order.where(_problems.containsKey).firstOrNull;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final c = first == null ? null : _at[first]?.currentContext;
      if (c != null && c.mounted) Scrollable.ensureVisible(c, duration: const Duration(milliseconds: 350), curve: Curves.easeOutCubic, alignment: 0.15);
    });
  }

  @override
  void initState() {
    super.initState();
    _prefill();
  }

  /// What the account already knows, never over what has been typed: the company's name or the person's, the number,
  /// the email and the country.
  void _prefill() {
    final u = Session.I.user;
    if (u == null) return;
    if (_name.text.isEmpty) _name.text = (u.companyName ?? '').isNotEmpty ? u.companyName! : u.name;
    if (_email.text.isEmpty) _email.text = u.email ?? '';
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

  /// A positive figure with at most `places` decimals, digits and one point only, as the website takes it: a comma is
  /// refused rather than guessed at ("6,500" and "6,5").
  static bool _figure(String s, int places) {
    final t = s.trim();
    if (!RegExp('^\\d+(\\.\\d{1,$places})?\$').hasMatch(t)) return false;
    final n = double.tryParse(t);
    return n != null && n > 0;
  }

  /// What is wrong with each field, in the website's own words (validateShipmentInquiry), and what the server said.
  Map<String, String> get _problems {
    final p = <String, String>{};
    if (_name.text.trim().isEmpty) p['customerName'] = 'Enter your company or your own name.';
    if (_phone.text.trim().isEmpty) {
      p['phone'] = 'Enter a mobile number.';
    } else if (!_phoneOk) {
      p['phone'] = 'Enter a valid mobile number for ${_dial.name}.';
    }
    final email = _email.text.trim();
    if (email.isNotEmpty && !RegExp(r'^[^\s@]+@[^\s@]+\.[^\s@]+$').hasMatch(email)) p['email'] = 'That email address doesn\'t look complete.';
    if (_country == null) p['country'] = 'Pick the country this shipment is for.';
    if (_commodity.text.trim().isEmpty) p['commodity'] = 'Say what the goods are.';
    if (_type == null) p['commodityType'] = 'Choose the type of cargo.';
    if (_mode == null) p['mode'] = 'Choose sea or air.';
    if (_method == null) p['method'] = _mode == null ? 'Choose sea or air first.' : 'Choose how it ships.';
    if (_pol.text.trim().isEmpty) p['portOfLoading'] = 'Enter the port the goods leave from.';
    if (_pod.text.trim().isEmpty) p['portOfDischarge'] = 'Enter the port the goods arrive at.';
    if (_term == null) p['terms'] = 'Choose the terms of sale.';
    if (!_figure(_cbm.text, 3)) p['cbm'] = 'Enter the volume in cubic metres, like 68 or 12.5.';
    if (!_figure(_weight.text, 2)) p['weightKg'] = 'Enter the weight in kilograms, like 6500.';
    final cartons = _cartons.text.trim();
    if (cartons.isNotEmpty) {
      final n = int.tryParse(cartons);
      if (n == null || n < 1 || n > 1000000 || !RegExp(r'^\d+$').hasMatch(cartons)) p['cartonBoxes'] = 'Enter a whole number of cartons.';
    }
    return {...p, ..._server};
  }

  String? _err(String field) => _tried ? _problems[field] : null;

  void _edited(String field) {
    if (_server.containsKey(field)) _server = {..._server}..remove(field);
    if (_tried) setState(() {});
  }

  Future<void> _submit() async {
    setState(() {
      _tried = true;
      _note = null;
      _server = {};
    });
    if (_problems.isNotEmpty) {
      setState(() => _note = 'Some details need another look.');
      _showFirstProblem();
      return;
    }
    // Filling it in is open to everyone; the account is asked for when it goes, as the website does.
    if (!Session.I.signedIn) {
      final ok = await requireSignIn(context, 'Sign in to send your freight request');
      if (!mounted) return;
      if (!ok) return setState(() => _note = 'Sign in to send this request. Everything you typed is still here.');
    }
    setState(() => _busy = true);
    try {
      final j = await Api.post('/shipping-inquiry/', {
        'customerName': _name.text.trim(),
        'phone': '${_dial.dial} ${_phone.text.replaceAll(RegExp(r'\D'), '')}',
        'email': _email.text.trim(),
        'country': _country!.name,
        'commodity': _commodity.text.trim(),
        'commodityType': _type,
        'mode': _mode,
        'method': _method,
        'portOfLoading': _pol.text.trim(),
        'portOfDischarge': _pod.text.trim(),
        'terms': _term,
        'cbm': _cbm.text.trim(),
        'weightKg': _weight.text.trim(),
        'cartonBoxes': _cartons.text.trim(),
        'notes': _notes.text.trim(),
      });
      if (mounted) setState(() => _sent = '${(j as Map?)?['referenceNo'] ?? ''}');
    } on ApiException catch (e) {
      if (!mounted) return;
      final fields = e.body?['fields'];
      setState(() {
        if (fields is Map) _server = {for (final f in fields.entries) '${f.key}': '${f.value}'};
        _note = e.status == 401 ? 'Your sign-in has ended. Sign in again to send it.' : e.message;
      });
      if (_server.isNotEmpty) _showFirstProblem();
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
      child: ConstrainedBox(
        constraints: BoxConstraints(maxHeight: MediaQuery.sizeOf(context).height * 0.94),
        child: _sent != null ? _sentView() : _form(),
      ),
    );
  }

  Widget _form() {
    final methods = _methods.where((m) => m.$4 == _mode).toList();
    final air = _mode == 'AIR';
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        const SheetHandle(),
        Padding(
          padding: const EdgeInsets.fromLTRB(18, 0, 8, 6),
          child: Row(
            children: [
              const Expanded(
                child: Text(
                  'Freight quote',
                  style: TextStyle(fontSize: 18, fontWeight: FontWeight.w700, color: C.s900),
                ),
              ),
              IconButton(
                onPressed: () => Navigator.pop(context),
                icon: const Icon(Icons.close_rounded, color: C.s500),
                tooltip: 'Close',
              ),
            ],
          ),
        ),
        Flexible(
          child: SingleChildScrollView(
            padding: EdgeInsets.fromLTRB(18, 4, 18, 18 + MediaQuery.viewPaddingOf(context).bottom),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const _Group('Your details'),
                _keyed(
                  'customerName',
                  _field(
                    'Company or your name',
                    'customerName',
                    _name,
                    required: true,
                    hint: 'Company, or your full name',
                    capital: TextCapitalization.words,
                    max: 120,
                  ),
                ),
                _gap,
                _label('Mobile number', true),
                const SizedBox(height: 7),
                _keyed(
                  'phone',
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      SizedBox(
                        width: 112,
                        child: _picker(
                          text: '${_dial.flag} ${_dial.dial}',
                          onTap: () async {
                            final c = await pickCountry(context, dial: true);
                            if (c != null) setState(() => _dial = c);
                          },
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: TextField(
                          controller: _phone,
                          keyboardType: TextInputType.phone,
                          autofillHints: const [AutofillHints.telephoneNumberNational],
                          onChanged: (_) => _edited('phone'),
                          onTapOutside: closeKeyboard,
                          style: const TextStyle(fontSize: 15),
                          decoration: inputDecoration(hint: '9876543210', error: _err('phone')),
                        ),
                      ),
                    ],
                  ),
                ),
                _gap,
                _keyed('email', _field('Email', 'email', _email, hint: 'you@company.com (optional)', keyboard: TextInputType.emailAddress, max: 200)),
                _gap,
                _label('Shipment country', true),
                const SizedBox(height: 7),
                _keyed(
                  'country',
                  _picker(
                    text: _country == null ? 'Select country' : '${_country!.flag}  ${_country!.name}',
                    muted: _country == null,
                    error: _err('country'),
                    onTap: () async {
                      final c = await pickCountry(context);
                      if (c != null) {
                        setState(() => _country = c);
                        _edited('country');
                      }
                    },
                  ),
                ),
                const _Group('The cargo'),
                _keyed(
                  'commodity',
                  _field(
                    'Commodity',
                    'commodity',
                    _commodity,
                    required: true,
                    hint: 'What the goods are, e.g. LED panel lights',
                    capital: TextCapitalization.sentences,
                    max: 120,
                  ),
                ),
                _gap,
                _label('Type of cargo', true),
                const SizedBox(height: 8),
                _keyed(
                  'commodityType',
                  Wrap(
                    spacing: 6,
                    runSpacing: 6,
                    children: [
                      for (final t in _cargoTypes)
                        _Pill(
                          label: t.$2,
                          on: _type == t.$1,
                          onTap: () {
                            setState(() => _type = t.$1);
                            _edited('commodityType');
                          },
                        ),
                    ],
                  ),
                ),
                _hintOrError(_err('commodityType'), _cargoHints[_type]),
                const _Group('Route and terms'),
                _label('Mode of shipment', true),
                const SizedBox(height: 8),
                _keyed(
                  'mode',
                  IntrinsicHeight(
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        for (var i = 0; i < _modes.length; i++) ...[
                          if (i > 0) const SizedBox(width: 8),
                          Expanded(
                            child: _Card(
                              icon: _modes[i].$4,
                              title: _modes[i].$2,
                              sub: _modes[i].$3,
                              on: _mode == _modes[i].$1,
                              onTap: () => setState(() {
                                if (_mode == _modes[i].$1) return;
                                _mode = _modes[i].$1;
                                // Each method belongs to one mode: air has one, so it is chosen with it.
                                final only = _methods.where((m) => m.$4 == _mode).toList();
                                _method = only.length == 1 ? only.first.$1 : null;
                                _edited('mode');
                              }),
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                ),
                _hintOrError(_err('mode'), null),
                if (_mode != null) ...[
                  _gap,
                  _label('Method of shipment', true),
                  const SizedBox(height: 8),
                  _keyed(
                    'method',
                    Wrap(
                      spacing: 6,
                      runSpacing: 6,
                      children: [
                        for (final m in methods)
                          _Pill(
                            label: '${m.$2} · ${m.$3}',
                            on: _method == m.$1,
                            onTap: () {
                              setState(() => _method = m.$1);
                              _edited('method');
                            },
                          ),
                      ],
                    ),
                  ),
                  _hintOrError(_err('method'), null),
                ],
                _gap,
                _keyed(
                  'portOfLoading',
                  _field(
                    'Port of loading (POL)',
                    'portOfLoading',
                    _pol,
                    required: true,
                    hint: air ? 'e.g. Guangzhou (CAN)' : 'e.g. Shanghai',
                    capital: TextCapitalization.words,
                    max: 80,
                  ),
                ),
                _gap,
                _keyed(
                  'portOfDischarge',
                  _field(
                    'Port of discharge (POD)',
                    'portOfDischarge',
                    _pod,
                    required: true,
                    hint: air ? 'e.g. Chennai (MAA)' : 'e.g. Chennai',
                    capital: TextCapitalization.words,
                    max: 80,
                  ),
                ),
                _gap,
                _label('Terms (Incoterm)', true),
                const SizedBox(height: 8),
                _keyed(
                  'terms',
                  Wrap(
                    spacing: 6,
                    runSpacing: 6,
                    children: [
                      for (final t in _terms)
                        _Pill(
                          label: t.$2,
                          on: _term == t.$1,
                          onTap: () {
                            setState(() => _term = t.$1);
                            _edited('terms');
                          },
                        ),
                    ],
                  ),
                ),
                _hintOrError(
                  _err('terms'),
                  _term == null
                      ? 'The term on your supplier\'s quote. Not sure? Choose Other and say so in the notes.'
                      : (_term == 'OTHER'
                            ? 'Say which terms in the notes.'
                            : '${_terms.firstWhere((t) => t.$1 == _term).$2}: ${_terms.firstWhere((t) => t.$1 == _term).$3}'),
                ),
                const _Group('Size of the load'),
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(
                      child: _keyed(
                        'cbm',
                        _field('Volume (CBM)', 'cbm', _cbm, required: true, hint: '68', keyboard: const TextInputType.numberWithOptions(decimal: true)),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: _keyed(
                        'weightKg',
                        _field(
                          'Weight (kg)',
                          'weightKg',
                          _weight,
                          required: true,
                          hint: '6500',
                          keyboard: const TextInputType.numberWithOptions(decimal: true),
                        ),
                      ),
                    ),
                  ],
                ),
                const Padding(
                  padding: EdgeInsets.only(top: 6),
                  child: Text(
                    'Volume: carton length × width × height in metres, times the cartons. Weight: gross, packing included.',
                    style: TextStyle(fontSize: 12.5, height: 1.4, color: C.s500),
                  ),
                ),
                _gap,
                _keyed('cartonBoxes', _field('Cartons', 'cartonBoxes', _cartons, hint: '120 (optional)', keyboard: TextInputType.number)),
                _gap,
                _keyed(
                  'notes',
                  _field(
                    'Anything else we should know',
                    'notes',
                    _notes,
                    hint: 'Ready date, pickup address, oversized pieces, a temperature range…',
                    lines: 3,
                    capital: TextCapitalization.sentences,
                    max: 2000,
                  ),
                ),
                if (_note != null) ...[
                  const SizedBox(height: 14),
                  Container(
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: const Color(0xFFFFF7ED),
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(color: const Color(0xFFFED7AA)),
                    ),
                    child: Text(_note!, style: const TextStyle(fontSize: 13.5, color: Color(0xFF9A3412))),
                  ),
                ],
                const SizedBox(height: 18),
                PrimaryButton(label: 'Send freight request', busy: _busy, onPressed: _submit, icon: Icons.send_rounded),
                const SizedBox(height: 10),
                const Text(
                  'Your request gets a reference number as soon as it is sent.',
                  textAlign: TextAlign.center,
                  style: TextStyle(fontSize: 12.5, color: C.s500),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }

  static const _gap = SizedBox(height: 16);

  Widget _label(String t, bool required) => Text.rich(
    TextSpan(
      text: t,
      children: [
        if (required)
          const TextSpan(
            text: ' *',
            style: TextStyle(color: Color(0xFFEF4444)),
          ),
      ],
    ),
    style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700, color: C.s700),
  );

  Widget _field(
    String label,
    String key,
    TextEditingController c, {
    bool required = false,
    String? hint,
    TextInputType? keyboard,
    TextCapitalization capital = TextCapitalization.none,
    int lines = 1,
    int? max,
  }) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _label(label, required),
        const SizedBox(height: 7),
        TextField(
          controller: c,
          keyboardType: keyboard ?? (lines > 1 ? TextInputType.multiline : null),
          textCapitalization: capital,
          minLines: lines,
          maxLines: lines > 1 ? 6 : 1,
          inputFormatters: [if (max != null) LengthLimitingTextInputFormatter(max)],
          onChanged: (_) => _edited(key),
          onTapOutside: closeKeyboard,
          style: const TextStyle(fontSize: 15, color: C.s900),
          decoration: inputDecoration(hint: hint, error: _err(key)),
        ),
      ],
    );
  }

  Widget _picker({required String text, required VoidCallback onTap, bool muted = false, String? error}) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(12),
          child: Container(
            height: 50,
            padding: const EdgeInsets.symmetric(horizontal: 14),
            decoration: BoxDecoration(
              color: C.s50,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: error != null ? const Color(0xFFF87171) : C.s200),
            ),
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    text,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(fontSize: 15, color: muted ? C.s400 : C.s900),
                  ),
                ),
                const Icon(Icons.keyboard_arrow_down_rounded, color: C.s500),
              ],
            ),
          ),
        ),
        if (error != null)
          Padding(
            padding: const EdgeInsets.only(left: 12, top: 6),
            child: Text(error, style: const TextStyle(fontSize: 12, color: Color(0xFFDC2626))),
          ),
      ],
    );
  }

  Widget _hintOrError(String? error, String? hint) {
    if (error != null) {
      return Padding(
        padding: const EdgeInsets.only(top: 6),
        child: Text(error, style: const TextStyle(fontSize: 12, color: Color(0xFFDC2626))),
      );
    }
    if (hint != null) {
      return Padding(
        padding: const EdgeInsets.only(top: 6),
        child: Text(hint, style: const TextStyle(fontSize: 12.5, height: 1.4, color: C.s500)),
      );
    }
    return const SizedBox.shrink();
  }

  /// Once it has gone: its reference, what happens next, and the way to My Shipments.
  Widget _sentView() {
    return SingleChildScrollView(
      padding: EdgeInsets.fromLTRB(20, 8, 20, 20 + MediaQuery.paddingOf(context).bottom),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const SheetHandle(),
          const SizedBox(height: 8),
          Container(
            width: 52,
            height: 52,
            decoration: const BoxDecoration(color: Color(0xFFDCFCE7), shape: BoxShape.circle),
            child: const Icon(Icons.check_rounded, size: 30, color: Color(0xFF16A34A)),
          ),
          const SizedBox(height: 14),
          const Text(
            'Request sent',
            style: TextStyle(fontSize: 22, fontWeight: FontWeight.w700, color: C.s900, letterSpacing: -0.3),
          ),
          const SizedBox(height: 2),
          const Text('Your freight request is with our shipping desk.', style: TextStyle(fontSize: 14.5, color: C.s500)),
          if (_sent!.isNotEmpty) ...[
            const SizedBox(height: 16),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: C.s50,
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: C.s100),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text('Your reference', style: TextStyle(fontSize: 12.5, color: C.s500)),
                  const SizedBox(height: 2),
                  SelectableText(
                    _sent!,
                    style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w700, color: C.s900),
                  ),
                ],
              ),
            ),
          ],
          const SizedBox(height: 14),
          const Text(
            'The shipping desk looks over the lane, the cargo and the terms, and comes back to you with a rate and a routing.',
            style: TextStyle(fontSize: 14, height: 1.5, color: C.s700),
          ),
          const SizedBox(height: 20),
          SizedBox(
            width: double.infinity,
            child: PrimaryButton(
              label: 'See My Shipments',
              icon: Icons.arrow_forward_rounded,
              onPressed: () {
                final nav = Navigator.of(context);
                nav.pop();
                nav.push(MaterialPageRoute(builder: (_) => const ShipmentsScreen()));
              },
            ),
          ),
          const SizedBox(height: 10),
          SizedBox(
            height: 48,
            width: double.infinity,
            child: OutlinedButton(
              style: OutlinedButton.styleFrom(
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                side: const BorderSide(color: C.s200),
                foregroundColor: C.s700,
                textStyle: const TextStyle(fontFamily: kFont, fontSize: 15, fontWeight: FontWeight.w700),
              ),
              onPressed: () => Navigator.pop(context),
              child: const Text('Done'),
            ),
          ),
        ],
      ),
    );
  }
}

/// A part of the form, by name, as the website's steps are ("Your details", "The cargo", …).
class _Group extends StatelessWidget {
  const _Group(this.title);
  final String title;
  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(top: 22, bottom: 12),
    child: Text(
      title,
      style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700, color: Color(0xFF222222)),
    ),
  );
}

/// A choice among a few: the brand at 8% with its deep teal when chosen, as the app's other chosen tags.
class _Pill extends StatelessWidget {
  const _Pill({required this.label, required this.on, required this.onTap});
  final String label;
  final bool on;
  final VoidCallback onTap;
  @override
  Widget build(BuildContext context) => Material(
    color: on ? C.brand.withValues(alpha: 0.1) : C.tile,
    shape: RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(8),
      side: BorderSide(color: on ? C.brandDark : Colors.transparent),
    ),
    child: InkWell(
      borderRadius: BorderRadius.circular(8),
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
        child: Text(
          label,
          style: TextStyle(fontSize: 13.5, fontWeight: on ? FontWeight.w600 : FontWeight.w400, color: on ? C.brandDark : C.meInk),
        ),
      ),
    ),
  );
}

/// Sea or air, each with its picture and a line.
class _Card extends StatelessWidget {
  const _Card({required this.icon, required this.title, required this.sub, required this.on, required this.onTap});
  final IconData icon;
  final String title, sub;
  final bool on;
  final VoidCallback onTap;
  @override
  Widget build(BuildContext context) => Material(
    color: on ? C.brand.withValues(alpha: 0.1) : Colors.white,
    shape: RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(12),
      side: BorderSide(color: on ? C.brandDark : C.s200, width: on ? 1.4 : 1),
    ),
    child: InkWell(
      borderRadius: BorderRadius.circular(12),
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Row(
          children: [
            Icon(icon, size: 26, color: C.brandDark),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    style: TextStyle(fontSize: 14.5, fontWeight: FontWeight.w700, color: on ? C.brandDark : const Color(0xFF222222)),
                  ),
                  const SizedBox(height: 2),
                  Text(sub, style: const TextStyle(fontSize: 12, color: C.meText)),
                ],
              ),
            ),
          ],
        ),
      ),
    ),
  );
}

// The app's own way of laying out a page (About Us, Help & Contact): white bands on grey, the title in 18, sections in
// 16, text in 14.
const _lead = TextStyle(fontSize: 18, height: 1.3, fontWeight: FontWeight.w700, color: Color(0xFF222222));
const _section = TextStyle(fontSize: 16, height: 1.25, fontWeight: FontWeight.w700, color: Color(0xFF222222));
const _body = TextStyle(fontSize: 14, height: 1.55, color: Color(0xFF333333));
const _rowTitle = TextStyle(fontSize: 14, height: 1.35, fontWeight: FontWeight.w600, color: Color(0xFF222222));
const _note = TextStyle(fontSize: 13, height: 1.4, color: C.meText);

class _Band extends StatelessWidget {
  const _Band({required this.children, this.title});
  final String? title;
  final List<Widget> children;
  @override
  Widget build(BuildContext context) => Container(
    width: double.infinity,
    margin: const EdgeInsets.only(bottom: 8),
    color: Colors.white,
    padding: const EdgeInsets.fromLTRB(16, 16, 16, 14),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (title != null) ...[Text(title!, style: _section), const SizedBox(height: 8)],
        ...children,
      ],
    ),
  );
}

/// One of what the desk does: its name and a line, a hairline under all but the last.
class _Line extends StatelessWidget {
  const _Line({required this.title, required this.text, this.last = false});
  final String title, text;
  final bool last;
  @override
  Widget build(BuildContext context) => Container(
    width: double.infinity,
    padding: const EdgeInsets.symmetric(vertical: 11),
    decoration: BoxDecoration(
      border: last ? null : const Border(bottom: BorderSide(color: Color(0xFFEEEEEE))),
    ),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(title, style: _rowTitle),
        const SizedBox(height: 2),
        Text(text, style: const TextStyle(fontSize: 13, height: 1.45, color: Color(0xFF666666))),
      ],
    ),
  );
}

/// A row to press, with its chevron.
class _Row extends StatelessWidget {
  const _Row({required this.label, required this.onTap, this.last = false});
  final String label;
  final VoidCallback onTap;
  final bool last;
  @override
  Widget build(BuildContext context) => InkWell(
    onTap: onTap,
    child: Container(
      padding: const EdgeInsets.symmetric(vertical: 13),
      decoration: BoxDecoration(
        border: last ? null : const Border(bottom: BorderSide(color: Color(0xFFEEEEEE))),
      ),
      child: Row(
        children: [
          Expanded(
            child: Text(label, style: const TextStyle(fontSize: 15, color: Color(0xFF222222))),
          ),
          const Icon(Icons.chevron_right_rounded, size: 22, color: C.meText),
        ],
      ),
    ),
  );
}
