import 'package:flutter/material.dart';

import '../core/session.dart';
import '../models.dart';
import '../theme.dart';
import '../widgets/ui.dart';
import 'home.dart';
import 'product.dart';
import 'quote.dart';

/// The Categories tab, as the website's (PhoneCategoryBrowser, after Alibaba's): a rail down the left, For you
/// first, then every category the menu lists at its top, largest first; the one picked fills the right with its
/// groups as round pictures three across and "View all", then "Get product inspiration", two across.
class CategoriesScreen extends StatefulWidget {
  const CategoriesScreen({super.key});
  @override
  State<CategoriesScreen> createState() => _CategoriesScreenState();
}

class _CategoriesScreenState extends State<CategoriesScreen> {
  List<CategoryNode> _rail = [], _minor = [], _popular = [];
  String? _picked; // null: For you
  bool _failed = false;
  final _right = ScrollController();

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final t = await Catalogue.tree();
    if (!mounted) return;
    if (t.isEmpty) return setState(() => _failed = true);
    final rail = t.where((n) => isGridEligibleRoot(n)).toList();
    final seen = <String>{};
    final popular = rail.expand(flattenLeaves).where((n) => n.displayThumbnail != null && seen.add(n.id)).toList()
      ..sort((a, b) => b.recursiveProductCount.compareTo(a.recursiveProductCount));
    setState(() {
      _failed = false;
      _rail = rail;
      _minor = t.where((n) => !isGridEligibleRoot(n)).toList();
      _popular = popular.take(18).toList();
    });
  }

  @override
  Widget build(BuildContext context) {
    final node = _picked == null ? null : _rail.where((n) => n.id == _picked).firstOrNull;
    return Column(children: [
      _CategoriesTop(),
      Expanded(
        child: _failed
            ? EmptyState(icon: Icons.wifi_off_rounded, title: 'Could not load the categories', text: 'Check your connection and try again.', action: 'Try again', onAction: () {
                setState(() => _failed = false);
                _load();
              })
            : _rail.isEmpty
                ? const Center(child: CircularProgressIndicator())
                : Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                    Container(
                      width: 108,
                      color: C.s100,
                      child: ListView(padding: EdgeInsets.zero, children: [
                        _RailItem(label: 'For you', on: _picked == null, onTap: () => _pick(null)),
                        for (final n in _rail) _RailItem(label: n.name, on: _picked == n.id, onTap: () => _pick(n.id)),
                      ]),
                    ),
                    Expanded(
                      child: _RightPane(
                        key: ValueKey(_picked ?? 'for-you'),
                        controller: _right,
                        node: node,
                        popular: [..._popular, ..._minor],
                      ),
                    ),
                  ]),
      ),
    ]);
  }

  void _pick(String? id) {
    setState(() => _picked = id);
    if (_right.hasClients) _right.jumpTo(0);
  }
}

class _CategoriesTop extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    return Container(
      color: Colors.white,
      padding: EdgeInsets.only(top: MediaQuery.paddingOf(context).top),
      child: Container(
        height: 56,
        padding: const EdgeInsets.symmetric(horizontal: 12),
        decoration: const BoxDecoration(border: Border(bottom: BorderSide(color: C.s100))),
        child: Row(children: [
          Image.asset('assets/images/logo.png', width: 40, height: 40),
          const SizedBox(width: 10),
          Expanded(
            child: GestureDetector(
              onTap: () => openSearch(context),
              child: Container(
                height: 40,
                padding: const EdgeInsets.symmetric(horizontal: 14),
                decoration: BoxDecoration(color: C.s100, borderRadius: BorderRadius.circular(99), border: Border.all(color: const Color(0xCCE2E8F0))),
                child: const Row(children: [
                  Icon(Icons.search_rounded, size: 19, color: C.s500),
                  SizedBox(width: 8),
                  Text('Search products', style: TextStyle(fontSize: 14, color: C.s500)),
                ]),
              ),
            ),
          ),
        ]),
      ),
    );
  }
}

