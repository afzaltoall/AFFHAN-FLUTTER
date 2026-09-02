/// Shapes for GET /api/rankings.
///
/// Note this endpoint does NOT return a `success` envelope like /api/products
/// and /api/categories do — it returns `groups` and `hasMore` at the top level.
/// Checking for `success` here would reject every valid response.
class RankedProduct {
  const RankedProduct({
    required this.id,
    required this.name,
    required this.rank,
    this.imageUrl,
  });

  final int id;
  final String name;
  final int rank;
  final String? imageUrl;

  factory RankedProduct.fromJson(Map<String, dynamic> json) => RankedProduct(
        id: (json['id'] as num).toInt(),
        name: (json['name'] ?? '') as String,
        rank: (json['rank'] as num?)?.toInt() ?? 0,
        imageUrl: json['imageUrl'] as String?,
      );
}

/// One leaderboard: a category and its ranked products.
class RankingGroup {
  const RankingGroup({
    required this.id,
    required this.name,
    required this.products,
    this.parentName,
  });

  final String id;
  final String name;
  final String? parentName;
  final List<RankedProduct> products;

  factory RankingGroup.fromJson(Map<String, dynamic> json) => RankingGroup(
        id: (json['id'] ?? '').toString(),
        name: (json['name'] ?? '') as String,
        parentName: json['parentName'] as String?,
        products: ((json['products'] ?? []) as List)
            .map((p) => RankedProduct.fromJson(p as Map<String, dynamic>))
            .toList(),
      );
}

class RankingsResult {
  const RankingsResult({required this.groups, required this.hasMore});
  final List<RankingGroup> groups;
  final bool hasMore;
}
