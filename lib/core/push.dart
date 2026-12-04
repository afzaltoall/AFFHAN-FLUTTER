import 'dart:async';
import 'dart:io' show Platform;

import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../screens/inquiry.dart';
import '../screens/product.dart';
import '../screens/shell.dart';
import '../theme.dart';
import '../widgets/ui.dart';
import 'api.dart';
import 'inquiries.dart';
import 'session.dart';

/// What the phone allows: notifications on, off (said no, or turned off in the phone's settings), or not asked yet
/// (Android 13 and later ask the person once). Unknown until read, and where notifications are not available.
enum PushState { unknown, on, off, notAsked }

/// The app's notifications (the owner, 2026-12-04: "we do the notifications"): when the team checks, confirms or
/// closes one of the customer's requests, or writes to them about it, the website tells this phone through Google's
/// Firebase Cloud Messaging (the website's lib/inquiry-news.ts), in the words My Inquiries shows, and a tap opens the
/// request.
///
/// A phone signs up only while someone is signed in and notifications are allowed, never at install (the manifest
/// turns Firebase's own start off): POST /api/mobile/push/ at each start, sign-in and switch of account, for the account
/// in use, which the server ties to its sign-in; DELETE when they are found turned off, and before signing out. The
/// question: once when the app first opens (the owner, 2026-12-04: "open aga modhu kooda katura maari"), as the app's
/// own sheet first, so a "Not now" never spends Android's one-time question; then on the receipt of a request
/// (PushOffer) and in Settings.
///
/// Product suggestions (the website's lib/server/product-news.ts) come on their own channel, "Products for you", which
/// Settings → Product suggestions turns off alone; a tap opens the product.
///
/// Android only for now: an iPhone build needs Apple's notification key in Firebase first. Built without Firebase's
/// settings (android/app/google-services.json), the app runs as before, without notifications.
///
/// The phone's address is FCM's registration token (getToken, deleteToken, onTokenRefresh), which the website sends to
/// as FCM's HTTP v1 API documents it (`message.token`, lib/server/fcm.ts). firebase_messaging 17 marks those calls
/// deprecated in favour of its new installation-ID registration (register, onRegistered); moving to that is a change to
/// both sides at once, so they are kept here on purpose and marked where used.
abstract final class Push {
  /// The app's navigator and messenger, for a tap that opens a request and the banner while the app is open.
  static final navigator = GlobalKey<NavigatorState>();
  static final messenger = GlobalKey<ScaffoldMessengerState>();

  static const _app = MethodChannel('affhan/app');
  static const _askedKey = 'push_asked', _signedUpKey = 'push_signed_up', _introKey = 'push_intro_shown';

  /// Whether Firebase started, so notifications can work at all.
  static bool available = false;

  static final state = ValueNotifier<PushState>(PushState.unknown);

  /// Whether product suggestions can show: notifications on, and the "Products for you" channel not turned off.
  static final productsOn = ValueNotifier<bool?>(null);

  /// Done when start has run (Firebase up or not), for the question when the app opens.
  static final _started = Completer<void>();

  /// The account this phone was signed up for in this run, so a start, a sign-in and a resume sign it up once.
  static String? _signedUpFor;
  static Future<void>? _syncing;

  static Future<void> start() async {
    try {
      if (!Platform.isAndroid) return;
      try {
        await Firebase.initializeApp();
      } catch (_) {
        return;
      }
      available = true;
      FirebaseMessaging.onMessage.listen(_inFront);
      FirebaseMessaging.onMessageOpenedApp.listen(_open);
      // ignore: deprecated_member_use, see the note on Push.
      FirebaseMessaging.instance.onTokenRefresh.listen((_) {
        _signedUpFor = null;
        sync();
      });
      Session.I.addListener(_accountChanged);
      WidgetsBinding.instance.addObserver(_Front());
      final tapped = await FirebaseMessaging.instance.getInitialMessage();
      if (tapped != null) unawaited(_open(tapped));
      await sync();
    } finally {
      if (!_started.isCompleted) _started.complete();
    }
  }

  static void _accountChanged() {
    if (Session.I.ready && Session.I.user?.id != _signedUpFor) sync();
  }

  /// Reads what the phone allows, then signs it up for the account in use, or off. One at a time.
  static Future<void> sync() => _syncing ??= _sync().whenComplete(() => _syncing = null);

