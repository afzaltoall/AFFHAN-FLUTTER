import 'package:flutter/material.dart';

import '../models/catalogue.dart';
import '../models/category_tree.dart';
import '../services/api_service.dart';
import '../theme.dart';
import '../widgets/category_browser.dart';
import '../widgets/product_card.dart';
import 'tab_back_handler.dart';

/// Browse the whole taxonomy, one level at a time.
///
/// Where the Catalog tab is a product list you can filter, this is the tree
/// itself: tap a category to descend into its children, and keep descending
/// until you reach a leaf, at which point the products appear. CJ's tree is
/// three deep, but nothing here assumes that — it recurses on `children`, so a
/// fourth level would work without a change.
///
/// The drill-down is internal state rather than pushed routes so the bottom
/// navigation bar stays put. That means Android's back button has to be
/// handled here: without the PopScope below, backing out of "Cookware" would
/// jump to the Home tab instead of returning to "Kitchen".
class CategoriesScreen extends StatefulWidget {
  const CategoriesScreen({super.key, this.backHandler, this.initialCategoryId});

  /// Open straight into this category instead of the root grid. Used when the
  /// Search tab's category strip pushes this screen.
  final String? initialCategoryId;

  /// Supplied by the tab shell. See [TabBackHandler] for why a plain PopScope
  /// here is not enough.
  final TabBackHandler? backHandler;

  @override
  State<CategoriesScreen> createState() => _CategoriesScreenState();
}

class _CategoriesScreenState extends State<CategoriesScreen> {
  final ApiService _api = ApiService();

  List<CategoryNode> _tree = const [];
  bool _loading = true;
  String? _error;

  /// Root → … → current. Empty means the top level.
  final List<CategoryNode> _path = [];

  // Products for a leaf category.
  final List<Product> _products = [];
  bool _productsLoading = false;
  bool _productsHasMore = true;
  int _productsPage = 1;
  int _productRequestId = 0;

  final ScrollController _scroll = ScrollController();

  @override
  void initState() {
    super.initState();
    _load();
    // Claim back while we are below the root grid; the shell defers to this.
    widget.backHandler?.onBack = () {
      if (_path.isEmpty) return false;
      _upTo(_path.length - 1);
      return true;
    };
    _scroll.addListener(() {
      if (_scroll.position.pixels >= _scroll.position.maxScrollExtent - 400) {
        _fetchProducts();
      }
    });
  }

