import 'dart:async';

import 'package:flutter/foundation.dart';

import '../models.dart';
import 'api.dart';
import 'session.dart';

/// What the signed-in account has looked at: the website's history route, the customer's own trail and nothing
/// more (no tracking). Shared by Home's tiles and My AFFHAN's "Inspired by your interests", so the two agree: the
/// products, latest first, and their categories, each once. Read when the account changes, and again once the
/// browsing pauses after a product is opened.
class Interests extends ChangeNotifier {
  Interests._() {
    Session.I.addListener(_onSession);
    _onSession();
  }
  static final Interests I = Interests._();

  /// Whose these are; null when nobody is signed in.
  String? owner;
  List<Product> viewed = const [];
  List<CategoryNode> categories = const [];
  bool loaded = false;

  /// The account in use is the one these were read for.
  bool get current => loaded && owner == Session.I.user?.id;

  Timer? _soon;
  bool _busy = false, _again = false;

  void _onSession() {
    if (Session.I.ready && !current) load();
  }

  /// A product was opened (ProductScreen records it): read again once the browsing pauses.
  void touched() {
    _soon?.cancel();
    _soon = Timer(const Duration(milliseconds: 900), load);
  }

  Future<void> load() async {
    if (_busy) {
      _again = true;
      return;
    }
    _busy = true;
    try {
      do {
        _again = false;
        await _read();
      } while (_again);
    } finally {
      _busy = false;
    }
  }

  Future<void> _read() async {
    final who = Session.I.user?.id;
    var seen = <Product>[];
    final cats = <CategoryNode>[];
    if (who != null) {
      try {
        final h = await Api.get('/web/account/history/') as Map<String, dynamic>;
        seen = ((h['history'] as List?) ?? const []).map((e) => Product.fromJson(e as Map<String, dynamic>)).toList();
        // The history names each product's category; the tree knows it by that name.
        final byName = <String, CategoryNode>{};
        for (final n in indexTree(await Catalogue.tree()).values) {
          byName.putIfAbsent(n.name.trim().toLowerCase(), () => n);
        }
        final ids = <String>{};
        for (final p in seen) {
          final n = byName[p.category?.trim().toLowerCase()];
          if (n != null && n.recursiveProductCount > 0 && ids.add(n.id)) cats.add(n);
          if (cats.length >= 8) break;
        }
      } catch (_) {
        // Keep what is shown for this account; the next read tries again.
        if (current) return;
      }
    }
    if (Session.I.user?.id != who) {
      _again = true;
      return;
    }
    owner = who;
    viewed = seen;
    categories = cats;
    loaded = true;
    notifyListeners();
  }
}
