import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../core/api.dart';
import '../core/offline.dart';
import '../core/session.dart';
import '../models.dart';
import '../theme.dart';
import '../widgets/no_internet.dart';
import '../widgets/refresh.dart';
import '../widgets/ui.dart';
import 'home.dart';
import 'product.dart';

/// A ranking card's category and its first products, each with its place (#1, #2, #3).
class RankGroup {
  RankGroup(this.id, this.name, this.parent, this.products);
  final String id, name;
  final String? parent;
  final List<(Product, int)> products;

  factory RankGroup.fromJson(Map<String, dynamic> m) => RankGroup(
        '${m['id']}',
        '${m['name']}'.trim(),
        (m['parentName'] as String?)?.trim(),
        ((m['products'] as List?) ?? const []).map((p) {
          final pm = p as Map<String, dynamic>;
          return (Product.fromJson(pm), (pm['rank'] as num?)?.toInt() ?? 0);
        }).where((e) => e.$1.imageUrl != null).toList(),
      );
}

/// A page of the ranking (/api/rankings/): its cards, and whether more follow.
Future<(List<RankGroup>, bool)> fetchRanking({required String tab, required int offset, int limit = 8, String? parentId}) async {
  final j = await Api.get('/rankings/', query: {'tab': tab, 'offset': '$offset', 'limit': '$limit', 'parentId': ?parentId}) as Map<String, dynamic>;
  final got = ((j['groups'] as List?) ?? const []).map((g) => RankGroup.fromJson(g as Map<String, dynamic>)).where((g) => g.products.isNotEmpty).toList();
  return (got, j['hasMore'] == true && got.isNotEmpty);
}

// Top Ranking's own palette, as Alibaba gives its ranking a dark bronze of its own: the brand's teal, deepened, with
// gold for the laurels and cream for what is chosen.
const _deep = Color(0xFF0A333D);
const _panel = Color(0xFF0E4552);
const _bar = Color(0xFF1A5C6B);
const _cream = Color(0xFFF3EADB);
const _gold = Color(0xFFD9B46A);
const _ink = Color(0xFF222222);
const _creamInk = Color(0xFF1E2A30);

/// Top Ranking after Alibaba's (the owner's screenshots, 2026-10-17): a dark head with the title over a faint TOP, the
/// category chooser between laurels, Hot selling and Most popular; then the ranked products two across, each with its
/// place in its category ("#1 Hot selling in Furniture"), which opens that category's own ranking. The two orderings
/// are the website's (src/lib/rankings.ts): over the best-stocked categories, newest listings first and long-standing
/// first. No sales, review or price figures exist and none are shown; the info button says so.
class TopRankingScreen extends StatefulWidget {
  const TopRankingScreen({super.key});
  @override
  State<TopRankingScreen> createState() => _TopRankingScreenState();
}

class _TopRankingScreenState extends State<TopRankingScreen> {
  // All first, as Alibaba's: both lists together. No Best reviewed: the catalogue holds no reviews (the owner asked
  // for one, 2026-10-17; it would have been made up).
  String _tab = 'all';
  CategoryNode? _scope;
  List<CategoryNode> _families = [];
  final _items = <(Product, int, RankGroup, String)>[];
  int _read = 0, _seq = 0;
  bool _loading = false, _done = false;
  String? _error;
  final _scroll = ScrollController();

  @override
  void initState() {
    super.initState();
    _scroll.addListener(() {
      if (_scroll.position.extentAfter < 900) _next();
    });
    _loadFamilies();
    Offline.back.addListener(_cameBack);
    _next();
  }

  void _loadFamilies() {
    Catalogue.tree().then((t) {
      if (mounted) setState(() => _families = t.where((n) => !n.promotedCopy && isGridEligibleRoot(n)).toList());
    });
  }

  /// The connection is back (core/offline.dart): what could not load loads now, by itself.
  void _cameBack() {
    if (!mounted) return;
    if (_families.isEmpty) _loadFamilies();
    if (_error == null) return;
    if (_items.isEmpty) {
      _reset();
    } else {
      setState(() => _error = null);
      _next();
    }
  }

