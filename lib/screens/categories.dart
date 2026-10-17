import 'package:flutter/material.dart';

import '../core/session.dart';
import '../models.dart';
import '../theme.dart';
import '../widgets/ui.dart';
import 'home.dart';
import 'product.dart';
import 'quote.dart';
import 'rankings.dart';
import 'search.dart';

/// The rail's own entries, before the families.
const _featured = '__featured';

/// The Categories tab after Alibaba's (the owner's screenshots, 2026-10-16): its title; a rail down the left, For
/// you and Featured first, then every family the menu lists at its top, largest first. For you is our banner,
/// Recommendations (Top Ranking first, its leaders marked), each category's No. 1, then products; Featured is themed
/// groups of categories; a family is its groups as round pictures three across, "View all" in each.
class CategoriesScreen extends StatefulWidget {
  const CategoriesScreen({super.key});
  @override
  State<CategoriesScreen> createState() => _CategoriesScreenState();
}

class _CategoriesScreenState extends State<CategoriesScreen> {
  List<CategoryNode> _rail = [], _minor = [], _popular = [];
  Map<String, CategoryNode> _index = {};
  List<RankGroup> _leaders = [];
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
      _index = indexTree(t);
      _minor = t.where((n) => !isGridEligibleRoot(n)).toList();
      _popular = popular.take(17).toList();
    });
    // Top Ranking's first cards: the leaders marked in Recommendations, and each one's No. 1.
    try {
      final (groups, _) = await fetchRanking(tab: 'hot', offset: 0, limit: 12);
      if (mounted) setState(() => _leaders = groups);
    } catch (_) {}
  }

  @override
  Widget build(BuildContext context) {
    final node = _picked == null || _picked == _featured ? null : _rail.where((n) => n.id == _picked).firstOrNull;
    return Column(children: [
      const _CategoriesTop(),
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
                        _RailItem(label: 'Featured', on: _picked == _featured, onTap: () => _pick(_featured)),
                        for (final n in _rail) _RailItem(label: n.name, on: _picked == n.id, onTap: () => _pick(n.id)),
                      ]),
                    ),
                    Expanded(
                      child: _RightPane(
                        key: ValueKey(_picked ?? 'for-you'),
                        controller: _right,
                        node: node,
                        featured: _picked == _featured,
                        popular: [..._popular, ..._minor],
                        leaders: _leaders,
                        index: _index,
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

/// Alibaba's head of its Categories: the title, the search and the photo search.
class _CategoriesTop extends StatelessWidget {
  const _CategoriesTop();
  @override
  Widget build(BuildContext context) {
    return Container(
      color: Colors.white,
      padding: EdgeInsets.only(top: MediaQuery.paddingOf(context).top),
      child: Container(
        height: 56,
        padding: const EdgeInsets.only(left: 16, right: 4),
        decoration: const BoxDecoration(border: Border(bottom: BorderSide(color: C.s100))),
        child: Row(children: [
          const Expanded(child: Text('Categories', style: TextStyle(fontSize: 21, fontWeight: FontWeight.w700, color: C.s900, letterSpacing: -0.3))),
          IconButton(onPressed: () => openSearch(context), tooltip: 'Search', icon: const Icon(Icons.search_rounded, size: 26, color: C.s800)),
          IconButton(onPressed: () => openPhotoSearch(context), tooltip: 'Search by photo', icon: const Icon(Icons.photo_camera_outlined, size: 24, color: C.s800)),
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
  const _RightPane({super.key, required this.controller, required this.node, required this.featured, required this.popular, required this.leaders, required this.index});
  final ScrollController controller;
  final CategoryNode? node;
  final bool featured;
  final List<CategoryNode> popular;
  final List<RankGroup> leaders;
  final Map<String, CategoryNode> index;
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
          if (widget.featured)
            ..._themes()
          else if (node == null)
            ..._forYou()
          else ...[
            Text(node.name, style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w700, color: C.s900)),
            if (node.promotedCopy && node.promotedParentName != null) Padding(padding: const EdgeInsets.only(top: 2), child: Text('In ${node.promotedParentName}', style: const TextStyle(fontSize: 12, color: C.s500))),
            const SizedBox(height: 12),
            ..._groups(node),
          ],
          if (_products.isNotEmpty || !_done) ...[
            const SizedBox(height: 18),
            const Divider(height: 1, color: C.s100),
            const SizedBox(height: 16),
            const Text('Get product inspiration', style: TextStyle(fontSize: 17, fontWeight: FontWeight.w700, color: C.s900)),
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

  /// For you: our banner; Recommendations, Top Ranking first and its first three marked TOP (the best-stocked: we
  /// have no sales figures, and none are claimed; six marked every circle of the first two rows); then each leading
  /// category's No. 1.
  List<Widget> _forYou() {
    final leaders = widget.leaders.map((g) => g.id).take(3).toSet();
    return [
      const _Banner(),
      const SizedBox(height: 18),
      const Text('Recommendations', style: TextStyle(fontSize: 17, fontWeight: FontWeight.w700, color: C.s900)),
      const SizedBox(height: 12),
      _KindGrid(kinds: widget.popular, top: leaders, lead: const _RankingCell()),
      if (widget.leaders.isNotEmpty) ...[
        const SizedBox(height: 20),
        Row(children: [
          const Expanded(child: Text('No. 1 in each category', style: TextStyle(fontSize: 17, fontWeight: FontWeight.w700, color: C.s900))),
          InkWell(
            borderRadius: BorderRadius.circular(8),
            onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const TopRankingScreen())),
            child: const Row(children: [
              Text('See all', style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700, color: C.brandDark)),
              Icon(Icons.chevron_right_rounded, size: 18, color: C.brandDark),
            ]),
          ),
        ]),
        const SizedBox(height: 10),
        SizedBox(
          height: 112 + 6 + MediaQuery.textScalerOf(context).scale(12) * 1.3 * 2 + 2 + MediaQuery.textScalerOf(context).scale(11) * 1.4 + 2,
          child: ListView.separated(
            scrollDirection: Axis.horizontal,
            itemCount: widget.leaders.length,
            separatorBuilder: (_, _) => const SizedBox(width: 10),
            itemBuilder: (context, i) => _NumberOne(group: widget.leaders[i]),
          ),
        ),
      ],
    ];
  }

  /// Featured: themed groups of real categories, each under its peach band (Alibaba's Featured). Chosen by hand
  /// from the catalogue, as Alibaba's are; a theme with fewer than three of its categories found is left out.
  List<Widget> _themes() {
    final byName = <String, CategoryNode>{};
    for (final n in widget.index.values) {
      final k = n.name.trim().toLowerCase();
      final had = byName[k];
      if (n.recursiveProductCount > 0 && (had == null || n.recursiveProductCount > had.recursiveProductCount)) byName[k] = n;
    }
    final out = <Widget>[];
    for (final t in _kThemes) {
      final kinds = t.$3.map((name) => byName[name.toLowerCase()]).whereType<CategoryNode>().toList();
      if (kinds.length < 3) continue;
      out
        ..add(_ThemeBand(
          title: t.$1,
          line: t.$2,
          pictures: kinds.map((k) => k.displayThumbnail).whereType<String>().take(2).toList(),
          onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => ThemePage(title: t.$1, line: t.$2, kinds: kinds, index: widget.index))),
        ))
        ..add(const SizedBox(height: 12))
        ..add(_KindGrid(kinds: kinds))
        ..add(const SizedBox(height: 20));
    }
    return out;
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

/// Featured's themes: a title, what it holds, and the catalogue's own category names.
const _kThemes = <(String, String, List<String>)>[
  ('Festive & party', 'Decorations, party supplies and wedding favours', ['Festive & Party Supplies', 'Event & Party Supplies', 'Christmas Decoration Supplies', 'Wedding & Engagement', 'Party Masks', 'Wedding Hair Jewelry']),
  ('Make the home', 'Furniture, storage, kitchens and lighting', ['Furniture', 'Home Office Storage', 'Kitchen Storage', 'Indoor Lighting', 'Bathroom Storage', 'Storage Bottles & Jars']),
  ('Wardrobe refresh', 'Tops, tees, jackets and trousers', ['Tops & Sets', 'T-Shirts', 'Outerwear & Jackets', 'Casual Pants', 'Man Hoodies & Sweatshirts', 'Sweaters']),
  ('Phones & gadgets', 'Cases, accessories, earphones and smart watches', ['Cases & Covers', 'Mobile Phone Accessories', 'Earphones & Headphones', 'Smart Watches', 'Silicone Cases', 'Leather Cases']),
  ('Beauty & self-care', 'Skin care, makeup, nails and hair', ['Skin Care', 'Makeup', 'Beauty Tools', 'Nail Art & Tools', 'Hair & Accessories', 'Face Skin Care Tools']),
  ('For pets', 'Clothes, toys, beds and walking gear', ['Pet Apparels', 'Pet Toys', 'Pet Collars, Harnesses & Accessories', 'Pet Bedding', 'Pet Drinking & Feeding', 'Pet Furnitures']),
  ('Sports & outdoors', 'Sportswear, camping, fitness and fishing', ['Sportswear', 'Camping & Hiking', 'Fitness & Bodybuilding', 'Cycling', 'Fishing', 'Other Sports Equipment']),
  ('Kids & baby', 'Toys, figures and baby clothing', ['Toys & Hobbies', 'Action & Toy Figures', 'Baby Clothing', 'Baby & Mother', 'Baby Rompers', "Baby's First Walkers"]),
  ('On the road', 'Car and motorcycle parts and gadgets', ['Auto Replacement Parts', 'Motorcycle Accessories & Parts', 'Car Electronics', 'Car Lights', 'Car Stickers', 'Vehicle Camera']),
  ('Jewelry & watches', 'Earrings, necklaces, rings and watches', ['Earrings', 'Necklace & Pendants', 'Rings', 'Bracelets & Bangles', "Men's Watches", "Women's Watches"]),
];

/// For you's banner: AFFHAN's own offer (Alibaba puts its own there), and the way to it.
class _Banner extends StatelessWidget {
  const _Banner();
  @override
  Widget build(BuildContext context) {
    return Material(
      borderRadius: BorderRadius.circular(16),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: () => showQuote(context),
        child: Ink(
          padding: const EdgeInsets.fromLTRB(14, 14, 10, 14),
          decoration: const BoxDecoration(gradient: LinearGradient(begin: Alignment.topLeft, end: Alignment.bottomRight, colors: [C.brandDeep, C.brandDark, C.brand])),
          child: Row(children: [
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                const Text('Source anything from China', style: TextStyle(fontSize: 15.5, height: 1.25, fontWeight: FontWeight.w700, color: Colors.white)),
                const SizedBox(height: 4),
                Text('Verified factories, checked by our team, shipped to your door', style: TextStyle(fontSize: 11.5, height: 1.35, color: Colors.white.withValues(alpha: 0.86))),
                const SizedBox(height: 10),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                  decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(99)),
                  child: const Text('Request a quote', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: C.brandDark)),
                ),
              ]),
            ),
            const SizedBox(width: 8),
            Image.asset('assets/ways-in/request.webp', width: 58, height: 58),
          ]),
        ),
      ),
    );
  }
}

