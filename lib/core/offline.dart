import 'dart:async';

import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:flutter/material.dart';

import '../theme.dart';
import 'api.dart';
import 'push.dart';

/// The app without a connection, as a professional app behaves (the owner, 2026-12-05, over Alibaba's and Flipkart's
/// "No internet connection": "offline naa ipadi katanum", and "net pota udane loading"):
///   - nothing stale: no copy of an old page is ever shown for a new one;
///   - a screen that can't load says so, with Retry (widgets/no_internet.dart);
///   - what is already on screen when the connection drops stays, and a toast says it is gone;
///   - the moment Android says a network is back (connectivity_plus), a small read asks whether AFFHAN answers, and
///     once it does, every screen that couldn't load loads by itself ([back]); every 6 s besides, in case Android's
///     word comes before the internet does.
/// Api marks the state: a call that can't connect makes the app offline, any answer makes it online again.
abstract final class Offline {
  /// True from a call that could not connect until AFFHAN answers again.
  static final showing = ValueNotifier<bool>(false);

  /// Counts each return of the connection: a screen that couldn't load listens, and loads.
  static final back = ValueNotifier<int>(0);

  static StreamSubscription<List<ConnectivityResult>>? _watch;
  static Timer? _every;
  static bool _checking = false;

  /// From the app's start (main.dart), Android's word on the network: lost, the app says so at once, as Alibaba's
  /// does, before any screen has tried to load; back, it asks whether AFFHAN answers.
  static void start() {
    _watch ??= Connectivity().onConnectivityChanged.listen((now) {
      if (now.every((r) => r == ConnectivityResult.none)) {
        wentOffline();
      } else if (showing.value) {
        // A network is up: ask now, and again shortly, as its internet can take a moment to follow.
        checkNow();
        Future<void>.delayed(const Duration(milliseconds: 1500), checkNow);
        Future<void>.delayed(const Duration(seconds: 4), checkNow);
      }
    });
  }

  static void wentOffline() {
    if (showing.value) return;
    showing.value = true;
    _toast();
    _every ??= Timer.periodic(const Duration(seconds: 6), (_) => checkNow());
  }

  static void cameBack() {
    if (!showing.value) return;
    _every?.cancel();
    _every = null;
    showing.value = false;
    back.value++;
  }

  /// One small read: answered, the connection is back (Api calls cameBack).
  static Future<void> checkNow() async {
    if (_checking || !showing.value) return;
    _checking = true;
    try {
      await Api.get('/search/popular/');
    } catch (_) {
      // Still offline.
    } finally {
      _checking = false;
    }
  }

  /// "No internet connection", once as the connection goes, as Alibaba's app says it: a pill over the tabs.
  static void _toast() {
    final messenger = Push.messenger.currentState;
    if (messenger == null) return;
    messenger
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(
        behavior: SnackBarBehavior.floating,
        backgroundColor: Colors.transparent,
        elevation: 0,
        duration: const Duration(seconds: 3),
        content: Center(
          child: Container(
            padding: const EdgeInsets.fromLTRB(10, 9, 18, 9),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(999),
              boxShadow: const [BoxShadow(color: Color(0x26000000), blurRadius: 18, offset: Offset(0, 6))],
            ),
            child: Row(mainAxisSize: MainAxisSize.min, children: [
              Image.asset('assets/images/emblem.webp', width: 26, height: 20, fit: BoxFit.contain),
              const SizedBox(width: 10),
              const Text('No internet connection', style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600, color: C.s800)),
            ]),
          ),
        ),
      ));
  }
}
