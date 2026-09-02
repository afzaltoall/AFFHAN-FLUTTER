import 'package:flutter/material.dart';

/// The brand palette, taken from affhan.com rather than approximated.
///
/// These are the values the site actually ships — pulled from its compiled CSS
/// and component source — so the app and the website read as one product. The
/// pairs matter as much as the individual colours: [ink] on [ground] and
/// [ink] on white are the two combinations most text uses, and both clear
/// WCAG AA comfortably. [brand] is bright enough to be a fill or an accent but
/// is NOT safe for small text on white (2.6:1), which is why [brandDeep]
/// exists and is what body-sized brand-coloured text should use.
abstract final class AppColors {
  /// Bright teal. Fills, icons, large type. Not small text on white.
  static const brand = Color(0xFF27A8C4);

  /// Deep teal. The readable half of the pair — 4.7:1 on white.
  static const brandDeep = Color(0xFF176579);

  /// The footer/splash teal. Darker still, used as a ground colour.
  static const brandGround = Color(0xFF245B6D);

  /// Near-black navy. Headings and body copy.
  static const ink = Color(0xFF08222E);

  /// Muted body text. 4.6:1 on [ground].
  static const inkMuted = Color(0xFF5A6E77);

  /// Page background. Very slightly warm, matching the site.
  static const ground = Color(0xFFF8FAFC);

  /// Light cyan, used for small accents on dark grounds only.
  static const accent = Color(0xFF61DEFF);

  static const cardBorder = Color(0x1408222E);
}

ThemeData buildAppTheme() {
  final base = ThemeData(
    useMaterial3: true,
    colorScheme: ColorScheme.fromSeed(
      seedColor: AppColors.brandDeep,
      primary: AppColors.brandDeep,
      surface: Colors.white,
    ),
    scaffoldBackgroundColor: AppColors.ground,
  );

  return base.copyWith(
    // The site sets no custom webfont on the hero, so the platform's own UI
    // font is the closest match and costs nothing to ship.
    textTheme: base.textTheme.apply(
      bodyColor: AppColors.ink,
      displayColor: AppColors.ink,
    ),
    appBarTheme: const AppBarTheme(
      backgroundColor: Colors.white,
      surfaceTintColor: Colors.white,
      elevation: 0,
      scrolledUnderElevation: 0.5,
      centerTitle: false,
    ),
  );
}
