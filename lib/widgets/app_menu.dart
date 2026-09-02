import 'package:flutter/material.dart';

import '../screens/about_screen.dart';
import '../screens/careers_screen.dart';
import '../screens/contact_screen.dart';
import '../screens/top_ranking_screen.dart';
import '../theme.dart';

/// The hamburger menu.
///
/// The icon existed on Home and Catalog and did nothing at all. This is what it
/// opens: the pages that are not tabs — About, Careers, Contact — plus Top
/// Ranking, mirroring the website's menu.
///
/// A bottom sheet rather than a Drawer: a Drawer needs to be attached to a
/// Scaffold, and these screens live inside an IndexedStack whose Scaffolds are
/// per-tab, so the same menu would have to be declared on each. A sheet is one
/// call from anywhere and reaches the thumb on a tall phone.
Future<void> showAppMenu(BuildContext context) {
  return showModalBottomSheet<void>(
    context: context,
    backgroundColor: Colors.white,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(22)),
    ),
    builder: (sheetContext) => SafeArea(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const SizedBox(height: 10),
          Container(
            width: 38,
            height: 4,
            decoration: BoxDecoration(
              color: AppColors.cardBorder,
              borderRadius: BorderRadius.circular(999),
            ),
          ),
          const SizedBox(height: 10),
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 6, 20, 12),
            child: Row(
              children: [
                Image.asset('assets/images/affhan-logo.png', height: 26),
                const Spacer(),
                IconButton(
                  icon: const Icon(Icons.close, color: AppColors.inkMuted),
                  onPressed: () => Navigator.pop(sheetContext),
                  tooltip: 'Close',
                ),
              ],
            ),
          ),
          const Divider(height: 1, color: AppColors.cardBorder),
          _MenuItem(
            icon: Icons.emoji_events_outlined,
            label: 'Top Ranking',
            onTap: () => _go(sheetContext, const TopRankingScreen()),
          ),
          _MenuItem(
            icon: Icons.info_outline,
            label: 'About Us',
            onTap: () => _go(sheetContext, const AboutScreen()),
          ),
          _MenuItem(
            icon: Icons.work_outline,
            label: 'Careers',
            onTap: () => _go(sheetContext, const CareersScreen()),
          ),
          _MenuItem(
            icon: Icons.mail_outline,
            label: 'Contact Us',
            onTap: () => _go(sheetContext, const ContactScreen()),
          ),
          const SizedBox(height: 10),
          const Padding(
            padding: EdgeInsets.only(bottom: 14),
            child: Text(
              'AFFHAN International Pvt Ltd',
              style: TextStyle(fontSize: 11.5, color: AppColors.inkMuted),
            ),
          ),
        ],
      ),
    ),
  );
}

/// Close the sheet, then push — using the navigator that owns the screen
/// underneath rather than the sheet's own, which is about to be popped.
void _go(BuildContext sheetContext, Widget page) {
  final navigator = Navigator.of(sheetContext);
  navigator.pop();
  navigator.push(MaterialPageRoute(builder: (_) => page));
}

class _MenuItem extends StatelessWidget {
  const _MenuItem({
    required this.icon,
    required this.label,
    required this.onTap,
  });

  final IconData icon;
  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return ListTile(
      leading: Icon(icon, size: 21, color: AppColors.brandDeep),
      title: Text(
        label,
        style: const TextStyle(
          fontSize: 15,
          fontWeight: FontWeight.w700,
          color: AppColors.ink,
        ),
      ),
      trailing:
          const Icon(Icons.chevron_right, size: 19, color: AppColors.inkMuted),
      onTap: onTap,
    );
  }
}
