import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';

import '../core/offline.dart';
import '../theme.dart';
import 'ui.dart';

/// A screen that could not load for want of a connection (core/offline.dart), as Alibaba's and Flipkart's apps say it
/// (the owner, 2026-12-05): our own picture, "No internet connection", one line, and Retry; nothing stale behind it.
/// The screen loads by itself the moment the connection is back, so Retry is only for the impatient.
class NoInternet extends StatelessWidget {
  const NoInternet({super.key, required this.onRetry, this.card = false});
  final VoidCallback onRetry;

  /// On a dark screen (Top Ranking's panel): on a white card of its own.
  final bool card;

  @override
  Widget build(BuildContext context) {
    final body = _body();
    return Center(
      child: card
          ? Container(
              margin: const EdgeInsets.fromLTRB(16, 8, 16, 24),
              decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(20)),
              child: body,
            )
          : body,
    );
  }

  Widget _body() => Padding(
          padding: const EdgeInsets.fromLTRB(28, 24, 28, 28),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            SvgPicture.string(_picture, width: 170, height: 145),
            const SizedBox(height: 18),
            const Text('No internet connection', textAlign: TextAlign.center, style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800, color: C.s900)),
            const SizedBox(height: 8),
            const Text(
              "You're offline. Check your Wi-Fi or mobile data. AFFHAN loads again by itself once you're back online.",
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 14, height: 1.45, color: C.s500),
            ),
            const SizedBox(height: 20),
            SizedBox(
              width: 240,
              child: PrimaryButton(
                label: 'Retry',
                onPressed: () {
                  onRetry();
                  Offline.checkNow();
                },
              ),
            ),
          ]),
        );
}

/// The same, in one line, under a list that could not load its next page: what is above it stays.
class NoInternetLine extends StatelessWidget {
  const NoInternetLine({super.key, required this.onRetry});
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.fromLTRB(20, 14, 12, 22),
        child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [
          const Icon(Icons.wifi_off_rounded, size: 18, color: C.s500),
          const SizedBox(width: 8),
          const Text('No internet connection', style: TextStyle(fontSize: 13.5, fontWeight: FontWeight.w600, color: C.s600)),
          TextButton(
            onPressed: () {
              onRetry();
              Offline.checkNow();
            },
            child: const Text('Retry', style: TextStyle(fontWeight: FontWeight.w700, color: C.brandDark)),
          ),
        ]),
      );
}

/// A screen's failed load: [NoInternet] while the app is offline, [other] for any other failure (the website's own
/// words), changing as the connection does.
class LoadFailed extends StatelessWidget {
  const LoadFailed({super.key, required this.onRetry, required this.other, this.card = false});
  final VoidCallback onRetry;
  final Widget other;
  final bool card;

  @override
  Widget build(BuildContext context) => ValueListenableBuilder<bool>(
        valueListenable: Offline.showing,
        builder: (context, offline, _) => offline ? NoInternet(onRetry: onRetry, card: card) : other,
      );
}

/// Our own picture: a cloud on a soft circle, the Wi-Fi sign in it struck through. The brand's teals and a coral
/// stroke; no filters (flutter_svg draws none), so the shadow is a flat ellipse.
const _picture = '''
<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 200 170">
  <defs>
    <linearGradient id="ground" x1="0" y1="0" x2="0" y2="1">
      <stop offset="0" stop-color="#EEF7FA"/>
      <stop offset="1" stop-color="#D9EDF3"/>
    </linearGradient>
    <linearGradient id="sign" x1="0" y1="0" x2="1" y2="1">
      <stop offset="0" stop-color="#2BA8C4"/>
      <stop offset="1" stop-color="#176579"/>
    </linearGradient>
  </defs>
  <circle cx="100" cy="90" r="72" fill="url(#ground)"/>
  <circle cx="34" cy="58" r="3.5" fill="#BFE1EA"/>
  <circle cx="168" cy="66" r="4.5" fill="#BFE1EA"/>
  <circle cx="160" cy="138" r="3" fill="#CFE8EF"/>
  <circle cx="44" cy="128" r="2.5" fill="#CFE8EF"/>
  <ellipse cx="100" cy="140" rx="50" ry="6.5" fill="#0F3B48" fill-opacity="0.08"/>
  <g fill="#FFFFFF">
    <rect x="52" y="98" width="96" height="34" rx="17"/>
    <circle cx="78" cy="100" r="22"/>
    <circle cx="104" cy="86" r="30"/>
    <circle cx="130" cy="102" r="20"/>
  </g>
  <g fill="none" stroke="url(#sign)" stroke-linecap="round" stroke-width="7.5">
    <path d="M80.2 92.2 A28 28 0 0 1 119.8 92.2"/>
    <path d="M88 100 A17 17 0 0 1 112 100"/>
  </g>
  <circle cx="100" cy="112" r="5" fill="#176579"/>
  <path d="M82 76 L118 116" stroke="#FFFFFF" stroke-width="13" stroke-linecap="round"/>
  <path d="M82 76 L118 116" stroke="#F26B5B" stroke-width="7" stroke-linecap="round"/>
</svg>
''';
