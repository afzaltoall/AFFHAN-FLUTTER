import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../core/api.dart';
import '../core/inquiries.dart';
import '../core/session.dart';
import '../models.dart';
import '../theme.dart';
import '../widgets/ui.dart';
import 'more.dart';
import 'product.dart';
import 'quote.dart';

/// One inquiry, opened from My Inquiries (the owner, 2026-11-17: "make this clickable and see what products and
/// details of it the user is ordering"): where it stands, with the team's message; the product, which opens its page;
/// and what was asked for: how many, when, and the customer's own words. Laid out as the product page is, Alibaba's
/// way: white bands on grey, a grey label with its value in a row. Only what /api/account/inquiries/ gives.
///
/// Live while open: it shows the request as the app's one list (InquiryBook) has it now, read every 30 s and when the
/// app comes back to the front, so a status the office sets shows here without going back.
class InquiryScreen extends StatefulWidget {
  const InquiryScreen({super.key, required this.row});
  final InquiryRow row;
  @override
  State<InquiryScreen> createState() => _InquiryScreenState();
}

class _InquiryScreenState extends State<InquiryScreen> {
  final _book = InquiryBook.I;

  /// The product as the catalogue has it now (its category); null while it is read. `_gone` when the catalogue no
  /// longer has it: the inquiry keeps its own copy of the name and picture, and there is no page to open.
  Product? _product;
  bool _gone = false;

  @override
  void initState() {
    super.initState();
    _book.addListener(_changed);
    _book.watch();
    final id = widget.row.productId;
    if (id != null) {
      Catalogue.product(id).then((p) {
        if (mounted) setState(() => _product = p);
      }).catchError((Object e) {
        if (mounted && e is ApiException && e.status == 404) setState(() => _gone = true);
      });
    }
  }

  @override
  void dispose() {
    _book.removeListener(_changed);
    _book.unwatch();
    super.dispose();
  }

  void _changed() {
    if (mounted) setState(() {});
  }

  void _openProduct(InquiryRow r) {
    Navigator.push(context, MaterialPageRoute(builder: (_) => ProductScreen(product: _product ?? Product(id: r.productId!, name: r.productName, imageUrl: r.productImage))));
  }

  @override
  Widget build(BuildContext context) {
    final r = _book.byId(widget.row.id) ?? widget.row;
    final canOpen = r.productId != null && !_gone;
    final category = _product?.category;
    return Scaffold(
      backgroundColor: C.meBand,
      appBar: pageBar('Inquiry details'),
      body: ListView(padding: EdgeInsets.only(top: 8, bottom: 16 + MediaQuery.viewPaddingOf(context).bottom), children: [
        _Band(child: _Status(row: r)),
        _Band(
          title: 'Product',
          child: InkWell(
            onTap: canOpen ? () => _openProduct(r) : null,
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 4),
              child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                SizedBox(width: 84, height: 84, child: NetImg(_product?.imageUrl ?? r.productImage, width: 84, radius: 10, blend: true)),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text(r.productName, maxLines: 3, overflow: TextOverflow.ellipsis, style: const TextStyle(fontFamily: kMeFont, fontSize: 14.5, height: 1.35, fontWeight: FontWeight.w600, color: C.meInk)),
                    if (category != null && category.isNotEmpty) ...[
                      const SizedBox(height: 4),
                      Text(category, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontFamily: kMeFont, fontSize: 12.5, color: _grey)),
                    ],
                    if (r.productId == null) ...[
                      const SizedBox(height: 4),
                      const Text('Not in the catalogue', style: TextStyle(fontFamily: kMeFont, fontSize: 12.5, color: _grey)),
                    ],
                  ]),
                ),
                if (canOpen) const Padding(padding: EdgeInsets.only(left: 6, top: 28), child: Icon(Icons.chevron_right_rounded, size: 20, color: _grey)),
              ]),
            ),
          ),
        ),
        _Band(
          title: 'Your request',
          child: Column(children: [
            _Row(label: 'Quantity', value: moqLabel(r.quantity)),
            if (r.createdAt != null) _Row(label: 'Sent', value: DateFormat('d MMM yyyy, h:mm a').format(r.createdAt!.toLocal())),
            if (r.customerNote != null && r.customerNote!.trim().isNotEmpty) _Row(label: 'Your message', value: r.customerNote!.trim()),
          ]),
        ),
        _Band(
          child: InkWell(
            onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const ContactScreen())),
            child: const Padding(
              padding: EdgeInsets.symmetric(vertical: 6),
              child: Row(children: [
                Expanded(child: Text('Ask our team about it', style: TextStyle(fontFamily: kMeFont, fontSize: 14, fontWeight: FontWeight.w600, color: C.meInk))),
                Icon(Icons.chevron_right_rounded, size: 20, color: _grey),
              ]),
            ),
          ),
        ),
      ]),
    );
  }
}

const _grey = Color(0xFF999999);

/// The steps the office works a request through, the same on the website's My Inquiries: Received when it is sent;
/// Checked once the team has looked at it and will call; Confirmed after the call. Closed takes the last place when it
/// did not go ahead. No more: an inquiry ends in a conversation, not a parcel.
const _stages = <(String, String)>[
  ('PENDING', 'Received'),
  ('CHECKED', 'Checked'),
  ('CONFIRMED', 'Confirmed'),
];

