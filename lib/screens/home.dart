import 'dart:async';

import 'package:flutter/material.dart';

import '../core/api.dart';
import '../core/interests.dart';
import '../core/offline.dart';
import '../core/session.dart';
import '../models.dart';
import '../theme.dart';
import '../widgets/no_internet.dart';
import '../widgets/refresh.dart';
import '../widgets/ui.dart';
import 'categories.dart';
import 'more.dart';
import 'product.dart';
import 'quote.dart';
import 'rankings.dart';
import 'search.dart';
import 'shell.dart';
import 'shipping.dart';

const _bg = Color(0xFFF5F7FA);

/// The homepage on a phone, as the website's (PhoneChrome's top, PhoneHomeTop and the hero's grid), with the parts
/// of Alibaba's the owner circled (2026-10-16): the logo and the search box; the catalogue's families in a row that
/// stays under it; the ways in; the account's own tiles, Browsing history and the categories it has looked at; then a
/// row that stays as well, Products and Inspirations, and what it picks. Picking a family turns both into that
/// family's. Top Ranking is the ways-in card's alone, opening its own screen, as on Alibaba's home: it had been a
/// pill as well, the same thing twice on one page (the owner, 2026-10-17). No China trip.
class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key, required this.scroll});
  final ScrollController scroll;
  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

enum _Mode { products, inspirations }

class _HomeScreenState extends State<HomeScreen> {
  List<CategoryNode> _families = [];
  Map<String, CategoryNode> _index = {};
  List<CategoryNode> _suggested = [];
  String? _picked;
  _Mode _mode = _Mode.products;

  // Products, more of them arriving as the end comes near.
  final _products = <Product>[];
  int _page = 0;
  bool _loading = false, _done = false;
  String? _error;
  int _seq = 0;
  // The next page could not load for want of a connection: what is shown stays, with a line under it, and the page
  // loads once the connection is back (core/offline.dart).
  bool _stalled = false;

  // Inspirations: the categories, each card reading its own row as it comes near, kept while the family stays.
  List<CategoryNode>? _sections;
  final _rows = <String, Future<List<Product>>>{};
  final _rowsRead = <String, List<Product>>{};

  @override
  void initState() {
    super.initState();
    widget.scroll.addListener(_nearEnd);
    Offline.back.addListener(_cameBack);
    _loadTree();
    _loadNext();
  }

  /// The connection is back: what could not load loads now, by itself ("net pota udane loading", the owner).
  void _cameBack() {
    if (!mounted) return;
    if (_families.isEmpty) _loadTree();
    if (_stalled) {
      setState(() => _stalled = false);
      _loadNext();
    } else if (_error != null || _products.isEmpty) {
      _refresh();
    }
  }

  /// Retry, pressed: the next page where the list stopped, else the whole feed.
  void _retry() {
    if (_stalled) {
      setState(() => _stalled = false);
      _loadNext();
    } else {
      _refresh();
    }
  }

  void _loadTree() {
    Catalogue.tree().then((t) {
      if (!mounted) return;
      // The real top-level families, largest first, as the website's row (promoted shortcuts are not families).
      final families = t.where((n) => !n.promotedCopy && isGridEligibleRoot(n)).toList();
      setState(() {
        _families = families;
        _index = indexTree(t);
        _suggested = _inTurn(families).where((n) => n.displayThumbnail != null).take(8).toList();
        if (_mode == _Mode.inspirations) _sections = _sectionsFor();
      });
    });
  }

  @override
  void dispose() {
    widget.scroll.removeListener(_nearEnd);
    Offline.back.removeListener(_cameBack);
    super.dispose();
  }

  void _nearEnd() {
    final s = widget.scroll;
    if (!s.hasClients || s.position.extentAfter > 900) return;
    if (_mode == _Mode.products) _loadNext();
  }

