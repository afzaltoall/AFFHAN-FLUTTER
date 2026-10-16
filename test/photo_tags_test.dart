import 'dart:ui';

import 'package:affhan_app/screens/search.dart';
import 'package:flutter_test/flutter_test.dart';

// The owner's photo of 2026-10-16, as near as its screenshot shows it: a laptop, a phone at its corner, a notebook
// under it, on a stage held to 42% of the screen's height. Every label must be placed, inside the stage, on one
// line and clear of the others.
void main() {
  const sizes = [Size(59, 18), Size(84, 18), Size(71, 18)];
  const boxes = [
    [0.0, 80.0, 560.0, 850.0], // laptop
    [80.0, 770.0, 300.0, 950.0], // smartphone
    [470.0, 260.0, 960.0, 830.0], // notebook
  ];

  for (final (w, h) in const [(288.0, 384.0), (380.0, 506.0), (240.0, 320.0)]) {
    for (var active = 0; active < 3; active++) {
      test('stage ${w}x$h, item $active chosen', () {
        final spots = placePhotoTags(sizes, boxes, w, h, active);
        final rects = <Rect>[];
        for (var i = 0; i < 3; i++) {
          expect(spots[i], isNotNull, reason: 'label $i placed');
          final r = spots[i]! & sizes[i];
          expect(r.left >= 0 && r.top >= 0 && r.right <= w && r.bottom <= h, isTrue, reason: 'label $i inside: $r');
          rects.add(r);
        }
        for (var i = 0; i < 3; i++) {
          for (var k = i + 1; k < 3; k++) {
            expect(rects[i].overlaps(rects[k]), isFalse, reason: 'labels $i and $k apart: ${rects[i]} ${rects[k]}');
          }
        }
      });
    }
  }

  test('labels stay put as the choice moves, when there is room', () {
    final a = placePhotoTags(sizes, boxes, 288, 384, 0);
    final b = placePhotoTags(sizes, boxes, 288, 384, 1);
    expect(a, b);
  });
}
