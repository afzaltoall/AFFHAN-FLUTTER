import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../core/inquiries.dart';
import '../core/session.dart';
import '../models.dart';
import '../theme.dart';
import '../widgets/no_internet.dart';
import '../widgets/refresh.dart';
import '../widgets/ui.dart';
import 'inquiry.dart';
import 'quote.dart';
import 'shell.dart';

/// The Inquiries tab: every quote request, the website's and the app's together, with where each stands. The list is
/// the app's one live list (InquiryBook): a request sent from the app is on top the moment it goes, and while this tab
/// is in view it is read again every 30 s and whenever the app comes back to the front, so what the office does in
/// the console shows here without a reload (the owner, 2026-11-17: "first it shows nothing, after reloading it shows
/// it"; "when we click Checked in admin, it has to change for the user").
class InquiriesScreen extends StatefulWidget {
  const InquiriesScreen({super.key});
  @override
  State<InquiriesScreen> createState() => _InquiriesScreenState();
}

class _InquiriesScreenState extends State<InquiriesScreen> {
  final _book = InquiryBook.I;
  bool _watching = false;

  @override
  void initState() {
    super.initState();
    _book.addListener(_changed);
    Session.I.addListener(_changed);
    Shell.tab.addListener(_shown);
    _shown();
  }

  @override
  void dispose() {
    _book.removeListener(_changed);
    Session.I.removeListener(_changed);
    Shell.tab.removeListener(_shown);
    if (_watching) _book.unwatch();
    super.dispose();
  }

  void _changed() {
    if (mounted) setState(() {});
  }

  /// The tab in view: the list kept live; out of view, left as it is.
  void _shown() {
    final inView = Shell.tab.value == 2;
    if (inView == _watching) return;
    _watching = inView;
    inView ? _book.watch() : _book.unwatch();
  }

  @override
  Widget build(BuildContext context) {
    final rows = _book.rows;
    return Scaffold(
      backgroundColor: C.s50,
      appBar: AppBar(
        title: const Text('My Inquiries'),
        actions: [if (Session.I.signedIn) IconButton(onPressed: () => showQuote(context), icon: const Icon(Icons.add_rounded), tooltip: 'Request a quotation')],
        bottom: const PreferredSize(preferredSize: Size.fromHeight(1), child: Divider(height: 1, color: C.s100)),
      ),
      body: !Session.I.ready
          ? const Center(child: CircularProgressIndicator())
          : !Session.I.signedIn
              ? EmptyState(icon: Icons.forum_outlined, title: 'Your quote requests live here', text: 'Sign in to send requests and follow each one as our sourcing team works on it.', action: 'Sign in', onAction: () => requireSignIn(context, 'Sign in to see your inquiries'))
              : _book.error != null && rows == null
                  ? LoadFailed(
                      onRetry: _book.load,
                      other: EmptyState(icon: Icons.wifi_off_rounded, title: 'Could not load your inquiries', text: _book.error!, action: 'Try again', onAction: _book.load),
                    )
                  : rows == null
                      ? const Center(child: CircularProgressIndicator())
                      : AffhanRefresh(
                          onRefresh: _book.load,
                          child: rows.isEmpty
                              ? ListView(physics: AffhanRefresh.physics, children: [
                                  SizedBox(height: MediaQuery.sizeOf(context).height * 0.15),
                                  EmptyState(icon: Icons.forum_outlined, title: 'No inquiries yet', text: 'Tap Inquire Now on any product, or tell us what you need and our team will source it.', action: 'Request a quotation', onAction: () => showQuote(context)),
                                ])
                              : ListView.separated(
                                  physics: AffhanRefresh.physics,
                                  padding: const EdgeInsets.fromLTRB(14, 14, 14, 24),
                                  itemCount: rows.length,
                                  separatorBuilder: (_, _) => const SizedBox(height: 12),
                                  itemBuilder: (context, i) => _InquiryCard(row: rows[i]),
                                ),
                        ),
    );
  }
}

/// Each status's badge: Received waiting on us (amber), Checked (blue), Confirmed (green), Closed (grey), the team's
/// own message (the brand's). The old IN_PROGRESS, which a website not yet updated may still send, reads as Checked.
const _tones = <String, (Color, Color)>{
  'PENDING': (Color(0xFFFFFBEB), Color(0xFFB45309)),
  'CHECKED': (Color(0xFFF0F9FF), Color(0xFF0369A1)),
  'IN_PROGRESS': (Color(0xFFF0F9FF), Color(0xFF0369A1)),
  'CONFIRMED': (Color(0xFFECFDF5), Color(0xFF047857)),
  'CLOSED': (Color(0xFFF1F5F9), Color(0xFF475569)),
  'CUSTOM': (Color(0x1A27A8C4), C.brandDark),
};

/// One request in the list; a press opens it (InquiryScreen): the product and everything asked for.
class _InquiryCard extends StatelessWidget {
  const _InquiryCard({required this.row});
  final InquiryRow row;
  @override
  Widget build(BuildContext context) {
    final tone = _tones[row.status] ?? _tones['PENDING']!;
    final when = row.createdAt == null ? '' : DateFormat('d MMM yyyy').format(row.createdAt!.toLocal());
    final shape = RoundedRectangleBorder(borderRadius: BorderRadius.circular(18), side: const BorderSide(color: C.s100));
    return DecoratedBox(
      decoration: BoxDecoration(borderRadius: BorderRadius.circular(18), boxShadow: const [BoxShadow(color: Color(0x0A0F172A), blurRadius: 12, offset: Offset(0, 4))]),
      child: Material(
        color: Colors.white,
        shape: shape,
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          customBorder: shape,
          onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => InquiryScreen(row: row))),
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                SizedBox(width: 64, height: 64, child: NetImg(row.productImage, width: 64, radius: 12, blend: true)),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text(row.productName, maxLines: 2, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 14.5, height: 1.3, fontWeight: FontWeight.w700, color: C.s900)),
                    const SizedBox(height: 6),
                    Text([if (row.quantity > 0) 'MOQ ${NumberFormat.decimalPattern('en_US').format(row.quantity)} pcs', if (when.isNotEmpty) when].join('  ·  '), style: const TextStyle(fontSize: 12.5, color: C.s500)),
                  ]),
                ),
              ]),
              const SizedBox(height: 12),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                decoration: BoxDecoration(color: tone.$1, borderRadius: BorderRadius.circular(99)),
                // The team's own message is the line under the badge, so the badge says only that it is one.
                child: Text(row.status == 'CUSTOM' ? 'Update' : row.label, style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: tone.$2)),
              ),
              // The server's sentence for the status, with the team's note in it (once: it had been shown again in a
              // box of its own).
              if (row.message.isNotEmpty) Padding(padding: const EdgeInsets.only(top: 8), child: Text(row.message, style: const TextStyle(fontSize: 13.5, height: 1.45, color: C.s600))),
            ]),
          ),
        ),
      ),
    );
  }
}