  @override
  void dispose() {
    widget.backHandler?.onBack = null;
    _scroll.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final result = await _api.fetchCategories();
      if (!mounted) return;
      final tree = buildCategoryTree(result.categories);
      // Seed the trail so a pushed instance lands inside the requested
      // category rather than at the root.
      final seed = pathTo(tree, widget.initialCategoryId);
      setState(() {
        _tree = tree;
        _path
          ..clear()
          ..addAll(seed);
        _loading = false;
      });
      if (_atLeaf) _fetchProducts();
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = e.toString();
        _loading = false;
      });
    }
  }

  CategoryNode? get _current => _path.isEmpty ? null : _path.last;

  /// What the grid shows: roots at the top, otherwise the current node's
  /// children. A leaf has none, which is what switches the view to products.
  List<CategoryNode> get _visibleChildren =>
      _current == null ? _rootsByName() : _current!.children;

  // Alphabetical at the root, matching the website and the Catalog tab; the
  // tree itself is already sorted by size for every level below.
  List<CategoryNode> _rootsByName() =>
      [..._tree]..sort((a, b) => a.name.compareTo(b.name));

  bool get _atLeaf => _current != null && _current!.children.isEmpty;

  void _open(CategoryNode node) {
    setState(() {
      _path.add(node);
      _resetProducts();
    });
    _jumpToTop();
    if (node.children.isEmpty) _fetchProducts();
  }

  /// Back up to a given depth. 0 = the root grid.
  void _upTo(int depth) {
    if (depth >= _path.length) return;
    setState(() {
      _path.removeRange(depth, _path.length);
      _resetProducts();
    });
    _jumpToTop();
    if (_atLeaf) _fetchProducts();
  }

  void _resetProducts() {
    _products.clear();
    _productsPage = 1;
    _productsHasMore = true;
    _productsLoading = false;
    // Invalidate any in-flight request so a slow response for the category we
    // just left cannot land in the list for the one we just opened.
    _productRequestId++;
  }

  void _jumpToTop() {
    if (_scroll.hasClients) _scroll.jumpTo(0);
  }

  Future<void> _fetchProducts() async {
    if (!_atLeaf || _productsLoading || !_productsHasMore) return;

    final requestId = ++_productRequestId;
    setState(() => _productsLoading = true);

    try {
      final page = await _api.fetchProducts(
        page: _productsPage,
        limit: 40,
        categoryId: _current!.id,
      );
      if (requestId != _productRequestId || !mounted) return;
      setState(() {
        if (page.isEmpty) {
          _productsHasMore = false;
        } else {
          _products.addAll(page);
          _productsPage++;
        }
        _productsLoading = false;
      });
    } catch (_) {
      if (requestId != _productRequestId || !mounted) return;
      setState(() {
        _productsLoading = false;
        _productsHasMore = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    // No PopScope here on purpose — see TabBackHandler. The shell owns the
    // gesture and calls into this screen through the handler registered above.
    return Scaffold(
        backgroundColor: AppColors.ground,
        appBar: AppBar(
          titleSpacing: 16,
          leading: _path.isEmpty
              ? null
              : IconButton(
                  icon: const Icon(Icons.arrow_back, color: AppColors.ink),
                  onPressed: () => _upTo(_path.length - 1),
                  tooltip: 'Back',
                ),
          title: Text(
            _current?.name ?? 'Categories',
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(
              color: AppColors.ink,
              fontWeight: FontWeight.w800,
              fontSize: 19,
            ),
          ),
        ),
      body: _buildBody(),
    );
  }

  Widget _buildBody() {
    if (_loading) {
      return const Center(child: CircularProgressIndicator());
    }
    if (_error != null && _tree.isEmpty) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(28),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              const Icon(Icons.wifi_off, size: 42, color: AppColors.inkMuted),
              const SizedBox(height: 14),
              const Text('Could not load categories',
                  style: TextStyle(
                      fontWeight: FontWeight.w800, color: AppColors.ink)),
              const SizedBox(height: 6),
              Text(_error!,
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                      fontSize: 12.5, color: AppColors.inkMuted)),
              const SizedBox(height: 16),
              FilledButton(
                onPressed: _load,
                style:
                    FilledButton.styleFrom(backgroundColor: AppColors.brandDeep),
                child: const Text('Retry'),
              ),
            ],
          ),
        ),
      );
    }

    final children = _visibleChildren;

    return RefreshIndicator(
      onRefresh: _load,
      child: CustomScrollView(
        controller: _scroll,
        slivers: [
          if (_path.isNotEmpty)
            SliverToBoxAdapter(
              child: _Breadcrumbs(path: _path, onJump: _upTo),
            ),
          if (children.isNotEmpty) ...[
            SliverToBoxAdapter(
              child: _SectionLabel(
                text: _current == null
                    ? 'ALL CATEGORIES'
                    : 'INSIDE ${_current!.name.toUpperCase()}',
                trailing: '${children.length}',
              ),
            ),
            SliverPadding(
              padding: const EdgeInsets.fromLTRB(16, 4, 16, 20),
              sliver: SliverGrid(
                gridDelegate:
                    const SliverGridDelegateWithFixedCrossAxisCount(
                  crossAxisCount: 3,
                  crossAxisSpacing: 6,
                  mainAxisSpacing: 14,
                  childAspectRatio: 0.95,
                ),
                delegate: SliverChildBuilderDelegate(
                  (context, i) => CategoryTile(
                    node: children[i],
                    onTap: () => _open(children[i]),
                  ),
                  childCount: children.length,
                ),
              ),
            ),
          ],
          if (_atLeaf) ..._leafSlivers(),
        ],
      ),
    );
  }

  List<Widget> _leafSlivers() {
    if (_products.isEmpty && _productsLoading) {
      return const [
        SliverToBoxAdapter(
          child: Padding(
            padding: EdgeInsets.symmetric(vertical: 56),
            child: Center(child: CircularProgressIndicator()),
          ),
        ),
      ];
    }
    if (_products.isEmpty) {
      return const [
        SliverToBoxAdapter(
          child: Padding(
            padding: EdgeInsets.symmetric(vertical: 56, horizontal: 28),
            child: Center(
              child: Text(
                'Nothing in this category yet.',
                style: TextStyle(color: AppColors.inkMuted),
              ),
            ),
          ),
        ),
      ];
    }

    return [
      SliverToBoxAdapter(
        child: _SectionLabel(
          text: '${_current!.name.toUpperCase()} PRODUCTS',
          trailing: formatIndian(_current!.recursiveProductCount),
        ),
      ),
      SliverPadding(
        padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
        sliver: SliverGrid(
          gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
            crossAxisCount: 2,
            mainAxisSpacing: 14,
            crossAxisSpacing: 14,
            childAspectRatio: 0.68,
          ),
          delegate: SliverChildBuilderDelegate(
            (context, i) => ProductCard(product: _products[i]),
            childCount: _products.length,
          ),
        ),
      ),
      if (_productsLoading)
        const SliverToBoxAdapter(
          child: Padding(
            padding: EdgeInsets.all(24),
            child: Center(child: CircularProgressIndicator()),
          ),
        ),
      SliverToBoxAdapter(
        child: SizedBox(height: 20 + MediaQuery.paddingOf(context).bottom),
      ),
    ];
  }
}

