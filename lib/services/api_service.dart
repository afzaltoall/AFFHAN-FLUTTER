import 'package:flutter/foundation.dart' hide Category;
import 'dart:convert';
import 'dart:io';
import 'package:http/http.dart' as http;
import '../models/catalogue.dart';
import '../models/image_search.dart';
import '../models/ranking.dart';
import '../models/video.dart';

class ApiService {
  /// Production, not a LAN dev server.
  ///
  /// This was http://192.168.88.44:3000/api, which had stopped working twice
  /// over: nothing is listening on port 3000, and this machine's address had
  /// moved to 192.168.88.66. A hard-coded LAN IP breaks whenever the router
  /// reassigns it or the phone is on mobile data, which is most of the time
  /// during real testing. The deployed API serves the same routes.
  ///
  /// Point this back at a dev server when working on the API itself.
  static const String baseUrl = String.fromEnvironment('API_BASE_URL', defaultValue: 'https://affhan.com/api');

  Future<List<Product>> fetchProducts({int limit = 60, int page = 1, String? categoryId, String? query}) async {
    final queryParams = <String, String>{
      'limit': limit.toString(),
      'page': page.toString(),
    };
    if (categoryId != null && categoryId.isNotEmpty) {
      queryParams['categoryId'] = categoryId;
    }
    if (query != null && query.isNotEmpty) {
      queryParams['q'] = query;
    }

    final uri = Uri.parse("$baseUrl/products/").replace(queryParameters: queryParams);
    try {
      final response = await http.get(uri).timeout(const Duration(seconds: 10));
      if (response.statusCode == 200) {
        final decoded = json.decode(response.body);
        if (decoded['success'] == true) {
          final List<dynamic> data = decoded['data'] ?? [];
          return data.map((json) => Product.fromJson(json)).toList();
        } else {
          throw Exception(decoded['error'] ?? 'Failed to fetch products');
        }
      } else {
        throw Exception('Server error: ${response.statusCode}');
      }
    } catch (e) {
      if (kDebugMode) print('DEBUG_API_ERROR: Network error -> $e');
      throw Exception('Network error: $e');
    }
  }

  Future<Product> fetchProductDetails(int id) async {
    final uri = Uri.parse("$baseUrl/products/$id/");
    try {
      final response = await http.get(uri).timeout(const Duration(seconds: 10));
      if (response.statusCode == 200) {
        final decoded = json.decode(response.body);
        if (decoded['success'] == true && decoded['data'] != null) {
          return Product.fromJson(decoded['data']);
        } else {
          throw Exception(decoded['error'] ?? 'Failed to fetch product details');
        }
      } else {
        throw Exception('Server error: ${response.statusCode}');
      }
    } catch (e) {
      if (kDebugMode) print('DEBUG_API_ERROR: Network error -> $e');
      throw Exception('Network error: $e');
    }
  }

  /// Categories plus the catalogue-wide product total, which the API returns
  /// alongside them and the catalog header needs.
  /// Top Ranking leaderboards.
  ///
  /// Unlike the other endpoints this one has no `success` envelope — it
  /// returns `groups` and `hasMore` directly, so the usual `success == true`
  /// check would reject every valid response.
  Future<RankingsResult> fetchRankings({
    String? parentId,
    String tab = 'hot',
    int offset = 0,
    int limit = 6,
  }) async {
    final params = <String, String>{
      'tab': tab,
      'offset': offset.toString(),
      'limit': limit.toString(),
    };
    if (parentId != null && parentId.isNotEmpty) params['parentId'] = parentId;

    final uri =
        Uri.parse("$baseUrl/rankings/").replace(queryParameters: params);
    try {
      final response = await http.get(uri).timeout(const Duration(seconds: 15));
      if (response.statusCode != 200) {
        throw Exception('Server error: ${response.statusCode}');
      }
      final decoded = json.decode(response.body) as Map<String, dynamic>;
      return RankingsResult(
        groups: ((decoded['groups'] ?? []) as List)
            .map((g) => RankingGroup.fromJson(g as Map<String, dynamic>))
            .toList(),
        hasMore: decoded['hasMore'] == true,
      );
    } catch (e) {
      if (kDebugMode) print('DEBUG_API_ERROR: Network error -> $e');
      throw Exception('Network error: $e');
    }
  }

