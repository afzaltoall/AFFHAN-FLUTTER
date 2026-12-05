import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:intl/intl.dart';

import '../core/api.dart';
import '../core/offline.dart';
import '../data/company.dart';
import '../models.dart';
import '../theme.dart';
import '../widgets/brand_icons.dart';
import '../widgets/no_internet.dart';
import '../widgets/ui.dart';
import 'product.dart';
import 'quote.dart';
import 'shipping.dart';

/// The account's own lists, each from the website's route, which takes the app's sign-in: Favourites, Browsing
/// history, My Shipments; and AFFHAN's own pages: About Us, Careers, Help & Contact.

class FavouritesScreen extends StatelessWidget {
  const FavouritesScreen({super.key});
  @override
  Widget build(BuildContext context) => _ProductList(
        title: 'Favourites',
        load: () async => (((await Api.get('/web/account/favourites/')) as Map)['favourites'] as List? ?? []).cast<Map<String, dynamic>>(),
        empty: const ('No favourites yet', 'Tap the heart on any product to keep it here.'),
      );
}

class HistoryScreen extends StatelessWidget {
  const HistoryScreen({super.key});
  @override
  Widget build(BuildContext context) => _ProductList(
        title: 'Browsing history',
        load: () async => (((await Api.get('/web/account/history/')) as Map)['history'] as List? ?? []).cast<Map<String, dynamic>>(),
        clear: () => Api.delete('/web/account/history/'),
        empty: const ('Nothing viewed yet', 'Products you open while signed in appear here.'),
      );
}

class _ProductList extends StatefulWidget {
  const _ProductList({required this.title, required this.load, required this.empty, this.clear});
  final String title;
  final Future<List<Map<String, dynamic>>> Function() load;
  final Future<dynamic> Function()? clear;
  final (String, String) empty;
  @override
  State<_ProductList> createState() => _ProductListState();
}

class _ProductListState extends State<_ProductList> {
  List<Product>? _items;
  String? _error;

  @override
  void initState() {
    super.initState();
    Offline.back.addListener(_cameBack);
    _run();
  }

  @override
  void dispose() {
    Offline.back.removeListener(_cameBack);
    super.dispose();
  }

  /// The connection is back (core/offline.dart): a list that could not load loads now, by itself.
  void _cameBack() {
    if (mounted && _error != null) _retry();
  }

  void _retry() {
    setState(() => _error = null);
    _run();
  }

  Future<void> _run() async {
    try {
      final rows = await widget.load();
      if (mounted) setState(() => _items = rows.map(Product.fromJson).toList());
    } on ApiException catch (e) {
      if (mounted) setState(() => _error = e.message);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: pageBar(widget.title, actions: [
        if (widget.clear != null && (_items?.isNotEmpty ?? false))
          TextButton(
            onPressed: () async {
              await widget.clear!();
              if (mounted) setState(() => _items = []);
            },
            child: const Text('Clear'),
          ),
      ]),
      body: _error != null
          ? LoadFailed(onRetry: _retry, other: EmptyState(icon: Icons.wifi_off_rounded, title: 'Could not load this', text: _error!, action: 'Try again', onAction: _retry))
          : _items == null
              ? const Center(child: CircularProgressIndicator())
              : _items!.isEmpty
                  ? EmptyState(icon: Icons.inventory_2_outlined, title: widget.empty.$1, text: widget.empty.$2)
                  : GridView.builder(
                      padding: EdgeInsets.fromLTRB(14, 14, 14, 24 + MediaQuery.viewPaddingOf(context).bottom),
                      gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(crossAxisCount: 2, mainAxisSpacing: 16, crossAxisSpacing: 12, mainAxisExtent: 238),
                      itemCount: _items!.length,
                      itemBuilder: (context, i) {
                        final p = _items![i];
                        return PlainProductCard(product: p, onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => ProductScreen(product: p))));
                      },
                    ),
    );
  }
}

class ShipmentsScreen extends StatefulWidget {
  const ShipmentsScreen({super.key});
  @override
  State<ShipmentsScreen> createState() => _ShipmentsScreenState();
}

class _ShipmentsScreenState extends State<ShipmentsScreen> {
  List<Shipment>? _rows;
  String? _error;

