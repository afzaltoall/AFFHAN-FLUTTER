import 'dart:async';

import 'package:flutter/material.dart';

import '../models/catalogue.dart';
import '../models/category_tree.dart';
import '../services/api_service.dart';
import '../theme.dart';
import '../widgets/category_browser.dart';
import '../widgets/product_card.dart';
import '../widgets/app_menu.dart';
import 'top_ranking_screen.dart';

/// The catalogue, following the website's /products page.
///
/// Structure, top to bottom: the "Product Catalog" heading with the live total,
/// the Top Ranking pill, the category browser card, then the results grid.
///
/// The category browser is hidden while a search is running, exactly as the
/// site does it — with a query in play the grid is answering the query, and a
/// category tree above it invites you to filter something that is already
/// filtered.
class CatalogScreen extends StatefulWidget {
  final String? initialCategoryId;

  const CatalogScreen({super.key, this.initialCategoryId});

  @override
  State<CatalogScreen> createState() => _CatalogScreenState();
}

class _CatalogScreenState extends State<CatalogScreen> {
  final ApiService _apiService = ApiService();
  final ScrollController _scrollController = ScrollController();
  final TextEditingController _searchController = TextEditingController();
  Timer? _debounce;

  final List<Product> _products = [];
  List<CategoryNode> _tree = const [];
  int _totalProducts = 0;
  bool _categoriesLoading = true;

  bool _isLoading = false;
  bool _hasMore = true;
  String? _error;
  int _page = 1;

  /// Guards against the search race: a slow early request landing after a
  /// faster later one and overwriting good results with stale ones. Every
  /// fetch takes a ticket, and only the current ticket may touch state.
  int _currentRequestId = 0;

  String _searchQuery = '';
  String? _selectedCategoryId;

  @override
  void initState() {
    super.initState();
    _selectedCategoryId = widget.initialCategoryId;
    _fetchCategories();
    _fetchPage();
    _scrollController.addListener(() {
      if (_scrollController.position.pixels >=
          _scrollController.position.maxScrollExtent - 400) {
        _fetchPage();
      }
    });
  }