  @override
  void dispose() {
    Offline.back.removeListener(_cameBack);
    _scroll.dispose();
    super.dispose();
  }

  Future<void> _next() async {
    if (_loading || _done) return;
    final mine = _seq;
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      // All reads both lists at once; their categories come in the same order, so a page is the same categories.
      final tabs = _tab == 'all' ? const ['hot', 'popular'] : [_tab];
      final pages = await Future.wait(tabs.map((t) => fetchRanking(tab: t, offset: _read, limit: 8, parentId: _scope?.id)));
      if (mine != _seq || !mounted) return;
      // A page of categories: each one's #1, then each one's #2, then #3, so the grid opens on firsts; in All, each
      // category's from both lists in turn, none twice.
      final seen = _items.map((e) => e.$1.id).toSet();
      final add = <(Product, int, RankGroup, String)>[];
      final most = pages.map((p) => p.$1.length).fold(0, math.max);
      for (var r = 1; r <= 3; r++) {
        for (var gi = 0; gi < most; gi++) {
          for (var ti = 0; ti < pages.length; ti++) {
            final groups = pages[ti].$1;
            if (gi >= groups.length) continue;
            for (final (p, rank) in groups[gi].products) {
              if (rank == r && seen.add(p.id)) add.add((p, rank, groups[gi], tabs[ti]));
            }
          }
        }
      }
      setState(() {
        _read += most;
        _items.addAll(add);
        if (!pages.any((p) => p.$2)) _done = true;
      });
    } on ApiException catch (e) {
      if (mine == _seq && mounted) setState(() => _error = e.message);
    } finally {
      if (mine == _seq && mounted) setState(() => _loading = false);
    }
  }

  Future<void> _reset({String? tab, CategoryNode? scope, bool newScope = false}) async {
    setState(() {
      _seq++;
      if (tab != null) _tab = tab;
      if (newScope) _scope = scope;
      _items.clear();
      _read = 0;
      _done = false;
      _loading = false;
      _error = null;
    });
    if (_scroll.hasClients) _scroll.jumpTo(0);
    await _next();
  }

  Future<void> _pickScope() async {
    final picked = await showModalBottomSheet<_Pick>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(16))),
      builder: (_) => FractionallySizedBox(heightFactor: 0.86, child: _ScopeSheet(families: _families, current: _scope)),
    );
    if (picked == null || picked.node?.id == _scope?.id) return;
    _reset(scope: picked.node, newScope: true);
  }

  void _about() => showModalBottomSheet(
        context: context,
        backgroundColor: Colors.white,
        shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(16))),
        builder: (context) => const SafeArea(
          child: Padding(
            padding: EdgeInsets.fromLTRB(20, 0, 20, 20),
            child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
              Center(child: SheetHandle()),
              Text('How Top Ranking works', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w700, color: _ink)),
              SizedBox(height: 10),
              Text(
                "Categories are ranked by how much our sourcing catalogue holds. Hot selling shows each one's newest listings first; Most popular, its longest-listed; All, both together. We have no sales or review figures, and nothing here carries a price: ask us to quote on anything you see.",
                style: TextStyle(fontSize: 14, height: 1.5, color: Color(0xFF444444)),
              ),
            ]),
          ),
        ),
      );

  @override
  Widget build(BuildContext context) {
    final w = MediaQuery.sizeOf(context).width;
    final ts = MediaQuery.textScalerOf(context);
    final tile = (w - 8 * 2 - 8) / 2;
    final extent = tile + 8 + ts.scale(14) * 1.3 * 2 + 6 + ts.scale(12.5) * 1.3 + 10 + 8;
    // The header is dark teal: the phone's clock and icons over it in white. The app's style (main.dart) draws them dark
    // for its white screens, and here they had all but disappeared into the header.
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: const SystemUiOverlayStyle(
        statusBarColor: Colors.transparent,
        statusBarIconBrightness: Brightness.light,
        statusBarBrightness: Brightness.dark,
        systemNavigationBarColor: Colors.white,
        systemNavigationBarIconBrightness: Brightness.dark,
      ),
      child: Scaffold(
      backgroundColor: _panel,
      body: AffhanRefresh(
        onRefresh: () => _reset(),
        child: CustomScrollView(controller: _scroll, physics: AffhanRefresh.physics, slivers: [
          SliverToBoxAdapter(child: _head()),
          if (_error != null && _items.isEmpty)
            SliverFillRemaining(
              hasScrollBody: false,
              // No connection: the no-internet card, and the list loads by itself once it is back (_cameBack).
              child: LoadFailed(
                card: true,
                onRetry: () => _reset(),
                other: Padding(
                  padding: const EdgeInsets.all(32),
                  child: Column(mainAxisSize: MainAxisSize.min, children: [
                    Text(_error!, textAlign: TextAlign.center, style: const TextStyle(fontSize: 14, height: 1.4, color: Colors.white)),
                    const SizedBox(height: 12),
                    OutlinedButton(
                      style: OutlinedButton.styleFrom(foregroundColor: _cream, side: const BorderSide(color: _cream)),
                      onPressed: () => _reset(),
                      child: const Text('Try again'),
                    ),
                  ]),
                ),
              ),
            )
          else
            SliverPadding(
              padding: const EdgeInsets.fromLTRB(8, 2, 8, 0),
              sliver: SliverGrid(
                gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(crossAxisCount: 2, mainAxisSpacing: 8, crossAxisSpacing: 8, mainAxisExtent: extent),
                delegate: SliverChildBuilderDelegate((context, i) {
                  if (i >= _items.length) return const _Skeleton();
                  final (p, rank, g, tab) = _items[i];
                  return _RankedProduct(product: p, rank: rank, group: g, tab: tab);
                }, childCount: _items.isEmpty && !_done ? 6 : _items.length),
              ),
            ),
          SliverToBoxAdapter(
            child: _loading && _items.isNotEmpty
                ? const Padding(padding: EdgeInsets.all(20), child: Center(child: SizedBox(width: 22, height: 22, child: CircularProgressIndicator(strokeWidth: 2.4, color: _cream))))
                : _done && _items.isEmpty
                    ? const Padding(padding: EdgeInsets.all(40), child: Text('Nothing ranked here yet.', textAlign: TextAlign.center, style: TextStyle(fontSize: 14, color: Colors.white70)))
                    : SizedBox(height: 24 + MediaQuery.viewPaddingOf(context).bottom),
          ),
        ]),
      ),
      ),
    );
  }

  Widget _head() {
    final top = MediaQuery.paddingOf(context).top;
    return Container(
      decoration: const BoxDecoration(gradient: LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [_deep, _panel])),
      child: Stack(children: [
        // Alibaba's watermark: the word, huge and faint, behind the title.
        Positioned(
          left: 0,
          right: 0,
          top: top - 4,
          child: IgnorePointer(
            child: Center(child: Text('TOP', style: TextStyle(fontSize: 116, height: 1, fontWeight: FontWeight.w900, letterSpacing: 6, color: Colors.white.withValues(alpha: 0.05)))),
          ),
        ),
        Column(children: [
          SizedBox(height: top),
          // Full width: a box in a column is only as wide as what it holds, and the title alone would size it.
          SizedBox(
            height: 52,
            width: double.infinity,
            child: Stack(alignment: Alignment.center, children: [
              const Text('Top Ranking', style: TextStyle(fontSize: 21, fontWeight: FontWeight.w700, color: Colors.white)),
              Positioned(
                left: 4,
                top: 0,
                bottom: 0,
                child: IconButton(onPressed: () => Navigator.maybePop(context), tooltip: 'Back', icon: const Icon(Icons.arrow_back_ios_new_rounded, size: 21, color: Colors.white)),
              ),
              Positioned(
                right: 4,
                top: 0,
                bottom: 0,
                child: Row(mainAxisSize: MainAxisSize.min, children: [
                  IconButton(visualDensity: VisualDensity.compact, onPressed: _about, tooltip: 'How Top Ranking works', icon: const Icon(Icons.info_outline_rounded, size: 22, color: Colors.white)),
                  IconButton(visualDensity: VisualDensity.compact, onPressed: () => openSearch(context), tooltip: 'Search', icon: const Icon(Icons.search_rounded, size: 25, color: Colors.white)),
                ]),
              ),
            ]),
          ),
          const SizedBox(height: 2),
          SizedBox(
            height: 72,
            child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [
              const SizedBox(width: 36, height: 72, child: CustomPaint(painter: _Laurel())),
              const SizedBox(width: 10),
              Material(
                color: _cream,
                shape: const StadiumBorder(),
                child: InkWell(
                  customBorder: const StadiumBorder(),
                  onTap: _pickScope,
                  child: Container(
                    constraints: const BoxConstraints(maxWidth: 230),
                    padding: const EdgeInsets.fromLTRB(18, 9, 12, 9),
                    child: Row(mainAxisSize: MainAxisSize.min, children: [
                      Flexible(child: Text(_scope?.name ?? 'Select category', maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w500, color: _creamInk))),
                      const SizedBox(width: 4),
                      const Icon(Icons.keyboard_arrow_down_rounded, size: 22, color: _creamInk),
                    ]),
                  ),
                ),
              ),
              const SizedBox(width: 10),
              const SizedBox(width: 36, height: 72, child: CustomPaint(painter: _Laurel(flip: true))),
            ]),
          ),
          const SizedBox(height: 14),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12),
            child: Container(
              padding: const EdgeInsets.all(4),
              decoration: BoxDecoration(color: _bar, borderRadius: BorderRadius.circular(10)),
              child: Row(children: [
                for (final t in const [('all', 'All'), ('hot', 'Hot selling'), ('popular', 'Most popular')])
                  Expanded(
                    child: GestureDetector(
                      onTap: () => _tab == t.$1 ? null : _reset(tab: t.$1),
                      child: Container(
                        height: 38,
                        alignment: Alignment.center,
                        decoration: BoxDecoration(color: _tab == t.$1 ? _cream : Colors.transparent, borderRadius: BorderRadius.circular(7)),
                        child: Text(t.$2, style: TextStyle(fontSize: 15, fontWeight: _tab == t.$1 ? FontWeight.w600 : FontWeight.w500, color: _tab == t.$1 ? _creamInk : Colors.white)),
                      ),
                    ),
                  ),
              ]),
            ),
          ),
          const SizedBox(height: 14),
        ]),
      ]),
    );
  }
}

