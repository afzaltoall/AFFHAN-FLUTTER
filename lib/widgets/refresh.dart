import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../theme.dart';

/// Pull to refresh with AFFHAN's own mark, as Alibaba's app pulls with its logo (the owner, 2026-10-16): the logo
/// comes down with the finger in a white disc, a teal ring filling as it nears the point of release; let go past
/// it and the ring turns while the page reloads, the page held down under it until it is done.
///
/// The scroll view inside must use [AffhanRefresh.physics], which lets the top be pulled past (Android otherwise
/// stops dead at the top and gives nothing to pull).
class AffhanRefresh extends StatefulWidget {
  const AffhanRefresh({super.key, required this.onRefresh, required this.child});
  final Future<void> Function() onRefresh;
  final Widget child;

  static const physics = BouncingScrollPhysics(parent: AlwaysScrollableScrollPhysics());

  @override
  State<AffhanRefresh> createState() => _AffhanRefreshState();
}

class _AffhanRefreshState extends State<AffhanRefresh> with SingleTickerProviderStateMixin {
  static const _trigger = 78.0;
  static const _hold = 64.0;
  double _pull = 0;
  bool _armed = false, _refreshing = false;
  late final AnimationController _spin = AnimationController(vsync: this, duration: const Duration(milliseconds: 850));

  @override
  void dispose() {
    _spin.dispose();
    super.dispose();
  }

  bool _onScroll(ScrollNotification n) {
    if (n.depth != 0 || n.metrics.axis != Axis.vertical) return false;
    final over = n.metrics.pixels < n.metrics.minScrollExtent ? n.metrics.minScrollExtent - n.metrics.pixels : 0.0;
    // The pull recorded first, and the refresh started only once this notification is done with: a page that jumps
    // to its top as it reloads (Top Ranking) sends its own notifications from inside that call, and this handler,
    // finishing after them, had put back the pull it read before the jump, leaving the mark stuck at the top (the
    // owner, 2026-10-17).
    if (over != _pull) setState(() => _pull = over);
    var start = false;
    if (n is ScrollUpdateNotification) {
      if (n.dragDetails != null) {
        _armed = over >= _trigger;
      } else if (_armed && !_refreshing) {
        start = true;
      }
    } else if (n is ScrollEndNotification && _armed && !_refreshing) {
      start = true;
    }
    if (start) {
      _armed = false;
      scheduleMicrotask(_start);
    }
    return false;
  }

  Future<void> _start() async {
    if (!mounted || _refreshing) return;
    setState(() => _refreshing = true);
    _spin.repeat();
    try {
      await widget.onRefresh();
    } finally {
      if (mounted) {
        _spin.stop();
        setState(() => _refreshing = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final shown = _refreshing ? _hold : _pull.clamp(0.0, 130.0);
    final progress = _refreshing ? 1.0 : (_pull / _trigger).clamp(0.0, 1.0);
    return Stack(children: [
      AnimatedPadding(
        duration: const Duration(milliseconds: 220),
        curve: Curves.easeOutCubic,
        padding: EdgeInsets.only(top: _refreshing ? _hold : 0),
        child: NotificationListener<ScrollNotification>(onNotification: _onScroll, child: widget.child),
      ),
      Positioned(
        top: 0,
        left: 0,
        right: 0,
        child: IgnorePointer(
          child: SizedBox(
            height: shown,
            child: shown < 8
                ? null
                : Center(
                    child: Opacity(
                      opacity: progress,
                      child: Transform.scale(
                        scale: 0.55 + 0.45 * progress,
                        child: SizedBox(
                          width: 46,
                          height: 46,
                          child: Stack(alignment: Alignment.center, children: [
                            Container(
                              width: 46,
                              height: 46,
                              decoration: const BoxDecoration(color: Colors.white, shape: BoxShape.circle, boxShadow: [BoxShadow(color: Color(0x220F172A), blurRadius: 10, offset: Offset(0, 3))]),
                            ),
                            RotationTransition(
                              turns: _spin,
                              child: CustomPaint(size: const Size(46, 46), painter: _RingPainter(_refreshing ? 0.28 : progress)),
                            ),
                            Transform.rotate(
                              angle: _refreshing ? 0 : (1 - progress) * -math.pi / 2,
                              child: Image.asset('assets/images/logo.png', width: 28, height: 28),
                            ),
                          ]),
                        ),
                      ),
                    ),
                  ),
          ),
        ),
      ),
    ]);
  }
}

class _RingPainter extends CustomPainter {
  _RingPainter(this.value);
  final double value;
  @override
  void paint(Canvas canvas, Size size) {
    final r = Rect.fromLTWH(2.5, 2.5, size.width - 5, size.height - 5);
    final p = Paint()
      ..color = C.brand
      ..style = PaintingStyle.stroke
      ..strokeWidth = 3
      ..strokeCap = StrokeCap.round;
    canvas.drawArc(r, -math.pi / 2, math.pi * 2 * value, false, p);
  }

  @override
  bool shouldRepaint(_RingPainter old) => old.value != value;
}
