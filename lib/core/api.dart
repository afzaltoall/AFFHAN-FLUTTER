import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:http/http.dart' as http;
import 'package:http_parser/http_parser.dart';

/// affhan.com's API. A compile-time value: build with --dart-define=API_BASE_URL=https://affhan.com/api (a LAN
/// address baked in here has shipped before and broken the app the moment the network changed).
const kApiBase = String.fromEnvironment('API_BASE_URL', defaultValue: 'https://affhan.com/api');

/// The website, for the pages the app opens as they are (Top Ranking, AFFHAN Shipping, the policies).
final kSite = kApiBase.replaceFirst(RegExp(r'/api/?$'), '');

class ApiException implements Exception {
  ApiException(this.status, this.message, [this.body]);
  final int status;
  final String message;
  final Map<String, dynamic>? body;
  @override
  String toString() => message;
}

/// The app's calls. Every path ends with its slash: the site answers a bare address with a 308 first.
abstract final class Api {
  /// The signed-in session's token (core/session.dart), sent as a Bearer token; the website's account routes
  /// accept it as they accept their own cookie.
  static String? token;

  /// One client for the app's life, so its connections stay open from one call to the next. A new one per call (the
  /// top-level http.get) paid the connection and its TLS handshake every time: on the phone's network the larger
  /// part of a page's wait.
  static final _client = http.Client();

  static Map<String, String> _headers({bool json = false}) => {
        'Accept': 'application/json',
        if (json) 'Content-Type': 'application/json',
        if (token != null) 'Authorization': 'Bearer $token',
      };

  static Uri uri(String path, [Map<String, String>? query]) =>
      Uri.parse('$kApiBase$path').replace(queryParameters: (query == null || query.isEmpty) ? null : query);

  static Future<dynamic> get(String path, {Map<String, String>? query, Duration timeout = const Duration(seconds: 15)}) =>
      _send(() => _client.get(uri(path, query), headers: _headers()).timeout(timeout));

  static Future<dynamic> post(String path, [Object? body]) =>
      _send(() => _client.post(uri(path), headers: _headers(json: true), body: jsonEncode(body ?? {})).timeout(const Duration(seconds: 20)));

  static Future<dynamic> patch(String path, Object body) =>
      _send(() => _client.patch(uri(path), headers: _headers(json: true), body: jsonEncode(body)).timeout(const Duration(seconds: 20)));

  /// With a body when the route reads one (/api/mobile/push/ names the phone's token).
  static Future<dynamic> delete(String path, [Object? body]) => _send(() => _client
      .delete(uri(path), headers: _headers(json: body != null), body: body == null ? null : jsonEncode(body))
      .timeout(const Duration(seconds: 20)));

  /// A photo for the photo search, as the website sends it: multipart, the field named image.
  static Future<dynamic> upload(String path, List<int> bytes, {String filename = 'photo.jpg'}) => _send(() async {
        final req = http.MultipartRequest('POST', uri(path))
          ..headers.addAll(_headers())
          ..files.add(http.MultipartFile.fromBytes('image', bytes, filename: filename, contentType: _jpeg));
        final streamed = await _client.send(req).timeout(const Duration(seconds: 45));
        return http.Response.fromStream(streamed);
      });

  static Future<dynamic> _send(Future<http.Response> Function() call) async {
    http.Response res;
    try {
      res = await call();
    } on TimeoutException {
      throw ApiException(0, 'AFFHAN is taking too long to answer. Check your connection and try again.');
    } on SocketException {
      throw ApiException(0, 'Could not reach AFFHAN. Check your connection and try again.');
    } on http.ClientException {
      throw ApiException(0, 'Could not reach AFFHAN. Check your connection and try again.');
    }
    dynamic body;
    try {
      body = res.body.isEmpty ? null : jsonDecode(res.body);
    } catch (_) {
      body = null;
    }
    if (res.statusCode >= 200 && res.statusCode < 300) return body;
    final map = body is Map<String, dynamic> ? body : null;
    final said = map?['error'];
    throw ApiException(res.statusCode, said is String && said.isNotEmpty ? said : _fallback(res.statusCode), map);
  }

  static String _fallback(int status) => switch (status) {
        401 => 'Sign in to continue.',
        404 => 'This needs the newest AFFHAN update on the website. Try again later.',
        429 => 'Too many tries just now. Please wait a little and try again.',
        _ => 'Something went wrong. Please try again.',
      };
}

/// Labelled JPEG: the photo search answers 415 to anything unlabelled.
final _jpeg = MediaType('image', 'jpeg');

/// The website's getCdnUrl (src/lib/cdn.ts): our own S3 pictures through the image handler at the asked width, as
/// WebP; CJ's resized by their own parameter. The same strings, so the app shares CloudFront's cache with the site.
String? cdnUrl(String? url, [int? width]) {
  if (url == null || url.isEmpty) return null;
  var u = url.replaceFirst(RegExp(r'^http://', caseSensitive: false), 'https://');
  const s3 = 'affan-product-images.s3.ap-south-1.amazonaws.com';
  if (u.contains(s3)) {
    if (width != null) {
      final key = u.split('$s3/')[1];
      final params = {
        'bucket': 'affan-product-images',
        'key': key,
        'edits': {
          'resize': {'width': width, 'fit': 'cover', 'withoutEnlargement': true},
          'toFormat': 'webp',
        },
      };
      final b64 = base64Encode(utf8.encode(jsonEncode(params))).replaceAll('+', '-').replaceAll('/', '_');
      return 'https://daje3fmp2npne.cloudfront.net/$b64';
    }
    return u.replaceFirst('https://$s3', 'https://d294cbym1d7nev.cloudfront.net');
  }
  // 1688's pictures (alicdn), in EPROLO's descriptions: its own resized copies, a tenth of the weight (310 px is
  // 23 KB where the original is 310 KB).
  if (width != null && u.contains('alicdn.com')) {
    final clean = u.split('?').first;
    final ext = RegExp(r'\.(jpe?g|png)$', caseSensitive: false).firstMatch(clean);
    if (ext != null && !RegExp(r'\.\d+x\d+\.(jpe?g|png)$', caseSensitive: false).hasMatch(clean)) {
      final size = width <= 310 ? 310 : (width <= 640 ? 640 : (width <= 800 ? 800 : 960));
      return '${clean.substring(0, ext.start)}.${size}x$size${ext[0]}';
    }
  }
  if (width != null && (u.contains('cjdropshipping.com') || u.contains('aliyuncs.com')) && !u.contains('x-oss-process')) {
    u = '$u${u.contains('?') ? '&' : '?'}x-oss-process=image/resize,w_$width';
  }
  return u;
}

/// The website's own candidate widths (ProductCard), so the same resized copies are reused.
int cdnWidth(double logical, double dpr) {
  final want = logical * dpr;
  for (final w in const [200, 260, 340, 400]) {
    if (w >= want) return w;
  }
  return 400;
}