/// A ranked product, as Alibaba's: white, the picture, the name where its price would be (AFFHAN quotes, so none),
/// and its place in its category, which opens that category's ranking.
class _RankedProduct extends StatelessWidget {
  const _RankedProduct({required this.product, required this.rank, required this.group, required this.tab});
  final Product product;
  final int rank;
  final RankGroup group;
  final String tab;

  Future<void> _openRanking(BuildContext context) async {
    final words = categoryLabel(group.name, group.parent);
    Catalogue.products(categoryId: group.id, query: words).ignore();
    final node = findNode(await Catalogue.tree(), group.id);
    if (node != null && context.mounted) openCategory(context, node, lead: group.products, query: words);
  }

  @override
  Widget build(BuildContext context) {
    final label = tab == 'hot' ? 'Hot selling' : 'Most popular';
    return Material(
      color: Colors.white,
      borderRadius: BorderRadius.circular(8),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => ProductScreen(product: product))),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          AspectRatio(aspectRatio: 1, child: NetImg(product.imageUrl, width: 200)),
          Padding(
            padding: const EdgeInsets.fromLTRB(10, 8, 10, 0),
            child: Text(product.name, maxLines: 2, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 14, height: 1.3, color: _ink)),
          ),
          const Spacer(),
          Padding(
            padding: const EdgeInsets.fromLTRB(8, 6, 8, 8),
            child: Material(
              color: const Color(0xFFF2F3F5),
              borderRadius: BorderRadius.circular(4),
              child: InkWell(
                borderRadius: BorderRadius.circular(4),
                onTap: () => _openRanking(context),
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(8, 5, 4, 5),
                  child: Row(children: [
                    Expanded(
                      child: Text.rich(
                        TextSpan(children: [
                          TextSpan(text: '#$rank $label', style: const TextStyle(fontWeight: FontWeight.w700)),
                          TextSpan(text: ' in ${categoryLabel(group.name, group.parent)}'),
                        ]),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(fontSize: 12.5, height: 1.3, color: _ink),
                      ),
                    ),
                    const Icon(Icons.chevron_right_rounded, size: 16, color: Color(0xFF666666)),
                  ]),
                ),
              ),
            ),
          ),
        ]),
      ),
    );
  }
}