  Future<void> _loadNext() async {
    if (_loading || _done || _stalled) return;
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
      if (mine != _seq || !mounted) return;
      // No connection under products already shown: they stay, the line under them says so (NoInternetLine).
      if (e.unreachable && _products.isNotEmpty) {
        setState(() => _stalled = true);
      } else {
        setState(() => _error = e.message);
      }
    } finally {
      if (mine == _seq && mounted) setState(() => _loading = false);
    }
  }

  /// Called inside setState.
  void _clearAll() {
    _seq++;
    _products.clear();
    _page = 0;
    _done = false;
    _loading = false;
    _error = null;
    _stalled = false;
    _rows.clear();
    _rowsRead.clear();
    _sections = _families.isEmpty ? null : _sectionsFor();
  }

  /// What the mode on show needs, when it has nothing yet.
  void _fill() {
    if (_mode == _Mode.products) _loadNext();
  }

  void _pick(String? id) {
    if (id == _picked) return;
    setState(() {
      _picked = id;
      _clearAll();
    });
    _toFeedTop();
    _fill();
  }

  void _setMode(_Mode m) {
    if (m != _mode) {
      setState(() {
        _mode = m;
        if (m == _Mode.inspirations && _families.isNotEmpty) _sections ??= _sectionsFor();
      });
      _fill();
    }
    _toFeedTop();
  }

  Future<void> _refresh() async {
    await Interests.I.load();
    if (!mounted) return;
    setState(_clearAll);
    if (_mode == _Mode.products) await _loadNext();
    if (_mode == _Mode.inspirations && _sections != null) await Future.wait(_sections!.take(2).map(_row));
  }

  /// Where the row of modes reaches its place under the families: the feed's own top.
  double get _feedTop => _WaysIn.height + (_tileItems().isEmpty ? 0 : _Tiles.heightFor(context));

  /// To the feed's top when it is further down.
  void _toFeedTop() {
    final s = widget.scroll;
    if (s.hasClients && s.offset > _feedTop) s.jumpTo(_feedTop);
  }

  /// The families' kinds in turn, largest first: each family's biggest, then each one's next.
  List<CategoryNode> _inTurn(List<CategoryNode> families) {
    final lists = [
      for (final f in families) flattenLeaves(f).where((n) => n.recursiveProductCount >= 6).toList()..sort((a, b) => b.recursiveProductCount.compareTo(a.recursiveProductCount)),
    ];
    final out = <CategoryNode>[];
    final seen = <String>{};
    for (var i = 0;; i++) {
      var any = false;
      for (final l in lists) {
        if (i >= l.length) continue;
        any = true;
        if (seen.add(l[i].id)) out.add(l[i]);
      }
      if (!any) return out;
    }
  }

  bool _under(CategoryNode n, String rootId) {
    for (CategoryNode? c = n; c != null; c = _index[c.parentId]) {
      if (c.id == rootId) return true;
    }
    return false;
  }

  /// The inspirations, the biggest first (the owner, 2026-10-16: a six-product category the account had looked at
  /// led them): the family's kinds, or every family's, the account's own categories among them by their size.
  List<CategoryNode> _sectionsFor() {
    final fam = _picked == null ? null : _families.where((f) => f.id == _picked).firstOrNull;
    final out = <CategoryNode>[];
    final seen = <String>{};
    void add(CategoryNode n) {
      if (n.recursiveProductCount >= 6 && seen.add(n.id)) out.add(n);
    }

    for (final n in Interests.I.current ? Interests.I.categories : const <CategoryNode>[]) {
      if (fam == null || _under(n, fam.id)) add(n);
    }
    _inTurn(fam == null ? _families : [fam]).forEach(add);
    out.sort((a, b) => b.recursiveProductCount.compareTo(a.recursiveProductCount));
    return out.take(60).toList();
  }

  /// A card's row: the category's products that its name says best first (the search, kept to the category), as
  /// the website's Top Ranking finds its ranked ones. The newest alone can be anything filed there: Home Office
  /// Storage's are sunglasses and wall stickers.
  Future<List<Product>> _row(CategoryNode n) => _rows[n.id] ??= Catalogue.products(categoryId: n.id, query: categoryLabel(n.name, _index[n.parentId]?.name), limit: 10).then((l) {
        _rowsRead[n.id] = l;
        return l;
      }, onError: (Object _) => _rowsRead[n.id] = const <Product>[]);

  /// The account's own tiles: Browsing history with its latest picture, then the categories it has looked at;
  /// for anyone else, the families' biggest kinds in turn.
  List<_TileItem> _tileItems() {
    final i = Interests.I;
    final last = i.current ? i.viewed.where((p) => p.imageUrl != null).firstOrNull : null;
    final mine = i.current ? i.categories.where((n) => n.displayThumbnail != null).toList() : const <CategoryNode>[];
    // The account's own first, then the catalogue's biggest kinds, so the row never ends after one or two (the owner,
    // 2026-10-16: a new account's row stopped at Pet Shower Products).
    final seen = <String>{};
    final cats = [...mine, ..._suggested].where((n) => seen.add(n.id)).take(8);
    return [
      if (last != null) _TileItem('Browsing history', last.imageUrl, () => Navigator.push(context, MaterialPageRoute(builder: (_) => const HistoryScreen()))),
      for (final n in cats)
        _TileItem(
          '${mine.contains(n) ? 'Keep looking for ' : ''}${categoryLabel(n.name, _index[n.parentId]?.name)}',
          n.displayThumbnail,
          () => openCategory(context, n),
        ),
    ];
  }

  void _open(Product p) => Navigator.push(context, MaterialPageRoute(builder: (_) => ProductScreen(product: p)));

  @override
  Widget build(BuildContext context) {
    return ColoredBox(
      color: _bg,
      child: Column(children: [
        const _TopBar(),
        Expanded(
          child: AffhanRefresh(
            onRefresh: _refresh,
            child: ListenableBuilder(
              listenable: Interests.I,
              builder: (context, _) {
                final tiles = _tileItems();
                return CustomScrollView(
                  controller: widget.scroll,
                  physics: AffhanRefresh.physics,
                  slivers: [
                    SliverPersistentHeader(pinned: true, delegate: _FamiliesHeader(families: _families, picked: _picked, onPick: _pick)),
                    SliverToBoxAdapter(child: _WaysIn(onRanking: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const TopRankingScreen())))),
                    if (tiles.isNotEmpty) SliverToBoxAdapter(child: _Tiles(items: tiles)),
                    SliverPersistentHeader(pinned: true, delegate: _ModesHeader(mode: _mode, onPick: _setMode)),
                    ...switch (_mode) {
                      _Mode.products => _productSlivers(),
                      _Mode.inspirations => _inspirationSlivers(),
                    },
                  ],
                );
              },
            ),
          ),
        ),
      ]),
    );
  }

  List<Widget> _productSlivers() => [
        SliverPadding(
          padding: const EdgeInsets.fromLTRB(14, 4, 14, 0),
          sliver: SliverGrid(
            gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(crossAxisCount: 2, mainAxisSpacing: 12, crossAxisSpacing: 12, mainAxisExtent: 290),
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
          // No connection: the no-internet screen where the products go, or a line under those already shown; either
          // way the feed loads by itself once the connection is back (_cameBack).
          child: _error != null
              ? LoadFailed(onRetry: _retry, other: _Failed(text: _error!, onRetry: _loadNext))
              : _stalled
                  ? NoInternetLine(onRetry: _retry)
                  : _loading && _products.isNotEmpty
                      ? const LoadingRow()
                      : _done && _products.isEmpty
                          ? const _Nothing()
                          : const SizedBox(height: 24),
        ),
      ];

  List<Widget> _inspirationSlivers() {
    final sections = _sections;
    if (sections == null) return const [SliverToBoxAdapter(child: LoadingRow())];
    if (sections.isEmpty) return const [SliverToBoxAdapter(child: _Nothing())];
    return [
      // Full width on white, as Alibaba's sections, ruled off from each other.
      SliverList.builder(
        itemCount: sections.length,
        itemBuilder: (context, i) {
          final n = sections[i];
          final parent = _index[n.parentId]?.name;
          return _Inspiration(node: n, label: categoryLabel(n.name, parent), parent: parent, products: _row(n), read: _rowsRead[n.id], last: i == sections.length - 1);
        },
      ),
      const SliverToBoxAdapter(child: ColoredBox(color: Colors.white, child: SizedBox(height: 24, width: double.infinity))),
    ];
  }

}