  Future<void> _fetchCategories() async {
    try {
      final result = await _apiService.fetchCategories();
      if (!mounted) return;
      setState(() {
        // Counts are aggregated here, not taken from the API: every root
        // category reports 0 of its own.
        _tree = buildCategoryTree(result.categories);
        _totalProducts = result.totalCount;
        _categoriesLoading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() => _categoriesLoading = false);
      debugPrint('Failed to load categories: $e');
    }
  }

  Future<void> _fetchPage({bool isRefresh = false}) async {
    if (_isLoading && !isRefresh) return;
    if (!_hasMore && !isRefresh) return;

    final requestId = ++_currentRequestId;

    setState(() {
      _isLoading = true;
      if (_page == 1) _error = null;
    });

    try {
      final newProducts = await _apiService.fetchProducts(
        page: _page,
        limit: 40,
        categoryId: _selectedCategoryId,
        query: _searchQuery,
      );

      if (requestId != _currentRequestId || !mounted) return;

      setState(() {
        if (newProducts.isEmpty) {
          _hasMore = false;
        } else {
          _products.addAll(newProducts);
          _page++;
        }
        _isLoading = false;
      });
    } catch (e) {
      if (requestId != _currentRequestId || !mounted) return;
      setState(() {
        _error = e.toString();
        _isLoading = false;
      });
    }
  }

  Future<void> _refresh() async {
    setState(() {
      _products.clear();
      _page = 1;
      _hasMore = true;
      _error = null;
    });
    await _fetchPage(isRefresh: true);
  }

  void _onSearchChanged(String query) {
    if (_debounce?.isActive ?? false) _debounce!.cancel();
    _debounce = Timer(const Duration(milliseconds: 500), () {
      if (_searchQuery != query) {
        setState(() => _searchQuery = query);
        _refresh();
      }
    });
  }

  void _onCategorySelected(String? categoryId) {
    if (_selectedCategoryId == categoryId) return;
    setState(() => _selectedCategoryId = categoryId);
    _refresh();
    // Opening a category changes what is below the browser; without this the
    // results silently change while the viewport stays down the page.
    if (_scrollController.hasClients) {
      _scrollController.animateTo(
        0,
        duration: const Duration(milliseconds: 320),
        curve: Curves.easeOutCubic,
      );
    }
  }

  @override
  void dispose() {
    _scrollController.dispose();
    _searchController.dispose();
    _debounce?.cancel();
    super.dispose();
  }

  bool get _searching => _searchQuery.isNotEmpty;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.ground,
      appBar: AppBar(
        titleSpacing: 16,
        title: Image.asset(
          'assets/images/affhan-logo.png',
          height: 28,
          fit: BoxFit.contain,
        ),
        actions: [
          IconButton(
            onPressed: () => showAppMenu(context),
            icon: const Icon(Icons.menu, color: AppColors.ink),
            tooltip: 'Menu',
          ),
          const SizedBox(width: 4),
        ],
      ),
      body: RefreshIndicator(
        onRefresh: _refresh,
        child: CustomScrollView(
          controller: _scrollController,
          slivers: [
            SliverToBoxAdapter(
              child: _CatalogHeader(
                total: _totalProducts,
                loading: _categoriesLoading,
              ),
            ),
            SliverToBoxAdapter(child: _SearchBar(
              controller: _searchController,
              onChanged: _onSearchChanged,
              onClear: () {
                _searchController.clear();
                _onSearchChanged('');
              },
            )),
            const SliverToBoxAdapter(child: SizedBox(height: 20)),
            if (!_searching && _tree.isNotEmpty)
              SliverToBoxAdapter(
                child: CategoryBrowser(
                  tree: _tree,
                  activeCategoryId: _selectedCategoryId,
                  onSelect: _onCategorySelected,
                ),
              ),
            const SliverToBoxAdapter(child: SizedBox(height: 24)),
            SliverToBoxAdapter(child: _ResultsHeading(
              searching: _searching,
              query: _searchQuery,
              categoryName: findNode(_tree, _selectedCategoryId)?.name,
            )),
            ..._buildResultSlivers(),
          ],
        ),
      ),
    );
  }

  List<Widget> _buildResultSlivers() {
    if (_products.isEmpty && _isLoading) {
      return const [
        SliverToBoxAdapter(
          child: Padding(
            padding: EdgeInsets.symmetric(vertical: 56),
            child: Center(child: CircularProgressIndicator()),
          ),
        ),
      ];
    }

    if (_products.isEmpty && _error != null) {
      return [
        SliverToBoxAdapter(
          child: Padding(
            padding: const EdgeInsets.all(28),
            child: Column(
              children: [
                const Icon(Icons.wifi_off, size: 42, color: AppColors.inkMuted),
                const SizedBox(height: 14),
                const Text(
                  'Could not load the catalogue',
                  style: TextStyle(
                    fontWeight: FontWeight.w800,
                    color: AppColors.ink,
                  ),
                ),
                const SizedBox(height: 6),
                Text(
                  _error!,
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                    fontSize: 12.5,
                    color: AppColors.inkMuted,
                  ),
                ),
                const SizedBox(height: 16),
                FilledButton(
                  onPressed: _refresh,
                  style: FilledButton.styleFrom(
                    backgroundColor: AppColors.brandDeep,
                  ),
                  child: const Text('Retry'),
                ),
              ],
            ),
          ),
        ),
      ];
    }

    if (_products.isEmpty) {
      return const [
        SliverToBoxAdapter(
          child: Padding(
            padding: EdgeInsets.symmetric(vertical: 56, horizontal: 28),
            child: Column(
              children: [
                Icon(Icons.search_off, size: 42, color: AppColors.inkMuted),
                SizedBox(height: 12),
                Text(
                  'Nothing matched that',
                  style: TextStyle(
                    fontWeight: FontWeight.w800,
                    color: AppColors.ink,
                  ),
                ),
                SizedBox(height: 6),
                Text(
                  'A close match is normal — we source to your specification, '
                  'so try a broader term or a different category.',
                  textAlign: TextAlign.center,
                  style: TextStyle(fontSize: 12.5, color: AppColors.inkMuted),
                ),
              ],
            ),
          ),
        ),
      ];
    }

    return [
      SliverPadding(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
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
      if (_isLoading)
        const SliverToBoxAdapter(
          child: Padding(
            padding: EdgeInsets.all(24),
            child: Center(child: CircularProgressIndicator()),
          ),
        ),
      if (!_hasMore)
        const SliverToBoxAdapter(
          child: Padding(
            padding: EdgeInsets.fromLTRB(24, 12, 24, 32),
            child: Center(
              child: Text(
                'That is everything in this selection.',
                style: TextStyle(fontSize: 12.5, color: AppColors.inkMuted),
              ),
            ),
          ),
        ),
      const SliverToBoxAdapter(child: SizedBox(height: 12)),
    ];
  }
}