  /// Photo search: upload an image, get catalogue matches back.
  ///
  /// The route is the same one the website uses — a multipart POST with the
  /// field named `image` — so the vision step, the moderation filter and the
  /// catalogue query are all server-side and shared. Nothing about the model
  /// or its key lives in this app.
  ///
  /// Note the response has no `success` envelope: it carries `products`,
  /// `message` and `error` directly.
  Future<ImageSearchResult> searchByImage(File image) async {
    final uri = Uri.parse("$baseUrl/search/image/");
    try {
      final request = http.MultipartRequest('POST', uri)
        ..files.add(await http.MultipartFile.fromPath('image', image.path));

      // Generous: the request carries a photo up and waits on a vision model.
      final streamed = await request.send().timeout(const Duration(seconds: 45));
      final response = await http.Response.fromStream(streamed);
      final decoded = json.decode(response.body) as Map<String, dynamic>;

      if (response.statusCode != 200) {
        throw Exception(decoded['error'] ?? 'Server error: ${response.statusCode}');
      }
      return ImageSearchResult.fromJson(decoded);
    } on FormatException {
      throw Exception('The server sent something unreadable.');
    } catch (e) {
      throw Exception('$e'.replaceFirst('Exception: ', ''));
    }
  }

  Future<CategoriesResult> fetchCategories() async {
    final uri = Uri.parse("$baseUrl/categories/");
    try {
      final response = await http.get(uri).timeout(const Duration(seconds: 10));
      if (response.statusCode == 200) {
        final decoded = json.decode(response.body);
        if (decoded['success'] == true) {
          final List<dynamic> data = decoded['data'] ?? [];
          return CategoriesResult(
            categories: data.map((json) => Category.fromJson(json)).toList(),
            totalCount: (decoded['totalCount'] as num?)?.toInt() ?? 0,
          );
        } else {
          throw Exception(decoded['error'] ?? 'Failed to fetch categories');
        }
      } else {
        throw Exception('Server error: ${response.statusCode}');
      }
    } catch (e) {
      if (kDebugMode) print('DEBUG_API_ERROR: Network error -> $e');
      throw Exception('Network error: $e');
    }
  }

  Future<VideoResult> fetchVideos({int page = 1, int limit = 20}) async {
    final uri = Uri.parse("$baseUrl/videos/?page=$page&limit=$limit");
    if (kDebugMode) print('DEBUG_API: API URL -> $uri');
    try {
      final response = await http.get(uri).timeout(const Duration(seconds: 10));
      if (kDebugMode) print('DEBUG_API: HTTP status -> ${response.statusCode}');
      if (kDebugMode) print('DEBUG_API: Raw response body -> ${response.body}');
      if (response.statusCode == 200) {
        final decoded = json.decode(response.body);
        if (decoded['success'] == true) {
          final List<dynamic> data = decoded['data'] ?? [];
          if (kDebugMode) print('DEBUG_API: Parsed count -> ${data.length}');
          if (data.isNotEmpty) {
            if (kDebugMode) print('DEBUG_API: First video id -> ${data[0]['id']}');
            if (kDebugMode) print('DEBUG_API: First video title -> ${data[0]['title']}');
            if (kDebugMode) print('DEBUG_API: First video thumbnailUrl -> ${data[0]['thumbnailUrl']}');
            if (kDebugMode) print('DEBUG_API: First video videoUrl -> ${data[0]['videoUrl']}');
          }
          return VideoResult(
            videos: data.map((j) => Video.fromJson(j)).toList(),
            hasMore: decoded['hasMore'] == true,
          );
        } else {
          throw Exception(decoded['error'] ?? 'Failed to fetch videos');
        }
      } else {
        throw Exception('Server error: ${response.statusCode}');
      }
    } catch (e) {
      if (kDebugMode) print('DEBUG_API_ERROR: Network error -> $e');
      throw Exception('Network error: $e');
    }
  }

  Future<void> viewVideo(String id) async {
    final uri = Uri.parse("$baseUrl/videos/$id/");
    try {
      await http.get(uri).timeout(const Duration(seconds: 5));
    } catch (_) {
      // Background ping; don't disrupt the user if it fails.
    }
  }
}