class _Skeleton extends StatelessWidget {
  const _Skeleton();
  @override
  Widget build(BuildContext context) => Container(
        decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(8)),
        clipBehavior: Clip.antiAlias,
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          const AspectRatio(aspectRatio: 1, child: ColoredBox(color: C.tile)),
          Padding(
            padding: const EdgeInsets.fromLTRB(10, 10, 30, 0),
            child: Container(height: 11, decoration: BoxDecoration(color: C.s100, borderRadius: BorderRadius.circular(99))),
          ),
        ]),
      );
}

/// Gold laurels, as Alibaba's flank its ranking's chooser: a branch curving up round it, its leaves pointed and paired,
/// the outer of each pair the larger, all of them smaller toward the tip; mirrored for the right-hand side. (Straight
/// stems with small even leaves had read as wheat.)
class _Laurel extends CustomPainter {
  const _Laurel({this.flip = false});
  final bool flip;

  @override
  void paint(Canvas canvas, Size size) {
    if (flip) {
      canvas.translate(size.width, 0);
      canvas.scale(-1, 1);
    }
    final w = size.width, h = size.height;
    final stem = Path()
      ..moveTo(w * 0.95, h * 0.98)
      ..quadraticBezierTo(w * 0.02, h * 0.72, w * 0.66, h * 0.03);
    canvas.drawPath(
      stem,
      Paint()
        ..color = _gold
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.6
        ..strokeCap = StrokeCap.round,
    );
    final m = stem.computeMetrics().first;
    const pairs = 7;
    for (var i = 0; i < pairs; i++) {
      final along = 0.1 + 0.86 * i / (pairs - 1);
      final t = m.getTangentForOffset(m.length * along);
      if (t == null) continue;
      final dir = math.atan2(t.vector.dy, t.vector.dx);
      final taper = 1.0 - 0.38 * along;
      // The outer leaf (away from the chooser) and the inner one, smaller.
      for (final (side, part) in const [(-1.0, 1.0), (1.0, 0.7)]) {
        final len = 14.0 * taper * part, wid = 5.8 * taper * part;
        canvas.save();
        canvas.translate(t.position.dx, t.position.dy);
        canvas.rotate(dir + side * 0.9);
        final leaf = Path()
          ..moveTo(0, 0)
          ..quadraticBezierTo(len * 0.5, -wid, len, 0)
          ..quadraticBezierTo(len * 0.5, wid, 0, 0)
          ..close();
        canvas.drawPath(leaf, Paint()..shader = const LinearGradient(colors: [Color(0xFFF3DCA4), Color(0xFFB98C43)]).createShader(Rect.fromLTWH(0, -wid, len, wid * 2)));
        canvas.restore();
      }
    }
  }