  @override
  void initState() {
    super.initState();
    Offline.back.addListener(_cameBack);
    _load();
  }

  @override
  void dispose() {
    Offline.back.removeListener(_cameBack);
    super.dispose();
  }

  /// The connection is back (core/offline.dart): shipments that could not load load now, by themselves.
  void _cameBack() {
    if (mounted && _error != null) _retry();
  }

  void _retry() {
    setState(() => _error = null);
    _load();
  }

  void _load() {
    Api.get('/account/shipments/').then((j) {
      if (mounted) setState(() => _rows = (((j as Map)['shipments'] as List?) ?? []).map((e) => Shipment.fromJson(e as Map<String, dynamic>)).toList());
    }).catchError((Object e) {
      if (mounted) setState(() => _error = '$e');
    });
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: C.s50,
      appBar: pageBar('My Shipments'),
      body: _error != null
          ? LoadFailed(onRetry: _retry, other: EmptyState(icon: Icons.wifi_off_rounded, title: 'Could not load your shipments', text: _error!, action: 'Try again', onAction: _retry))
          : _rows == null
              ? const Center(child: CircularProgressIndicator())
              : _rows!.isEmpty
                  ? EmptyState(icon: Icons.directions_boat_outlined, title: 'No shipments yet', text: 'Freight quotes you request from AFFHAN Shipping appear here.', action: 'Get a freight quote', onAction: () => showFreightQuote(context))
                  : ListView.separated(
                      padding: EdgeInsets.fromLTRB(14, 14, 14, 14 + MediaQuery.viewPaddingOf(context).bottom),
                      itemCount: _rows!.length,
                      separatorBuilder: (_, _) => const SizedBox(height: 12),
                      itemBuilder: (context, i) {
                        final s = _rows![i];
                        return Container(
                          padding: const EdgeInsets.all(16),
                          decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(18), border: Border.all(color: C.s100)),
                          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                            Row(children: [
                              Expanded(child: Text(s.reference, style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: C.brandDark))),
                              if (s.createdAt != null) Text(DateFormat('d MMM yyyy').format(s.createdAt!.toLocal()), style: const TextStyle(fontSize: 12.5, color: C.s500)),
                            ]),
                            const SizedBox(height: 8),
                            Text(s.commodity, style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w700, color: C.s900)),
                            const SizedBox(height: 6),
                            Text('${s.from}  →  ${s.to}', style: const TextStyle(fontSize: 13.5, color: C.s600)),
                            const SizedBox(height: 4),
                            Text([s.mode, if (s.cbm.isNotEmpty) '${s.cbm} CBM', if (s.weightKg.isNotEmpty) '${s.weightKg} kg'].where((x) => x.isNotEmpty).join('  ·  '), style: const TextStyle(fontSize: 12.5, color: C.s500)),
                          ]),
                        );
                      },
                    ),
    );
  }
}

/// AFFHAN's profiles, each by its site (brand.ts SOCIAL_PROFILES), as My AFFHAN's foot on the website.
class FollowAffhan extends StatelessWidget {
  const FollowAffhan({super.key});
  // The website's own marks (widgets/brand_icons.dart). X's is named Twitter beside its mark, as the website's footer
  // calls it Twitter/X: a close cross and the letter X had read as two Xs (the owner, 2026-10-17).
  static const _links = [
    ('Facebook', 'https://www.facebook.com/affhaninternational', BrandIcons.facebook),
    ('Instagram', 'https://www.instagram.com/affhanglobal', BrandIcons.instagram),
    ('YouTube', 'https://www.youtube.com/@affhan_global', BrandIcons.youtube),
    ('LinkedIn', 'https://www.linkedin.com/company/affhanglobal/', BrandIcons.linkedin),
    ('TikTok', 'https://www.tiktok.com/@affhan_global', BrandIcons.tiktok),
    ('Twitter', 'https://x.com/affhan_shipping', BrandIcons.x),
  ];
  // Two rows of three, each its icon and name on a light pill, the rows on the More grid's own edges: six
  // fixed cells in one row left the names touching (the owner, 2026-10-17).
  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(top: 14),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        const Text('Follow AFFHAN', style: TextStyle(fontFamily: kMeFont, fontSize: 13, color: Color(0xFF999999))),
        const SizedBox(height: 10),
        LayoutBuilder(builder: (context, c) {
          const gap = 8.0;
          final w = (c.maxWidth - 2 * gap) / 3;
          return Wrap(spacing: gap, runSpacing: gap, children: [
            for (final l in _links)
              SizedBox(
                width: w,
                height: 38,
                child: Material(
                  color: const Color(0xFFF5F5F7),
                  borderRadius: BorderRadius.circular(8),
                  child: InkWell(
                    borderRadius: BorderRadius.circular(8),
                    onTap: () => openExternal(context, l.$2),
                    child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [
                      SvgPicture.string(l.$3, width: 17, height: 17, theme: const SvgTheme(currentColor: C.meInk)),
                      const SizedBox(width: 6),
                      Flexible(child: Text(l.$1, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontFamily: kMeFont, fontSize: 12.5, color: C.meInk))),
                    ]),
                  ),
                ),
              ),
          ]);
        }),
      ]),
    );
  }
}

