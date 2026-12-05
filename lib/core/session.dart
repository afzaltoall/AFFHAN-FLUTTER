import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:google_sign_in/google_sign_in.dart';

import '../models.dart';
import 'api.dart';
import 'offline.dart';
import 'push.dart';

/// Who is signed in. The token sits where the old app kept it ('auth_token'), so an update keeps people signed in.
class Session extends ChangeNotifier {
  Session._();
  static final Session I = Session._();

  final _store = const FlutterSecureStorage();
  final _google = GoogleSignIn(
    // The Web client ID, not the Android one: Google issues the idToken against this audience and the server
    // verifies it with the same value (GOOGLE_WEB_CLIENT_ID).
    serverClientId: '677184552842-89dji974psu8n8r043r4t0gcg8dett88.apps.googleusercontent.com',
    scopes: ['email'],
  );

  Profile? user;
  bool ready = false;
  bool get signedIn => user != null;

  /// Every account signed in on this phone, each with its own session, for Alibaba's "Switch account": the one
  /// in use first. Kept in the phone's secure store, as the token is.
  List<SavedAccount> accounts = [];

  Future<void> start() async {
    try {
      final raw = await _store.read(key: 'accounts');
      if (raw != null) accounts = (jsonDecode(raw) as List).map((e) => SavedAccount.fromJson(e as Map<String, dynamic>)).toList();
    } catch (_) {
      accounts = [];
    }
    Api.token = await _store.read(key: 'auth_token');
    if (Api.token != null) {
      try {
        await refresh();
      } on ApiException catch (e) {
        if (e.status == 401) await _forget();
      }
    }
    ready = true;
    notifyListeners();
    if (signedIn) Favourites.I.load();
  }

  Future<Profile?> refresh() async {
    final j = await Api.get('/mobile/auth/me/');
    user = Profile.fromJson((j as Map<String, dynamic>)['user'] as Map<String, dynamic>);
    await _remember();
    notifyListeners();
    return user;
  }

  /// The account in use, first in the list, with its name and picture as they now are.
  Future<void> _remember() async {
    final u = user, t = Api.token;
    if (u == null || t == null) return;
    accounts = [SavedAccount(u.id, u.name, u.email, u.profileImage, t), ...accounts.where((a) => a.id != u.id)];
    await _store.write(key: 'accounts', value: jsonEncode(accounts.map((a) => a.toJson()).toList()));
  }

  /// Use another account signed in on this phone. Its session may have ended; then it leaves the list.
  Future<void> switchTo(SavedAccount a) async {
    final before = Api.token;
    Api.token = a.token;
    try {
      await refresh();
      await _store.write(key: 'auth_token', value: a.token);
      Favourites.I.load();
    } on ApiException catch (e) {
      Api.token = before;
      if (e.status == 401) {
        accounts = accounts.where((x) => x.id != a.id).toList();
        await _store.write(key: 'accounts', value: jsonEncode(accounts.map((x) => x.toJson()).toList()));
        notifyListeners();
        throw ApiException(401, 'That account\'s sign-in has ended. Sign in to it again.');
      }
      rethrow;
    }
  }

  Future<void> _adopt(dynamic j) async {
    final map = j as Map<String, dynamic>;
    Api.token = map['token'] as String?;
    if (Api.token != null) await _store.write(key: 'auth_token', value: Api.token);
    user = Profile.fromJson(map['user'] as Map<String, dynamic>);
    notifyListeners();
    // The sign-in's own answer lacks the company and address; /me has them.
    try {
      await refresh();
    } catch (_) {}
    Favourites.I.load();
  }

  Future<void> signIn(String email, String password) async =>
      _adopt(await Api.post('/mobile/auth/login/', {'email': email.trim(), 'password': password}));

  /// Both halves of the name, so the profile does not ask for the full name again at once (the website keeps them
  /// apart since 2026-12-03); the joined name too, which a website from before that reads.
  Future<void> register(String first, String last, String email, String password) async => _adopt(await Api.post('/mobile/auth/register/', {
        'firstName': first.trim(),
        'lastName': last.trim(),
        'name': '${first.trim()} ${last.trim()}'.trim(),
        'email': email.trim(),
        'password': password,
      }));

