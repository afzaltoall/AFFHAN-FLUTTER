import 'dart:async';
import 'dart:io' show Platform;

import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../screens/inquiry.dart';
import '../screens/shell.dart';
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
/// question is asked when it means something to the customer: on the receipt of a request (PushOffer), and in Settings.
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
  static const _askedKey = 'push_asked', _signedUpKey = 'push_signed_up';

  /// Whether Firebase started, so notifications can work at all.
  static bool available = false;

  static final state = ValueNotifier<PushState>(PushState.unknown);

  /// The account this phone was signed up for in this run, so a start, a sign-in and a resume sign it up once.
  static String? _signedUpFor;
  static Future<void>? _syncing;

  static Future<void> start() async {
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
  /// or a request no longer in the list: My Inquiries.
  static Future<void> _open(RemoteMessage m) async {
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