// About Us, Careers and Help & Contact in the app's own way of laying out a page (Alibaba's): white bands on grey, the
// page's title in 18 and its sections' in 16, text in 14, lists as rows ruled off from each other. The poster headings
// in 24, the capital-letter line over them and the boxed cards had read as generated (the owner's taste, 2026-10-17).
const _lead = TextStyle(fontSize: 18, height: 1.3, fontWeight: FontWeight.w700, color: Color(0xFF222222));
const _section = TextStyle(fontSize: 16, height: 1.25, fontWeight: FontWeight.w700, color: Color(0xFF222222));
const _body = TextStyle(fontSize: 14, height: 1.55, color: Color(0xFF333333));
const _rowTitle = TextStyle(fontSize: 14, height: 1.35, fontWeight: FontWeight.w600, color: Color(0xFF222222));
const _rowText = TextStyle(fontSize: 13, height: 1.45, color: Color(0xFF666666));

/// A white band of a page, its title if it has one.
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
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          if (title != null) ...[Text(title!, style: _section), const SizedBox(height: 6)],
          ...children,
        ]),
      );
}

/// One row of a band: what it is and a line about it, a hairline under all but the last.
class _Line extends StatelessWidget {
  const _Line({required this.title, this.text, this.last = false, this.trailing});
  final String title;
  final String? text;
  final bool last;
  final Widget? trailing;
  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.symmetric(vertical: 11),
        decoration: BoxDecoration(border: last ? null : const Border(bottom: BorderSide(color: Color(0xFFEEEEEE)))),
        child: Row(children: [
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(title, style: _rowTitle),
              if (text != null) ...[const SizedBox(height: 2), Text(text!, style: _rowText)],
            ]),
          ),
          ?trailing,
        ]),
      );
}

class AboutScreen extends StatelessWidget {
  const AboutScreen({super.key});
  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: C.meBand,
      appBar: pageBar('About Us'),
      body: ListView(padding: EdgeInsets.only(top: 8, bottom: 24 + MediaQuery.viewPaddingOf(context).bottom), children: [
        const _Band(children: [
          Text('Sourcing from China, since $kFoundedYear', style: _lead),
          SizedBox(height: 10),
          Text('We find the factory, check the goods before they are packed, and move them to your door. The catalogue in this app is a guide to what we can source — not stock we hold — which is why nothing in it carries a price: every quote is built for what you ask.', style: _body),
          SizedBox(height: 10),
          Text('Being in Guangzhou matters more than it sounds. It means someone can stand in the supplier\'s building and check the goods before they are packed — while a fault is still the factory\'s to fix, not yours.', style: _body),
        ]),
        _Band(title: 'What we do', children: [
          for (var i = 0; i < kServices.length; i++) _Line(title: kServices[i].$1, text: kServices[i].$2, last: i == kServices.length - 1),
        ]),
        _Band(title: 'Our offices', children: [
          for (var i = 0; i < kOffices.length; i++) _Line(title: '${kOffices[i].city}, ${kOffices[i].country}', text: kOffices[i].note, last: i == kOffices.length - 1),
        ]),
      ]),
    );
  }
}

