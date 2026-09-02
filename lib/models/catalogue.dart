class Product {
  const Product({
    required this.id,
    required this.name,
    required this.category,
    this.imageUrl,
    this.description,
    this.allImages,
  });

  final int id;
  final String name;
  final String category;
  final String? imageUrl;
  final String? description;
  final List<String>? allImages;

  factory Product.fromJson(Map<String, dynamic> json) {
    List<String>? parsedImages;
    if (json['allImages'] != null) {
      if (json['allImages'] is String) {
        // Sometimes it's a JSON string, but the API might return the already parsed list if it's Json type in Prisma
        // actually Prisma Json returns as list/map in Next.js response.
      } else if (json['allImages'] is List) {
        parsedImages = (json['allImages'] as List)
            .map((e) => e.toString())
            .toList();
      }
    }

    return Product(
      id: json['id'] as int,
      name: (json['name'] ?? '') as String,
      category: (json['categoryName'] ?? json['category'] ?? '') as String,
      imageUrl: json['imageUrl'] as String?,
      description: json['description'] as String?,
      allImages: parsedImages,
    );
  }
}

class Category {
  const Category({
    required this.id,
    required this.name,
    this.parentId,
    this.productCount,
    this.thumbnailUrl,
  });

  final String id;
  final String name;

  /// Null for the fourteen top-level categories. Everything else hangs off a
  /// parent, and the browser's whole drill-down depends on this being carried
  /// through — the API returns it and the model was dropping it.
  final String? parentId;

  /// Products attached to *this* category only. CJ attaches products to
  /// third-level leaves, so every root reports 0 here; the recursive figure
  /// the UI shows is computed in category_tree.dart.
  final int? productCount;

  final String? thumbnailUrl;

  factory Category.fromJson(Map<String, dynamic> json) => Category(
    id: (json['id'] ?? '').toString(),
    name: (json['name'] ?? '') as String,
    parentId: json['parentId'] as String?,
    productCount: json['productCount'] as int?,
    thumbnailUrl: json['thumbnailUrl'] as String?,
  );
}

/// /api/categories returns the rows *and* the catalogue-wide product total.
/// The total is what the catalog header prints, so it must not be dropped —
/// hard-coding "10,68,225" would be wrong the day after the next sync.
class CategoriesResult {
  const CategoriesResult({required this.categories, required this.totalCount});
  final List<Category> categories;
  final int totalCount;
}
