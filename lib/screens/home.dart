import 'dart:async';

import 'package:flutter/material.dart';

import '../core/api.dart';
import '../core/session.dart';
import '../models.dart';
import '../theme.dart';
import '../widgets/refresh.dart';
import '../widgets/ui.dart';
import 'categories.dart';
import 'product.dart';
import 'quote.dart';
import 'rankings.dart';
import 'search.dart';
import 'shell.dart';

/// The homepage on a phone, as the website's (PhoneChrome's top, PhoneHomeTop and the hero's grid): the logo
/// and the search box, the catalogue's families in a row that stays under it, the ways in, then products, more of
/// them arriving as the end comes near. Picking a family turns the products into that family's. No China trip.
class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key, required this.scroll});
  final ScrollController scroll;
  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  List<CategoryNode> _families = [];
  String? _picked;
  final _products = <Product>[];
  int _page = 0;
  bool _loading = false, _done = false;
  String? _error;
  int _seq = 0;

  @override
  void initState() {
    super.initState();
    widget.scroll.addListener(_nearEnd);
    Catalogue.tree().then((t) {
      if (!mounted) return;
      // The real top-level families, largest first, as the website's row (promoted shortcuts are not families).
      setState(() => _families = t.where((n) => !n.promotedCopy && isGridEligibleRoot(n)).toList());
    });
    _loadNext();
  }

  @override
  void dispose() {
    widget.scroll.removeListener(_nearEnd);
    super.dispose();
  }

  void _nearEnd() {
    if (widget.scroll.hasClients && widget.scroll.position.extentAfter < 900) _loadNext();
  }

  Future<void> _loadNext() async {
    if (_loading || _done) return;
    final mine = _seq;
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final page = _page + 1;
      final got = _picked == null
          ? await Catalogue.products(limit: 40, exclude: _products.map((p) => p.id).toList())
          : await Catalogue.products(categoryId: _picked, page: page, limit: 40);
      if (mine != _seq || !mounted) return;
      final seen = _products.map((p) => p.id).toSet();
      setState(() {
        _page = page;
        _products.addAll(got.where((p) => seen.add(p.id)));
        if (got.isEmpty || page >= 10) _done = true;
      });
    } on ApiException catch (e) {
      if (mine == _seq && mounted) setState(() => _error = e.message);
    } finally {
      if (mine == _seq && mounted) setState(() => _loading = false);
    }
  }

  void _pick(String? id) {
    if (id == _picked) return;
    setState(() {
      _seq++;
      _picked = id;
      _products.clear();
      _page = 0;
      _done = false;
      _loading = false;
    });
    if (widget.scroll.hasClients && widget.scroll.offset > 120) widget.scroll.jumpTo(120);
    _loadNext();
  }

  Future<void> _refresh() async {
    setState(() {
      _seq++;
      _products.clear();
      _page = 0;
      _done = false;
      _loading = false;
    });
    await _loadNext();
  }

  void _open(Product p) => Navigator.push(context, MaterialPageRoute(builder: (_) => ProductScreen(product: p)));

  @override
  Widget build(BuildContext context) {
    return ColoredBox(
      color: const Color(0xFFF5F7FA),
      child: Column(children: [
        const _TopBar(),
        Expanded(
          child: AffhanRefresh(
            onRefresh: _refresh,
            child: CustomScrollView(
              controller: widget.scroll,
              physics: AffhanRefresh.physics,
              slivers: [
                SliverPersistentHeader(pinned: true, delegate: _FamiliesHeader(families: _families, picked: _picked, onPick: _pick)),
                const SliverToBoxAdapter(child: _WaysIn()),
                SliverPadding(
                  padding: const EdgeInsets.fromLTRB(14, 14, 14, 0),
                  sliver: SliverGrid(
                    gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(crossAxisCount: 2, mainAxisSpacing: 12, crossAxisSpacing: 12, mainAxisExtent: 255),
                    delegate: SliverChildBuilderDelegate(
                      (context, i) {
                        if (i >= _products.length) return const CardSkeleton(glass: true);
                        final p = _products[i];
                        return GlassProductCard(product: p, onOpen: () => _open(p), onInquire: () => showQuote(context, product: p));
                      },
                      childCount: _products.isEmpty && !_done && _error == null ? 6 : _products.length,
                    ),
                  ),
                ),
                SliverToBoxAdapter(
                  child: _error != null
                      ? Padding(
                          padding: const EdgeInsets.all(24),
                          child: Column(children: [
                            Text(_error!, textAlign: TextAlign.center, style: const TextStyle(color: C.s600)),
                            const SizedBox(height: 10),
                            OutlinedButton(onPressed: _loadNext, child: const Text('Try again')),
                          ]),
                        )
                      : _loading && _products.isNotEmpty
                          ? const LoadingRow()
                          : _done && _products.isEmpty
                              ? const Padding(padding: EdgeInsets.all(40), child: Text('Nothing in this family to show yet.', textAlign: TextAlign.center, style: TextStyle(color: C.s500)))
                              : const SizedBox(height: 24),
                ),
              ],
            ),
          ),
        ),
      ]),
    );
  }
}