class _RailItem extends StatelessWidget {
  const _RailItem({required this.label, required this.on, required this.onTap});
  final String label;
  final bool on;
  final VoidCallback onTap;
  @override
  Widget build(BuildContext context) {
    return Material(
      color: on ? Colors.white : Colors.transparent,
      child: InkWell(
        onTap: onTap,
        child: Stack(children: [
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 14),
            // The weight never changes, so a picked name keeps its exact line breaks; it is thickened instead.
            child: Text(label, style: TextStyle(fontSize: 13, height: 1.35, fontWeight: FontWeight.w500, color: on ? C.s900 : C.s700, shadows: on ? const [Shadow(color: C.s900, offset: Offset(0.3, 0)), Shadow(color: C.s900, offset: Offset(-0.15, 0))] : null)),
          ),
          if (on) Positioned(left: 0, top: 10, bottom: 10, child: Container(width: 3, decoration: const BoxDecoration(color: C.brandDark, borderRadius: BorderRadius.horizontal(right: Radius.circular(99))))),
        ]),
      ),
    );
  }
}

class _RightPane extends StatefulWidget {
  const _RightPane({super.key, required this.controller, required this.node, required this.popular});
  final ScrollController controller;
  final CategoryNode? node;
  final List<CategoryNode> popular;
  @override
  State<_RightPane> createState() => _RightPaneState();
}

class _RightPaneState extends State<_RightPane> {
  final _products = <Product>[];
  int _page = 0;
  bool _loading = false, _done = false;

  @override
  void initState() {
    super.initState();
    widget.controller.addListener(_nearEnd);
    _next();
  }

  @override
  void dispose() {
    widget.controller.removeListener(_nearEnd);
    super.dispose();
  }

  void _nearEnd() {
    if (widget.controller.hasClients && widget.controller.position.extentAfter < 700) _next();
  }

  Future<void> _next() async {
    if (_loading || _done) return;
    setState(() => _loading = true);
    try {
      final page = _page + 1;
      final got = widget.node == null
          ? await Catalogue.products(limit: 40, exclude: _products.map((p) => p.id).toList())
          : await Catalogue.products(categoryId: widget.node!.id, page: page);
      if (!mounted) return;
      final seen = _products.map((p) => p.id).toSet();
      setState(() {
        _page = page;
        _products.addAll(got.where((p) => seen.add(p.id)));
        if (got.isEmpty || page >= 10) _done = true;
      });
    } catch (_) {
      if (mounted) setState(() => _done = true);
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final node = widget.node;
    return CustomScrollView(controller: widget.controller, slivers: [
      SliverPadding(
        padding: const EdgeInsets.fromLTRB(12, 12, 12, 0),
        sliver: SliverList.list(children: [
          if (node == null) ...[
            const Text('Recommendations', style: TextStyle(fontSize: 17, fontWeight: FontWeight.w800, color: C.s900)),
            const SizedBox(height: 12),
            _KindGrid(kinds: widget.popular),
          ] else ...[
            Text(node.name, style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w800, color: C.s900)),
            if (node.promotedCopy && node.promotedParentName != null) Padding(padding: const EdgeInsets.only(top: 2), child: Text('In ${node.promotedParentName}', style: const TextStyle(fontSize: 12, color: C.s500))),
            const SizedBox(height: 12),
            ..._groups(node),
          ],
          if (_products.isNotEmpty || !_done) ...[
            const SizedBox(height: 18),
            const Divider(height: 1, color: C.s100),
            const SizedBox(height: 16),
            const Text('Get product inspiration', style: TextStyle(fontSize: 17, fontWeight: FontWeight.w800, color: C.s900)),
            const SizedBox(height: 12),
          ],
        ]),
      ),
      SliverPadding(
        padding: const EdgeInsets.symmetric(horizontal: 12),
        sliver: SliverGrid(
          gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(crossAxisCount: 2, mainAxisSpacing: 14, crossAxisSpacing: 12, mainAxisExtent: 182),
          delegate: SliverChildBuilderDelegate(
            (context, i) {
              if (i >= _products.length) return const CardSkeleton();
              final p = _products[i];
              // The product's own page first, to look at it, as everywhere else in the app (the owner, 2026-10-16:
              // straight to the quote form left no way to inspect the product); Inquire Now is at its foot.
              return PlainProductCard(product: p, width: 130, onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => ProductScreen(product: p))));
            },
            childCount: _products.isEmpty && !_done ? 4 : _products.length,
          ),
        ),
      ),
      SliverToBoxAdapter(child: _loading && _products.isNotEmpty ? const LoadingRow() : const SizedBox(height: 28)),
    ]);
  }

  List<Widget> _groups(CategoryNode family) {
    final groups = family.children.where((g) => g.recursiveProductCount > 0).toList();
    if (groups.isEmpty) {
      return [_KindGrid(kinds: const [], all: family)];
    }
    final withKinds = groups.where((g) => g.children.any((k) => k.recursiveProductCount > 0)).toList();
    final lone = groups.where((g) => !g.children.any((k) => k.recursiveProductCount > 0)).toList();
    return [
      for (final g in withKinds) ...[
        InkWell(
          onTap: () => openCategory(context, g),
          child: Padding(
            padding: const EdgeInsets.only(bottom: 10),
            child: Row(children: [
              Expanded(child: Text(g.name, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w700, color: C.s800))),
              const Icon(Icons.chevron_right_rounded, size: 18, color: C.s400),
            ]),
          ),
        ),
        _KindGrid(kinds: g.children.where((k) => k.recursiveProductCount > 0).toList(), all: g),
        const SizedBox(height: 18),
      ],
      if (lone.isNotEmpty) ...[
        if (withKinds.isNotEmpty) Padding(padding: const EdgeInsets.only(bottom: 10), child: Text('More in ${family.name}', style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w700, color: C.s800))),
        _KindGrid(kinds: lone, all: family),
      ],
    ];
  }
}