  static Future<void> _sync() async {
    if (!available) return;
    try {
      final settings = await FirebaseMessaging.instance.getNotificationSettings();
      final allowed = settings.authorizationStatus == AuthorizationStatus.authorized || settings.authorizationStatus == AuthorizationStatus.provisional;
      final prefs = await SharedPreferences.getInstance();
      state.value = allowed ? PushState.on : ((prefs.getBool(_askedKey) ?? false) ? PushState.off : PushState.notAsked);
      productsOn.value = allowed && await _channelOn('products');
      final user = Session.I.user;
      if (!allowed) {
        // Turned off since this phone signed up: off the server's list too, and the token given back to Firebase.
        if ((prefs.getBool(_signedUpKey) ?? false) && user != null) await _signOff(prefs);
        _signedUpFor = null;
        return;
      }
      if (user == null || user.id == _signedUpFor) return;
      // ignore: deprecated_member_use, see the note on Push.
      final token = await FirebaseMessaging.instance.getToken();
      if (token == null) return;
      await Api.post('/mobile/push/', {'token': token, 'platform': 'ANDROID'});
      await prefs.setBool(_signedUpKey, true);
      if (Session.I.user?.id == user.id) _signedUpFor = user.id;
    } catch (_) {
      // Offline, or the website not answering: the next start or resume tries again.
    }
  }

  static Future<void> _signOff(SharedPreferences prefs) async {
    // ignore: deprecated_member_use, see the note on Push.
    final token = await FirebaseMessaging.instance.getToken();
    if (token != null) await Api.delete('/mobile/push/', {'token': token});
    // ignore: deprecated_member_use, see the note on Push.
    await FirebaseMessaging.instance.deleteToken();
    await prefs.setBool(_signedUpKey, false);
  }

  /// Before signing out of the account in use (core/session.dart): this phone off its notifications, while its sign-in
  /// still works. The sign-in's end removes the phone on the server anyway; this covers a sign-out the server never
  /// heard, offline. With no other account left on the phone, the token goes back to Firebase as well. `serverGone`:
  /// the account was deleted, and the phone with it.
  static Future<void> signingOut({required bool lastAccount, bool serverGone = false}) async {
    if (!available) return;
    _signedUpFor = null;
    try {
      final prefs = await SharedPreferences.getInstance();
      if (!(prefs.getBool(_signedUpKey) ?? false)) return;
      // ignore: deprecated_member_use, see the note on Push.
      final token = await FirebaseMessaging.instance.getToken();
      if (token != null && !serverGone) await Api.delete('/mobile/push/', {'token': token}).timeout(const Duration(seconds: 5));
      if (lastAccount) {
        // ignore: deprecated_member_use, see the note on Push.
        await FirebaseMessaging.instance.deleteToken();
        await prefs.setBool(_signedUpKey, false);
      }
    } catch (_) {}
  }

