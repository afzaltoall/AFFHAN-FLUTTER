import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:phone_numbers_parser/phone_numbers_parser.dart';

import '../core/api.dart';
import '../core/session.dart';
import '../data/countries.dart';
import '../models.dart';
import '../theme.dart';
import '../widgets/ui.dart';
import 'auth.dart';
import 'more.dart';
import 'quote.dart';
import 'shell.dart';

/// My AFFHAN, as the website's (MyAffhanMenu, after Alibaba's My Alibaba): who is signed in, the rows, Settings,
/// and AFFHAN's profiles.
class MyAffhanScreen extends StatelessWidget {
  const MyAffhanScreen({super.key});
  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.white,
      appBar: const MeTitleBar(title: 'My AFFHAN', back: false),
      body: ListenableBuilder(
        listenable: Session.I,
        builder: (context, _) {
          final u = Session.I.user;
          Future<void> signedIn(Widget page) async {
            if (await requireSignIn(context, 'Sign in to see this') && context.mounted) Navigator.push(context, MaterialPageRoute(builder: (_) => page));
          }

          return ListView(padding: EdgeInsets.zero, children: [
            _Who(user: u),
            MeRow(icon: Icons.chat_outlined, label: 'My Inquiries', onTap: () => Shell.go(2)),
            MeRow(icon: Icons.directions_boat_outlined, label: 'My Shipments', onTap: () => signedIn(const ShipmentsScreen())),
            MeRow(icon: Icons.favorite_border_rounded, label: 'Favourites', onTap: () => signedIn(const FavouritesScreen())),
            MeRow(icon: Icons.schedule_rounded, label: 'Browsing history', onTap: () => signedIn(const HistoryScreen())),
            MeRow(icon: Icons.info_outline_rounded, label: 'About Us', onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const AboutScreen()))),
            MeRow(icon: Icons.work_outline_rounded, label: 'Careers', onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const CareersScreen()))),
            MeRow(icon: Icons.help_outline_rounded, label: 'Help & Contact', onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const ContactScreen()))),
            const MeBand(),
            MeRow(icon: Icons.settings_outlined, label: 'Settings', onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const SettingsScreen()))),
            const MeBand(),
            const FollowAffhan(),
            const Padding(padding: EdgeInsets.only(top: 8, bottom: 28), child: Text('AFFHAN International Pvt Ltd', textAlign: TextAlign.center, style: TextStyle(fontFamily: kMeFont, fontSize: 12, color: Color(0xFF999999)))),
          ]);
        },
      ),
    );
  }
}

class _Who extends StatelessWidget {
  const _Who({required this.user});
  final Profile? user;
  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.white,
      child: InkWell(
        onTap: () => user == null ? requireSignIn(context, 'Sign in to AFFHAN') : Navigator.push(context, MaterialPageRoute(builder: (_) => const SettingsScreen())),
        child: SizedBox(
          height: 77,
          child: Row(children: [
            const SizedBox(width: 13),
            Avatar(image: user?.profileImage),
            const SizedBox(width: 15),
            Expanded(
              child: Text(user?.name ?? 'Sign in or Register', maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontFamily: kMeFont, fontSize: 17.5, fontWeight: FontWeight.w700, color: C.meInk)),
            ),
            const SizedBox(width: 17),
          ]),
        ),
      ),
    );
  }
}

/// The account's picture, or our own plain grey figure (the website's MyAffhanMenu Avatar).
class Avatar extends StatelessWidget {
  const Avatar({super.key, this.image, this.size = 52});
  final String? image;
  final double size;
  @override
  Widget build(BuildContext context) {
    if (image != null) return ClipOval(child: SizedBox(width: size, height: size, child: Image.network(image!, fit: BoxFit.cover, errorBuilder: (_, _, _) => _figure())));
    return _figure();
  }

  Widget _figure() => Container(
        width: size,
        height: size,
        decoration: const BoxDecoration(color: Color(0xFFEEEEF1), shape: BoxShape.circle),
        clipBehavior: Clip.antiAlias,
        child: CustomPaint(painter: _FigurePainter()),
      );
}