/// The logo and the search box, whose hint turns through the catalogue's big categories, each with its picture.
class _TopBar extends StatefulWidget {
  const _TopBar();
  @override
  State<_TopBar> createState() => _TopBarState();
}

class _TopBarState extends State<_TopBar> {
  List<Hint> _hints = [];
  int _at = 0;
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    Catalogue.hints().then((h) {
      if (!mounted || h.isEmpty) return;
      setState(() => _hints = h);
      _timer = Timer.periodic(const Duration(milliseconds: 3200), (_) {
        if (mounted) setState(() => _at = (_at + 1) % _hints.length);
      });
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final hint = _hints.isEmpty ? null : _hints[_at % _hints.length];
    return Container(
      color: Colors.white,
      padding: EdgeInsets.only(top: MediaQuery.paddingOf(context).top),
      child: Container(
        height: 56,
        padding: const EdgeInsets.only(left: 12, right: 10),
        decoration: const BoxDecoration(border: Border(bottom: BorderSide(color: C.s100))),
        child: Row(children: [
          Image.asset('assets/images/logo.png', width: 40, height: 40),
          const SizedBox(width: 10),
          Expanded(
            child: Container(
              height: 40,
              padding: const EdgeInsets.only(left: 14, right: 4),
              decoration: BoxDecoration(color: C.s100, borderRadius: BorderRadius.circular(99), border: Border.all(color: const Color(0xCCE2E8F0))),
              child: Row(children: [
                Expanded(
                  child: GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    onTap: () => openSearch(context),
                    child: AnimatedSwitcher(
                      duration: const Duration(milliseconds: 380),
                      transitionBuilder: (child, a) => ClipRect(
                        child: SlideTransition(position: Tween(begin: const Offset(0, 0.6), end: Offset.zero).animate(CurvedAnimation(parent: a, curve: Curves.easeOutCubic)), child: FadeTransition(opacity: a, child: child)),
                      ),
                      child: Row(
                        key: ValueKey(hint?.id ?? 'none'),
                        children: [
                          if (hint?.image != null) ...[
                            ClipOval(child: SizedBox(width: 22, height: 22, child: NetImg(hint!.image, width: 22))),
                            const SizedBox(width: 8),
                          ],
                          Expanded(child: Text(hint?.name ?? 'Search products', maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 14, color: C.s500))),
                        ],
                      ),
                    ),
                  ),
                ),
                Container(width: 1, height: 20, color: C.s200, margin: const EdgeInsets.only(right: 2)),
                IconButton(
                  onPressed: () => openPhotoSearch(context),
                  icon: const Icon(Icons.photo_camera_outlined, size: 19, color: C.s600),
                  tooltip: 'Search by photo',
                  visualDensity: VisualDensity.compact,
                ),
                Material(
                  color: C.brandDark,
                  shape: const StadiumBorder(),
                  child: InkWell(
                    customBorder: const StadiumBorder(),
                    onTap: () => openSearch(context),
                    child: const SizedBox(width: 44, height: 32, child: Icon(Icons.search_rounded, size: 19, color: Colors.white)),
                  ),
                ),
              ]),
            ),
          ),
        ]),
      ),
    );
  }
}

class _FamiliesHeader extends SliverPersistentHeaderDelegate {
  _FamiliesHeader({required this.families, required this.picked, required this.onPick});
  final List<CategoryNode> families;
  final String? picked;
  final ValueChanged<String?> onPick;

  @override
  double get minExtent => 44;
  @override
  double get maxExtent => 44;
  @override
  bool shouldRebuild(_FamiliesHeader old) => old.families != families || old.picked != picked;

  @override
  Widget build(BuildContext context, double shrinkOffset, bool overlapsContent) {
    return Container(
      decoration: const BoxDecoration(color: Colors.white, border: Border(bottom: BorderSide(color: Color(0xB3E2E8F0)))),
      child: Stack(children: [
        ListView(
          scrollDirection: Axis.horizontal,
          padding: const EdgeInsets.only(left: 16, right: 56),
          children: [
            _FamilyTab(label: 'All', on: picked == null, onTap: () => onPick(null)),
            for (final f in families) _FamilyTab(label: f.name, on: picked == f.id, onTap: () => onPick(f.id)),
          ],
        ),
        Positioned(
          right: 44,
          top: 0,
          bottom: 0,
          width: 32,
          child: IgnorePointer(child: DecoratedBox(decoration: BoxDecoration(gradient: LinearGradient(colors: [Colors.white.withValues(alpha: 0), Colors.white])))),
        ),
        Positioned(
          right: 0,
          top: 0,
          bottom: 0,
          width: 44,
          child: Material(
            color: Colors.white,
            child: InkWell(
              onTap: () => _familySheet(context),
              child: const Icon(Icons.keyboard_arrow_down_rounded, size: 24, color: C.s700),
            ),
          ),
        ),
      ]),
    );
  }

