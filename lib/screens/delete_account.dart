import 'package:flutter/material.dart';

import '../core/api.dart';
import '../core/session.dart';
import '../data/company.dart';
import '../theme.dart';
import '../widgets/ui.dart';
import 'shell.dart';

/// Delete account, from Settings (2026-12-03: Google Play asks every app that makes accounts to let people delete them
/// in the app, and the Privacy Policy had promised it with no way to do it). What goes and what stays, said first, as
/// the website's /delete-account/ and the Privacy Policy say it; a tick that it can't be undone; then the question
/// once more; then the website's own deletion (POST /api/account/delete/), and the account leaves this phone.
class DeleteAccountScreen extends StatefulWidget {
  const DeleteAccountScreen({super.key});
  @override
  State<DeleteAccountScreen> createState() => _DeleteAccountScreenState();
}

class _DeleteAccountScreenState extends State<DeleteAccountScreen> {
  bool _understood = false, _busy = false;
  String? _error;

  Future<void> _delete() async {
    final yes = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        backgroundColor: Colors.white,
        surfaceTintColor: Colors.white,
        title: const Text(
          'Delete your account?',
          style: TextStyle(fontSize: 18, fontWeight: FontWeight.w700, color: Color(0xFF222222)),
        ),
        content: const Text(
          'Your account, your saved and viewed products, and your sign-ins on every device are deleted at once. This can\'t be undone.',
          style: TextStyle(fontSize: 14, height: 1.5, color: Color(0xFF333333)),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('Cancel')),
          TextButton(
            style: TextButton.styleFrom(foregroundColor: _red),
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Delete', style: TextStyle(fontWeight: FontWeight.w700)),
          ),
        ],
      ),
    );
    if (yes != true || !mounted) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await Session.I.deleteAccount();
      if (!mounted) return;
      final messenger = ScaffoldMessenger.of(context);
      Navigator.of(context).popUntil((r) => r.isFirst);
      Shell.go(0);
      messenger.showSnackBar(const SnackBar(content: Text('Your account has been deleted.'), duration: Duration(seconds: 4)));
    } on ApiException catch (e) {
      if (mounted) setState(() => _error = e.status == 401 ? 'Your sign-in has ended. Sign in again, then delete your account.' : e.message);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final u = Session.I.user;
    return Scaffold(
      backgroundColor: C.meBand,
      appBar: pageBar('Delete account'),
      body: ListView(
        padding: EdgeInsets.only(top: 8, bottom: 24 + MediaQuery.viewPaddingOf(context).bottom),
        children: [
          _Band(
            children: [
              const Text('Delete your AFFHAN account', style: _lead),
              if (u != null) ...[
                const SizedBox(height: 6),
                Text.rich(
                  TextSpan(
                    text: 'Signed in as ',
                    children: [
                      TextSpan(
                        text: u.email ?? u.name,
                        style: const TextStyle(fontWeight: FontWeight.w600, color: Color(0xFF222222)),
                      ),
                    ],
                  ),
                  style: _body,
                ),
              ],
            ],
          ),
          const _Band(
            title: 'What is deleted',
            children: [
              _Point('Your account: your name, email address, mobile number, password, company and address, and its link to your Google account.'),
              _Point('Your saved and recently viewed products.'),
              _Point('Your sign-ins, on every device, in the app and on the website.'),
            ],
          ),
          _Band(
            title: 'What we keep',
            children: [
              const _Point(
                'Quote requests and shipping requests you have already sent stay with our team as business records, with the details you gave in them, no longer linked to an account.',
              ),
              _Point.rich(
                TextSpan(
                  children: [
                    const TextSpan(text: 'To have those deleted as well, email '),
                    WidgetSpan(
                      alignment: PlaceholderAlignment.baseline,
                      baseline: TextBaseline.alphabetic,
                      child: GestureDetector(
                        onTap: () => openExternal(context, 'mailto:$kContactEmail?subject=${Uri.encodeComponent('Delete my requests')}'),
                        child: const Text(
                          kContactEmail,
                          style: TextStyle(fontSize: 14, height: 1.55, fontWeight: FontWeight.w600, color: C.brandDark),
                        ),
                      ),
                    ),
                    const TextSpan(text: '.'),
                  ],
                ),
              ),
            ],
          ),
          _Band(
            children: [
              InkWell(
                onTap: _busy ? null : () => setState(() => _understood = !_understood),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Checkbox(
                      value: _understood,
                      onChanged: _busy ? null : (v) => setState(() => _understood = v ?? false),
                      activeColor: _red,
                      materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
                      visualDensity: VisualDensity.compact,
                    ),
                    const SizedBox(width: 6),
                    const Expanded(
                      child: Padding(
                        padding: EdgeInsets.only(top: 9),
                        child: Text('I understand that deleting my account can\'t be undone.', style: _body),
                      ),
                    ),
                  ],
                ),
              ),
              if (_error != null)
                Padding(
                  padding: const EdgeInsets.only(top: 10),
                  child: Text(_error!, style: const TextStyle(fontSize: 13.5, color: Color(0xFFDC2626))),
                ),
              const SizedBox(height: 14),
              SizedBox(
                width: double.infinity,
                child: PrimaryButton(label: 'Delete account', color: _red, busy: _busy, onPressed: _understood && u != null ? _delete : null),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

const _red = Color(0xFFDC2626);
const _lead = TextStyle(fontSize: 18, height: 1.3, fontWeight: FontWeight.w700, color: Color(0xFF222222));
const _section = TextStyle(fontSize: 16, height: 1.25, fontWeight: FontWeight.w700, color: Color(0xFF222222));
const _body = TextStyle(fontSize: 14, height: 1.55, color: Color(0xFF333333));

class _Band extends StatelessWidget {
  const _Band({required this.children, this.title});
  final String? title;
  final List<Widget> children;
  @override
  Widget build(BuildContext context) => Container(
    width: double.infinity,
    margin: const EdgeInsets.only(bottom: 8),
    color: Colors.white,
    padding: const EdgeInsets.fromLTRB(16, 16, 16, 14),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (title != null) ...[Text(title!, style: _section), const SizedBox(height: 8)],
        ...children,
      ],
    ),
  );
}

/// One point of a list, with its dot.
class _Point extends StatelessWidget {
  const _Point(this.text) : span = null;
  const _Point.rich(InlineSpan this.span) : text = null;
  final String? text;
  final InlineSpan? span;
  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: 8),
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Padding(
          padding: EdgeInsets.only(top: 8, right: 10, left: 2),
          child: SizedBox(
            width: 5,
            height: 5,
            child: DecoratedBox(
              decoration: BoxDecoration(color: C.meText, shape: BoxShape.circle),
            ),
          ),
        ),
        Expanded(
          child: span != null ? Text.rich(span!, style: _body) : Text(text!, style: _body),
        ),
      ],
    ),
  );
}