/// Featured's peach band: the theme, what it holds, and two of its pictures; it opens the theme's products.
class _ThemeBand extends StatelessWidget {
  const _ThemeBand({required this.title, required this.line, required this.pictures, required this.onTap});
  final String title, line;
  final List<String> pictures;
  final VoidCallback onTap;
  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      behavior: HitTestBehavior.opaque,
      child: Container(
      padding: const EdgeInsets.fromLTRB(12, 10, 10, 10),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(14),
        gradient: const LinearGradient(begin: Alignment.centerLeft, end: Alignment.centerRight, colors: [Color(0xFFFFE2CF), Color(0xFFFFF3EA)]),
      ),
      child: Row(children: [
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(title, style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w700, color: Color(0xFF7C2D12))),
            const SizedBox(height: 2),
            Text(line, maxLines: 2, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 11.5, height: 1.3, color: Color(0xFF9A3412))),
          ]),
        ),
        if (pictures.isNotEmpty)
          SizedBox(
            width: 30.0 + 26 * pictures.length,
            height: 44,
            child: Stack(children: [
              for (var i = 0; i < pictures.length; i++)
                Positioned(
                  right: 26.0 * (pictures.length - 1 - i),
                  top: 0,
                  child: Container(
                    width: 44,
                    height: 44,
                    decoration: BoxDecoration(shape: BoxShape.circle, color: Colors.white, border: Border.all(color: Colors.white, width: 2)),
                    clipBehavior: Clip.antiAlias,
                    child: NetImg(pictures[i], width: 44),
                  ),
                ),
            ]),
          ),
        const Icon(Icons.chevron_right_rounded, color: Color(0xFF9A3412)),
      ]),
      ),
    );
  }
}

