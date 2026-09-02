import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import '../data/company.dart';
import '../theme.dart';
import '../widgets/page_scaffold.dart';

/// Careers.
///
/// The copy is the website's, condensed. The four disciplines are the ones the
/// careers page names — sourcing, quality, freight, customs — and applications
/// go to the same address the site uses, rather than to a form this app has no
/// endpoint for.
class CareersScreen extends StatelessWidget {
  const CareersScreen({super.key});

  static const _disciplines = <(IconData, String, String)>[
    (
      Icons.travel_explore,
      'Sourcing',
      'Find the factory, and prove it actually makes the thing.'
    ),
    (
      Icons.fact_check_outlined,
      'Quality',
      'Inspect it in the supplier\'s building, while a fault is still theirs.'
    ),
    (
      Icons.local_shipping_outlined,
      'Freight',
      'Sea, air and rail, priced side by side rather than one quoted.'
    ),
    (
      Icons.assignment_turned_in_outlined,
      'Customs',
      'The declaration filed at both ends, not handed back to you.'
    ),
  ];

  Future<void> _apply(BuildContext context) async {
    final uri = Uri.parse(
      'mailto:$kContactEmail?subject=${Uri.encodeComponent('Application — AFFHAN careers')}',
    );
    final ok = await launchUrl(uri, mode: LaunchMode.externalApplication)
        .catchError((_) => false);
    if (!ok && context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Could not open your mail app — write to $kContactEmail'),
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final years = DateTime.now().year - kFoundedYear;

    return InfoPageScaffold(
      title: 'Careers',
      children: [
        const PageHeading(
          eyebrow: 'OPEN ROLES',
          title: 'Find your place in the crossing',
          body:
              'Real ownership from day one. Learn the craft of sourcing, QC and '
              'freight from a team that has been shipping since 2000 — and rise '
              'as fast as your ambition. What you can do matters more than '
              'where you are from.',
        ),
        StatRow(
          stats: [
            ('$years+', 'YEARS TRADING'),
            ('${kOffices.length}', 'OFFICES'),
            ('190+', 'MARKETS'),
          ],
        ),
        const SectionTitle('WHAT THAT ACTUALLY MEANS'),
        for (final (icon, name, note) in _disciplines)
          InfoCard(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Container(
                  width: 36,
                  height: 36,
                  decoration: BoxDecoration(
                    color: AppColors.ground,
                    borderRadius: BorderRadius.circular(999),
                  ),
                  child: Icon(icon, size: 18, color: AppColors.brandDeep),
                ),
                const SizedBox(width: 13),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        name,
                        style: const TextStyle(
                          fontSize: 15,
                          fontWeight: FontWeight.w800,
                          color: AppColors.ink,
                        ),
                      ),
                      const SizedBox(height: 3),
                      Text(
                        note,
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
          ),
        const SectionTitle('WHERE YOU WOULD SIT'),
        InfoCard(
          child: Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final o in kOffices)
                Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
                  decoration: BoxDecoration(
                    color: AppColors.ground,
                    borderRadius: BorderRadius.circular(999),
                  ),
                  child: Text(
                    o.city,
                    style: const TextStyle(
                      fontSize: 12.5,
                      fontWeight: FontWeight.w700,
                      color: AppColors.ink,
                    ),
                  ),
                ),
            ],
          ),
        ),
        const SizedBox(height: 6),
        SizedBox(
          width: double.infinity,
          child: FilledButton.icon(
            onPressed: () => _apply(context),
            style: FilledButton.styleFrom(
              backgroundColor: AppColors.brandDeep,
              padding: const EdgeInsets.symmetric(vertical: 15),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(999),
              ),
            ),
            icon: const Icon(Icons.mail_outline, size: 18),
            label: const Text(
              'Send us your CV',
              style: TextStyle(fontSize: 15, fontWeight: FontWeight.w800),
            ),
          ),
        ),
        const SizedBox(height: 10),
        const Center(
          child: Text(
            'We read every application ourselves.',
            style: TextStyle(fontSize: 12.5, color: AppColors.inkMuted),
          ),
        ),
      ],
    );
  }
}
