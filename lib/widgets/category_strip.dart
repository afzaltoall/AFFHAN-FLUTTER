import 'package:flutter/material.dart';

import '../models/category_tree.dart';
import '../theme.dart';

/// The horizontal strip of top-level categories: circular image, name beneath.
///
/// Shared by Home and Search rather than copied into each — they want the same
/// row and differ only in where a tap goes, which is what [onTap] is for.
///
/// Scrolls sideways with no visible scrollbar, matching the reference. The
/// fourteen roots come from the category tree, so their images and order are
/// whatever the live data says; nothing here is hard-coded.
class CategoryStrip extends StatelessWidget {
  const CategoryStrip({
    super.key,
    required this.roots,
    required this.onTap,
    this.height = 96,
  });

  final List<CategoryNode> roots;
  final ValueChanged<CategoryNode> onTap;
  final double height;

  @override
  Widget build(BuildContext context) {
    if (roots.isEmpty) return const SizedBox.shrink();

    return SizedBox(
      height: height,
      child: ScrollConfiguration(
        // Android shows no scrollbar on a horizontal strip by default, but
        // being explicit means a desktop or web build does not sprout one.
        behavior: const _NoScrollbar(),
        child: ListView.separated(
          scrollDirection: Axis.horizontal,
          physics: const BouncingScrollPhysics(),
          padding: const EdgeInsets.fromLTRB(14, 4, 14, 6),
          itemCount: roots.length,
          separatorBuilder: (_, _) => const SizedBox(width: 8),
          itemBuilder: (context, i) => _StripItem(
            node: roots[i],
            onTap: () => onTap(roots[i]),
          ),
        ),
      ),
    );
  }
}

class _NoScrollbar extends ScrollBehavior {
  const _NoScrollbar();

  @override
  Widget buildScrollbar(BuildContext context, Widget child, ScrollableDetails d) =>
      child;
}

class _StripItem extends StatelessWidget {
  const _StripItem({required this.node, required this.onTap});

  final CategoryNode node;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(10),
      child: SizedBox(
        // Fixed width keeps the labels aligned and the row scrolling evenly.
        // AFFHAN's category names are long — "Automobiles & Motorcycles",
        // "Health, Beauty & Hair" — so this allows two lines rather than
        // truncating a name to fit one.
        width: 74,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 50,
              height: 50,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: AppColors.ground,
                border: Border.all(color: AppColors.cardBorder),
              ),
              clipBehavior: Clip.antiAlias,
              child: node.displayThumbnail == null
                  ? const Icon(Icons.category_outlined,
                      size: 20, color: Color(0xFFB6C2C7))
                  : Image.network(
                      node.displayThumbnail!,
                      fit: BoxFit.cover,
                      errorBuilder: (_, _, _) => const Icon(
                          Icons.category_outlined,
                          size: 20,
                          color: Color(0xFFB6C2C7)),
                    ),
            ),
            const SizedBox(height: 6),
            Text(
              node.name,
              textAlign: TextAlign.center,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                fontSize: 10.5,
                height: 1.2,
                fontWeight: FontWeight.w700,
                color: AppColors.ink,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
