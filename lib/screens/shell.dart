import 'package:flutter/material.dart';

import '../core/session.dart';
import '../theme.dart';
import '../widgets/offline_note.dart';
import '../widgets/ui.dart';
import 'auth.dart';
import 'categories.dart';
import 'home.dart';
import 'inquiries.dart';
import 'my_affhan.dart';

/// The app's frame, as the phone website's (PhoneChrome): Home, Categories, Inquiries and My AFFHAN along the
/// bottom, and, to someone not signed in, the invitation over them, which they may put away.
class Shell extends StatefulWidget {
  const Shell({super.key});
  static final tab = ValueNotifier<int>(0);
  static void go(int index) => tab.value = index;

  @override
  State<Shell> createState() => _ShellState();
}

class _ShellState extends State<Shell> {
  bool _stripDismissed = false;
  final _homeTop = ScrollController();

  @override
  void initState() {
    super.initState();
    requireSignIn = (context, why) async {
      if (Session.I.signedIn) return true;
      await Navigator.of(context, rootNavigator: true).push(MaterialPageRoute(builder: (_) => SignInScreen(reason: why), fullscreenDialog: true));
      return Session.I.signedIn;
    };
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    precacheImage(const AssetImage('assets/images/emblem.webp'), context);
  }

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<int>(
      valueListenable: Shell.tab,
      builder: (context, index, _) => PopScope(
        canPop: index == 0,
        onPopInvokedWithResult: (didPop, _) {
          if (!didPop) Shell.go(0);
        },
        child: Scaffold(
          body: IndexedStack(index: index, children: [
            HomeScreen(scroll: _homeTop),
            const CategoriesScreen(),
            const InquiriesScreen(),
            const MyAffhanScreen(),
          ]),
          bottomNavigationBar: ListenableBuilder(
            listenable: Session.I,
            builder: (context, _) => Column(mainAxisSize: MainAxisSize.min, children: [
              // Offline: the products and requests seen last, and this note over the tabs (core/offline.dart).
              const OfflineNote(),
              if (Session.I.ready && !Session.I.signedIn && !_stripDismissed && index != 3) _SignInStrip(onClose: () => setState(() => _stripDismissed = true)),
              _Tabs(index: index, onTap: (i) {
                if (i == index && i == 0 && _homeTop.hasClients) {
                  _homeTop.animateTo(0, duration: const Duration(milliseconds: 380), curve: Curves.easeOutCubic);
                }
                Shell.go(i);
              }),
            ]),
          ),
        ),
      ),
    );
  }
}

class _Tabs extends StatelessWidget {
  const _Tabs({required this.index, required this.onTap});
  final int index;
  final ValueChanged<int> onTap;

  @override
  Widget build(BuildContext context) {
    final items = [
      ('Home', TabIcons.home),
      ('Categories', TabIcons.categories),
      ('Inquiries', TabIcons.inquiries),
      ('My AFFHAN', TabIcons.me),
    ];
    return Container(
      decoration: const BoxDecoration(color: Colors.white, border: Border(top: BorderSide(color: Color(0xCCE2E8F0)))),
      padding: EdgeInsets.only(bottom: MediaQuery.paddingOf(context).bottom),
      child: SizedBox(
        height: 58,
        child: Row(children: [
          for (var i = 0; i < items.length; i++)
            Expanded(
              child: InkResponse(
                onTap: () => onTap(i),
                highlightShape: BoxShape.rectangle,
                containedInkWell: true,
                child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
                  // Every icon in a box of one height, so the names stay on one line whatever is drawn above them.
                  SizedBox(
                    height: 30,
                    child: Center(child: i == 0 && index == 0 ? const _HomeBadge() : TabIcons.draw(items[i].$2(i == index), i == index ? C.brandDark : C.s500)),
                  ),
                  const SizedBox(height: 2),
                  Text(items[i].$1, style: TextStyle(fontSize: 11, fontWeight: i == index ? FontWeight.w700 : FontWeight.w500, color: i == index ? C.brandDark : C.s500)),
                ]),
              ),
            ),
        ]),
      ),
    );
  }
}

/// Home's tab on Home, as Alibaba's turns into its logo (the owner, 2026-10-16): our 3D emblem itself, no circle
/// round it (the owner, the same day); the house anywhere else. It changes on the tap itself, with no transition (a
/// turning card read as slow motion).
class _HomeBadge extends StatelessWidget {
  const _HomeBadge();
  @override
  Widget build(BuildContext context) =>
      // The size of the icons beside it (the owner, 2026-10-17: at 32 points it read as very big). Their outlines sit
      // inside 22-point boxes; the emblem fills its own, so it is drawn a little under them.
      Image.asset('assets/images/emblem.webp', width: 24, height: 19, fit: BoxFit.contain, filterQuality: FilterQuality.medium);
}

class _SignInStrip extends StatelessWidget {
  const _SignInStrip({required this.onClose});
  final VoidCallback onClose;
  @override
  Widget build(BuildContext context) {
    return Container(
      color: const Color(0xF2FFFFFF),
      padding: const EdgeInsets.fromLTRB(16, 8, 6, 8),
      child: Row(children: [
        const Expanded(child: Text('Sign in to request quotes and track them', style: TextStyle(fontSize: 13.5, fontWeight: FontWeight.w600, color: C.s700))),
        FilledButton(
          style: FilledButton.styleFrom(backgroundColor: C.brandDark, minimumSize: const Size(0, 34), padding: const EdgeInsets.symmetric(horizontal: 16), textStyle: const TextStyle(fontFamily: kFont, fontSize: 13, fontWeight: FontWeight.w700)),
          onPressed: () => requireSignIn(context, 'Sign in to AFFHAN'),
          child: const Text('Sign in'),
        ),
        IconButton(onPressed: onClose, icon: const Icon(Icons.close_rounded, size: 20, color: C.s500), tooltip: 'Not now'),
      ]),
    );
  }
}
