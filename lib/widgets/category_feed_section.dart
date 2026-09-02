import 'package:flutter/material.dart';

import '../models/catalogue.dart';
import '../models/category_tree.dart';
import '../services/api_service.dart';
import '../theme.dart';
import 'product_card.dart';

/// One band of the home feed: a real category name, an arrow into the full
/// catalogue, and four of its products.
///
/// The title is the category's own name from /api/categories. There are no
/// invented headings like "Today's Hot Pick" or "Brands in Spotlight" — those
/// promise an editorial selection nobody made, and this catalogue has no
/// merchandising behind them.
///
/// Fetching happens in initState, and that IS the lazy loading: the parent puts
/// these in a SliverList, which builds a child only as it approaches the
/// viewport. So the fourteen sections issue fourteen requests spread across the
/// scroll rather than all at once on open.
class CategoryFeedSection extends StatefulWidget {
  const CategoryFeedSection({
    super.key,
    required this.category,
    required this.onOpenCategory,
    this.tinted = false,
  });

  final CategoryNode category;
  final ValueChanged<CategoryNode> onOpenCategory;

  /// Alternating wash so consecutive sections separate without a hard rule.
  final bool tinted;

  @override
  State<CategoryFeedSection> createState() => _CategoryFeedSectionState();
}

class _CategoryFeedSectionState extends State<CategoryFeedSection>
    with AutomaticKeepAliveClientMixin {
  final ApiService _api = ApiService();

  List<Product>? _products;
  bool _failed = false;

  // Without this a section that scrolls out of range is disposed and refetches
  // on the way back — four requests every time the user changes their mind.
  @override
  bool get wantKeepAlive => true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final items = await _api.fetchProducts(
        categoryId: widget.category.id,
        limit: 4,
      );
      if (!mounted) return;
      setState(() => _products = items);
    } catch (_) {
      if (!mounted) return;
      setState(() => _failed = true);
    }
  }

  @override
  Widget build(BuildContext context) {
    super.build(context);

    // A section whose products would not load is dropped rather than left as a
    // heading over an empty box — a title promising products and showing none
    // reads as broken.
    if (_failed) return const SizedBox.shrink();
    if (_products != null && _products!.isEmpty) return const SizedBox.shrink();

    return Container(
      color: widget.tinted ? const Color(0xFFEFF6F8) : Colors.white,
      padding: const EdgeInsets.fromLTRB(16, 18, 16, 22),
      margin: const EdgeInsets.only(bottom: 10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _Header(
            title: widget.category.name,
            onOpen: () => widget.onOpenCategory(widget.category),
          ),
          const SizedBox(height: 14),
          if (_products == null)
            const _Skeleton()
          else
            GridView.builder(
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                crossAxisCount: 2,
                mainAxisSpacing: 14,
                crossAxisSpacing: 14,
                childAspectRatio: 0.68,
              ),
              itemCount: _products!.length,
              itemBuilder: (context, i) => ProductCard(product: _products![i]),
            ),
        ],
      ),
    );
  }
}

class _Header extends StatelessWidget {
  const _Header({required this.title, required this.onOpen});

  final String title;
  final VoidCallback onOpen;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Expanded(
          child: Text(
            title,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(
              fontSize: 18,
              fontWeight: FontWeight.w900,
              letterSpacing: -0.2,
              color: AppColors.ink,
            ),
          ),
        ),
        const SizedBox(width: 10),
        Material(
          color: AppColors.ink,
          shape: const CircleBorder(),
          child: InkWell(
            onTap: onOpen,
            customBorder: const CircleBorder(),
            child: const SizedBox(
              width: 36,
              height: 36,
              child: Icon(Icons.arrow_forward, size: 18, color: Colors.white),
            ),
          ),
        ),
      ],
    );
  }
}

class _Skeleton extends StatelessWidget {
  const _Skeleton();

  @override
  Widget build(BuildContext context) {
    return GridView.builder(
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
        crossAxisCount: 2,
        mainAxisSpacing: 14,
        crossAxisSpacing: 14,
        childAspectRatio: 0.68,
      ),
      itemCount: 4,
      itemBuilder: (context, _) => Container(
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: AppColors.cardBorder),
        ),
      ),
    );
  }
}
