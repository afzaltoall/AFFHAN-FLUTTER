import 'package:flutter/material.dart';

import '../models/category_tree.dart';
import '../theme.dart';

/// Groups digits the Indian way — 10,68,225 rather than 1,068,225.
///
/// The website renders these with toLocaleString() under an en-IN locale, so
/// the app has to match or the same number reads differently in two places.
String formatIndian(int n) {
  final s = n.toString();
  if (s.length <= 3) return s;
  final last3 = s.substring(s.length - 3);
  var rest = s.substring(0, s.length - 3);
  final parts = <String>[];
  while (rest.length > 2) {
    parts.insert(0, rest.substring(rest.length - 2));
    rest = rest.substring(0, rest.length - 2);
  }
  if (rest.isNotEmpty) parts.insert(0, rest);
  return '${parts.join(',')},$last3';
}

/// The rounded white card holding the category browser: an optional breadcrumb
/// header with a Clear control, a level label, and a three-column grid of
/// circular tiles.
class CategoryBrowser extends StatelessWidget {
  const CategoryBrowser({
    super.key,
    required this.tree,
    required this.activeCategoryId,
    required this.onSelect,
  });

  final List<CategoryNode> tree;
  final String? activeCategoryId;
  final ValueChanged<String?> onSelect;

  @override
  Widget build(BuildContext context) {
    final level = levelOptionsFor(tree, activeCategoryId);
    final path = pathTo(tree, activeCategoryId);
    if (level.items.isEmpty) return const SizedBox.shrink();

    return Container(
      margin: const EdgeInsets.symmetric(horizontal: 16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(24),
        border: Border.all(color: AppColors.cardBorder),
        boxShadow: const [
          BoxShadow(
            color: Color(0x0F08222E),
            blurRadius: 18,
            offset: Offset(0, 6),
          ),
        ],
      ),
      clipBehavior: Clip.antiAlias,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (path.isNotEmpty) _Breadcrumb(path: path, onSelect: onSelect),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 20),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  '${level.label.toUpperCase()}:',
                  style: const TextStyle(
                    fontSize: 11.5,
                    fontWeight: FontWeight.w800,
                    letterSpacing: 1.0,
                    color: AppColors.inkMuted,
                  ),
                ),
                const SizedBox(height: 16),
                GridView.builder(
                  shrinkWrap: true,
                  physics: const NeverScrollableScrollPhysics(),
                  gridDelegate:
                      const SliverGridDelegateWithFixedCrossAxisCount(
                    crossAxisCount: 3,
                    crossAxisSpacing: 6,
                    mainAxisSpacing: 14,
                    // Derived from the content, not tuned by eye. A column here
                    // is ~112 logical px, and a tile stacks 54 (circle) + 7 +
                    // ~29 (two lines of name) + 2 + 14 (count) = ~106. At 0.80
                    // the cell was 140 tall, so every row carried ~34px of dead
                    // space and the grid read as far looser than the reference.
                    // 0.95 gives 118 — the content plus a little breathing room.
                    childAspectRatio: 0.95,
                  ),
                  itemCount: level.items.length,
                  itemBuilder: (context, i) {
                    final node = level.items[i];
                    return CategoryTile(
                      node: node,
                      active: node.id == level.activeId,
                      onTap: () => onSelect(node.id),
                    );
                  },
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _Breadcrumb extends StatelessWidget {
  const _Breadcrumb({required this.path, required this.onSelect});

  final List<CategoryNode> path;
  final ValueChanged<String?> onSelect;

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: const BoxDecoration(
        border: Border(bottom: BorderSide(color: Color(0x1408222E))),
      ),
      padding: const EdgeInsets.fromLTRB(14, 10, 10, 10),
      child: Row(
        children: [
          // One sideways-scrolling line rather than a wrapping trail: wrapped
          // crumbs put chevrons at the start of new lines and grow the header
          // to three rows on a phone.
          Expanded(
            child: SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              reverse: true, // keeps the deepest crumb — where you are — visible
              child: Row(
                children: [
                  _Crumb(
                    label: 'All Categories',
                    onTap: () => onSelect(null),
                    current: false,
                  ),
                  for (var i = 0; i < path.length; i++) ...[
                    const Icon(Icons.chevron_right,
                        size: 15, color: Color(0xFFB6C2C7)),
                    _Crumb(
                      label: path[i].name,
                      current: i == path.length - 1,
                      onTap: () => onSelect(path[i].id),
                    ),
                  ],
                ],
              ),
            ),
          ),
          const SizedBox(width: 8),
          // Outside the scrolling strip so it stays reachable however deep the
          // trail gets.
          _ClearButton(onTap: () => onSelect(null)),
        ],
      ),
    );
  }
}

class _Crumb extends StatelessWidget {
  const _Crumb({
    required this.label,
    required this.onTap,
    required this.current,
  });

  final String label;
  final VoidCallback onTap;
  final bool current;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: current ? null : onTap,
      borderRadius: BorderRadius.circular(6),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 3, vertical: 4),
        child: Text(
          label,
          maxLines: 1,
          style: TextStyle(
            fontSize: 13,
            fontWeight: FontWeight.w700,
            color: current ? AppColors.brandDeep : AppColors.inkMuted,
          ),
        ),
      ),
    );
  }
}

class _ClearButton extends StatelessWidget {
  const _ClearButton({required this.onTap});
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.white,
      borderRadius: BorderRadius.circular(999),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(999),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 8),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(999),
            border: Border.all(color: AppColors.cardBorder),
          ),
          child: const Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(Icons.close, size: 14, color: AppColors.inkMuted),
              SizedBox(width: 5),
              Text(
                'Clear',
                style: TextStyle(
                  fontSize: 12.5,
                  fontWeight: FontWeight.w700,
                  color: AppColors.inkMuted,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Circular image, name, recursive product count.
class CategoryTile extends StatelessWidget {
  const CategoryTile({
    super.key,
    required this.node,
    required this.onTap,
    this.active = false,
  });

  final CategoryNode node;
  final VoidCallback onTap;
  final bool active;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(12),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 54,
            height: 54,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: AppColors.ground,
              border: Border.all(
                // The selected tile is the only teal thing in the grid, which
                // is what makes it findable at a glance.
                color: active ? AppColors.brand : const Color(0x1408222E),
                width: active ? 2.5 : 1,
              ),
            ),
            clipBehavior: Clip.antiAlias,
            child: node.displayThumbnail == null
                ? const Icon(Icons.category_outlined,
                    size: 22, color: Color(0xFFB6C2C7))
                : Image.network(
                    node.displayThumbnail!,
                    fit: BoxFit.cover,
                    errorBuilder: (_, _, _) => const Icon(
                        Icons.category_outlined,
                        size: 22,
                        color: Color(0xFFB6C2C7)),
                  ),
          ),
          const SizedBox(height: 7),
          Text(
            node.name,
            textAlign: TextAlign.center,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              fontSize: 11.5,
              height: 1.25,
              fontWeight: FontWeight.w700,
              color: active ? AppColors.brandDeep : AppColors.ink,
            ),
          ),
          const SizedBox(height: 2),
          Text(
            formatIndian(node.recursiveProductCount),
            style: const TextStyle(
              fontSize: 11,
              fontWeight: FontWeight.w600,
              color: AppColors.inkMuted,
            ),
          ),
        ],
      ),
    );
  }
}
