import 'package:flutter/material.dart';

import 'screens/main_navigation_screen.dart';
import 'theme.dart';

void main() => runApp(const AffhanApp());

class AffhanApp extends StatelessWidget {
  const AffhanApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'AFFHAN',
      // The DEBUG ribbon obscures the top-right corner, which is where the
      // menu control sits. Off, so the layout can be judged as shipped.
      debugShowCheckedModeBanner: false,
      theme: buildAppTheme(),
      home: const MainNavigationScreen(),
    );
  }
}