  /// Turn notifications on: Android's own question the first time, or the phone's settings for AFFHAN when the person
  /// said no before (Android asks only once). Then the phone is signed up.
  static Future<void> turnOn() async {
    if (!available) return;
    if (state.value == PushState.off) {
      await openSettings();
      return;
    }
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_askedKey, true);
    await FirebaseMessaging.instance.requestPermission();
    await sync();
  }

  /// The phone's notification settings for AFFHAN, to turn them on or off there. Read again on coming back.
  static Future<void> openSettings() async {
    try {
      await _app.invokeMethod('notificationSettings');
    } catch (_) {}
  }

  /// The "Products for you" channel's own settings, to turn product suggestions off or on alone. Read again on coming
  /// back. With notifications off altogether, the question (or AFFHAN's settings) first.
  static Future<void> openProductSettings() async {
    if (state.value != PushState.on) return turnOn();
    try {
      await _app.invokeMethod('channelSettings', {'channel': 'products'});
    } catch (_) {}
  }

  static Future<bool> _channelOn(String channel) async {
    try {
      return await _app.invokeMethod<bool>('channelEnabled', {'channel': channel}) ?? true;
    } catch (_) {
      return true;
    }
  }

  /// Once, when the app first opens (the owner, 2026-12-04): the app's own sheet, then Android's question on Allow.
  /// Only where Android asks (13 and later) and it has not been asked yet; Not now leaves Android's question unspent,
  /// for the request receipt and Settings.
  static Future<void> introOnce() async {
    await _started.future.timeout(const Duration(seconds: 15), onTimeout: () {});
    if (!available || state.value != PushState.notAsked) return;
    final prefs = await SharedPreferences.getInstance();
    if ((prefs.getBool(_introKey) ?? false) || navigator.currentContext == null) return;
    await prefs.setBool(_introKey, true);
    final context = navigator.currentContext;
    if (context == null || !context.mounted) return;
    final allow = await showModalBottomSheet<bool>(
      context: context,
      backgroundColor: Colors.white,
      showDragHandle: false,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(24))),
      builder: (context) => const _Intro(),
    );
    if (allow == true) await turnOn();
  }

  /// A notification while the app is open: Android shows nothing by itself then, so the list is read again and the
  /// news shown along the bottom, with View.
  static void _inFront(RemoteMessage m) {
    if (m.data['kind'] != 'inquiry') return;
    unawaited(InquiryBook.I.load());
    final words = m.notification?.body ?? '';
    final title = m.notification?.title ?? '';
    messenger.currentState
      ?..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          behavior: SnackBarBehavior.floating,
          duration: const Duration(seconds: 6),
          content: Text(title.isEmpty ? words : '$title\n$words', maxLines: 3, overflow: TextOverflow.ellipsis),
          action: SnackBarAction(label: 'View', onPressed: () => _open(m)),
        ),
      );
  }

  /// A tapped notification: the request it is about, over My Inquiries. Another account's (switched since it came),
  /// or a request no longer in the list: My Inquiries. A product suggestion: that product's page.
  static Future<void> _open(RemoteMessage m) async {
    if (m.data['kind'] == 'product') return _openProduct(int.tryParse('${m.data['productId']}'));
    final id = m.data['inquiryId'];
    if (m.data['kind'] != 'inquiry' || id is! String || id.isEmpty) return;
    await _sessionReady();
    await WidgetsBinding.instance.endOfFrame;
    final nav = navigator.currentState;
    if (nav == null) return;
    nav.popUntil((r) => r.isFirst);
    Shell.go(2);
    if (Session.I.user?.id != m.data['userId']) return;
    var row = InquiryBook.I.byRequestId(id);
    if (row == null) {
      await InquiryBook.I.load();
      row = InquiryBook.I.byRequestId(id);
    }
    final found = row;
    if (found != null && navigator.currentState != null) {
      unawaited(navigator.currentState!.push(MaterialPageRoute(builder: (_) => InquiryScreen(row: found))));
    }
  }

  static Future<void> _openProduct(int? productId) async {
    if (productId == null) return;
    await _sessionReady();
    await WidgetsBinding.instance.endOfFrame;
    try {
      final product = await Catalogue.product(productId);
      final nav = navigator.currentState;
      if (nav != null) unawaited(nav.push(MaterialPageRoute(builder: (_) => ProductScreen(product: product))));
    } catch (_) {
      // No longer in the catalogue, or offline: the app stays where it opened.
    }
  }

  static Future<void> _sessionReady() async {
    if (Session.I.ready) return;
    final ready = Completer<void>();
    void check() {
      if (Session.I.ready && !ready.isCompleted) ready.complete();
    }

    Session.I.addListener(check);
    await ready.future.timeout(const Duration(seconds: 20), onTimeout: () {});
    Session.I.removeListener(check);
  }
}

/// Back in front (from the phone's settings, perhaps): what the phone allows may have changed.
class _Front with WidgetsBindingObserver {
  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) Push.sync();
  }
}

/// The sheet when the app first opens (Push.introOnce): what notifications bring, then Allow or Not now.
class _Intro extends StatelessWidget {
  const _Intro();

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      top: false,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(24, 0, 24, 16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const SheetHandle(),
            const SizedBox(height: 12),
            Container(
              width: 56,
              height: 56,
              decoration: const BoxDecoration(color: Color(0x1F27A8C4), shape: BoxShape.circle),
              child: const Icon(Icons.notifications_active_outlined, color: C.brandDark, size: 30),
            ),
            const SizedBox(height: 16),
            const Text('Turn on notifications', style: TextStyle(fontSize: 21, fontWeight: FontWeight.w700, color: C.s900, letterSpacing: -0.2)),
            const SizedBox(height: 8),
            const Text(
              'Hear when our team checks, confirms or closes your requests, and see products picked for you now and then.',
              style: TextStyle(fontSize: 15, height: 1.45, color: C.s600),
            ),
            const SizedBox(height: 22),
            SizedBox(width: double.infinity, child: PrimaryButton(label: 'Allow notifications', onPressed: () => Navigator.pop(context, true))),
            const SizedBox(height: 6),
            SizedBox(
              width: double.infinity,
              height: 48,
              child: TextButton(
                onPressed: () => Navigator.pop(context, false),
                style: TextButton.styleFrom(foregroundColor: C.s600, textStyle: const TextStyle(fontFamily: kFont, fontSize: 15, fontWeight: FontWeight.w600)),
                child: const Text('Not now'),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