class _FigurePainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size s) {
    final p = Paint()..color = const Color(0xFFC9CAD1);
    final k = s.width / 52;
    canvas.drawCircle(Offset(26 * k, 20 * k), 9 * k, p);
    final body = Path()
      ..moveTo(8 * k, 52 * k)
      ..cubicTo(8 * k, 41.5 * k, 16 * k, 35 * k, 26 * k, 35 * k)
      ..cubicTo(36 * k, 35 * k, 44 * k, 41.5 * k, 44 * k, 52 * k)
      ..close();
    canvas.drawPath(body, p);
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

/// Settings: the profile to complete (the owner, 2026-10-16: in the app only), the policies, and Sign out.
class SettingsScreen extends StatelessWidget {
  const SettingsScreen({super.key});
  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.white,
      appBar: const MeTitleBar(title: 'Settings'),
      body: ListenableBuilder(
        listenable: Session.I,
        builder: (context, _) {
          final u = Session.I.user;
          return ListView(padding: EdgeInsets.only(bottom: MediaQuery.paddingOf(context).bottom + 24), children: [
            if (u != null) ...[ProfileCard(user: u), const MeBand(), MeRow(label: 'Account information', onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const AccountInfoScreen())))],
            MeRow(label: 'Privacy Policy', onTap: () => openWeb(context, '/privacy-policy/')),
            MeRow(label: 'Terms & Conditions', onTap: () => openWeb(context, '/terms-conditions/')),
            if (u != null)
              Padding(
                padding: const EdgeInsets.only(top: 22, bottom: 8),
                child: Center(
                  child: SizedBox(
                    width: 167,
                    height: 40.5,
                    child: OutlinedButton(
                      style: OutlinedButton.styleFrom(shape: const StadiumBorder(), side: const BorderSide(color: Color(0xFFEEEEEE), width: 0.6), foregroundColor: C.meText, textStyle: const TextStyle(fontFamily: kMeFont, fontSize: 15.4)),
                      onPressed: () async {
                        await Session.I.signOut();
                        if (context.mounted) Navigator.pop(context);
                      },
                      child: const Text('Sign out'),
                    ),
                  ),
                ),
              ),
          ]);
        },
      ),
    );
  }
}

/// The account's details, each with its form (Settings' "Account information").
class AccountInfoScreen extends StatelessWidget {
  const AccountInfoScreen({super.key});
  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.white,
      appBar: const MeTitleBar(title: 'Account information'),
      body: ListenableBuilder(
        listenable: Session.I,
        builder: (context, _) {
          final u = Session.I.user;
          if (u == null) return const SizedBox.shrink();
          return ListView(padding: EdgeInsets.zero, children: [
            MeRow(label: 'Name', trailing: u.name, onTap: () => editName(context)),
            MeRow(label: 'Email', trailing: u.email ?? '', onTap: () {}),
            MeRow(label: 'Mobile number', trailing: u.phone ?? 'Add', onTap: () => editPhone(context)),
            MeRow(label: 'Company', trailing: u.companyName ?? 'Add', onTap: () => editCompany(context)),
            MeRow(label: 'Address', trailing: u.address.isComplete ? (u.address.city ?? '') : 'Add', onTap: () => editAddress(context)),
            MeRow(label: u.hasPassword ? 'Change password' : 'Set a password', onTap: () => editPassword(context)),
          ]);
        },
      ),
    );
  }
}

/// Alibaba's "Complete your profile": how much is done as a ring, and each step left with its Add.
class ProfileCard extends StatefulWidget {
  const ProfileCard({super.key, required this.user});
  final Profile user;
  @override
  State<ProfileCard> createState() => _ProfileCardState();
}

