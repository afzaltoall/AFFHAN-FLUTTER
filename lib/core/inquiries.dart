import 'dart:async';

import 'package:flutter/widgets.dart';

import '../models.dart';
import 'api.dart';
import 'offline.dart';
import 'session.dart';

/// The account's quote requests, one list for the whole app: My Inquiries, an inquiry's details and My AFFHAN's
/// counts all read it (/api/account/inquiries/: the website's and the app's together, as the office moves them).
///
/// Live (the owner, 2026-11-17: "when we click Checked in admin, it has to change for the user ... on web or mobile
/// it has to update"): a request sent from the app is in it the moment it goes, and it is read again then, whenever
/// the app comes back to the front, and every 30 s while a screen that shows it is open (watch). Each read is
/// numbered and only the latest one's answer is kept, so an older read still out never puts back a list from before.
class InquiryBook extends ChangeNotifier with WidgetsBindingObserver {
  InquiryBook._() {
    WidgetsBinding.instance.addObserver(this);
    Session.I.addListener(_account);
    // The connection back (core/offline.dart): a list that could not be read, or one on screen, is read at once.
    Offline.back.addListener(() {
      if (error != null || _watching > 0) load();
    });
    _account();
  }

  static final I = InquiryBook._();

  /// Every request the account has sent, newest first; null until read, and with nobody signed in.
  List<InquiryRow>? rows;

  /// Why the last read failed (shown only while there is nothing to show).
  String? error;

  String? _for;
  int _reads = 0, _watching = 0;
  Timer? _every;
  bool _front = true;

  static const _period = Duration(seconds: 30);

  /// One of them, as it is now (null when it is not in the list).
  InquiryRow? byId(String id) {
    for (final r in rows ?? const <InquiryRow>[]) {
      if (r.id == id) return r;
    }
    return null;
  }

  /// A request as a notification names it: the website's Inquiry id, which the list keeps as `WEBSITE-` and the id
  /// (InquiryRow.fromJson) because it holds the old app table's rows too (core/push.dart).
  InquiryRow? byRequestId(String id) => byId('WEBSITE-$id');

  /// The account changed (signed in, out, switched): its own list, read afresh.
  void _account() {
    final id = Session.I.user?.id;
    if (id == _for) return;
    _for = id;
    rows = null;
    error = null;
    notifyListeners();
    if (id != null) load();
  }

  /// Reads the list again. Quietly: what is shown stays until the answer, and a failed read keeps it.
  Future<void> load() async {
    if (!Session.I.signedIn) return;
    final read = ++_reads;
    final account = Session.I.user?.id;
    try {
      final j = await Api.get('/account/inquiries/') as Map<String, dynamic>;
      final list = ((j['inquiries'] as List?) ?? const []).map((e) => InquiryRow.fromJson(e as Map<String, dynamic>)).toList();
      if (read != _reads || account != Session.I.user?.id) return;
      rows = list;
      error = null;
      notifyListeners();
    } on ApiException catch (e) {
      if (read != _reads || account != Session.I.user?.id) return;
      error = e.message;
      notifyListeners();
    } catch (_) {
      // An answer it could not read: what is shown stays true.
    }
  }

  /// A request just sent from the app, in the list's own shape: on top at once, then the list read again.
  void sent(InquiryRow row) {
    if (!Session.I.signedIn) return;
    rows = [row, ...?rows?.where((r) => r.id != row.id)];
    error = null;
    notifyListeners();
    load();
  }

  /// A screen showing the list opened: read now, and every 30 s while any such screen is open and the app in front.
  void watch() {
    _watching++;
    _tick();
    load();
  }

  /// That screen closed, or went out of view.
  void unwatch() {
    if (_watching > 0) _watching--;
    _tick();
  }

  void _tick() {
    if (_watching > 0 && _front) {
      _every ??= Timer.periodic(_period, (_) => load());
    } else {
      _every?.cancel();
      _every = null;
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    final front = state == AppLifecycleState.resumed;
    if (front == _front) return;
    _front = front;
    _tick();
    // Back in front with a list on screen: read at once, since the office may have moved it meanwhile.
    if (front && _watching > 0) load();
  }
}