  void _familySheet(BuildContext context) {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      showDragHandle: false,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(24))),
      builder: (context) {
        final rows = <(String?, String)>[(null, 'All'), ...families.map((f) => (f.id, f.name))];
        return ConstrainedBox(
          constraints: BoxConstraints(maxHeight: MediaQuery.sizeOf(context).height * 0.78),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            const SheetHandle(),
            Flexible(
              child: ListView(shrinkWrap: true, padding: EdgeInsets.fromLTRB(8, 0, 8, 16 + MediaQuery.viewPaddingOf(context).bottom), children: [
                for (final r in rows)
                  InkWell(
                    borderRadius: BorderRadius.circular(16),
                    onTap: () {
                      Navigator.pop(context);
                      onPick(r.$1);
                    },
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 15),
                      child: Row(children: [
                        Expanded(child: Text(r.$2, style: TextStyle(fontSize: 15, fontWeight: picked == r.$1 ? FontWeight.w700 : FontWeight.w400, color: picked == r.$1 ? C.s900 : C.s700))),
                        Container(
                          width: 24,
                          height: 24,
                          decoration: BoxDecoration(shape: BoxShape.circle, color: picked == r.$1 ? C.brandDark : null, border: picked == r.$1 ? null : Border.all(color: C.s300, width: 1.5)),
                          child: picked == r.$1 ? Center(child: Container(width: 10, height: 10, decoration: const BoxDecoration(color: Colors.white, shape: BoxShape.circle))) : null,
                        ),
                      ]),
                    ),
                  ),
              ]),
            ),
          ]),
        );
      },
    );
  }
}

class _FamilyTab extends StatelessWidget {
  const _FamilyTab({required this.label, required this.on, required this.onTap});
  final String label;
  final bool on;
  final VoidCallback onTap;
  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      behavior: HitTestBehavior.opaque,
      child: Padding(
        padding: const EdgeInsets.only(right: 20),
        // As wide as its bold self (an invisible bold copy in the same place), so picking one never moves the tabs
        // after it; the line under it is as wide as the name. IntrinsicWidth gives the row's unbounded width a size.
        child: IntrinsicWidth(
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            const Spacer(),
            Stack(alignment: Alignment.center, children: [
              Opacity(opacity: 0, child: Text(label, style: const TextStyle(fontSize: 14.5, fontWeight: FontWeight.w700))),
              Text(label, style: TextStyle(fontSize: 14.5, fontWeight: on ? FontWeight.w700 : FontWeight.w500, color: on ? C.s900 : C.s500)),
            ]),
            const Spacer(),
            AnimatedOpacity(
              duration: const Duration(milliseconds: 160),
              opacity: on ? 1 : 0,
              child: Container(height: 3, decoration: BoxDecoration(color: C.brandDark, borderRadius: BorderRadius.circular(99))),
            ),
          ]),
        ),
      ),
    );
  }
}

/// Alibaba's ways in: Source by category, Request for Quotation, Top Ranking, AFFHAN Shipping.
class _WaysIn extends StatelessWidget {
  const _WaysIn();
  @override
  Widget build(BuildContext context) {
    final ways = [
      ('Source by category', 'source', () => Shell.go(1)),
      ('Request for Quotation', 'request', () => showQuote(context)),
      ('Top Ranking', 'ranking', () => Navigator.push(context, MaterialPageRoute(builder: (_) => const TopRankingScreen()))),
      ('AFFHAN Shipping', 'shipping', () => openWeb(context, '/shipping/')),
    ];
    return SizedBox(
      height: 62,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.fromLTRB(14, 12, 14, 2),
        itemCount: ways.length,
        separatorBuilder: (_, _) => const SizedBox(width: 10),
        itemBuilder: (context, i) {
          final w = ways[i];
          return Material(
            color: Colors.white.withValues(alpha: 0.85),
            borderRadius: BorderRadius.circular(10),
            child: InkWell(
              borderRadius: BorderRadius.circular(10),
              onTap: w.$3,
              child: Container(
                constraints: const BoxConstraints(maxWidth: 140),
                padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 6),
                child: Row(mainAxisSize: MainAxisSize.min, children: [
                  Image.asset('assets/ways-in/${w.$2}.webp', width: 28, height: 28),
                  const SizedBox(width: 8),
                  Flexible(child: Text(w.$1, maxLines: 2, style: const TextStyle(fontSize: 12, height: 1.3, fontWeight: FontWeight.w600, color: C.s800))),
                ]),
              ),
            ),
          );
        },
      ),
    );
  }
}

/// The search, on the whole screen (search.dart); the categories screen's own entry is the Categories tab.
void openSearch(BuildContext context, [String initial = '']) =>
    Navigator.push(context, PageRouteBuilder(pageBuilder: (_, _, _) => SearchScreen(initial: initial), transitionsBuilder: (_, a, _, child) => FadeTransition(opacity: a, child: child)));

/// A category's own page, from anywhere (categories.dart).
void openCategory(BuildContext context, CategoryNode node) => Navigator.push(context, MaterialPageRoute(builder: (_) => CategoryPage(node: node)));