/// Recommendations' first circle: Top Ranking, in its trophy gold.
class _RankingCell extends StatelessWidget {
  const _RankingCell();
  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const TopRankingScreen())),
      behavior: HitTestBehavior.opaque,
      child: Column(children: [
        AspectRatio(
          aspectRatio: 1,
          child: Container(
            decoration: const BoxDecoration(shape: BoxShape.circle, gradient: LinearGradient(begin: Alignment.topLeft, end: Alignment.bottomRight, colors: [Color(0xFFFFF4D6), Color(0xFFFDE68A)])),
            padding: const EdgeInsets.all(14),
            child: Image.asset('assets/ways-in/ranking.webp'),
          ),
        ),
        const SizedBox(height: 6),
        const Text('Top Ranking', maxLines: 2, textAlign: TextAlign.center, style: TextStyle(fontSize: 12, height: 1.2, fontWeight: FontWeight.w700, color: Color(0xFFB45309))),
      ]),
    );
  }
}

/// A leading category's No. 1 (Top Ranking's first card of it): the picture with its medal, the name, the category.
class _NumberOne extends StatelessWidget {
  const _NumberOne({required this.group});
  final RankGroup group;
  @override
  Widget build(BuildContext context) {
    final p = group.products.first.$1;
    return GestureDetector(
      onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => ProductScreen(product: p))),
      child: SizedBox(
        width: 112,
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          SizedBox(
            width: 112,
            height: 112,
            child: Stack(fit: StackFit.expand, children: [
              NetImg(p.imageUrl, width: 112, radius: 12),
              Positioned(
                left: 0,
                top: 0,
                child: Container(
                  width: 26,
                  height: 26,
                  alignment: Alignment.center,
                  decoration: const BoxDecoration(
                    gradient: LinearGradient(colors: [Color(0xFFFBBF24), Color(0xFFF59E0B)]),
                    borderRadius: BorderRadius.only(topLeft: Radius.circular(12), bottomRight: Radius.circular(10)),
                  ),
                  child: const Text('1', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w900, color: Colors.white)),
                ),
              ),
            ]),
          ),
          const SizedBox(height: 6),
          Text(p.name, maxLines: 2, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 12, height: 1.3, fontWeight: FontWeight.w600, color: C.s800)),
          const SizedBox(height: 2),
          Text(group.name, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 11, height: 1.4, color: C.s500)),
        ]),
      ),
    );
  }
}