  @override
  bool shouldRepaint(_Laurel old) => old.flip != flip;
}

/// What the chooser gave back: a category, or none for all of them.
class _Pick {
  const _Pick(this.node);
  final CategoryNode? node;
}

/// Alibaba's "Select category": the families down a rail and, on the right, one list running through all of them, All
/// categories first. Scrolling the list moves the rail to the family in view; a family tapped in the rail brings its
/// section up (the owner, 2026-10-17: each family on its own had cut the list off). Every section's height is known
/// before it is built, so the list builds only what is in view and can still go straight to any family.
class _ScopeSheet extends StatefulWidget {
  const _ScopeSheet({required this.families, required this.current});
  final List<CategoryNode> families;
  final CategoryNode? current;
  @override
  State<_ScopeSheet> createState() => _ScopeSheetState();
}

class _ScopeSheetState extends State<_ScopeSheet> {
  // Alibaba's sheet, measured on this phone (2026-10-17): titles 15, names 12 in lines 14.3 apart, 13 between tiles, 12
  // from a picture to its name, 23 between rows, 36 between families.
  static const _pad = 14.0, _gap = 13.0, _run = 23.0, _toName = 12.0, _afterSection = 36.0;
  final _right = ScrollController();
  late final _railKeys = List.generate(widget.families.length + 1, (_) => GlobalKey());
  int _at = 0;
  bool _jumping = false, _placed = false;