class _CatalogHeader extends StatelessWidget {
  const _CatalogHeader({required this.total, required this.loading});

  final int total;
  final bool loading;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 24, 16, 0),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'Product Catalog',
            style: TextStyle(
              fontSize: 32,
              fontWeight: FontWeight.w900,
              letterSpacing: -0.6,
              color: AppColors.ink,
            ),
          ),
          const SizedBox(height: 8),
          // Never a hard-coded figure: this is the count the API reports, so it
          // follows the next sync instead of going quietly stale.
          Text(
            loading
                ? 'Loading the global sourcing network…'
                : '${formatIndian(total)} products from across our '
                    'global sourcing network',
            style: const TextStyle(
              fontSize: 15,
              height: 1.4,
              fontWeight: FontWeight.w500,
              color: AppColors.inkMuted,
            ),
          ),
          const SizedBox(height: 18),
          const _TopRankingPill(),
          const SizedBox(height: 22),
        ],
      ),
    );
  }
}

class _TopRankingPill extends StatelessWidget {
  const _TopRankingPill();

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.white,
      borderRadius: BorderRadius.circular(999),
      child: InkWell(
        // A dedicated page, matching the website's /rankings link. The pill
        // previously did nothing at all.
        onTap: () => Navigator.push(
          context,
          MaterialPageRoute(builder: (_) => const TopRankingScreen()),
        ),
        borderRadius: BorderRadius.circular(999),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 12),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(999),
            border: Border.all(color: AppColors.cardBorder),
            boxShadow: const [
              BoxShadow(
                color: Color(0x0F08222E),
                blurRadius: 12,
                offset: Offset(0, 4),
              ),
            ],
          ),
          child: const Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text('🏆', style: TextStyle(fontSize: 15)),
              SizedBox(width: 9),
              Text(
                'Top Ranking',
                style: TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.w700,
                  color: AppColors.ink,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _SearchBar extends StatelessWidget {
  const _SearchBar({
    required this.controller,
    required this.onChanged,
    required this.onClear,
  });

  final TextEditingController controller;
  final ValueChanged<String> onChanged;
  final VoidCallback onClear;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16),
      child: Container(
        height: 48,
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(999),
          border: Border.all(color: AppColors.cardBorder),
        ),
        child: Row(
          children: [
            const SizedBox(width: 15),
            const Icon(Icons.search, size: 19, color: AppColors.inkMuted),
            const SizedBox(width: 9),
            Expanded(
              child: TextField(
                controller: controller,
                onChanged: onChanged,
                textInputAction: TextInputAction.search,
                style: const TextStyle(fontSize: 14, color: AppColors.ink),
                decoration: const InputDecoration(
                  isCollapsed: true,
                  border: InputBorder.none,
                  hintText: 'Search the catalogue',
                  hintStyle:
                      TextStyle(color: AppColors.inkMuted, fontSize: 14),
                ),
              ),
            ),
            ValueListenableBuilder<TextEditingValue>(
              valueListenable: controller,
              builder: (context, value, _) => value.text.isEmpty
                  ? const SizedBox(width: 12)
                  : IconButton(
                      icon: const Icon(Icons.close,
                          size: 18, color: AppColors.inkMuted),
                      onPressed: onClear,
                      tooltip: 'Clear search',
                    ),
            ),
          ],
        ),
      ),
    );
  }
}

class _ResultsHeading extends StatelessWidget {
  const _ResultsHeading({
    required this.searching,
    required this.query,
    required this.categoryName,
  });

  final bool searching;
  final String query;
  final String? categoryName;

  @override
  Widget build(BuildContext context) {
    final String text;
    if (searching) {
      text = 'Results for "$query"';
    } else if (categoryName != null) {
      text = categoryName!;
    } else {
      text = 'All Products';
    }

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16),
      child: Align(
        alignment: Alignment.centerLeft,
        child: Text(
          text,
          style: const TextStyle(
            fontSize: 18,
            fontWeight: FontWeight.w900,
            color: AppColors.ink,
          ),
        ),
      ),
    );
  }
}