class _KindGrid extends StatelessWidget {
  const _KindGrid({required this.kinds, this.all, this.top = const {}, this.lead});
  final List<CategoryNode> kinds;
  final CategoryNode? all;

  /// The categories leading Top Ranking, marked TOP.
  final Set<String> top;

  /// A first cell of its own (For you's Top Ranking).
  final Widget? lead;

  @override
  Widget build(BuildContext context) {
    final cells = <Widget>[
      ?lead,
      for (final k in kinds) _Kind(label: k.name, image: k.displayThumbnail, top: top.contains(k.id), onTap: () => openCategory(context, k)),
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
  const _Kind({required this.label, required this.onTap, this.image, this.icon, this.top = false});
  final String label;
  final String? image;
  final IconData? icon;
  final bool top;
  final VoidCallback onTap;
  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      behavior: HitTestBehavior.opaque,
      child: Column(children: [
        AspectRatio(
          aspectRatio: 1,
          child: Stack(clipBehavior: Clip.none, children: [
            Positioned.fill(
              child: Container(
                decoration: BoxDecoration(shape: BoxShape.circle, color: C.s100, border: Border.all(color: const Color(0xB3E2E8F0))),
                clipBehavior: Clip.antiAlias,
                child: icon != null ? Icon(icon, size: 24, color: C.s500) : NetImg(image, width: 72),
              ),
            ),
            // Alibaba's flame, as Top Ranking's gold: one of the categories leading it.
            if (top)
              Positioned(
                right: -2,
                top: -2,
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 2),
                  decoration: BoxDecoration(
                    gradient: const LinearGradient(colors: [Color(0xFFFBBF24), Color(0xFFF59E0B)]),
                    borderRadius: BorderRadius.circular(99),
                    border: Border.all(color: Colors.white, width: 1.5),
                  ),
                  child: const Text('TOP', style: TextStyle(fontSize: 8.5, fontWeight: FontWeight.w900, letterSpacing: 0.4, color: Colors.white)),
                ),
              ),
          ]),
        ),
        const SizedBox(height: 6),
        Text(label, maxLines: 2, textAlign: TextAlign.center, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 12, height: 1.2, color: C.s700)),
      ]),
    );
  }
}