  /// Where each section starts in the list (0 is All categories, i is family i - 1).
  List<double> _starts = const [];

  @override
  void initState() {
    super.initState();
    _right.addListener(_spy);
  }

  @override
  void dispose() {
    _right.dispose();
    super.dispose();
  }

  /// The rail follows the section at the top of the list.
  void _spy() {
    if (_jumping || _starts.isEmpty || !_right.hasClients) return;
    final y = _right.offset + 1;
    var i = 0;
    while (i + 1 < _starts.length && _starts[i + 1] <= y) {
      i++;
    }
    // At the end of the list, the last family, though its title cannot come up to the top.
    if (_right.offset >= _right.position.maxScrollExtent - 1) i = _starts.length - 1;
    if (i != _at) {
      setState(() => _at = i);
      _showInRail(i);
    }
  }

  void _showInRail(int i) {
    final c = _railKeys[i].currentContext;
    if (c != null) Scrollable.ensureVisible(c, alignment: 0.4, duration: const Duration(milliseconds: 200));
  }

  Future<void> _go(int i) async {
    if (_starts.isEmpty || !_right.hasClients) return;
    setState(() => _at = i);
    _jumping = true;
    await _right.animateTo(math.min(_starts[i], _right.position.maxScrollExtent), duration: const Duration(milliseconds: 280), curve: Curves.easeOutCubic);
    _jumping = false;
  }

  int _sectionOfCurrent() {
    final c = widget.current;
    if (c == null) return 0;
    final i = widget.families.indexWhere((f) => _holds(f, c.id));
    return i < 0 ? 0 : i + 1;
  }

  bool _holds(CategoryNode n, String id) => n.id == id || n.children.any((k) => _holds(k, id));

  List<CategoryNode> _kinds(CategoryNode f) => f.children.where((k) => k.recursiveProductCount > 0).toList();