/// Home Storage › Kitchen › Cookware — one sideways-scrolling line.
class _Breadcrumbs extends StatelessWidget {
  const _Breadcrumbs({required this.path, required this.onJump});

  final List<CategoryNode> path;
  final ValueChanged<int> onJump;

  @override
  Widget build(BuildContext context) {
    return Container(
      color: Colors.white,
      padding: const EdgeInsets.fromLTRB(16, 10, 16, 10),
      child: SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        // Pinned to the right so the deepest crumb — the one answering "where
        // am I" — stays visible as the trail grows.
        reverse: true,
        child: Row(
          children: [
            InkWell(
              onTap: () => onJump(0),
              child: const Padding(
                padding: EdgeInsets.symmetric(horizontal: 3, vertical: 3),
                child: Text(
                  'All',
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w700,
                    color: AppColors.inkMuted,
                  ),
                ),
              ),
            ),
            for (var i = 0; i < path.length; i++) ...[
              const Icon(Icons.chevron_right,
                  size: 15, color: Color(0xFFB6C2C7)),
              InkWell(
                onTap: i == path.length - 1 ? null : () => onJump(i + 1),
                child: Padding(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 3, vertical: 3),
                  child: Text(
                    path[i].name,
                    style: TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w700,
                      color: i == path.length - 1
                          ? AppColors.brandDeep
                          : AppColors.inkMuted,
                    ),
                  ),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _SectionLabel extends StatelessWidget {
  const _SectionLabel({required this.text, this.trailing});

  final String text;
  final String? trailing;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 18, 16, 6),
      child: Row(
        children: [
          Expanded(
            child: Text(
              '$text:',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                fontSize: 11.5,
                fontWeight: FontWeight.w800,
                letterSpacing: 1.0,
                color: AppColors.inkMuted,
              ),
            ),
          ),
          if (trailing != null)
            Text(
              trailing!,
              style: const TextStyle(
                fontSize: 11.5,
                fontWeight: FontWeight.w700,
                color: AppColors.brandDeep,
              ),
            ),
        ],
      ),
    );
  }
}