class _Failed extends StatelessWidget {
  const _Failed({required this.text, required this.onRetry});
  final String text;
  final VoidCallback onRetry;
  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.all(24),
        child: Column(children: [
          Text(text, textAlign: TextAlign.center, style: const TextStyle(color: C.s600)),
          const SizedBox(height: 10),
          OutlinedButton(onPressed: onRetry, child: const Text('Try again')),
        ]),
      );
}

class _Nothing extends StatelessWidget {
  const _Nothing();
  @override
  Widget build(BuildContext context) =>
      const Padding(padding: EdgeInsets.all(40), child: Text('Nothing in this family to show yet.', textAlign: TextAlign.center, style: TextStyle(color: C.s500)));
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
          padding: const EdgeInsets.only(left: 14, right: 56),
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
              // 13.5: Alibaba's own tabs measure 13 on this phone (the owner, 2026-10-17: at 15.5 "very big"); the website's
              // colours, grey and the chosen one dark and bold.
              Opacity(opacity: 0, child: Text(label, style: const TextStyle(fontSize: 13.5, fontWeight: FontWeight.w700))),
              Text(label, style: TextStyle(fontSize: 13.5, fontWeight: on ? FontWeight.w700 : FontWeight.w500, color: on ? C.s900 : C.s500)),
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

/// Alibaba's ways in: Source by category, Request for Quotation, Top Ranking (its own screen), AFFHAN Shipping.
class _WaysIn extends StatelessWidget {
  const _WaysIn({required this.onRanking});
  final VoidCallback onRanking;
  static const height = 62.0;
  static const _wayStyle = TextStyle(fontSize: 11, height: 1.2, fontWeight: FontWeight.w600, color: Color(0xFF222222));
  @override
  Widget build(BuildContext context) {
    final ways = [
      // The last field: the name on one line, its card as wide as it needs (the owner, 2026-10-17: AFFHAN Shipping in
      // one line).
      ('Source by category', 'source', () => Shell.go(1), false),
      ('Request for Quotation', 'request', () => showQuote(context), false),
      ('Top Ranking', 'ranking', onRanking, true),
      ('AFFHAN Shipping', 'shipping', () => openShipping(context), true),
    ];
    return SizedBox(
      height: height,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.fromLTRB(14, 12, 14, 2),
        itemCount: ways.length,
        // Alibaba's row, measured from the owner's screenshot (2026-10-17) and scaled to this screen: cards of one width,
        // 139 by 48, five apart; the picture about 25 across where it is drawn; the name in two lines of 11.
        separatorBuilder: (_, _) => const SizedBox(width: 5),
        itemBuilder: (context, i) {
          final w = ways[i];
          return Material(
            color: Colors.white,
            borderRadius: BorderRadius.circular(8),
            child: InkWell(
              borderRadius: BorderRadius.circular(8),
              onTap: w.$3,
              child: Container(
                constraints: const BoxConstraints(minWidth: 139),
                padding: const EdgeInsets.symmetric(horizontal: 7),
                child: Row(mainAxisSize: MainAxisSize.min, children: [
                  Image.asset('assets/ways-in/${w.$2}.webp', width: 36, height: 36),
                  const SizedBox(width: 3),
                  if (w.$4)
                    Text(w.$1, maxLines: 1, softWrap: false, style: _wayStyle)
                  else
                    SizedBox(width: 139 - 14 - 36 - 3, child: Text(w.$1, maxLines: 2, overflow: TextOverflow.ellipsis, style: _wayStyle)),
                ]),
              ),
            ),
          );
        },
      ),
    );
  }
}