class _KindGrid extends StatelessWidget {
  const _KindGrid({required this.kinds, this.all});
  final List<CategoryNode> kinds;
  final CategoryNode? all;
  @override
  Widget build(BuildContext context) {
    final cells = <Widget>[
      for (final k in kinds) _Kind(label: k.name, image: k.displayThumbnail, onTap: () => openCategory(context, k)),
      if (all != null) _Kind(label: 'View all', onTap: () => openCategory(context, all!), icon: Icons.grid_view_rounded),
    ];
    return GridView.count(
      crossAxisCount: 3,
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      mainAxisSpacing: 14,
      crossAxisSpacing: 8,
      childAspectRatio: 0.72,
      padding: EdgeInsets.zero,
      children: cells,
    );
  }
}

class _Kind extends StatelessWidget {
  const _Kind({required this.label, required this.onTap, this.image, this.icon});
  final String label;
  final String? image;
  final IconData? icon;
  final VoidCallback onTap;
  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      behavior: HitTestBehavior.opaque,
      child: Column(children: [
        AspectRatio(
          aspectRatio: 1,
          child: Container(
            decoration: BoxDecoration(shape: BoxShape.circle, color: C.s100, border: Border.all(color: const Color(0xB3E2E8F0))),
            clipBehavior: Clip.antiAlias,
            child: icon != null ? Icon(icon, size: 24, color: C.s500) : NetImg(image, width: 72),
          ),
        ),
        const SizedBox(height: 6),
        Text(label, maxLines: 2, textAlign: TextAlign.center, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 12, height: 1.2, color: C.s700)),
      ]),
    );
  }
}

/// A category's own page (the website's PhoneCategoryPage): the trail up to it, its name and how many products it
/// holds, then its products two across, more of them arriving as the end comes near, and at the end, the offer
/// to source what is not listed.
class CategoryPage extends StatefulWidget {
  const CategoryPage({super.key, required this.node});
  final CategoryNode node;
  @override
  State<CategoryPage> createState() => _CategoryPageState();
}

class _CategoryPageState extends State<CategoryPage> {
  final _scroll = ScrollController();
  final _products = <Product>[];
  int _page = 0;
  bool _loading = false, _done = false;

