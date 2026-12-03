import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';

import '../core/api.dart';
import '../core/session.dart';
import '../theme.dart';
import '../widgets/ui.dart';
import 'legal.dart';
import 'me.dart';

/// Sign in or create an account: email and password, or Google, as the website's. After a Google sign-in on an
/// account with no number, the number is asked for (the website's phone prompt), without a code.
class SignInScreen extends StatefulWidget {
  const SignInScreen({super.key, this.reason = 'Sign in to AFFHAN'});
  final String reason;
  @override
  State<SignInScreen> createState() => _SignInScreenState();
}

class _SignInScreenState extends State<SignInScreen> {
  bool _create = false, _busy = false, _google = false, _hide = true;
  final _first = TextEditingController();
  final _last = TextEditingController();
  final _email = TextEditingController();
  final _password = TextEditingController();
  String? _error;

  // The agreement's two documents, each a press away (2026-12-03): they had been plain words that opened nothing.
  late final _termsTap = TapGestureRecognizer()..onTap = () => openLegal(context, LegalDoc.terms);
  late final _privacyTap = TapGestureRecognizer()..onTap = () => openLegal(context, LegalDoc.privacy);

  @override
  void dispose() {
    _termsTap.dispose();
    _privacyTap.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    final email = _email.text.trim();
    final pw = _password.text;
    if (!RegExp(r'^[^\s@]+@[^\s@]+\.[^\s@]+$').hasMatch(email)) return setState(() => _error = 'Enter a valid email address.');
    if (_create) {
      if (_first.text.trim().isEmpty) return setState(() => _error = 'Enter your first name.');
      final problem = passwordProblem(pw);
      if (problem != null) return setState(() => _error = problem);
    } else if (pw.isEmpty) {
      return setState(() => _error = 'Enter your password.');
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      if (_create) {
        await Session.I.register(_first.text, _last.text, email, pw);
      } else {
        await Session.I.signIn(email, pw);
      }
      if (mounted) Navigator.pop(context);
    } on ApiException catch (e) {
      if (mounted) setState(() => _error = e.message);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _withGoogle() async {
    setState(() {
      _google = true;
      _error = null;
    });
    try {
      final ok = await Session.I.signInWithGoogle();
      if (!ok || !mounted) return;
      if (Session.I.user?.phone == null) await editPhone(context, firstTime: true);
      if (mounted) Navigator.pop(context);
    } on ApiException catch (e) {
      if (mounted) setState(() => _error = e.message);
    } finally {
      if (mounted) setState(() => _google = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.white,
      appBar: AppBar(leading: const CloseButton()),
      body: SafeArea(
        top: false,
        child: ListView(padding: const EdgeInsets.fromLTRB(24, 0, 24, 24), children: [
          Center(child: Image.asset('assets/images/logo.png', width: 64, height: 64)),
          const SizedBox(height: 14),
          Text(_create ? 'Create your account' : 'Sign in', textAlign: TextAlign.center, style: const TextStyle(fontSize: 24, fontWeight: FontWeight.w700, color: C.s900, letterSpacing: -0.3)),
          const SizedBox(height: 4),
          Text(_create ? 'One screen, and you are in — no code to wait for.' : widget.reason, textAlign: TextAlign.center, style: const TextStyle(fontSize: 14, color: C.s500)),
          const SizedBox(height: 24),
          SizedBox(
            height: 50,
            child: OutlinedButton(
              style: OutlinedButton.styleFrom(side: const BorderSide(color: C.s200), shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)), foregroundColor: C.s800, textStyle: const TextStyle(fontFamily: kFont, fontSize: 15, fontWeight: FontWeight.w700)),
              onPressed: _google || _busy ? null : _withGoogle,
              child: _google
                  ? const SizedBox(width: 22, height: 22, child: CircularProgressIndicator(strokeWidth: 2.4))
                  : Row(mainAxisAlignment: MainAxisAlignment.center, children: [
                      Container(width: 22, height: 22, alignment: Alignment.center, child: const Text('G', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w700, color: Color(0xFF4285F4)))),
                      const SizedBox(width: 10),
                      const Text('Continue with Google'),
                    ]),
            ),
          ),
          const SizedBox(height: 18),
          const Row(children: [Expanded(child: Divider(color: C.s200)), Padding(padding: EdgeInsets.symmetric(horizontal: 12), child: Text('OR', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, letterSpacing: 1, color: C.s400))), Expanded(child: Divider(color: C.s200))]),
          const SizedBox(height: 18),
          AutofillGroup(
            child: Column(children: [
              if (_create) ...[
                Row(children: [
                  Expanded(child: Field(label: 'First name', required: true, controller: _first, capital: TextCapitalization.words, autofill: const [AutofillHints.givenName], action: TextInputAction.next)),
                  const SizedBox(width: 10),
                  Expanded(child: Field(label: 'Last name', controller: _last, capital: TextCapitalization.words, autofill: const [AutofillHints.familyName], action: TextInputAction.next)),
                ]),
                const SizedBox(height: 14),
              ],
              Field(label: 'Email', required: true, controller: _email, keyboard: TextInputType.emailAddress, autofill: const [AutofillHints.email], action: TextInputAction.next, hint: 'name@company.com'),
              const SizedBox(height: 14),
              Field(
                label: 'Password',
                required: true,
                controller: _password,
                obscure: _hide,
                autofill: [_create ? AutofillHints.newPassword : AutofillHints.password],
                action: TextInputAction.done,
                hint: _create ? 'At least 8 characters' : null,
                suffix: IconButton(tooltip: _hide ? 'Show password' : 'Hide password', onPressed: () => setState(() => _hide = !_hide), icon: Icon(_hide ? Icons.visibility_outlined : Icons.visibility_off_outlined, color: C.s500)),
              ),
            ]),
          ),
          if (!_create)
            Align(
              alignment: Alignment.centerRight,
              child: TextButton(onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (_) => ForgotPasswordScreen(email: _email.text.trim()))), child: const Text('Forgot password?')),
            ),
          if (_error != null) Padding(padding: const EdgeInsets.only(top: 8, bottom: 4), child: Text(_error!, style: const TextStyle(fontSize: 13.5, color: Color(0xFFDC2626)))),
          const SizedBox(height: 12),
          PrimaryButton(label: _create ? 'Create account' : 'Sign in', busy: _busy, onPressed: _google ? null : _submit),
          const SizedBox(height: 14),
          Row(mainAxisAlignment: MainAxisAlignment.center, children: [
            Text(_create ? 'Already have an account?' : 'New to AFFHAN?', style: const TextStyle(color: C.s500)),
            TextButton(onPressed: () => setState(() {
                  _create = !_create;
                  _error = null;
                }), child: Text(_create ? 'Sign in' : 'Create an account')),
          ]),
          const SizedBox(height: 8),
          // C.s500 on white is 4.8:1; the s400 it had was 2.6:1, under the 4.5:1 that text needs.
          Text.rich(
            TextSpan(text: 'By continuing you agree to our ', children: [
              TextSpan(text: 'Terms & Conditions', style: _link, recognizer: _termsTap),
              const TextSpan(text: ' and '),
              TextSpan(text: 'Privacy Policy', style: _link, recognizer: _privacyTap),
              const TextSpan(text: '.'),
            ]),
            textAlign: TextAlign.center,
            style: const TextStyle(fontSize: 12.5, height: 1.5, color: C.s500),
          ),
        ]),
      ),
    );
  }
}

