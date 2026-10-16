import 'package:flutter/material.dart';

/// affhan.com's own values (src/app/globals.css and the Tailwind slate scale it builds with), so the app and the
/// phone website read as one product.
abstract final class C {
  static const brand = Color(0xFF27A8C4);
  static const brandDark = Color(0xFF176579);
  static const brandDeep = Color(0xFF10505F);
  static const ink = Color(0xFF081F2A);
  static const receipt = Color(0xFF336888);

  static const s50 = Color(0xFFF8FAFC);
  static const s100 = Color(0xFFF1F5F9);
  static const s200 = Color(0xFFE2E8F0);
  static const s300 = Color(0xFFCBD5E1);
  static const s400 = Color(0xFF94A3B8);
  static const s500 = Color(0xFF64748B);
  static const s600 = Color(0xFF475569);
  static const s700 = Color(0xFF334155);
  static const s800 = Color(0xFF1E293B);
  static const s900 = Color(0xFF0F172A);

  /// My AFFHAN and Settings, measured from Alibaba's screens (the website's MyAffhanMenu).
  static const meInk = Color(0xFF333333);
  static const meText = Color(0xFF666666);
  static const meBand = Color(0xFFF2F3F7);
  static const meLine = Color(0xFFE0E0E0);
  static const tile = Color(0xFFF5F5F5);
}

const kFont = 'Plus Jakarta Sans';

/// My AFFHAN's type, as the website's (Roboto, the phone's own).
const kMeFont = 'Roboto';

ThemeData buildTheme() {
  final base = ThemeData(
    useMaterial3: true,
    fontFamily: kFont,
    colorScheme: ColorScheme.fromSeed(seedColor: C.brandDark, primary: C.brandDark, surface: Colors.white),
    scaffoldBackgroundColor: Colors.white,
    splashFactory: InkRipple.splashFactory,
  );
  return base.copyWith(
    textTheme: base.textTheme.apply(bodyColor: C.s900, displayColor: C.s900, fontFamily: kFont),
    appBarTheme: const AppBarTheme(
      backgroundColor: Colors.white,
      surfaceTintColor: Colors.white,
      foregroundColor: C.s900,
      elevation: 0,
      scrolledUnderElevation: 0,
      centerTitle: false,
      titleTextStyle: TextStyle(fontFamily: kFont, fontSize: 17, fontWeight: FontWeight.w700, color: C.s900),
    ),
    snackBarTheme: const SnackBarThemeData(behavior: SnackBarBehavior.floating),
    progressIndicatorTheme: const ProgressIndicatorThemeData(color: C.brandDark),
  );
}