class CareersScreen extends StatelessWidget {
  const CareersScreen({super.key});
  @override
  Widget build(BuildContext context) {
    final services = kServices.take(4).toList();
    return Scaffold(
      backgroundColor: C.meBand,
      appBar: pageBar('Careers'),
      body: ListView(padding: EdgeInsets.only(top: 8, bottom: 24 + MediaQuery.viewPaddingOf(context).bottom), children: [
        const _Band(children: [
          Text('Find your place in the crossing', style: _lead),
          SizedBox(height: 10),
          Text('Real ownership from day one. Learn the craft of sourcing, QC and freight from a team that has been shipping since 2000 — and rise as fast as your ambition. What you can do matters more than where you studied.', style: _body),
        ]),
        _Band(title: 'What we do', children: [
          for (var i = 0; i < services.length; i++) _Line(title: services[i].$1, text: services[i].$2, last: i == services.length - 1),
        ]),
        _Band(children: [
          const SizedBox(height: 2),
          PrimaryButton(label: 'Send us your CV', icon: Icons.mail_outline_rounded, onPressed: () => openExternal(context, 'mailto:$kContactEmail?subject=${Uri.encodeComponent('Careers at AFFHAN')}')),
          const SizedBox(height: 10),
          const Center(child: Text('We read every application ourselves.', style: TextStyle(fontSize: 13, color: Color(0xFF666666)))),
        ]),
      ]),
    );
  }
}

class ContactScreen extends StatelessWidget {
  const ContactScreen({super.key});
  @override
  Widget build(BuildContext context) {
    final head = kOffices.first;
    return Scaffold(
      backgroundColor: C.meBand,
      appBar: pageBar('Help & Contact'),
      body: ListView(padding: EdgeInsets.only(top: 8, bottom: 24 + MediaQuery.viewPaddingOf(context).bottom), children: [
        _Band(children: [
          const Text('Talk to the sourcing team', style: _lead),
          const SizedBox(height: 10),
          const Text('Tell us what you need and the quantity. We come back with a quote based on your specification — there is no price list, because what a thing costs depends on what you are asking for.', style: _body),
          const SizedBox(height: 16),
          PrimaryButton(label: 'Request a quotation', icon: Icons.request_quote_outlined, onPressed: () => showQuote(context)),
          const SizedBox(height: 10),
          Row(children: [
            Expanded(child: _ContactButton(icon: Icons.call_outlined, label: 'Call', onTap: () => openExternal(context, 'tel:${head.phone.replaceAll(' ', '')}'))),
            const SizedBox(width: 8),
            Expanded(child: _ContactButton(icon: Icons.chat_outlined, label: 'WhatsApp', onTap: () => openExternal(context, 'https://wa.me/${head.phone.replaceAll(RegExp(r'\D'), '')}'))),
            const SizedBox(width: 8),
            Expanded(child: _ContactButton(icon: Icons.mail_outline_rounded, label: 'Email', onTap: () => openExternal(context, 'mailto:$kContactEmail'))),
          ]),
        ]),
        const _Band(title: 'Head office', children: [
          SizedBox(height: 4),
          Text('AFFHAN INTERNATIONAL PVT LTD\n$kHeadOfficeAddress', style: _body),
        ]),
        _Band(title: 'Offices', children: [
          for (var i = 0; i < kOffices.length; i++)
            _Line(
              title: '${kOffices[i].city}, ${kOffices[i].country}',
              text: kOffices[i].phone,
              last: i == kOffices.length - 1,
              trailing: IconButton(tooltip: 'Call', icon: const Icon(Icons.call_outlined, color: C.brandDark), onPressed: () => openExternal(context, 'tel:${kOffices[i].phone.replaceAll(' ', '')}')),
            ),
        ]),
      ]),
    );
  }
}

class _ContactButton extends StatelessWidget {
  const _ContactButton({required this.icon, required this.label, required this.onTap});
  final IconData icon;
  final String label;
  final VoidCallback onTap;
  @override
  Widget build(BuildContext context) {
    return OutlinedButton(
      style: OutlinedButton.styleFrom(minimumSize: const Size(0, 58), shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)), side: const BorderSide(color: Color(0xFFE0E0E0)), foregroundColor: const Color(0xFF222222)),
      onPressed: onTap,
      child: Column(mainAxisSize: MainAxisSize.min, children: [Icon(icon, size: 22, color: C.brandDark), const SizedBox(height: 4), Text(label, style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w500))]),
    );
  }
}