  /// Null when the person closed Google's chooser.
  Future<bool> signInWithGoogle() async {
    try {
      // Google's chooser every time: the plugin otherwise goes straight back to the account it last used, so Add
      // account could only add that one again (the owner, 2026-10-16). It signs no one out of AFFHAN.
      await _google.signOut().catchError((_) => null);
      final account = await _google.signIn();
      if (account == null) return false;
      final idToken = (await account.authentication).idToken;
      if (idToken == null) throw ApiException(0, 'Google did not answer. Try again.');
      await _adopt(await Api.post('/mobile/auth/google/', {'idToken': idToken}));
      return true;
    } catch (e) {
      await _google.signOut().catchError((_) => null);
      if (e is ApiException) rethrow;
      throw ApiException(0, 'Google sign-in did not finish. Try again.');
    }
  }

  Future<void> signOut() async {
    final id = user?.id;
    // This phone off the account's notifications while its sign-in still works (core/push.dart).
    await Push.signingOut(lastAccount: accounts.every((a) => a.id == id));
    try {
      await Api.post('/mobile/auth/logout/');
    } catch (_) {}
    await _google.signOut().catchError((_) => null);
    accounts = accounts.where((a) => a.id != id).toList();
    await _store.write(key: 'accounts', value: jsonEncode(accounts.map((a) => a.toJson()).toList()));
    await _forget();
  }

  /// Deletes the account in use, for good, through the website's own deletion (POST /api/account/delete/; its
  /// lib/account-deletion.ts says what goes and what stays). Then it leaves this phone as a sign-out does: out of
  /// Switch account, its token gone. Any other account signed in on the phone stays.
  Future<void> deleteAccount() async {
    final id = user?.id;
    await Api.post('/account/delete/', {'confirm': 'DELETE'});
    // The deletion took this phone off the server's list with the account; the token goes back to Firebase too when no
    // other account is left on the phone.
    await Push.signingOut(lastAccount: accounts.every((a) => a.id == id), serverGone: true);
    await _google.signOut().catchError((_) => null);
    accounts = accounts.where((a) => a.id != id).toList();
    await _store.write(key: 'accounts', value: jsonEncode(accounts.map((a) => a.toJson()).toList()));
    await _forget();
  }

  Future<void> _forget() async {
    final token = Api.token;
    Api.token = null;
    user = null;
    await _store.delete(key: 'auth_token');
    Favourites.I.clear();
    // The account's requests, favourites and history kept for offline go with it (core/offline.dart).
    await Offline.forgetAccount(token);
    notifyListeners();
  }

  Future<void> savePhone(String e164) async {
    await Api.post('/mobile/account/phone/', {'phone': e164});
    await refresh();
  }

  /// The name, company and address (/api/mobile/account/profile/), any of them in one save.
  Future<void> saveProfile(Map<String, dynamic> changes) async {
    final j = await Api.patch('/mobile/account/profile/', changes) as Map<String, dynamic>;
    user = Profile.fromJson(j['user'] as Map<String, dynamic>);
    notifyListeners();
  }

  Future<void> setPassword(String newPassword, {String? current}) async {
    await Api.post('/web/auth/set-password/', {'newPassword': newPassword, 'currentPassword': ?current});
    await refresh();
  }

  // Password reset: the app's request (no Turnstile), then the website's own two steps.
  Future<String> requestReset(String email) async {
    final j = await Api.post('/mobile/auth/forgot-password/', {'email': email.trim()});
    return (j is Map && j['message'] is String) ? j['message'] as String : 'If that email is registered, we have sent a code to it.';
  }

  Future<String> verifyReset(String email, String code) async {
    final j = await Api.post('/web/auth/verify-reset-otp/', {'email': email.trim(), 'code': code.trim()}) as Map<String, dynamic>;
    return j['resetToken'] as String;
  }

  Future<void> resetPassword(String email, String resetToken, String password) async =>
      Api.post('/web/auth/reset-password/', {'email': email.trim(), 'resetToken': resetToken, 'newPassword': password});
}

/// An account signed in on this phone (Session.accounts).
class SavedAccount {
  const SavedAccount(this.id, this.name, this.email, this.image, this.token);
  final String id, name;
  final String? email, image;
  final String token;
  Map<String, dynamic> toJson() => {'id': id, 'name': name, 'email': email, 'image': image, 'token': token};
  factory SavedAccount.fromJson(Map<String, dynamic> j) => SavedAccount('${j['id']}', '${j['name']}', j['email'] as String?, j['image'] as String?, '${j['token']}');
}

