import 'package:flutter/material.dart';

import '../theme.dart';

/// The search pill, and the two quick entry points under it.
///
/// The camera control is here because the website has it here, and because in
/// the app it is the one thing the website cannot do: it opens the device
/// camera rather than a file picker. It is wired to a callback for now — the
/// capture itself lands with the photo-search screen.
class CatalogueSearchField extends StatelessWidget {
  const CatalogueSearchField({super.key, this.onSearch, this.onCamera});

  final ValueChanged<String>? onSearch;
  final VoidCallback? onCamera;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 20),
      child: Container(
        height: 52,
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(999),
          border: Border.all(color: AppColors.cardBorder),
          boxShadow: const [
            BoxShadow(
              color: Color(0x0F08222E),
              blurRadius: 14,
              offset: Offset(0, 4),
            ),
          ],
        ),
        child: Row(
          children: [
            const SizedBox(width: 16),
            const Icon(Icons.search, size: 20, color: AppColors.inkMuted),
            const SizedBox(width: 10),
            Expanded(
              child: TextField(
                onSubmitted: onSearch,
                textInputAction: TextInputAction.search,
                style: const TextStyle(fontSize: 14.5, color: AppColors.ink),
                decoration: const InputDecoration(
                  isCollapsed: true,
                  border: InputBorder.none,
                  hintText: 'What are you sourcing today?',
                  hintStyle: TextStyle(
                    // inkMuted, not a lighter grey. Measured on the site: the
                    // lighter placeholder greys came out at 2.6:1 and 1.5:1,
                    // both under the 4.5:1 that placeholder text needs.
                    color: AppColors.inkMuted,
                    fontSize: 14.5,
                  ),
                ),
              ),
            ),
            const SizedBox(width: 8),
            _CameraButton(onTap: onCamera),
            const SizedBox(width: 6),
            /* The labelled button is the website's design and is kept where
               there is room for it. There often is not: this phone is 360
               logical px wide, and between the two icons, the button and the
               padding the hint was left about 130px for text that needs 190 —
               so "What are you sourcing today?" arrived as "What are you
               sourcing to…". The same truncation is visible on the website at
               this width. Below the threshold the label gives way to the
               glyph, which buys back roughly fifty pixels and lets the hint
               read in full. */
            LayoutBuilder(
              builder: (context, _) {
                // Derived, not guessed. Inside the 40px page margins the row
                // spends 101px on the leading icon, gaps and the camera, and
                // ~90px on a labelled button, so the hint gets width - 231.
                // "What are you sourcing today?" needs about 200px at 14.5sp,
                // which means the label only earns its place above ~431px.
                // This phone is 411 (720px / 1.75) and clipped at a 380
                // threshold — the first cut-off was a guess and was wrong.
                final wide = MediaQuery.sizeOf(context).width >= 440;
                return _SearchButton(
                  compact: !wide,
                  onTap: () => onSearch?.call(''),
                );
              },
            ),
            const SizedBox(width: 5),
          ],
        ),
      ),
    );
  }
}

class _CameraButton extends StatelessWidget {
  const _CameraButton({this.onTap});
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      label: 'Search by photo',
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(999),
        child: Container(
          height: 36,
          width: 36,
          decoration: BoxDecoration(
            color: AppColors.ground,
            borderRadius: BorderRadius.circular(999),
          ),
          child: const Icon(
            Icons.photo_camera_outlined,
            size: 18,
            color: AppColors.brandDeep,
          ),
        ),
      ),
    );
  }
}

class _SearchButton extends StatelessWidget {
  const _SearchButton({this.onTap, this.compact = false});
  final VoidCallback? onTap;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      label: 'Search',
      child: Material(
        color: AppColors.brand,
        borderRadius: BorderRadius.circular(999),
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(999),
          child: compact
              ? const SizedBox(
                  height: 40,
                  width: 40,
                  child: Icon(Icons.search, size: 20, color: Colors.white),
                )
              : const Padding(
                  padding: EdgeInsets.symmetric(horizontal: 20, vertical: 11),
                  child: Text(
                    'Search',
                    style: TextStyle(
                      color: Colors.white,
                      fontWeight: FontWeight.w700,
                      fontSize: 14,
                    ),
                  ),
                ),
        ),
      ),
    );
  }
}

/// Top Ranking / Full Catalog.
class QuickLinks extends StatelessWidget {
  const QuickLinks({super.key, this.onRanking, this.onCatalogue});

  final VoidCallback? onRanking;
  final VoidCallback? onCatalogue;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 20),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          _Pill(
            icon: Icons.emoji_events_outlined,
            label: 'Top Ranking',
            onTap: onRanking,
          ),
          const SizedBox(width: 12),
          _Pill(
            icon: Icons.menu_book_outlined,
            label: 'Full Catalog',
            onTap: onCatalogue,
          ),
        ],
      ),
    );
  }
}

class _Pill extends StatelessWidget {
  const _Pill({required this.icon, required this.label, this.onTap});

  final IconData icon;
  final String label;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.white,
      borderRadius: BorderRadius.circular(999),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(999),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 11),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(999),
            border: Border.all(color: AppColors.cardBorder),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(icon, size: 17, color: AppColors.brandDeep),
              const SizedBox(width: 8),
              Text(
                label,
                style: const TextStyle(
                  fontSize: 13.5,
                  fontWeight: FontWeight.w700,
                  color: AppColors.ink,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
