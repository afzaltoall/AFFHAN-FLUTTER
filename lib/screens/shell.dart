import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../core/session.dart';
import '../theme.dart';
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
                    child: Center(child: i == 0 ? _HomeIcon(on: index == 0) : TabIcons.draw(items[i].$2(i == index), i == index ? C.brandDark : C.s500)),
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

/// Home's tab as Alibaba's (the owner, 2026-10-16): the house anywhere else, and on Home our own badge, the 3D
/// emblem in a ring of the brand's blues. The house turns over like a card to show it, and back on leaving.
class _HomeIcon extends StatelessWidget {
  const _HomeIcon({required this.on});
  final bool on;

  @override
  Widget build(BuildContext context) {
    return AnimatedSwitcher(
      duration: const Duration(milliseconds: 440),
      // Each face turns through its own half: the one leaving to edge-on, then the one arriving from the other edge,
      // so the turn reads as one card's.
      transitionBuilder: (child, a) => AnimatedBuilder(
        animation: a,
        child: child,
        builder: (context, child) {
          final t = Curves.easeInOutCubic.transform(const Interval(0.5, 1).transform(a.value));
          final leaving = a.status == AnimationStatus.reverse;
          return Transform(
            alignment: Alignment.center,
            transform: Matrix4.identity()
              ..setEntry(3, 2, 0.0025)
              ..rotateY((leaving ? 1 : -1) * (1 - t) * math.pi / 2),
            child: child,
          );
        },
      ),
      layoutBuilder: (current, previous) => Stack(alignment: Alignment.center, children: [...previous, ?current]),
      child: on ? const _HomeBadge(key: ValueKey('badge')) : KeyedSubtree(key: const ValueKey('house'), child: TabIcons.draw(TabIcons.home(false), C.s500)),
    );
  }
}

class _HomeBadge extends StatelessWidget {
  const _HomeBadge({super.key});
  @override
  Widget build(BuildContext context) => Container(
        width: 30,
        height: 30,
        padding: const EdgeInsets.all(1.5),
        decoration: const BoxDecoration(
          shape: BoxShape.circle,
          gradient: LinearGradient(begin: Alignment.topLeft, end: Alignment.bottomRight, colors: [C.brand, C.brandDark]),
          boxShadow: [BoxShadow(color: Color(0x3327A8C4), blurRadius: 6, offset: Offset(0, 2))],
        ),
        child: Container(
          decoration: const BoxDecoration(shape: BoxShape.circle, color: Colors.white),
          padding: const EdgeInsets.fromLTRB(3.5, 4.5, 3.5, 3.5),
          child: Image.asset('assets/images/emblem.webp', fit: BoxFit.contain, filterQuality: FilterQuality.medium),
        ),
      );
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
          style: FilledButton.styleFrom(backgroundColor: C.brandDark, minimumSize: const Size(0, 34), padding: const EdgeInsets.symmetric(horizontal: 16), textStyle: const TextStyle(fontFamily: kFont, fontSize: 13, fontWeight: FontWeight.w800)),
          onPressed: () => requireSignIn(context, 'Sign in to AFFHAN'),
          child: const Text('Sign in'),
        ),
        IconButton(onPressed: onClose, icon: const Icon(Icons.close_rounded, size: 20, color: C.s500), tooltip: 'Not now'),
      ]),
    );
  }
}
