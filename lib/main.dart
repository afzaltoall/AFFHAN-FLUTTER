import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'core/offline.dart';
import 'core/push.dart';
import 'core/session.dart';
import 'screens/shell.dart';
import 'theme.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  // Plus Jakarta Sans, the website's typeface, ships under the SIL Open Font License, listed with the others.
  LicenseRegistry.addLicense(() async* {
    yield LicenseEntryWithLineBreaks(['Plus Jakarta Sans'], await rootBundle.loadString('assets/fonts/OFL.txt'));
  });
  SystemChrome.setSystemUIOverlayStyle(const SystemUiOverlayStyle(statusBarColor: Colors.white, statusBarIconBrightness: Brightness.dark, systemNavigationBarColor: Colors.white, systemNavigationBarIconBrightness: Brightness.dark));
  // The network, from the start: "No internet connection" the moment it goes, loading the moment it is back.
  Offline.start();
  Session.I.start();
  runApp(const AffhanApp());
  // Notifications (core/push.dart): after the first frame is on its way, so they never hold the app's start. The
  // question about them, once, a moment after the first screen is up.
  Push.start();
  WidgetsBinding.instance.addPostFrameCallback((_) => Future.delayed(const Duration(milliseconds: 1500), Push.introOnce));
}

class AffhanApp extends StatelessWidget {
  const AffhanApp({super.key});
  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'AFFHAN',
      navigatorKey: Push.navigator,
      scaffoldMessengerKey: Push.messenger,
      debugShowCheckedModeBanner: false,
      theme: buildTheme(),
      home: const Shell(),
    );
  }
}
