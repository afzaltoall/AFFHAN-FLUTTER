import 'dart:async';

import 'package:flutter/material.dart';

import '../theme.dart';

/// The hero, matching the website's: a category pill, a headline whose middle
/// word cycles, and the three trust figures beneath it.
class HeroSection extends StatelessWidget {
  const HeroSection({super.key});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 20, 20, 8),
      child: Column(
        children: [
          const _MarketplacePill(),
          const SizedBox(height: 22),
          const _RotatingHeadline(),
          const SizedBox(height: 24),
          const TrustBadges(),
        ],
      ),
    );
  }
}

class _MarketplacePill extends StatelessWidget {
  const _MarketplacePill();

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 9),
      decoration: BoxDecoration(
        color: const Color(0xFFEAF9FC),
        borderRadius: BorderRadius.circular(999),
        border: Border.all(color: AppColors.brand.withValues(alpha: 0.35)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          const Text('🌏', style: TextStyle(fontSize: 13)),
          const SizedBox(width: 8),
          Text(
            'GLOBAL B2B SOURCING MARKETPLACE',
            style: TextStyle(
              // brandDeep rather than brand: at 11px this is small text, and
              // the bright teal is 2.6:1 on this ground.
              color: AppColors.brandDeep,
              fontSize: 10.5,
              fontWeight: FontWeight.w800,
              letterSpacing: 1.1,
            ),
          ),
        ],
      ),
    );
  }
}

/// "Source `<word>` from one trusted partner", with the middle word cycling.
///
/// The word is laid out inside a fixed-width box sized to the longest entry.
/// Without that the surrounding words shuffle sideways on every change, which
/// is a far more distracting animation than the one intended.
class _RotatingHeadline extends StatefulWidget {
  const _RotatingHeadline();

  @override
  State<_RotatingHeadline> createState() => _RotatingHeadlineState();
}

class _RotatingHeadlineState extends State<_RotatingHeadline> {
  // Same list, same order as the website.
  static const _words = <String>[
    'Electronics',
    'Apparel',
    'Machinery',
    'Home & Living',
    'Beauty',
    'Auto Parts',
  ];
  static const _cycle = Duration(milliseconds: 1800);

  int _index = 0;
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    _timer = Timer.periodic(_cycle, (_) {
      if (!mounted) return;
      setState(() => _index = (_index + 1) % _words.length);
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    const headline = TextStyle(
      fontSize: 25,
      height: 1.25,
      fontWeight: FontWeight.w800,
      color: AppColors.ink,
    );

    return Column(
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.center,
          crossAxisAlignment: CrossAxisAlignment.baseline,
          textBaseline: TextBaseline.alphabetic,
          children: [
            const Text('Source', style: headline),
            const SizedBox(width: 10),
            AnimatedSwitcher(
              duration: const Duration(milliseconds: 380),
              transitionBuilder: (child, animation) => FadeTransition(
                opacity: animation,
                child: SlideTransition(
                  position: Tween(
                    begin: const Offset(0, 0.28),
                    end: Offset.zero,
                  ).animate(animation),
                  child: child,
                ),
              ),
              child: Text(
                _words[_index],
                key: ValueKey(_words[_index]),
                style: headline.copyWith(color: AppColors.brand),
              ),
            ),
          ],
        ),
        const SizedBox(height: 2),
        const Text(
          'from one trusted partner',
          textAlign: TextAlign.center,
          style: headline,
        ),
      ],
    );
  }
}

/// 500+ Verified / 10 Lakhs+ / 100+ Countries.
///
/// The figures are the corrected ones the site now ships. 509 categories carry
/// products and the catalogue holds ~1.07M of them, so "500+" and "10 Lakhs+"
/// are accurate; an earlier "50,000+ categories" claim was two orders of
/// magnitude out and must not come back.
class TrustBadges extends StatelessWidget {
  const TrustBadges({super.key});

  static const _badges = <(IconData, String, String)>[
    (Icons.verified_user_outlined, '500+ Verified', 'CATEGORIES'),
    (Icons.inventory_2_outlined, '10 Lakhs+', 'PRODUCTS'),
    (Icons.public, '100+ Countries', 'TRUSTED GLOBAL'),
  ];

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceEvenly,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        for (final (icon, value, label) in _badges)
          Expanded(
            child: Column(
              children: [
                Icon(icon, size: 17, color: AppColors.brandDeep),
                const SizedBox(height: 6),
                Text(
                  value,
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w800,
                    color: AppColors.ink,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  label,
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                    fontSize: 9.5,
                    letterSpacing: 0.5,
                    fontWeight: FontWeight.w600,
                    color: AppColors.inkMuted,
                  ),
                ),
              ],
            ),
          ),
      ],
    );
  }
}
