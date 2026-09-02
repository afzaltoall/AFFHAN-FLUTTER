import 'package:flutter/material.dart';

import '../models/catalogue.dart';
import '../models/category_tree.dart';
import '../models/ranking.dart';
import '../services/api_service.dart';
import '../theme.dart';
import '../widgets/product_card.dart';
import 'catalog_screen.dart';
import 'product_detail_screen.dart';

/// Top Ranking, following the website's /rankings page.
///
/// Two rows of controls: a scope strip of top-level categories, then Hot
/// selling / Most popular / All. The first two show leaderboards — one card
/// per category, three ranked products across — and "All" drops the grouping
/// and shows a flat grid of everything in the current scope.
class TopRankingScreen extends StatefulWidget {
  const TopRankingScreen({super.key});

  @override
  State<TopRankingScreen> createState() => _TopRankingScreenState();
}

enum _Tab { hot, popular, all }

class _TopRankingScreenState extends State<TopRankingScreen> {
  final ApiService _api = ApiService();
  final ScrollController _scroll = ScrollController();

  List<CategoryNode> _roots = const [];
  String? _scopeId; // null = All categories
  _Tab _tab = _Tab.hot;

  final List<RankingGroup> _groups = [];
  final List<Product> _allProducts = [];

  bool _loading = false;
  bool _hasMore = true;
  String? _error;
  int _page = 1;

  /// One ticket for every fetch. Switching scope or tab mid-flight must not let
  /// the previous selection's response append itself to the new list.
  int _requestId = 0;

  @override
  void initState() {
    super.initState();
    _loadScopes();
    _fetch(reset: true);
    _scroll.addListener(() {
      if (_scroll.position.pixels >= _scroll.position.maxScrollExtent - 400) {
        _fetch();
      }
    });
  }

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  Future<void> _loadScopes() async {
    try {
      final result = await _api.fetchCategories();
      if (!mounted) return;
      setState(() {
        _roots = buildCategoryTree(result.categories)
          ..sort((a, b) => a.name.compareTo(b.name));
      });
    } catch (_) {
      // The scope strip is a refinement; rankings still work without it.
    }
  }

  Future<void> _fetch({bool reset = false}) async {
    if (_loading) return;
    if (!reset && !_hasMore) return;

    final requestId = ++_requestId;
    setState(() {
      _loading = true;
      if (reset) _error = null;
    });

    try {
      if (_tab == _Tab.all) {
        final page = await _api.fetchProducts(
          page: reset ? 1 : _page,
          limit: 40,
          categoryId: _scopeId,
        );
        if (requestId != _requestId || !mounted) return;
        setState(() {
          if (reset) {
            _allProducts.clear();
            _page = 1;
          }
          if (page.isEmpty) {
            _hasMore = false;
          } else {
            _allProducts.addAll(page);
            _page++;
          }
          _loading = false;
        });
      } else {
        final result = await _api.fetchRankings(
          parentId: _scopeId,
          tab: _tab == _Tab.hot ? 'hot' : 'popular',
          offset: reset ? 0 : _groups.length,
          limit: 6,
        );
        if (requestId != _requestId || !mounted) return;
        setState(() {
          if (reset) _groups.clear();
          _groups.addAll(result.groups);
          _hasMore = result.hasMore;
          _loading = false;
        });
      }
    } catch (e) {
      if (requestId != _requestId || !mounted) return;
      setState(() {
        _error = e.toString();
        _loading = false;
      });
    }
  }

  void _resetAndFetch() {
    setState(() {
      _groups.clear();
      _allProducts.clear();
      _hasMore = true;
      _page = 1;
    });
    if (_scroll.hasClients) _scroll.jumpTo(0);
    _fetch(reset: true);
  }

  void _selectScope(String? id) {
    if (_scopeId == id) return;
    setState(() => _scopeId = id);
    _resetAndFetch();
  }

  void _selectTab(_Tab tab) {
    if (_tab == tab) return;
    setState(() => _tab = tab);
    _resetAndFetch();
  }