class _ProfileCardState extends State<ProfileCard> {
  bool _open = true;
  @override
  Widget build(BuildContext context) {
    final u = widget.user;
    final steps = <(String, bool, Future<void> Function(BuildContext))>[
      ('Add your full name', (u.firstName ?? '').isNotEmpty && (u.lastName ?? '').isNotEmpty, editName),
      ('Add your mobile number', u.phone != null, editPhone),
      ('Add your address', u.address.isComplete, editAddress),
      ('Add your company', (u.companyName ?? '').isNotEmpty, editCompany),
      ('Set a password', u.hasPassword, editPassword),
    ];
    final done = steps.where((s) => s.$2).length;
    final pct = (done * 100 / steps.length).round();
    final left = steps.where((s) => !s.$2).toList();
    return Container(
      color: Colors.white,
      padding: const EdgeInsets.fromLTRB(16, 14, 8, 10),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        InkWell(
          onTap: left.isEmpty ? null : () => setState(() => _open = !_open),
          child: Row(children: [
            SizedBox(
              width: 50,
              height: 50,
              child: CustomPaint(
                painter: _Ring(pct / 100),
                child: Center(child: Text('$pct%', style: const TextStyle(fontFamily: kMeFont, fontSize: 13, fontWeight: FontWeight.w700, color: C.meInk))),
              ),
            ),
            const SizedBox(width: 16),
            Expanded(child: Text(left.isEmpty ? 'Your profile is complete' : 'Complete your profile', style: const TextStyle(fontFamily: kMeFont, fontSize: 17, fontWeight: FontWeight.w700, color: C.meInk))),
            if (left.isNotEmpty) Padding(padding: const EdgeInsets.only(right: 8), child: Icon(_open ? Icons.keyboard_arrow_up_rounded : Icons.keyboard_arrow_down_rounded, size: 28, color: C.meInk)),
          ]),
        ),
        // One step at a time, as Alibaba: the next thing to add, and its Add. Done, the next one takes its place.
        if (_open && left.isNotEmpty) ...[
          const SizedBox(height: 12),
          Container(
            margin: const EdgeInsets.only(right: 8),
            padding: const EdgeInsets.fromLTRB(14, 12, 10, 12),
            decoration: BoxDecoration(color: const Color(0xFFFFF6F1), borderRadius: BorderRadius.circular(12)),
            child: Row(children: [
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(left.first.$1, style: const TextStyle(fontFamily: kMeFont, fontSize: 15, fontWeight: FontWeight.w500, color: C.meInk)),
                  const SizedBox(height: 3),
                  Text('${steps.length - left.length + 1} of ${steps.length}', style: const TextStyle(fontFamily: kMeFont, fontSize: 12.5, color: Color(0xFF999999))),
                ]),
              ),
              SizedBox(
                height: 32,
                child: OutlinedButton(
                  style: OutlinedButton.styleFrom(shape: const StadiumBorder(), side: const BorderSide(color: C.meInk), foregroundColor: C.meInk, backgroundColor: Colors.white, padding: const EdgeInsets.symmetric(horizontal: 18), textStyle: const TextStyle(fontFamily: kMeFont, fontSize: 14, fontWeight: FontWeight.w500)),
                  onPressed: () => left.first.$3(context),
                  child: const Text('Add'),
                ),
              ),
            ]),
          ),
          const SizedBox(height: 6),
        ],
      ]),
    );
  }
}

class _Ring extends CustomPainter {
  _Ring(this.value);
  final double value;
  @override
  void paint(Canvas canvas, Size size) {
    final r = Rect.fromLTWH(3, 3, size.width - 6, size.height - 6);
    final back = Paint()
      ..color = const Color(0xFFEEEEEE)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 4;
    final fore = Paint()
      ..color = const Color(0xFFFF6A00)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 4
      ..strokeCap = StrokeCap.round;
    canvas.drawArc(r, 0, math.pi * 2, false, back);
    if (value > 0) canvas.drawArc(r, -math.pi / 2, math.pi * 2 * value, false, fore);
  }

  @override
  bool shouldRepaint(_Ring old) => old.value != value;
}

/// A small form in a sheet: its fields, Save, and the server's own sentence when something is wrong.
Future<void> _editSheet(BuildContext context, {required String title, String? note, required List<Widget> Function(StateSetter) fields, required Future<void> Function() save}) {
  return showModalBottomSheet(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    backgroundColor: Colors.white,
    shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(24))),
    builder: (context) {
      String? error;
      var busy = false;
      return StatefulBuilder(
        builder: (context, set) => Padding(
          padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
          child: SingleChildScrollView(
            padding: EdgeInsets.fromLTRB(20, 0, 20, 20 + MediaQuery.viewPaddingOf(context).bottom),
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, mainAxisSize: MainAxisSize.min, children: [
              const SheetHandle(),
              Text(title, style: const TextStyle(fontSize: 19, fontWeight: FontWeight.w800, color: C.s900)),
              if (note != null) Padding(padding: const EdgeInsets.only(top: 4), child: Text(note, style: const TextStyle(fontSize: 13.5, height: 1.45, color: C.s500))),
              const SizedBox(height: 16),
              ...fields(set),
              if (error != null) Padding(padding: const EdgeInsets.only(top: 12), child: Text(error!, style: const TextStyle(fontSize: 13.5, color: Color(0xFFDC2626)))),
              const SizedBox(height: 18),
              PrimaryButton(
                label: 'Save',
                busy: busy,
                onPressed: () async {
                  set(() {
                    busy = true;
                    error = null;
                  });
                  try {
                    await save();
                    if (context.mounted) Navigator.pop(context);
                  } on ApiException catch (e) {
                    set(() => error = e.message);
                  } on FormatException catch (e) {
                    set(() => error = e.message);
                  } finally {
                    if (context.mounted) set(() => busy = false);
                  }
                },
              ),
            ]),
          ),
        ),
      );
    },
  );
}

