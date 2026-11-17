import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../core/api.dart';
import '../core/inquiries.dart';
import '../core/session.dart';
import '../models.dart';
import '../theme.dart';
import '../widgets/refresh.dart';
import '../widgets/ui.dart';
import 'inquiry.dart';
import 'quote.dart';
import 'shell.dart';

/// The Inquiries tab: every quote request, the website's and the app's together (/api/account/inquiries/), with
/// where each stands. Live (the owner, 2026-11-17: "first it shows nothing, after reloading it shows it"): one sent
/// from the app is on top the moment it goes, and the list is read again then and whenever the tab is opened, so a
/// request sent on the website or moved on by the team shows too.
class InquiriesScreen extends StatefulWidget {
  const InquiriesScreen({super.key});
  @override
  State<InquiriesScreen> createState() => _InquiriesScreenState();
}

class _InquiriesScreenState extends State<InquiriesScreen> {
  List<InquiryRow>? _rows;
  String? _error;
  String? _for;
  // Each read numbered: only the latest one's answer is shown (an older read, still out, must not put back a list
  // from before a request just sent).
  int _reads = 0;

  @override
  void initState() {
    super.initState();
    Session.I.addListener(_maybeLoad);
    SentInquiries.last.addListener(_sent);
    Shell.tab.addListener(_shown);
    _maybeLoad();
  }

  @override
  void dispose() {
    Session.I.removeListener(_maybeLoad);
    SentInquiries.last.removeListener(_sent);
    Shell.tab.removeListener(_shown);
    super.dispose();
  }

  /// One just sent from the app: on top at once, then the list read again.
  void _sent() {
    final row = SentInquiries.last.value;
    if (row == null || !Session.I.signedIn || !mounted) return;
    setState(() {
      _rows = [row, ...?_rows?.where((r) => r.id != row.id)];
      _error = null;
    });
    _load();
  }

  /// The tab opened: read again, quietly, the list staying as it is until the answer.
  void _shown() {
    if (Shell.tab.value == 2 && Session.I.signedIn && _rows != null) _load();
  }

  void _maybeLoad() {
    final id = Session.I.user?.id;
    if (id != _for) {
      _for = id;
      _rows = null;
      if (id != null) _load();
    }
    if (mounted) setState(() {});
  }

  Future<void> _load() async {
    final read = ++_reads;
    try {
      final j = await Api.get('/account/inquiries/') as Map<String, dynamic>;
      final rows = ((j['inquiries'] as List?) ?? []).map((e) => InquiryRow.fromJson(e as Map<String, dynamic>)).toList();
      if (mounted && read == _reads) {
        setState(() {
          _rows = rows;
          _error = null;
        });
      }
    } on ApiException catch (e) {
      if (mounted && read == _reads) setState(() => _error = e.message);
    }
  }

  @override
  Widget build(BuildContext context) {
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
              : _error != null && _rows == null
                  ? EmptyState(icon: Icons.wifi_off_rounded, title: 'Could not load your inquiries', text: _error!, action: 'Try again', onAction: _load)
                  : _rows == null
                      ? const Center(child: CircularProgressIndicator())
                      : AffhanRefresh(
                          onRefresh: _load,
                          child: _rows!.isEmpty
                              ? ListView(physics: AffhanRefresh.physics, children: [
                                  SizedBox(height: MediaQuery.sizeOf(context).height * 0.15),
                                  EmptyState(icon: Icons.forum_outlined, title: 'No inquiries yet', text: 'Tap Inquire Now on any product, or tell us what you need and our team will source it.', action: 'Request a quotation', onAction: () => showQuote(context)),
                                ])
                              : ListView.separated(
                                  physics: AffhanRefresh.physics,
                                  padding: const EdgeInsets.fromLTRB(14, 14, 14, 24),
                                  itemCount: _rows!.length,
                                  separatorBuilder: (_, _) => const SizedBox(height: 12),
                                  itemBuilder: (context, i) => _InquiryCard(row: _rows![i]),
                                ),
                        ),
    );
  }
}

const _tones = <String, (Color, Color)>{
  'PENDING': (Color(0xFFFFFBEB), Color(0xFFB45309)),
  'CHECKED': (Color(0xFFF0F9FF), Color(0xFF0369A1)),
  'IN_PROGRESS': (Color(0xFFECFDF5), Color(0xFF047857)),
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
            child: _content(tone, when),
          ),
        ),
      ),
    );
  }

  Widget _content((Color, Color) tone, String when) {
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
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
          child: Text(row.label, style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: tone.$2)),
        ),
        if (row.message.isNotEmpty) Padding(padding: const EdgeInsets.only(top: 8), child: Text(row.message, style: const TextStyle(fontSize: 13.5, height: 1.45, color: C.s600))),
        if (row.note != null)
          Container(
            margin: const EdgeInsets.only(top: 10),
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(color: C.s50, borderRadius: BorderRadius.circular(12)),
            child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
              const Icon(Icons.support_agent_rounded, size: 18, color: C.brandDark),
              const SizedBox(width: 8),
              Expanded(child: Text(row.note!, style: const TextStyle(fontSize: 13, height: 1.45, color: C.s700))),
            ]),
          ),
      ]);
  }
}
