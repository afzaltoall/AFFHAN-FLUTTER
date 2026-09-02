import 'catalogue.dart';

/// The category tree, ported from the website's `src/lib/categoryTree.ts`.
///
/// This is not an optional nicety. /api/categories returns a flat list of 609
/// rows in which **all fourteen root categories report productCount 0 and
/// thumbnailUrl null** — CJ attaches products only to third-level leaves. Drawn
/// straight from the API, every top-level tile would read "0" under a blank
/// square.
///
/// So each node takes the sum of its subtree, and borrows an image from its
/// largest populated descendant. Nodes whose whole subtree is empty are
/// dropped, which is what keeps the genuinely-empty branches of CJ's taxonomy
/// out of the UI: without it a shopper can tap into a category and land on
/// "No products found", having been told there were some.
class CategoryNode {
  CategoryNode({
    required this.id,
    required this.name,
    required this.parentId,
    required this.thumbnailUrl,
    required this.productCount,
  });

  final String id;
  final String name;
  final String? parentId;
  final String? thumbnailUrl;
  final int productCount;

  final List<CategoryNode> children = [];

  /// This node's own products plus every descendant's.
  int recursiveProductCount = 0;

  /// Own thumbnail, or the first one found in the largest populated subtree.
  String? displayThumbnail;

  bool get isLeaf => children.isEmpty;
}

/// Builds the tree, aggregates counts bottom-up, drops empty subtrees and
/// sorts every level by size.
List<CategoryNode> buildCategoryTree(List<Category> categories) {
  final byId = <String, CategoryNode>{
    for (final c in categories)
      c.id: CategoryNode(
        id: c.id,
        name: c.name,
        parentId: c.parentId,
        thumbnailUrl: c.thumbnailUrl,
        productCount: c.productCount ?? 0,
      ),
  };

  final roots = <CategoryNode>[];
  for (final node in byId.values) {
    final parent = node.parentId == null ? null : byId[node.parentId];
    if (parent != null) {
      parent.children.add(node);
    } else {
      // Either a genuine root, or an orphan whose parent was filtered out
      // server-side by moderation. Treating orphans as roots keeps their
      // products reachable rather than stranding them.
      roots.add(node);
    }
  }

  List<CategoryNode> finalize(List<CategoryNode> nodes) {
    final out = <CategoryNode>[];
    for (final node in nodes) {
      final kept = finalize(node.children);
      node.children
        ..clear()
        ..addAll(kept);

      final childrenTotal =
          kept.fold<int>(0, (sum, c) => sum + c.recursiveProductCount);
      node.recursiveProductCount = node.productCount + childrenTotal;

      // Children are already sorted by size, so the first with an image is the
      // biggest populated subtree — the most representative picture available.
      node.displayThumbnail = node.thumbnailUrl ??
          kept
              .cast<CategoryNode?>()
              .firstWhere((c) => c?.displayThumbnail != null,
                  orElse: () => null)
              ?.displayThumbnail;

      if (node.recursiveProductCount > 0) out.add(node);
    }
    out.sort((a, b) {
      final byCount = b.recursiveProductCount.compareTo(a.recursiveProductCount);
      return byCount != 0 ? byCount : a.name.compareTo(b.name);
    });
    return out;
  }

  return finalize(roots);
}

/// Depth-first lookup by id.
CategoryNode? findNode(List<CategoryNode> nodes, String? id) {
  if (id == null) return null;
  for (final n in nodes) {
    if (n.id == id) return n;
    final hit = findNode(n.children, id);
    if (hit != null) return hit;
  }
  return null;
}

/// Root → … → active, for the breadcrumb.
List<CategoryNode> pathTo(List<CategoryNode> tree, String? id) {
  if (id == null) return const [];
  final path = <CategoryNode>[];

  bool walk(List<CategoryNode> nodes) {
    for (final n in nodes) {
      path.add(n);
      if (n.id == id || walk(n.children)) return true;
      path.removeLast();
    }
    return false;
  }

  walk(tree);
  return path;
}

/// What the category browser should show, and what to call it.
///
/// Mirrors the website's `levelOptions`: the root grid at the top level, a
/// category's children once you open it, and — at a leaf, which has none — the
/// leaf's siblings, so the grid never empties out and you can move sideways.
({String label, List<CategoryNode> items, String? activeId}) levelOptionsFor(
  List<CategoryNode> tree,
  String? activeId,
) {
  // The root grid is sorted by NAME, not by size. Every level below it is
  // sorted by size. That asymmetry is deliberate on the website — the fourteen
  // top-level categories are a fixed, familiar list people scan alphabetically,
  // while deeper levels are long tails where the biggest are the useful ones —
  // and sorting the root by count instead puts "Home, Garden & Furniture"
  // first and "Automobiles" last, which is visibly not the reference.
  List<CategoryNode> rootsByName() =>
      [...tree]..sort((a, b) => a.name.compareTo(b.name));

  if (activeId == null || tree.isEmpty) {
    return (label: 'Browse by Category', items: rootsByName(), activeId: null);
  }
  final active = findNode(tree, activeId);
  if (active == null) {
    return (label: 'Browse by Category', items: rootsByName(), activeId: null);
  }
  if (active.children.isNotEmpty) {
    return (
      label: 'Refine within this category',
      items: active.children,
      activeId: null,
    );
  }
  final parent = findNode(tree, active.parentId);
  return (
    label: parent != null ? 'More in ${parent.name}' : 'Browse by Category',
    items: parent?.children ?? [active],
    activeId: activeId,
  );
}
