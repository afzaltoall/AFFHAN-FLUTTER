import 'catalogue.dart';

/// What POST /api/search/image returns.
///
/// The endpoint answers three different ways and the UI has to tell them
/// apart: matches found, a photo that is not a product at all, or a product it
/// recognised but could not match. Collapsing those into "no results" loses the
/// only useful thing the model said.
class ImageSearchResult {
  const ImageSearchResult({
    required this.products,
    this.isProduct = true,
    this.productType,
    this.searchQuery,
    this.message,
  });

  final List<Product> products;

  /// False when the photo is not of a product — a face, a wall, a screenshot.
  final bool isProduct;

  /// What the model decided the thing is, if anything.
  final String? productType;

  /// The terms it searched the catalogue with.
  final String? searchQuery;

  /// Server-supplied explanation, shown verbatim rather than paraphrased.
  final String? message;

  bool get hasMatches => products.isNotEmpty;

  factory ImageSearchResult.fromJson(Map<String, dynamic> json) =>
      ImageSearchResult(
        // isProduct is absent on success responses, so a missing value must
        // mean true — defaulting to false would report every good match as
        // "that is not a product".
        isProduct: json['isProduct'] as bool? ?? true,
        productType: json['productType'] as String?,
        searchQuery: json['searchQuery'] as String?,
        message: json['message'] as String?,
        products: ((json['products'] ?? []) as List)
            .map((p) => Product.fromJson(p as Map<String, dynamic>))
            .toList(),
      );
}
