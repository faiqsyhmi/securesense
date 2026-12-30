import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:secure_sense/ai/fall_detection_algorithm.dart';

const g = FallDetectionAlgorithm.gravity;

/// Feeds (milliseconds, magnitude in g) segments at 50 Hz with sensor noise and
/// returns how many falls were reported.
int run(List<(int, double)> segments, {int periodMs = 20, double noise = 0.02}) {
  final algorithm = FallDetectionAlgorithm();
  final random = Random(1);
  var time = Duration.zero;
  var falls = 0;
  for (final (duration, magnitude) in segments) {
    for (var t = 0; t < duration; t += periodMs) {
      final value = (magnitude + (random.nextDouble() - 0.5) * noise) * g;
      if (algorithm.addSample(0, 0, value, time)) falls++;
      time += Duration(milliseconds: periodMs);
    }
  }
  return falls;
}

void main() {
  test('detects free fall, impact, then stillness, exactly once', () {
    expect(run([(2000, 1), (400, 0.2), (60, 4), (5000, 1)]), 1);
  });

  test('works at other sampling rates', () {
    expect(run([(2000, 1), (400, 0.2), (60, 4), (5000, 1)], periodMs: 10), 1);
    expect(run([(2000, 1), (400, 0.2), (60, 4), (5000, 1)], periodMs: 7), 1);
  });

  test('detects a second fall later on', () {
    const fall = [(400, 0.2), (60, 4.0), (5000, 1.0)];
    expect(run([(1000, 1), ...fall, ...fall]), 2);
  });

  test('a phone at rest is not a fall', () {
    expect(run([(60000, 1)]), 0);
  });

  test('impact without free fall is not a fall', () {
    expect(run([(2000, 1), (60, 4), (5000, 1)]), 0);
  });

  test('free fall without impact is not a fall', () {
    expect(run([(2000, 1), (400, 0.2), (8000, 1)]), 0);
  });

  test('impact long after free fall is not a fall', () {
    expect(run([(2000, 1), (400, 0.2), (1500, 1), (60, 4), (5000, 1)]), 0);
  });

  test('a momentary dip is not free fall', () {
    expect(run([(2000, 1), (40, 0.2), (60, 4), (5000, 1)]), 0);
  });

  test('jumping and running on is not a fall', () {
    final strides = [
      for (var i = 0; i < 40; i++) ...[(150, 0.3), (60, 3.0), (150, 1.2)],
    ];
    expect(run(strides), 0);
  });
}
