import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:path_provider/path_provider.dart';

import 'api.dart';

/// What the app last loaded, kept on the phone, so that without a connection it still shows the products, the
/// categories and the customer's own requests, as Amazon's and Flipkart's apps do (the owner, 2026-12-05: "net off
/// but katudhu"), with a note that it is offline (OfflineNote in widgets/offline_note.dart). Api.get keeps a copy of
/// every read listed here once it is answered, and hands it back when the phone can't reach AFFHAN.
///
/// The catalogue's reads are kept for everyone on the phone; an account's own (its requests, favourites, history and
/// shipments) in a folder of that sign-in's own, deleted when it signs out, its session ends or the account is deleted
/// (Session._forget). Never the session itself, the search box's suggestions or a cargo number. At most [_keep] copies
/// a folder, the oldest going first; they live in the app's cache folder, which Android may clear when space runs low.
abstract final class Offline {
  /// True while the app shows what it saw last, or has nothing to show, for want of a connection.
  static final showing = ValueNotifier<bool>(false);

  /// Counts each return of the connection, so that a screen showing a copy, or nothing, loads afresh.
  static final back = ValueNotifier<int>(0);

  static const _public = ['/products/', '/categories/', '/search/popular/', '/rankings/', '/mobile/legal/'];
  static const _account = ['/account/inquiries/', '/web/account/history/', '/web/account/favourites/', '/account/shipments/'];
  static const _keep = 300;

  static Future<Directory>? _root;
  static Future<Directory> _dir() => _root ??= getApplicationCacheDirectory().then((d) => Directory('${d.path}/offline'));
  static int _writes = 0;
  static Timer? _retry;

  /// The no-connection state: the note shows, and every few seconds a small read asks whether AFFHAN answers again.
  static void wentOffline() {
    if (!showing.value) showing.value = true;
    _retry ??= Timer.periodic(const Duration(seconds: 8), (_) => checkNow());
  }

  /// AFFHAN answered: the note goes, and the screens that showed a copy load afresh.
  static void cameBack() {
    _retry?.cancel();
    _retry = null;
    if (!showing.value) return;
    showing.value = false;
    back.value++;
  }

  /// One small read: answered, the connection is back (Api.get calls cameBack).
  static Future<void> checkNow() async {
    try {
      await Api.get('/search/popular/');
    } catch (_) {}
  }

  /// Where a read's copy lives: null for a read that is never kept, or an account's read with nobody signed in. Named
  /// after the request, or after [copyAs] where a screen names its own (Catalogue.products: a feed's draw).
  static Future<File?> _file(String path, Uri uri, String? token, String? copyAs) async {
    final public = _public.any(path.startsWith);
    if (!public && (token == null || !_account.any(path.startsWith))) return null;
    final root = await _dir();
    final folder = public ? 'public' : 'a${_hash(token!)}';
    return File('${root.path}/$folder/${_hash(copyAs != null ? 'copy:$copyAs' : uri.toString())}.json');
  }

  /// Keep what a read answered, as it came.
  static Future<void> save(String path, Uri uri, String? token, String body, [String? copyAs]) async {
    if (body.isEmpty) return;
    try {
      final file = await _file(path, uri, token, copyAs);
      if (file == null) return;
      await file.parent.create(recursive: true);
      await file.writeAsString(body);
      if (++_writes % 40 == 0) unawaited(_prune(file.parent));
    } catch (_) {
      // A copy that could not be kept only means the read has none offline.
    }
  }

  /// What the read answered last time, or null where there is none.
  static Future<dynamic> read(String path, Uri uri, String? token, [String? copyAs]) async {
    try {
      final file = await _file(path, uri, token, copyAs);
      if (file == null || !await file.exists()) return null;
      return jsonDecode(await file.readAsString());
    } catch (_) {
      return null;
    }
  }

  /// A sign-in leaving the phone takes its copies with it.
  static Future<void> forgetAccount(String? token) async {
    if (token == null) return;
    try {
      final root = await _dir();
      final folder = Directory('${root.path}/a${_hash(token)}');
      if (await folder.exists()) await folder.delete(recursive: true);
    } catch (_) {}
  }

  static Future<void> _prune(Directory folder) async {
    try {
      final files = await folder.list().where((e) => e is File).cast<File>().toList();
      if (files.length <= _keep) return;
      final dated = [for (final f in files) (f, (await f.stat()).modified)]..sort((a, b) => a.$2.compareTo(b.$2));
      for (final (file, _) in dated.take(files.length - _keep)) {
        await file.delete().catchError((Object _) => file);
      }
    } catch (_) {}
  }

  /// A file name from a request (or a sign-in): two 32-bit FNV-1a hashes, so nothing of the address or the token is in it.
  static String _hash(String text) {
    var a = 0x811c9dc5, b = 0x050c5d1f;
    for (final c in utf8.encode(text)) {
      a = ((a ^ c) * 0x01000193) & 0xffffffff;
      b = ((b ^ c) * 0x01000193) & 0xffffffff;
    }
    return '${a.toRadixString(16).padLeft(8, '0')}${b.toRadixString(16).padLeft(8, '0')}';
  }
}