Future<void> editName(BuildContext context) {
  final u = Session.I.user!;
  final first = TextEditingController(text: u.firstName ?? u.name.split(' ').first);
  final last = TextEditingController(text: u.lastName ?? (u.name.contains(' ') ? u.name.substring(u.name.indexOf(' ') + 1) : ''));
  return _editSheet(context, title: 'Your name', fields: (_) => [
        Field(label: 'First name', required: true, controller: first, capital: TextCapitalization.words),
        const SizedBox(height: 14),
        Field(label: 'Last name', controller: last, capital: TextCapitalization.words),
      ], save: () {
    if (first.text.trim().isEmpty) throw const FormatException('Enter your first name.');
    return Session.I.saveProfile({'firstName': first.text.trim(), 'lastName': last.text.trim()});
  });
}

Future<void> editCompany(BuildContext context) {
  final c = TextEditingController(text: Session.I.user?.companyName ?? '');
  return _editSheet(context, title: 'Your company', note: 'So our team can prepare quotes in your company\'s name.', fields: (_) => [
        Field(label: 'Company name', controller: c, capital: TextCapitalization.words, hint: 'e.g. Raman Traders'),
      ], save: () => Session.I.saveProfile({'companyName': c.text.trim()}));
}

Future<void> editAddress(BuildContext context) {
  final a = Session.I.user?.address ?? const Address();
  final line1 = TextEditingController(text: a.line1 ?? '');
  final line2 = TextEditingController(text: a.line2 ?? '');
  final city = TextEditingController(text: a.city ?? '');
  final state = TextEditingController(text: a.state ?? '');
  final postal = TextEditingController(text: a.postalCode ?? '');
  Country? country = a.country == null ? null : kCountries.where((k) => k.name.toLowerCase() == a.country!.toLowerCase()).firstOrNull;
  return _editSheet(context, title: 'Your address', note: 'Where your goods are delivered.', fields: (set) => [
        Field(label: 'Address', required: true, controller: line1, hint: 'Street and number', capital: TextCapitalization.words, autofill: const [AutofillHints.streetAddressLine1]),
        const SizedBox(height: 14),
        Field(label: 'Address line 2', controller: line2, hint: 'Building, floor (optional)', capital: TextCapitalization.words),
        const SizedBox(height: 14),
        Row(children: [
          Expanded(child: Field(label: 'City', required: true, controller: city, capital: TextCapitalization.words, autofill: const [AutofillHints.addressCity])),
          const SizedBox(width: 10),
          Expanded(child: Field(label: 'Postal code', controller: postal, keyboard: TextInputType.text, autofill: const [AutofillHints.postalCode])),
        ]),
        const SizedBox(height: 14),
        Field(label: 'State or region', controller: state, capital: TextCapitalization.words, autofill: const [AutofillHints.addressState]),
        const SizedBox(height: 14),
        const Text.rich(TextSpan(text: 'Country', children: [TextSpan(text: ' *', style: TextStyle(color: Color(0xFFEF4444)))]), style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700, color: C.s700)),
        const SizedBox(height: 7),
        InkWell(
          borderRadius: BorderRadius.circular(12),
          onTap: () async {
            final c = await pickCountry(context);
            if (c != null) set(() => country = c);
          },
          child: Container(
            height: 50,
            padding: const EdgeInsets.symmetric(horizontal: 14),
            decoration: BoxDecoration(color: C.s50, borderRadius: BorderRadius.circular(12), border: Border.all(color: C.s200)),
            child: Row(children: [
              Expanded(child: Text(country == null ? 'Select country' : '${country!.flag}  ${country!.name}', style: TextStyle(fontSize: 15, color: country == null ? C.s400 : C.s900))),
              const Icon(Icons.keyboard_arrow_down_rounded, color: C.s500),
            ]),
          ),
        ),
      ], save: () {
    if (line1.text.trim().isEmpty || city.text.trim().isEmpty || country == null) throw const FormatException('Enter the address, the city and the country.');
    return Session.I.saveProfile({
      'address': {'line1': line1.text.trim(), 'line2': line2.text.trim(), 'city': city.text.trim(), 'state': state.text.trim(), 'postalCode': postal.text.trim(), 'country': country!.name},
    });
  });
}