/// A Featured theme's own page (the owner, 2026-10-16: its band should open its products): what it holds, its
/// categories to narrow it to one, and their products, a few from each in turn, those their names say first, more as
/// the end comes near.
class ThemePage extends StatefulWidget {
  const ThemePage({super.key, required this.title, required this.line, required this.kinds, required this.index});
  final String title, line;
  final List<CategoryNode> kinds;
  final Map<String, CategoryNode> index;
  @override
  State<ThemePage> createState() => _ThemePageState();
}

class _ThemePageState extends State<ThemePage> {
  final _scroll = ScrollController();
  final _products = <Product>[];
  String? _picked;
  int _page = 0, _seq = 0;
  bool _loading = false, _done = false;

  @override
  void initState() {
    super.initState();
    _scroll.addListener(() {
      if (_scroll.position.extentAfter < 900) _next();
    });
    _next();
  }

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  String _words(CategoryNode k) => categoryLabel(k.name, widget.index[k.parentId]?.name);

  Future<void> _next() async {
    if (_loading || _done) return;
    final mine = _seq;
    setState(() => _loading = true);
    try {
      final page = _page + 1;
      final kinds = _picked == null ? widget.kinds : widget.kinds.where((k) => k.id == _picked).toList();
      final per = _picked == null ? (24 / kinds.length).ceil() : 24;
      final lists = await Future.wait(kinds.map((k) => Catalogue.products(categoryId: k.id, query: _words(k), page: page, limit: per).then((l) => l, onError: (Object _) => const <Product>[])));
      if (mine != _seq || !mounted) return;
      final got = <Product>[];
      for (var i = 0; i < per; i++) {
        for (final l in lists) {
          if (i < l.length) got.add(l[i]);
        }
      }
      final seen = _products.map((p) => p.id).toSet();
      setState(() {
        _page = page;
        _products.addAll(got.where((p) => seen.add(p.id)));
        if (got.isEmpty || page >= 15) _done = true;
      });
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
    if (_scroll.hasClients) _scroll.jumpTo(0);
    _next();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: pageBar(widget.title),
      body: CustomScrollView(controller: _scroll, slivers: [
        SliverToBoxAdapter(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(14, 10, 14, 4),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(widget.line, style: const TextStyle(fontSize: 14, height: 1.4, color: C.meText)),
              const SizedBox(height: 12),
              SizedBox(
                height: 34,
                child: ListView(scrollDirection: Axis.horizontal, children: [
                  ThemeChip(label: 'All', on: _picked == null, onTap: () => _pick(null)),
                  for (final k in widget.kinds) ThemeChip(label: _words(k), on: _picked == k.id, onTap: () => _pick(k.id)),
                ]),
              ),
            ]),
          ),
        ),
        SliverPadding(
          padding: const EdgeInsets.fromLTRB(14, 12, 14, 0),
          sliver: SliverGrid(
            gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(crossAxisCount: 2, mainAxisSpacing: 16, crossAxisSpacing: 12, mainAxisExtent: 238),
            delegate: SliverChildBuilderDelegate((context, i) {
              if (i >= _products.length) return const CardSkeleton();
              final p = _products[i];
              return PlainProductCard(product: p, onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => ProductScreen(product: p))));
            }, childCount: _products.isEmpty && !_done ? 6 : _products.length),
          ),
        ),
        SliverToBoxAdapter(child: _loading && _products.isNotEmpty ? const LoadingRow() : SizedBox(height: 24 + MediaQuery.viewPaddingOf(context).bottom)),
      ]),
    );
  }
}