/// Where the inquiry stands: its status, the team's message, when it last moved, and the three steps, the reached ones
/// in the brand's teal, where it is in its dark teal (Closed in grey). A message the team wrote itself (CUSTOM) is off
/// the fixed path, so it stands alone, as on the website.
class _Status extends StatelessWidget {
  const _Status({required this.row});
  final InquiryRow row;

  @override
  Widget build(BuildContext context) {
    final custom = row.status == 'CUSTOM';
    final closed = row.status == 'CLOSED';
    // The old In Progress (a website not yet updated may still send it) is told as Checked.
    final status = row.status == 'IN_PROGRESS' ? 'CHECKED' : row.status;
    final at = closed ? _stages.length - 1 : _stages.indexWhere((s) => s.$1 == status);
    final moved = row.statusChangedAt;
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Text(custom ? 'An update from our team' : row.label, style: const TextStyle(fontFamily: kMeFont, fontSize: 18, height: 1.3, fontWeight: FontWeight.w700, color: Color(0xFF222222))),
      if (row.message.isNotEmpty) ...[
        const SizedBox(height: 4),
        Text(row.message, style: const TextStyle(fontFamily: kMeFont, fontSize: 14, height: 1.45, color: C.meInk)),
      ],
      if (moved != null) ...[
        const SizedBox(height: 4),
        Text('Updated ${_ago(moved)}', style: const TextStyle(fontFamily: kMeFont, fontSize: 12.5, color: _grey)),
      ],
      if (!custom && at >= 0) ...[
        const SizedBox(height: 16),
        Row(children: [
          for (var i = 0; i < _stages.length; i++)
            Expanded(
              child: Column(children: [
                Row(children: [
                  Expanded(child: Container(height: 2, color: i == 0 ? Colors.transparent : (i <= at ? C.brand : C.s200))),
                  // Every dot in a slot of one size, so the names under them stay on one line.
                  SizedBox(
                    width: 14,
                    height: 14,
                    child: Center(
                      child: Container(
                        width: i == at ? 14 : 10,
                        height: i == at ? 14 : 10,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          color: i == at ? (closed ? C.s400 : C.brandDark) : (i < at ? C.brand : Colors.white),
                          border: i > at ? Border.all(color: C.s300, width: 1.5) : null,
                          boxShadow: i == at && !closed ? [BoxShadow(color: C.brand.withValues(alpha: 0.25), spreadRadius: 4)] : null,
                        ),
                      ),
                    ),
                  ),
                  Expanded(child: Container(height: 2, color: i == _stages.length - 1 ? Colors.transparent : (i < at ? C.brand : C.s200))),
                ]),
                const SizedBox(height: 8),
                Text(closed && i == at ? 'Closed' : _stages[i].$2, style: TextStyle(fontFamily: kMeFont, fontSize: 12, fontWeight: i == at ? FontWeight.w700 : FontWeight.w500, color: i <= at ? C.meInk : _grey)),
              ]),
            ),
        ]),
      ],
      // A request that did not go ahead still leaves a way back.
      if (closed) ...[
        const SizedBox(height: 16),
        const Text('You can send a new request any time.', style: TextStyle(fontFamily: kMeFont, fontSize: 13.5, color: C.meInk)),
        const SizedBox(height: 10),
        SizedBox(
          height: 40,
          child: OutlinedButton(
            style: OutlinedButton.styleFrom(
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
              side: const BorderSide(color: C.s200),
              foregroundColor: C.brandDark,
              textStyle: const TextStyle(fontFamily: kMeFont, fontSize: 14, fontWeight: FontWeight.w600),
            ),
            onPressed: () => showQuote(context),
            child: const Text('Request a quotation'),
          ),
        ),
      ],
    ]);
  }
}

/// How long ago, as a person says it.
String _ago(DateTime t) {
  final d = DateTime.now().difference(t.toLocal());
  if (d.inMinutes < 1) return 'just now';
  if (d.inMinutes < 60) return '${d.inMinutes} min ago';
  if (d.inHours < 24) return '${d.inHours} h ago';
  if (d.inDays < 7) return d.inDays == 1 ? 'yesterday' : '${d.inDays} days ago';
  return 'on ${DateFormat('d MMM yyyy').format(t.toLocal())}';
}

/// A white band of the page, as the product page's: its title, if any, and what it holds.
class _Band extends StatelessWidget {
  const _Band({required this.child, this.title});
  final String? title;
  final Widget child;
  @override
  Widget build(BuildContext context) => Container(
        width: double.infinity,
        margin: const EdgeInsets.only(bottom: 8),
        color: Colors.white,
        padding: const EdgeInsets.fromLTRB(16, 14, 16, 12),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          if (title != null) ...[
            Text(title!, style: const TextStyle(fontFamily: kMeFont, fontSize: 16, fontWeight: FontWeight.w700, color: C.meInk)),
            const SizedBox(height: 8),
          ],
          child,
        ]),
      );
}

/// One row: a grey label and its value, as the product page's.
class _Row extends StatelessWidget {
  const _Row({required this.label, required this.value});
  final String label, value;
  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 9),
        child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          SizedBox(width: 108, child: Padding(padding: const EdgeInsets.only(right: 10), child: Text(label, style: const TextStyle(fontFamily: kMeFont, fontSize: 14, height: 1.35, color: _grey)))),
          Expanded(child: Text(value, style: const TextStyle(fontFamily: kMeFont, fontSize: 14, height: 1.35, color: C.meInk))),
        ]),
      );
}
