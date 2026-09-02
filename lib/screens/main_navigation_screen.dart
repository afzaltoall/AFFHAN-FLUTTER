import 'package:flutter/material.dart';

import '../theme.dart';
import 'home_screen.dart';
import 'catalog_screen.dart';
import 'play_screen.dart';
import 'categories_screen.dart';
import 'account_screen.dart';
import 'tab_back_handler.dart';

class MainNavigationScreen extends StatefulWidget {
  const MainNavigationScreen({super.key});

  @override
  State<MainNavigationScreen> createState() => _MainNavigationScreenState();
}

class _MainNavigationScreenState extends State<MainNavigationScreen> {
  int _currentIndex = 0;

  static const _playTab = 1;
  static const _categoriesTab = 2;
  static const _accountTab = 3;

  void _openTab(int index) => setState(() => _currentIndex = index);

  /// Navigation structure: Home | Play | Categories | Account
  List<Widget> get _pages => [
        HomeScreen(onOpenCatalog: () {
          // Push catalog to the stack instead of switching tab
          Navigator.push(context, MaterialPageRoute(builder: (_) => const CatalogScreen()));
        }),
        const PlayScreen(),
        const CategoriesScreen(),
        const AccountScreen(),
      ];

  @override
  Widget build(BuildContext context) {
    return PopScope(
        canPop: _currentIndex == 0,
        onPopInvokedWithResult: (didPop, _) {
          if (didPop) return;
          setState(() => _currentIndex = 0);
        },
      child: Scaffold(
        body: IndexedStack(index: _currentIndex, children: _pages),
        bottomNavigationBar: BottomNavigationBar(
          currentIndex: _currentIndex,
          type: BottomNavigationBarType.fixed,
          selectedItemColor: AppColors.brandDeep,
          unselectedItemColor: AppColors.inkMuted,
          onTap: _openTab,
          items: const [
            BottomNavigationBarItem(
              icon: Icon(Icons.home_outlined),
              activeIcon: Icon(Icons.home),
              label: 'Home',
            ),
            BottomNavigationBarItem(
              icon: Icon(Icons.play_circle_outline),
              activeIcon: Icon(Icons.play_circle_filled),
              label: 'Play',
            ),
            BottomNavigationBarItem(
              icon: Icon(Icons.category_outlined),
              activeIcon: Icon(Icons.category),
              label: 'Categories',
            ),
            BottomNavigationBarItem(
              icon: Icon(Icons.person_outline),
              activeIcon: Icon(Icons.person),
              label: 'Account',
            ),
          ],
        ),
      ),
    );
  }
}
