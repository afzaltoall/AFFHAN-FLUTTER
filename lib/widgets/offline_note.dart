import 'package:flutter/material.dart';

import '../core/offline.dart';
import '../theme.dart';

/// That the app is offline and shows what it saw last (core/offline.dart), as Amazon's and Flipkart's apps say it (the
/// owner, 2026-12-05): a slim dark bar over the tabs, in place of an error where the products were. Gone the moment
/// AFFHAN answers again; a tap asks at once.
class OfflineNote extends StatelessWidget {
  const OfflineNote({super.key});

  @override
  Widget build(BuildContext context) => ValueListenableBuilder<bool>(
        valueListenable: Offline.showing,
        builder: (context, offline, _) => AnimatedSize(
          duration: const Duration(milliseconds: 180),
          curve: Curves.easeOut,
          alignment: Alignment.bottomCenter,
          child: !offline
              ? const SizedBox(width: double.infinity)
              : Material(
                  color: C.s800,
                  child: InkWell(
                    onTap: Offline.checkNow,
                    child: const Padding(
                      padding: EdgeInsets.fromLTRB(16, 9, 16, 9),
                      child: Row(children: [
                        Icon(Icons.cloud_off_rounded, size: 18, color: Colors.white),
                        SizedBox(width: 10),
                        Expanded(
                          child: Text(
                            "You're offline. Showing what you saw last.",
                            style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: Colors.white),
                          ),
                        ),
                        SizedBox(width: 8),
                        Text('Retry', style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: Color(0xFF7DD3FC))),
                      ]),
                    ),
                  ),
                ),
        ),
      );
}