  @override
  void initState() {
    super.initState();
    _scroll.addListener(() {
      if (_scroll.position.extentAfter < 900) _next();
    });
    _next();
  }

  Future<void> _next() async {
    if (_loading || _done) return;
    setState(() => _loading = true);
    try {
      final page = _page + 1;
      final got = await Catalogue.products(categoryId: widget.node.id, page: page);
      if (!mounted) return;
      final seen = _products.map((p) => p.id).toSet();
      setState(() {
        _page = page;
        _products.addAll(got.where((p) => seen.add(p.id)));
        if (got.isEmpty || page >= 25) _done = true;
      });
    } catch (_) {
      if (mounted) setState(() => _done = true);
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final n = widget.node;
    return Scaffold(
      appBar: AppBar(
        titleSpacing: 0,
        title: GestureDetector(
          onTap: () => openSearch(context, n.name),
          child: Container(
            height: 38,
            margin: const EdgeInsets.only(right: 12),
            padding: const EdgeInsets.symmetric(horizontal: 14),
            decoration: BoxDecoration(color: C.s100, borderRadius: BorderRadius.circular(99)),
            child: Row(children: [
              const Icon(Icons.search_rounded, size: 18, color: C.s500),
              const SizedBox(width: 8),
              Expanded(child: Text(n.name, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w400, color: C.s800))),
            ]),
          ),
        ),
      ),
      body: CustomScrollView(controller: _scroll, slivers: [
        SliverToBoxAdapter(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(14, 12, 14, 14),
            child: Text.rich(
              TextSpan(text: '${n.name} ', children: [TextSpan(text: '(${_fmt(n.recursiveProductCount)})', style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600, color: C.s500))]),
              style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w800, color: C.s900, height: 1.2),
            ),
          ),
        ),
        SliverPadding(
          padding: const EdgeInsets.symmetric(horizontal: 14),
          sliver: SliverGrid(
            gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(crossAxisCount: 2, mainAxisSpacing: 16, crossAxisSpacing: 12, mainAxisExtent: 238),
            delegate: SliverChildBuilderDelegate(
              (context, i) {
                if (i >= _products.length) return const CardSkeleton();
                final p = _products[i];
                return PlainProductCard(product: p, onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => ProductScreen(product: p))));
              },
              childCount: _products.isEmpty && !_done ? 6 : _products.length,
            ),
          ),
        ),
        SliverToBoxAdapter(
          child: _loading && _products.isNotEmpty
              ? const LoadingRow()
              : _done
                  ? Container(
                      margin: EdgeInsets.fromLTRB(14, 24, 14, 32 + MediaQuery.viewPaddingOf(context).bottom),
                      padding: const EdgeInsets.fromLTRB(16, 20, 16, 20),
                      decoration: BoxDecoration(color: C.s50, borderRadius: BorderRadius.circular(14)),
                      child: Column(children: [
                        Text(_products.isEmpty ? 'Nothing listed here yet' : 'Not what you need?', style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w700, color: C.s800)),
                        const SizedBox(height: 4),
                        const Text('Our catalogue shows what we source, not all of it. Tell us what you need and our team in China will find it.', textAlign: TextAlign.center, style: TextStyle(fontSize: 13, height: 1.45, color: C.s500)),
                        const SizedBox(height: 12),
                        FilledButton(
                          style: FilledButton.styleFrom(backgroundColor: C.brandDark, shape: const StadiumBorder(), textStyle: const TextStyle(fontFamily: kFont, fontSize: 13, fontWeight: FontWeight.w800)),
                          onPressed: () => showQuote(context, lookingFor: n.name),
                          child: const Text('Request this product'),
                        ),
                      ]),
                    )
                  : SizedBox(height: 24 + MediaQuery.viewPaddingOf(context).bottom),
        ),
      ]),
    );
  }
}

String _fmt(int n) {
  final s = n.toString();
  final b = StringBuffer();
  for (var i = 0; i < s.length; i++) {
    if (i > 0 && (s.length - i) % 3 == 0) b.write(',');
    b.write(s[i]);
  }
  return b.toString();
}
