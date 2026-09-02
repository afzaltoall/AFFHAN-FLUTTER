import 'package:flutter/material.dart';

import '../models/category_tree.dart';
import '../services/api_service.dart';
import '../theme.dart';
import '../widgets/app_menu.dart';
import '../widgets/category_feed_section.dart';
import '../widgets/category_strip.dart';
import '../widgets/hero_section.dart';
import '../widgets/search_field.dart';
import 'catalog_screen.dart';
import 'top_ranking_screen.dart';

/// Home: the hero, the search pill, a strip of the fourteen top-level
/// categories, then a band per category.
///
/// The feed is ordered by live product count, biggest first, so the sections a
/// buyer is most likely to want come first — and the order follows the next
/// sync rather than a list someone typed out.
class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key, this.onOpenCatalog});

  /// Switches the bottom navigation to the Catalog tab. Null in tests and
  /// anywhere the screen is shown outside the tab shell.
  final VoidCallback? onOpenCatalog;

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  final ApiService _api = ApiService();

  List<CategoryNode> _roots = const [];
  bool _loading = true;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final result = await _api.fetchCategories();
      if (!mounted) return;
      setState(() {
        // buildCategoryTree already sorts every level by recursive count,
        // descending — which is exactly the feed order wanted here, and the
        // reason the counts are usable at all (each root reports 0 of its own).
        _roots = buildCategoryTree(result.categories);
        _loading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = '$e'.replaceFirst('Exception: ', '');
        _loading = false;
      });
    }
  }

  void _openCategory(CategoryNode node) {
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => CatalogScreen(initialCategoryId: node.id),
      ),
    );
  }

  // The strip reads left-to-right as a familiar list, so it is alphabetical;
  // the feed below is ordered by size. Same fourteen categories, two different
  // jobs.
  List<CategoryNode> get _stripOrder =>
      [..._roots]..sort((a, b) => a.name.compareTo(b.name));

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.ground,
      appBar: AppBar(
        titleSpacing: 16,
        title: Image.asset(
          'assets/images/affhan-logo.png',
          height: 30,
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
        onRefresh: _load,
        child: CustomScrollView(
          slivers: [
            const SliverToBoxAdapter(child: HeroSection()),
            const SliverToBoxAdapter(child: SizedBox(height: 6)),
            const SliverToBoxAdapter(child: CatalogueSearchField()),
            const SliverToBoxAdapter(child: SizedBox(height: 14)),
            SliverToBoxAdapter(
              child: QuickLinks(
                onCatalogue: widget.onOpenCatalog,
                onRanking: () => Navigator.push(
                  context,
                  MaterialPageRoute(builder: (_) => const TopRankingScreen()),
                ),
              ),
            ),
            const SliverToBoxAdapter(child: SizedBox(height: 18)),
            if (_roots.isNotEmpty)
              SliverToBoxAdapter(
                child: Container(
                  color: Colors.white,
                  padding: const EdgeInsets.only(top: 6, bottom: 4),
                  child: CategoryStrip(
                    roots: _stripOrder,
                    onTap: _openCategory,
                  ),
                ),
              ),
            const SliverToBoxAdapter(child: SizedBox(height: 10)),
            if (_loading)
              const SliverToBoxAdapter(
                child: Padding(
                  padding: EdgeInsets.symmetric(vertical: 60),
                  child: Center(child: CircularProgressIndicator()),
                ),
              )
            else if (_error != null && _roots.isEmpty)
              SliverToBoxAdapter(child: _ErrorBlock(message: _error!, onRetry: _load))
            else
              SliverList(
                delegate: SliverChildBuilderDelegate(
                  (context, i) => CategoryFeedSection(
                    // Keyed by id so a refresh reuses the right state rather
                    // than shuffling loaded products between sections.
                    key: ValueKey(_roots[i].id),
                    category: _roots[i],
                    tinted: i.isOdd,
                    onOpenCategory: _openCategory,
                  ),
                  childCount: _roots.length,
                ),
              ),
            SliverToBoxAdapter(
              child: SizedBox(height: 16 + MediaQuery.paddingOf(context).bottom),
            ),
          ],
        ),
      ),
    );
  }
}

class _ErrorBlock extends StatelessWidget {
  const _ErrorBlock({required this.message, required this.onRetry});

  final String message;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.all(28),
      child: Column(
        children: [
          const Icon(Icons.wifi_off, size: 42, color: AppColors.inkMuted),
          const SizedBox(height: 14),
          const Text(
            'Could not load the catalogue',
            style: TextStyle(fontWeight: FontWeight.w800, color: AppColors.ink),
          ),
          const SizedBox(height: 6),
          Text(
            message,
            textAlign: TextAlign.center,
            style: const TextStyle(fontSize: 12.5, color: AppColors.inkMuted),
          ),
          const SizedBox(height: 16),
          FilledButton(
            onPressed: onRetry,
            style: FilledButton.styleFrom(backgroundColor: AppColors.brandDeep),
            child: const Text('Retry'),
          ),
        ],
      ),
    );
  }
}