/// A pill as Alibaba's: grey when not chosen, white with a dark ring when chosen.
class ThemeChip extends StatelessWidget {
  const ThemeChip({super.key, required this.label, required this.on, required this.onTap});
  final String label;
  final bool on;
  final VoidCallback onTap;
  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(right: 8),
        child: Material(
          color: on ? Colors.white : const Color(0xFFF2F3F5),
          shape: StadiumBorder(side: BorderSide(color: on ? C.meInk : Colors.transparent, width: 1.2)),
          child: InkWell(
            customBorder: const StadiumBorder(),
            onTap: onTap,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 14),
              child: Center(child: Text(label, style: TextStyle(fontSize: 14, fontWeight: on ? FontWeight.w600 : FontWeight.w400, color: C.meInk))),
            ),
          ),
        ),
      );
}

/// A category's own page (the website's PhoneCategoryPage): the trail up to it, its name and how many products it
/// holds, then its products two across, more of them arriving as the end comes near, and at the end, the offer
/// to source what is not listed.
class CategoryPage extends StatefulWidget {
  const CategoryPage({super.key, required this.node, this.lead = const [], this.query});
  final CategoryNode node;

  /// A Top Ranking card's products, when this is its View all: first, so the page goes on from the card (the owner,
  /// 2026-10-16: both tabs' View all opened on the same sunglasses). No numbers on them here: the owner, the same day,
  /// "after opening still showing the 1 2 3".
  final List<(Product, int)> lead;

  /// The words its products are read by, when the opener knows them (and may have started the read).
  final String? query;
  @override
  State<CategoryPage> createState() => _CategoryPageState();
}

class _CategoryPageState extends State<CategoryPage> {
  final _scroll = ScrollController();
  final _products = <Product>[];
  int _page = 0;
  bool _loading = false, _done = false;

  /// The category's name as its search reads it ("Solid T-Shirts").
  String? _label;

  /// Its first read is not in yet.
  bool get _firstRead => !_done && _named && _page == 0;

  /// First the products its name says (the search, kept to the category), as Top Ranking and Home's inspirations
  /// find theirs: newest first, a category can open on anything filed there (Home Office Storage's 151,937 open on
  /// sunglasses and wall stickers). Once those run out, the rest of the category, newest first, none twice.
  bool _named = true;

  @override
  void initState() {
    super.initState();
    _products.addAll(widget.lead.map((e) => e.$1));
    _scroll.addListener(() {
      if (_scroll.position.extentAfter < 900) _next();
    });
    if (widget.query != null) {
      _label = widget.query;
      _next();
    } else {
      Catalogue.tree().then((t) {
        _label = categoryLabel(widget.node.name, indexTree(t)[widget.node.parentId]?.name);
      }).whenComplete(() {
        if (mounted) _next();
      });
    }
  }

  Future<void> _next() async {
    if (_loading || _done) return;
    setState(() => _loading = true);
    var more = false;
    try {
      final page = _page + 1;
      final got = await Catalogue.products(categoryId: widget.node.id, query: _named ? (_label ?? widget.node.name) : null, page: page);
      if (!mounted) return;
      final seen = _products.map((p) => p.id).toSet();
      setState(() {
        _products.addAll(got.where((p) => seen.add(p.id)));
        if (_named && (got.length < 30 || page >= 25)) {
          _named = false;
          _page = 0;
          more = true;
        } else {
          _page = page;
          if (got.isEmpty || page >= 25) _done = true;
        }
      });
    } catch (_) {
      if (mounted) setState(() => _done = true);
    } finally {
      if (mounted) setState(() => _loading = false);
    }
    // The name's matches ran out with the page still short: the rest straight after.
    if (more && mounted && (!_scroll.hasClients || _scroll.position.extentAfter < 900)) _next();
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
              TextSpan(text: '${n.name} ', children: [TextSpan(text: '(${fmtCount(n.recursiveProductCount)})', style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600, color: C.s500))]),
              style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w700, color: C.s900, height: 1.2),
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
              // Until the first read is in, cards held in place after any the opener gave, never a lone spinner.
              childCount: _products.length + (_firstRead ? 6 : 0),
            ),
          ),
        ),
        SliverToBoxAdapter(
          child: _loading && !_firstRead && _products.isNotEmpty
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
                          style: FilledButton.styleFrom(backgroundColor: C.brandDark, shape: const StadiumBorder(), textStyle: const TextStyle(fontFamily: kFont, fontSize: 13, fontWeight: FontWeight.w700)),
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
