import 'package:flutter/material.dart';

import '../data/company.dart';
import '../theme.dart';
import '../widgets/page_scaffold.dart';

class AboutScreen extends StatelessWidget {
  const AboutScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final years = DateTime.now().year - kFoundedYear;

    return InfoPageScaffold(
      title: 'About Us',
      children: [
        const PageHeading(
          eyebrow: 'AFFHAN INTERNATIONAL PVT LTD',
          title: 'Sourcing from China, since 2000',
          body:
              'We find the factory, check the goods before they are packed, and '
              'move them to your door. The catalogue in this app is a guide to '
              'what we can source — not stock we hold — which is why nothing in '
              'it carries a price.',
        ),
        StatRow(
          stats: [
            ('$years+', 'YEARS TRADING'),
            ('${kOffices.length}', 'OFFICES'),
            ('100+', 'COUNTRIES'),
          ],
        ),
        const SectionTitle('WHAT WE DO'),
        for (final (title, detail) in kServices)
          _ServiceRow(title: title, detail: detail),
        const SectionTitle('WHERE WE ARE'),
        const _OfficeList(),
        const SizedBox(height: 8),
        const InfoCard(
          child: Text(
            'Being in Guangzhou matters more than it sounds. It means someone '
            'can stand in the supplier\'s building and look at your goods '
            'before they are packed — the difference between finding a fault '
            'while it is still the factory\'s problem, and finding it after it '
            'has crossed an ocean.',
            style: TextStyle(
              fontSize: 13.5,
              height: 1.55,
              color: AppColors.inkMuted,
            ),
          ),
        ),
      ],
    );
  }
}

class _ServiceRow extends StatelessWidget {
  const _ServiceRow({required this.title, required this.detail});

  final String title;
  final String detail;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 14),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            margin: const EdgeInsets.only(top: 5),
            width: 6,
            height: 6,
            decoration: const BoxDecoration(
              color: AppColors.brand,
              shape: BoxShape.circle,
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: const TextStyle(
                    fontSize: 14.5,
                    fontWeight: FontWeight.w800,
                    color: AppColors.ink,
                  ),
                ),
                const SizedBox(height: 3),
                Text(
                  detail,
                  style: const TextStyle(
                    fontSize: 13,
                    height: 1.45,
                    color: AppColors.inkMuted,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _OfficeList extends StatelessWidget {
  const _OfficeList();

  @override
  Widget build(BuildContext context) {
    return InfoCard(
      padding: EdgeInsets.zero,
      child: Column(
        children: [
          for (var i = 0; i < kOffices.length; i++) ...[
            if (i > 0)
              const Divider(height: 1, indent: 16, color: AppColors.cardBorder),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 13),
              child: Row(
                children: [
                  const Icon(Icons.place_outlined,
                      size: 18, color: AppColors.brandDeep),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          '${kOffices[i].city}, ${kOffices[i].country}',
                          style: const TextStyle(
                            fontSize: 14,
                            fontWeight: FontWeight.w700,
                            color: AppColors.ink,
                          ),
                        ),
                        if (kOffices[i].note != null)
                          Text(
                            kOffices[i].note!,
                            style: const TextStyle(
                              fontSize: 12,
                              color: AppColors.inkMuted,
                            ),
                          ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }
}