class _TileItem {
  const _TileItem(this.label, this.image, this.onTap);
  final String label;
  final String? image;
  final VoidCallback onTap;
}

/// Alibaba's tiles (the owner's image 8): Browsing history with the latest picture, then the categories the account
/// has looked at, each with its own picture; for anyone else, the catalogue's biggest kinds.
class _Tiles extends StatelessWidget {
  const _Tiles({required this.items});
  final List<_TileItem> items;
  // Alibaba's tiles, measured against ours on this phone (2026-10-21; the crops' scale, 1.079 px a point, from the bottom
  // tabs' spacing): about 106 wide, five apart, the picture 92, the name under it in 11 semibold (13 had read as big),
  // two lines at most.
  static const _width = 106.0, _picture = 92.0;
  static const _caption = TextStyle(fontSize: 11, height: 1.2, fontWeight: FontWeight.w600, color: Color(0xFF222222));

  /// Its height at the reader's text size: the row's top gap, the picture, the caption's two lines.
  static double heightFor(BuildContext context) => 12 + 7 + _picture + 7 + MediaQuery.textScalerOf(context).scale(11) * 1.2 * 2 + 10;
  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: heightFor(context),
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.fromLTRB(14, 12, 14, 0),
        itemCount: items.length,
        separatorBuilder: (_, _) => const SizedBox(width: 5),
        itemBuilder: (context, i) {
          final t = items[i];
          return Material(
            color: Colors.white,
            borderRadius: BorderRadius.circular(10),
            child: InkWell(
              borderRadius: BorderRadius.circular(10),
              onTap: t.onTap,
              child: SizedBox(
                width: _width,
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(7, 7, 7, 0),
                  child: Column(children: [
                    SizedBox(width: _picture, height: _picture, child: NetImg(t.image, width: _picture, radius: 6)),
                    const SizedBox(height: 7),
                    Text(t.label, maxLines: 2, textAlign: TextAlign.center, overflow: TextOverflow.ellipsis, style: _caption),
                  ]),
                ),
              ),
            ),
          );
        },
      ),
    );
  }
}

