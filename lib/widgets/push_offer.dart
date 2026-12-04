import 'package:flutter/material.dart';

import '../core/push.dart';
import '../core/session.dart';
import '../theme.dart';

/// On the receipt of a request, the moment it means something: be told when the team replies (core/push.dart). Shown
/// only while notifications are not on for a signed-in customer; once they are, it is gone.
class PushOffer extends StatelessWidget {
  const PushOffer({super.key});

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<PushState>(
      valueListenable: Push.state,
      builder: (context, state, _) {
        final offer = Push.available && Session.I.signedIn && (state == PushState.notAsked || state == PushState.off);
        return AnimatedSize(
          duration: const Duration(milliseconds: 220),
          curve: Curves.easeOutCubic,
          child: !offer
              ? const SizedBox(width: double.infinity)
              : Container(
                  margin: const EdgeInsets.only(top: 16),
                  padding: const EdgeInsets.fromLTRB(14, 8, 4, 8),
                  decoration: BoxDecoration(
                    color: C.s50,
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(color: C.s100),
                  ),
                  child: Row(
                    children: [
                      const Icon(Icons.notifications_none_rounded, size: 22, color: C.receipt),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Text(
                          state == PushState.off
                              ? 'Notifications are off for AFFHAN. Turn them on to know when our team replies.'
                              : 'Get a notification when our team replies.',
                          style: const TextStyle(fontSize: 13.5, height: 1.35, color: C.s700),
                        ),
                      ),
                      TextButton(
                        onPressed: Push.turnOn,
                        style: TextButton.styleFrom(
                          foregroundColor: C.receipt,
                          textStyle: const TextStyle(fontFamily: kFont, fontSize: 14, fontWeight: FontWeight.w700),
                        ),
                        child: const Text('Turn on'),
                      ),
                    ],
                  ),
                ),
        );
      },
    );
  }
}