  @override
  Widget build(BuildContext context) {
    final ts = MediaQuery.textScalerOf(context);
    final titleH = ts.scale(15) * 1.2;
    final labelH = ts.scale(12) * 1.19 * 2 + 1;
    return Column(children: [
      const SheetHandle(),
      Padding(
        padding: const EdgeInsets.fromLTRB(16, 0, 4, 6),
        child: Row(children: [
          const SizedBox(width: 40),
          const Expanded(child: Text('Select category', textAlign: TextAlign.center, style: TextStyle(fontSize: 18, fontWeight: FontWeight.w700, color: _ink))),
          IconButton(onPressed: () => Navigator.pop(context), tooltip: 'Close', icon: const Icon(Icons.close_rounded, color: _ink)),
        ]),
      ),
      const Divider(height: 1, color: Color(0xFFEEEEEE)),
      Expanded(
        child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Container(
            width: 110,
            color: const Color(0xFFF5F5F5),
            child: SingleChildScrollView(
              // Clear of the phone's own bar, so the last family can be reached and seen.
              padding: EdgeInsets.only(bottom: MediaQuery.viewPaddingOf(context).bottom + 8),
              child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                for (var i = 0; i <= widget.families.length; i++) KeyedSubtree(key: _railKeys[i], child: _railItem(i == 0 ? 'All categories' : widget.families[i - 1].name, i)),
              ]),
            ),
          ),
          Expanded(
            child: LayoutBuilder(builder: (context, c) {
              final tile = (c.maxWidth - _pad * 2 - _gap * 2) / 3;
              final cellH = tile + _toName + labelH;
              final n = widget.families.length + 1;
              final extents = [
                for (var i = 0; i < n; i++)
                  () {
                    final cells = i == 0 ? 1 : 1 + _kinds(widget.families[i - 1]).length;
                    final rows = (cells / 3).ceil();
                    return titleH + 16 + rows * cellH + (rows - 1) * _run + _afterSection;
                  }(),
              ];
              final starts = <double>[0];
              for (var i = 0; i < n - 1; i++) {
                starts.add(starts.last + extents[i]);
              }
              _starts = starts;
              if (!_placed) {
                _placed = true;
                final s = _sectionOfCurrent();
                if (s > 0) {
                  WidgetsBinding.instance.addPostFrameCallback((_) {
                    if (!mounted || !_right.hasClients) return;
                    _right.jumpTo(math.min(_starts[s], _right.position.maxScrollExtent));
                    setState(() => _at = s);
                    _showInRail(s);
                  });
                }
              }
              return ListView.builder(
                controller: _right,
                // The list ends where its last family ends, as Alibaba's does (room added under it read as an empty page).
                padding: EdgeInsets.fromLTRB(_pad, _pad, _pad, 8 + MediaQuery.viewPaddingOf(context).bottom),
                itemCount: n,
                itemExtentBuilder: (i, _) => extents[i],
                itemBuilder: (context, i) => _section(i, tile, labelH, titleH),
              );
            }),
          ),
        ]),
      ),
    ]);
  }

  Widget _railItem(String label, int i) {
    final on = i == _at;
    return Material(
      color: on ? Colors.white : Colors.transparent,
      child: InkWell(
        onTap: () => _go(i),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(13, 17, 10, 17),
          child: Text(label, style: TextStyle(fontSize: 12, height: 1.19, fontWeight: on ? FontWeight.w700 : FontWeight.w400, color: const Color(0xFF333333))),
        ),
      ),
    );
  }

  Widget _section(int i, double tile, double labelH, double titleH) {
    final fam = i == 0 ? null : widget.families[i - 1];
    final current = widget.current?.id;
    final cells = <Widget>[
      if (fam == null)
        _tile(label: 'All top-ranking products', icon: Icons.workspace_premium_outlined, on: current == null, pick: null, tile: tile, labelH: labelH)
      else ...[
        _tile(label: 'All ${fam.name}', icon: Icons.grid_view_rounded, on: current == fam.id, pick: fam, tile: tile, labelH: labelH),
        for (final k in _kinds(fam)) _tile(label: k.name, image: k.displayThumbnail, on: current == k.id, pick: k, tile: tile, labelH: labelH),
      ],
    ];
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      SizedBox(height: titleH, child: Text(fam?.name ?? 'All categories', maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 15, height: 1.2, fontWeight: FontWeight.w700, color: _ink))),
      const SizedBox(height: 16),
      Wrap(spacing: _gap, runSpacing: _run, children: cells),
    ]);
  }

  Widget _tile({required String label, String? image, IconData? icon, required bool on, required CategoryNode? pick, required double tile, required double labelH}) => GestureDetector(
        onTap: () => Navigator.pop(context, _Pick(pick)),
        behavior: HitTestBehavior.opaque,
        child: SizedBox(
          width: tile,
          child: Column(children: [
            Container(
              width: tile,
              height: tile,
              decoration: BoxDecoration(color: const Color(0xFFF5F5F5), borderRadius: BorderRadius.circular(8), border: on ? Border.all(color: C.brandDark, width: 1.5) : null),
              clipBehavior: Clip.antiAlias,
              child: icon != null ? Icon(icon, size: 30, color: const Color(0xFF333333)) : NetImg(image, width: tile),
            ),
            const SizedBox(height: _toName),
            SizedBox(
              height: labelH,
              child: Text(label, maxLines: 2, textAlign: TextAlign.center, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 12, height: 1.19, color: Color(0xFF666666))),
            ),
          ]),
        ),
      );
}