/// The account's mobile number, as typed, no code (/api/mobile/account/phone/). After a Google sign-in on an
/// account with none, it is asked for; it may be left for later.
Future<void> editPhone(BuildContext context, {bool firstTime = false}) {
  var dial = countryByIso('in');
  final number = TextEditingController();
  final have = Session.I.user?.phone;
  if (have != null) {
    try {
      final p = PhoneNumber.parse(have);
      dial = kCountries.where((k) => k.dial == '+${p.countryCode}').firstOrNull ?? dial;
      number.text = p.nsn;
    } catch (_) {}
  }
  return _editSheet(context, title: firstTime ? 'Add your mobile number' : 'Your mobile number', note: 'So our sourcing team can reach you on call or WhatsApp. No code is needed.', fields: (set) => [
        Row(children: [
          InkWell(
            borderRadius: BorderRadius.circular(12),
            onTap: () async {
              final c = await pickCountry(context, dial: true);
              if (c != null) set(() => dial = c);
            },
            child: Container(
              height: 50,
              width: 112,
              padding: const EdgeInsets.symmetric(horizontal: 12),
              decoration: BoxDecoration(color: C.s50, borderRadius: BorderRadius.circular(12), border: Border.all(color: C.s200)),
              child: Row(children: [Expanded(child: Text('${dial.flag} ${dial.dial}', style: const TextStyle(fontSize: 15))), const Icon(Icons.keyboard_arrow_down_rounded, color: C.s500)]),
            ),
          ),
          const SizedBox(width: 8),
          Expanded(child: TextField(controller: number, keyboardType: TextInputType.phone, autofocus: true, decoration: inputDecoration(hint: '9876543210'))),
        ]),
      ], save: () {
    final digits = number.text.replaceAll(RegExp(r'\D'), '');
    if (digits.isEmpty) throw const FormatException('Enter your mobile number.');
    return Session.I.savePhone('${dial.dial}$digits');
  });
}

Future<void> editPassword(BuildContext context) {
  final has = Session.I.user?.hasPassword ?? true;
  final current = TextEditingController();
  final next = TextEditingController();
  return _editSheet(context, title: has ? 'Change password' : 'Set a password', note: has ? null : 'Then you can sign in with your email as well as with Google.', fields: (_) => [
        if (has) ...[
          Field(label: 'Current password', required: true, controller: current, obscure: true, autofill: const [AutofillHints.password]),
          // No way out of this form for someone who has forgotten it (the owner, 2026-10-16): the emailed-code reset,
          // the address already in.
          Align(
            alignment: Alignment.centerRight,
            child: TextButton(
              onPressed: () {
                Navigator.of(context).pop();
                Navigator.of(context).push(MaterialPageRoute(builder: (_) => ForgotPasswordScreen(email: Session.I.user?.email ?? '')));
              },
              child: const Text('Forgot your current password?'),
            ),
          ),
          const SizedBox(height: 4),
        ],
        Field(label: 'New password', required: true, controller: next, obscure: true, hint: 'At least 8 characters', autofill: const [AutofillHints.newPassword]),
      ], save: () {
    final problem = passwordProblem(next.text);
    if (problem != null) throw FormatException(problem);
    return Session.I.setPassword(next.text, current: has ? current.text : null);
  });
}

/// Unused here but kept with the forms: the RFQ form is quote.dart's.
void openRfq(BuildContext context) => showQuote(context);