  String get _scopeName => _scopeId == null
      ? 'All categories'
      : (findNode(_roots, _scopeId)?.name ?? 'this category');

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.ground,
      appBar: AppBar(
        title: const Text(
          'Top Ranking',
          style: TextStyle(
            color: AppColors.ink,
            fontWeight: FontWeight.w800,
            fontSize: 19,
          ),
        ),
        iconTheme: const IconThemeData(color: AppColors.ink),
      ),
      body: Column(
        children: [
          _ScopeStrip(
            roots: _roots,
            selectedId: _scopeId,
            onSelect: _selectScope,
          ),
          _TabStrip(active: _tab, onSelect: _selectTab),
          const Divider(height: 1, color: AppColors.cardBorder),
          Expanded(child: _buildBody()),
        ],
      ),
    );
  }

  Widget _buildBody() {
    final empty = _tab == _Tab.all ? _allProducts.isEmpty : _groups.isEmpty;

    if (empty && _loading) {
      return const Center(child: CircularProgressIndicator());
    }
    if (empty && _error != null) {
      return _ErrorState(message: _error!, onRetry: () => _fetch(reset: true));
    }
    if (empty) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(28),
          child: Text(
            'No rankings for $_scopeName yet.',
            textAlign: TextAlign.center,
            style: const TextStyle(color: AppColors.inkMuted),
          ),
        ),
      );
    }

    final bottomInset = MediaQuery.paddingOf(context).bottom;

    return CustomScrollView(
      controller: _scroll,
      slivers: [
        if (_tab == _Tab.all) ...[
          SliverToBoxAdapter(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 14, 16, 4),
              child: Text.rich(
                TextSpan(
                  text: 'Showing products in ',
                  style: const TextStyle(
                      fontSize: 13, color: AppColors.inkMuted),
                  children: [
                    TextSpan(
                      text: _scopeName,
                      style: const TextStyle(
                        fontWeight: FontWeight.w800,
                        color: AppColors.ink,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
          SliverPadding(
            padding: const EdgeInsets.fromLTRB(16, 10, 16, 8),
            sliver: SliverGrid(
              gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                crossAxisCount: 2,
                mainAxisSpacing: 14,
                crossAxisSpacing: 14,
                childAspectRatio: 0.68,
              ),
              delegate: SliverChildBuilderDelegate(
                (context, i) => ProductCard(product: _allProducts[i]),
                childCount: _allProducts.length,
              ),
            ),
          ),
        ] else
          SliverList(
            delegate: SliverChildBuilderDelegate(
              (context, i) => _GroupCard(group: _groups[i]),
              childCount: _groups.length,
            ),
          ),
        if (_loading)
          const SliverToBoxAdapter(
            child: Padding(
              padding: EdgeInsets.all(24),
              child: Center(child: CircularProgressIndicator()),
            ),
          ),
        SliverToBoxAdapter(child: SizedBox(height: 24 + bottomInset)),
      ],
    );
  }
}

/// Top-level categories, plus "All categories". Horizontal, like the website.
class _ScopeStrip extends StatelessWidget {
  const _ScopeStrip({
    required this.roots,
    required this.selectedId,
    required this.onSelect,
  });

  final List<CategoryNode> roots;
  final String? selectedId;
  final ValueChanged<String?> onSelect;

  @override
  Widget build(BuildContext context) {
    return Container(
      color: Colors.white,
      padding: const EdgeInsets.fromLTRB(0, 10, 0, 6),
      child: SizedBox(
        height: 38,
        child: ListView(
          scrollDirection: Axis.horizontal,
          padding: const EdgeInsets.symmetric(horizontal: 14),
          children: [
            _Chip(
              label: 'All categories',
              selected: selectedId == null,
              filled: true,
              onTap: () => onSelect(null),
            ),
            for (final r in roots)
              _Chip(
                label: r.name,
                selected: selectedId == r.id,
                filled: true,
                onTap: () => onSelect(r.id),
              ),
          ],
        ),
      ),
    );
  }
}

class _TabStrip extends StatelessWidget {
  const _TabStrip({required this.active, required this.onSelect});

  final _Tab active;
  final ValueChanged<_Tab> onSelect;

  @override
  Widget build(BuildContext context) {
    return Container(
      color: Colors.white,
      padding: const EdgeInsets.fromLTRB(14, 0, 14, 10),
      child: Row(
        children: [
          _Chip(
            label: 'Hot selling',
            selected: active == _Tab.hot,
            onTap: () => onSelect(_Tab.hot),
          ),
          _Chip(
            label: 'Most popular',
            selected: active == _Tab.popular,
            onTap: () => onSelect(_Tab.popular),
          ),
          _Chip(
            label: 'All',
            selected: active == _Tab.all,
            onTap: () => onSelect(_Tab.all),
          ),
        ],
      ),
    );
  }
}

class _Chip extends StatelessWidget {
  const _Chip({
    required this.label,
    required this.selected,
    required this.onTap,
    this.filled = false,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;

  /// Scope chips go dark when chosen; the tab chips use a lighter treatment,
  /// so the two rows do not compete for attention.
  final bool filled;

  @override
  Widget build(BuildContext context) {
    final bg = selected
        ? (filled ? AppColors.ink : const Color(0xFFEAF9FC))
        : Colors.white;
    final fg = selected
        ? (filled ? Colors.white : AppColors.brandDeep)
        : AppColors.inkMuted;

    return Padding(
      padding: const EdgeInsets.only(right: 8),
      child: Material(
        color: bg,
        borderRadius: BorderRadius.circular(999),
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(999),
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 15, vertical: 9),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(999),
              border: Border.all(
                color: selected && filled
                    ? AppColors.ink
                    : AppColors.cardBorder,
              ),
            ),
            child: Text(
              label,
              style: TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w700,
                color: fg,
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// One leaderboard: the category, a "View all", and three ranked products
/// across — matching the website rather than a vertical list.
class _GroupCard extends StatelessWidget {
  const _GroupCard({required this.group});

  final RankingGroup group;

  @override
  Widget build(BuildContext context) {
    final top = group.products.take(3).toList();

    return Container(
      margin: const EdgeInsets.fromLTRB(16, 14, 16, 0),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: AppColors.cardBorder),
        boxShadow: const [
          BoxShadow(
              color: Color(0x0F08222E), blurRadius: 14, offset: Offset(0, 5)),
        ],
      ),
      clipBehavior: Clip.antiAlias,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // The short accent bar the website puts along the top of each card.
          Container(
            height: 3,
            width: 76,
            decoration: const BoxDecoration(
              gradient: LinearGradient(
                colors: [AppColors.brand, AppColors.brandDeep],
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(14, 12, 8, 4),
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    group.name,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontSize: 15.5,
                      fontWeight: FontWeight.w900,
                      color: AppColors.ink,
                    ),
                  ),
                ),
                TextButton(
                  onPressed: () => Navigator.push(
                    context,
                    MaterialPageRoute(
                      builder: (_) =>
                          CatalogScreen(initialCategoryId: group.id),
                    ),
                  ),
                  style: TextButton.styleFrom(
                    padding: const EdgeInsets.symmetric(horizontal: 8),
                    minimumSize: Size.zero,
                    tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                  ),
                  child: const Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        'View all',
                        style: TextStyle(
                          fontSize: 12.5,
                          fontWeight: FontWeight.w700,
                          color: AppColors.brandDeep,
                        ),
                      ),
                      Icon(Icons.chevron_right,
                          size: 15, color: AppColors.brandDeep),
                    ],
                  ),
                ),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(14, 4, 14, 14),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                for (var i = 0; i < 3; i++) ...[
                  if (i > 0) const SizedBox(width: 10),
                  Expanded(
                    child: i < top.length
                        ? _RankedTile(product: top[i])
                        : const SizedBox.shrink(),
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _RankedTile extends StatelessWidget {
  const _RankedTile({required this.product});

  final RankedProduct product;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: () => Navigator.push(
        context,
        MaterialPageRoute(
          builder: (_) => ProductDetailScreen(
            // The detail screen takes the shared Product model, so the ranked
            // row is adapted here rather than that screen being changed.
            initialProduct: Product(
              id: product.id,
              name: product.name,
              category: '',
              imageUrl: product.imageUrl,
            ),
          ),
        ),
      ),
      borderRadius: BorderRadius.circular(10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          AspectRatio(
            aspectRatio: 1,
            child: Stack(
              children: [
                Positioned.fill(
                  child: Container(
                    decoration: BoxDecoration(
                      color: AppColors.ground,
                      borderRadius: BorderRadius.circular(10),
                    ),
                    clipBehavior: Clip.antiAlias,
                    child: product.imageUrl == null
                        ? const Icon(Icons.image_outlined,
                            size: 20, color: Color(0xFFB6C2C7))
                        : Image.network(
                            product.imageUrl!,
                            fit: BoxFit.cover,
                            errorBuilder: (_, _, _) => const Icon(
                                Icons.image_outlined,
                                size: 20,
                                color: Color(0xFFB6C2C7)),
                          ),
                  ),
                ),
                Positioned(top: 0, left: 0, child: _RankBadge(product.rank)),
              ],
            ),
          ),
          const SizedBox(height: 6),
          Text(
            product.name,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(
              fontSize: 11.5,
              height: 1.3,
              fontWeight: FontWeight.w600,
              color: AppColors.brandDeep,
            ),
          ),
        ],
      ),
    );
  }
}

class _RankBadge extends StatelessWidget {
  const _RankBadge(this.rank);
  final int rank;

  @override
  Widget build(BuildContext context) {
    // Gold, silver, bronze for the podium; anything below stays neutral. All
    // four carry white numerals, and each ground is dark enough to hold them.
    const golds = <int, Color>{
      1: Color(0xFFF59E0B),
      2: Color(0xFF94A3B8),
      3: Color(0xFFEA8C3A),
    };
    final bg = golds[rank] ?? AppColors.inkMuted;

    return Container(
      width: 21,
      height: 21,
      decoration: BoxDecoration(
        color: bg,
        borderRadius: const BorderRadius.only(
          topLeft: Radius.circular(10),
          bottomRight: Radius.circular(8),
        ),
      ),
      alignment: Alignment.center,
      child: Text(
        '$rank',
        style: const TextStyle(
          fontSize: 11,
          fontWeight: FontWeight.w900,
          color: Colors.white,
        ),
      ),
    );
  }
}

class _ErrorState extends StatelessWidget {
  const _ErrorState({required this.message, required this.onRetry});

  final String message;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(28),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            const Icon(Icons.wifi_off, size: 42, color: AppColors.inkMuted),
            const SizedBox(height: 14),
            const Text('Could not load rankings',
                style: TextStyle(
                    fontWeight: FontWeight.w800, color: AppColors.ink)),
            const SizedBox(height: 6),
            Text(message,
                textAlign: TextAlign.center,
                style:
                    const TextStyle(fontSize: 12.5, color: AppColors.inkMuted)),
            const SizedBox(height: 16),
            FilledButton(
              onPressed: onRetry,
              style:
                  FilledButton.styleFrom(backgroundColor: AppColors.brandDeep),
              child: const Text('Retry'),
            ),
          ],
        ),
      ),
    );
  }
}
