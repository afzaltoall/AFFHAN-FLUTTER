import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import '../data/company.dart';
import '../theme.dart';
import '../widgets/page_scaffold.dart';

/// Contact, built around actions rather than a form.
///
/// On a phone the useful thing is a tap that dials or opens mail, not a text
/// box that needs a keyboard and a server round trip — and the app already has
/// a real enquiry path through a product's Request a Quote.
class ContactScreen extends StatelessWidget {
  const ContactScreen({super.key});

  Future<void> _open(BuildContext context, Uri uri, String label) async {
    // Deliberately not fire-and-forget: if no app can handle tel: or mailto:
    // the tap would otherwise do nothing at all and look broken.
    final ok = await launchUrl(uri, mode: LaunchMode.externalApplication)
        .catchError((_) => false);
    if (!ok && context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Could not open $label on this device')),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    return InfoPageScaffold(
      title: 'Contact Us',
      children: [
        const PageHeading(
          eyebrow: 'WE REPLY IN PERSON',
          title: 'Talk to the sourcing team',
          body:
              'Tell us what you need and the quantity. We come back with a '
              'quote based on your specification — there is no price list, '
              'because what a thing costs depends on what you are asking for.',
        ),
        const SectionTitle('HEAD OFFICE'),
        InfoCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                'AFFHAN INTERNATIONAL PVT LTD',
                style: TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w800,
                  color: AppColors.ink,
                ),
              ),
              const SizedBox(height: 8),
              const Text(
                kHeadOfficeAddress,
                style: TextStyle(
                  fontSize: 13,
                  height: 1.5,
                  color: AppColors.inkMuted,
                ),
              ),
              const SizedBox(height: 14),
              _ActionRow(
                icon: Icons.call_outlined,
                label: kHeadOfficeLandline,
                caption: 'Office landline',
                onTap: () => _open(
                  context,
                  Uri.parse('tel:+914447432777'),
                  'the dialler',
                ),
              ),
              const SizedBox(height: 10),
              _ActionRow(
                icon: Icons.mail_outline,
                label: kContactEmail,
                caption: 'Email us',
                onTap: () => _open(
                  context,
                  Uri.parse('mailto:$kContactEmail'),
                  'your mail app',
                ),
              ),
            ],
          ),
        ),
        const SectionTitle('CALL AN OFFICE'),
        for (final office in kOffices)
          InfoCard(
            padding: EdgeInsets.zero,
            child: _ActionRow(
              icon: Icons.call_outlined,
              label: '${office.city}, ${office.country}',
              caption: office.phone,
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
              onTap: () => _open(
                context,
                Uri.parse('tel:${office.phone.replaceAll(' ', '')}'),
                'the dialler',
              ),
            ),
          ),
      ],
    );
  }
}

class _ActionRow extends StatelessWidget {
  const _ActionRow({
    required this.icon,
    required this.label,
    required this.caption,
    required this.onTap,
    this.padding = EdgeInsets.zero,
  });

  final IconData icon;
  final String label;
  final String caption;
  final VoidCallback onTap;
  final EdgeInsets padding;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(12),
      child: Padding(
        padding: padding,
        child: Row(
          children: [
            Container(
              width: 34,
              height: 34,
              decoration: BoxDecoration(
                color: AppColors.ground,
                borderRadius: BorderRadius.circular(999),
              ),
              child: Icon(icon, size: 17, color: AppColors.brandDeep),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    label,
                    style: const TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.w700,
                      color: AppColors.ink,
                    ),
                  ),
                  Text(
                    caption,
                    style: const TextStyle(
                      fontSize: 12.5,
                      color: AppColors.inkMuted,
                    ),
                  ),
                ],
              ),
            ),
            const Icon(Icons.chevron_right,
                size: 18, color: AppColors.inkMuted),
          ],
        ),
      ),
    );
  }
}