/// The row of modes, as Alibaba's pills under its tiles: it stays under the families once it reaches them.
class _ModesHeader extends SliverPersistentHeaderDelegate {
  _ModesHeader({required this.mode, required this.onPick});
  final _Mode mode;
  final ValueChanged<_Mode> onPick;

  // Each with its picture before it, as Alibaba's pills (the owner's glossy heart and glowing bulb, 2026-10-21), at
  // Alibaba's measures on this phone: pills 28 high, pictures 13, five to the word, the words 13 (14.5 had read as big),
  // the chosen one medium in a dark ring.
  // The bulb (the owner's, 2026-10-21) carries its rays in its picture: in 15 its bulb is the heart's size in 13.
  static const _labels = {
    _Mode.products: ('Products', 'assets/images/pill-products.webp', 13.0),
    _Mode.inspirations: ('Inspirations', 'assets/images/pill-inspirations.webp', 15.0),
  };

  @override
  double get minExtent => 46;
  @override
  double get maxExtent => 46;
  @override
  bool shouldRebuild(_ModesHeader old) => old.mode != mode;

  @override
  Widget build(BuildContext context, double shrinkOffset, bool overlapsContent) {
    return Container(
      decoration: BoxDecoration(color: _bg, border: overlapsContent ? const Border(bottom: BorderSide(color: Color(0xB3E2E8F0))) : null),
      child: ListView(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.fromLTRB(14, 9, 14, 9),
        children: [
          for (final m in _Mode.values)
            Padding(
              padding: const EdgeInsets.only(right: 8),
              child: Material(
                color: Colors.white,
                shape: StadiumBorder(side: BorderSide(color: m == mode ? const Color(0xFF222222) : Colors.transparent, width: 1.4)),
                child: InkWell(
                  customBorder: const StadiumBorder(),
                  onTap: () => onPick(m),
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(13, 0, 13, 0),
                    child: Row(mainAxisSize: MainAxisSize.min, children: [
                      Image.asset(_labels[m]!.$2, width: _labels[m]!.$3, height: _labels[m]!.$3, fit: BoxFit.contain, filterQuality: FilterQuality.medium),
                      const SizedBox(width: 5),
                      Text(_labels[m]!.$1, style: TextStyle(fontSize: 13, fontWeight: m == mode ? FontWeight.w500 : FontWeight.w400, color: const Color(0xFF222222))),
                    ]),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

/// An inspiration as Alibaba's Inspirations lays one out, measured from the owner's screenshots on this phone
/// (2026-10-17): no card, a white band ruled off from the next; the category's name in 16 bold with a chevron; a line
/// in 13 with its figure in bold; then a row of 108-point square pictures, five apart, the fourth cut by the edge,
/// each with one line under it. Alibaba's line counts searches and inquiries and its pictures carry prices; ours
/// counts products and carries names, the figures we have.
class _Inspiration extends StatelessWidget {
  const _Inspiration({required this.node, required this.label, required this.parent, required this.products, this.read, this.last = false});
  final CategoryNode node;
  final String label;
  final String? parent;
  final Future<List<Product>> products;

  /// The row as last read, so a section scrolled back to is drawn at once.
  final List<Product>? read;

  /// The last section: no rule under it.
  final bool last;

  static const _side = 14.0;
  static const _tile = 108.0;

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<List<Product>>(
      future: products,
      initialData: read,
      builder: (context, snap) {
        final list = snap.data;
        if (snap.hasError || (list != null && list.isEmpty)) return const SizedBox.shrink();
        final line = MediaQuery.textScalerOf(context).scale(12.5) * 1.25;
        return Container(
          color: Colors.white,
          padding: const EdgeInsets.only(top: 16),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            InkWell(
              onTap: () => openCategory(context, node, query: label),
              child: Padding(
                padding: const EdgeInsets.fromLTRB(_side, 0, 8, 0),
                child: Row(children: [
                  Expanded(child: Text(label, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 16, height: 1.25, fontWeight: FontWeight.w700, color: Color(0xFF222222)))),
                  const Icon(Icons.chevron_right_rounded, size: 22, color: Color(0xFF333333)),
                ]),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(_side, 5, _side, 0),
              child: Text.rich(
                TextSpan(children: [
                  TextSpan(text: '${fmtCount(node.recursiveProductCount)} products', style: const TextStyle(fontWeight: FontWeight.w700, color: Color(0xFF111111))),
                  TextSpan(text: parent != null ? ' in $parent' : ' to source'),
                ]),
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(fontSize: 13, height: 1.23, color: Color(0xFF333333)),
              ),
            ),
            const SizedBox(height: 12),
            SizedBox(
              height: _tile + 10 + line,
              child: list == null
                  ? ListView(scrollDirection: Axis.horizontal, physics: const NeverScrollableScrollPhysics(), padding: const EdgeInsets.symmetric(horizontal: _side), children: [
                      for (var i = 0; i < 4; i++)
                        Container(width: _tile, height: _tile, margin: EdgeInsets.only(right: 5, bottom: 10 + line), decoration: BoxDecoration(color: C.tile, borderRadius: BorderRadius.circular(4))),
                    ])
                  : ListView.separated(
                      scrollDirection: Axis.horizontal,
                      padding: const EdgeInsets.symmetric(horizontal: _side),
                      itemCount: list.length,
                      separatorBuilder: (_, _) => const SizedBox(width: 5),
                      itemBuilder: (context, i) => _Mini(product: list[i]),
                    ),
            ),
            const SizedBox(height: 16),
            if (!last) const Divider(height: 1, thickness: 1, indent: _side, endIndent: _side, color: Color(0xFFEEEEEE)),
          ]),
        );
      },
    );
  }
}

class _Mini extends StatelessWidget {
  const _Mini({required this.product});
  final Product product;
  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => ProductScreen(product: product))),
      child: SizedBox(
        width: _Inspiration._tile,
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          SizedBox(width: _Inspiration._tile, height: _Inspiration._tile, child: NetImg(product.imageUrl, width: _Inspiration._tile, radius: 4)),
          const SizedBox(height: 10),
          Text(product.name, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 12.5, height: 1.25, fontWeight: FontWeight.w500, color: Color(0xFF222222))),
        ]),
      ),
    );
  }
}

/// The search, on the whole screen (search.dart); the categories screen's own entry is the Categories tab.
void openSearch(BuildContext context, [String initial = '']) =>
    Navigator.push(context, PageRouteBuilder(pageBuilder: (_, _, _) => SearchScreen(initial: initial), transitionsBuilder: (_, a, _, child) => FadeTransition(opacity: a, child: child)));

/// A category's own page, from anywhere (categories.dart). `lead`: a Top Ranking card's products, first; `query`: the
/// words its products are read by, when already known (so a read started on the tap is the page's own).
void openCategory(BuildContext context, CategoryNode node, {List<(Product, int)> lead = const [], String? query}) =>
    Navigator.push(context, MaterialPageRoute(builder: (_) => CategoryPage(node: node, lead: lead, query: query)));