/// A link in the agreement line: the teal of the app's links, underlined, so it reads as one without its colour.
const _link = TextStyle(fontWeight: FontWeight.w600, color: C.brandDark, decoration: TextDecoration.underline, decorationColor: C.brandDark);

/// The website's password rule (lib/password-rules.ts): 8 to 200 characters, two kinds of character mixed.
String? passwordProblem(String p) {
  if (p.isEmpty) return 'Choose a password.';
  if (p.length < 8) return 'Use at least 8 characters.';
  if (p.length > 200) return 'That password is too long.';
  final kinds = [RegExp(r'[a-z]'), RegExp(r'[A-Z]'), RegExp(r'\d'), RegExp(r'[^A-Za-z0-9]')].where((r) => r.hasMatch(p)).length;
  if (kinds < 2) return 'Mix letters with numbers or symbols.';
  return null;
}

/// Reset by a code sent to the email: ask, enter the code, choose the new password.
class ForgotPasswordScreen extends StatefulWidget {
  const ForgotPasswordScreen({super.key, this.email = ''});
  final String email;
  @override
  State<ForgotPasswordScreen> createState() => _ForgotPasswordScreenState();
}

class _ForgotPasswordScreenState extends State<ForgotPasswordScreen> {
  late final _email = TextEditingController(text: widget.email);
  final _code = TextEditingController();
  final _password = TextEditingController();
  int _step = 0;
  String? _token, _error, _info;
  bool _busy = false;

  Future<void> _run(Future<void> Function() f) async {
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await f();
    } on ApiException catch (e) {
      if (mounted) setState(() => _error = e.message);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: pageBar('Reset your password'),
      body: ListView(padding: EdgeInsets.fromLTRB(24, 24, 24, 24 + MediaQuery.viewPaddingOf(context).bottom), children: [
        Text(['Enter the email on your account and we will send you a 6-digit code.', 'Enter the code we sent to ${_email.text.trim()}.', 'Choose your new password.'][_step], style: const TextStyle(fontSize: 15, height: 1.5, color: C.s600)),
        if (_info != null) Padding(padding: const EdgeInsets.only(top: 10), child: Text(_info!, style: const TextStyle(fontSize: 13.5, color: C.brandDark, fontWeight: FontWeight.w600))),
        const SizedBox(height: 20),
        if (_step == 0) Field(label: 'Email', required: true, controller: _email, keyboard: TextInputType.emailAddress, autofill: const [AutofillHints.email]),
        if (_step == 1) Field(label: 'Code', required: true, controller: _code, keyboard: TextInputType.number, autofill: const [AutofillHints.oneTimeCode], hint: '6 digits'),
        if (_step == 2) Field(label: 'New password', required: true, controller: _password, obscure: true, autofill: const [AutofillHints.newPassword], hint: 'At least 8 characters'),
        if (_error != null) Padding(padding: const EdgeInsets.only(top: 12), child: Text(_error!, style: const TextStyle(fontSize: 13.5, color: Color(0xFFDC2626)))),
        const SizedBox(height: 22),
        PrimaryButton(
          label: ['Send code', 'Continue', 'Save new password'][_step],
          busy: _busy,
          onPressed: () => _run(() async {
            if (_step == 0) {
              final msg = await Session.I.requestReset(_email.text);
              setState(() {
                _info = msg;
                _step = 1;
              });
            } else if (_step == 1) {
              _token = await Session.I.verifyReset(_email.text, _code.text);
              setState(() {
                _info = null;
                _step = 2;
              });
            } else {
              final problem = passwordProblem(_password.text);
              if (problem != null) return setState(() => _error = problem);
              await Session.I.resetPassword(_email.text, _token!, _password.text);
              if (!context.mounted) return;
              toast(context, 'Password changed. Sign in with your new password.');
              Navigator.pop(context);
            }
          }),
        ),
      ]),
    );
  }
}