/// The hearts on every product: the account's saved products (the website's own route, which takes the token).
class Favourites extends ChangeNotifier {
  Favourites._();
  static final Favourites I = Favourites._();
  final Set<int> ids = {};

  bool has(int id) => ids.contains(id);

  Future<void> load() async {
    try {
      final j = await Api.get('/web/account/favourites/', query: {'ids': '1'}) as Map<String, dynamic>;
      ids
        ..clear()
        ..addAll(((j['ids'] as List?) ?? const []).map((e) => e is int ? e : int.tryParse('$e') ?? -1));
      notifyListeners();
    } catch (_) {}
  }

  void clear() {
    ids.clear();
    notifyListeners();
  }

  /// Drawn at once, then from what the server holds.
  Future<void> toggle(int id) async {
    final was = has(id);
    was ? ids.remove(id) : ids.add(id);
    notifyListeners();
    try {
      final j = await Api.post('/web/account/favourites/', {'productId': id}) as Map<String, dynamic>;
      final saved = j['saved'] == true;
      saved ? ids.add(id) : ids.remove(id);
    } catch (e) {
      was ? ids.add(id) : ids.remove(id);
      notifyListeners();
      rethrow;
    }
    notifyListeners();
  }
}

/// The category tree, fetched once and shared by Home's tabs, the Categories screen and the search.
abstract final class Catalogue {
  static Future<List<CategoryNode>>? _tree;

  static Future<List<CategoryNode>> tree() => _tree ??= () async {
        final j = await Api.get('/categories/') as Map<String, dynamic>;
        final flat = ((j['data'] as List?) ?? const []).map((e) => CategoryNode.fromJson(e as Map<String, dynamic>)).toList();
        return buildCategoryTree(flat);
      }()
        ..catchError((Object _) {
          _tree = null;
          return <CategoryNode>[];
        });

  // A category's or a search's reads kept for a minute, as the website's edge keeps them: a page opened again, or read
  // ahead on a tap, is there at once. The home feed is a fresh draw every time and is never kept.
  static final _kept = <String, (DateTime, Future<List<Product>>)>{};

  /// What was kept while offline is the phone's copy: when the connection comes back (main.dart listens to
  /// Offline.back), every page reads afresh.
  static void forgetKept() => _kept.clear();

  /// [copyAs]: a feed's draw (no category, no words) is a different one at every read, and two screens draw from the
  /// same address; each keeps the first page of its own for offline under this name (core/offline.dart), and later
  /// pages are never kept. Without a name, a draw keeps nothing.
  static Future<List<Product>> products(
      {String? categoryId, String? query, int page = 1, int limit = 40, List<int> exclude = const [], String? copyAs}) {
    final q = <String, String>{'limit': '$limit', 'page': '$page'};
    if (categoryId != null) q['categoryId'] = categoryId;
    if (query != null && query.isNotEmpty) q['q'] = query;
    if (exclude.isNotEmpty) q['excludeIds'] = exclude.join(',');
    final keep = categoryId != null || q.containsKey('q');
    final key = Uri(queryParameters: q).query;
    final had = keep ? _kept[key] : null;
    if (had != null && DateTime.now().difference(had.$1) < const Duration(minutes: 1)) return had.$2;
    final draw = !keep;
    final read = Api.get('/products/', query: q, copyAs: draw ? copyAs : null, keep: !draw || (copyAs != null && exclude.isEmpty))
        .then((j) => ((((j as Map<String, dynamic>)['data']) as List?) ?? const []).map((e) => Product.fromJson(e as Map<String, dynamic>)).where((p) => p.imageUrl != null).toList());
    if (keep) {
      _kept[key] = (DateTime.now(), read);
      read.catchError((Object _) {
        _kept.remove(key);
        return const <Product>[];
      });
      if (_kept.length > 120) _kept.remove(_kept.keys.first);
    }
    return read;
  }

  static Future<Product> product(int id) async {
    final j = await Api.get('/products/$id/') as Map<String, dynamic>;
    return Product.fromJson(j['data'] as Map<String, dynamic>);
  }

  static List<Hint>? _hints;
  static Future<List<Hint>> hints() async {
    if (_hints != null) return _hints!;
    try {
      final j = await Api.get('/search/popular/') as Map<String, dynamic>;
      _hints = ((j['popular'] as List?) ?? const []).map((e) => Hint.fromJson(e as Map<String, dynamic>)).toList();
    } catch (_) {
      return const [];
    }
    return _hints!;
  }
}
