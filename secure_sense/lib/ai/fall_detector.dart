import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:sensors_plus/sensors_plus.dart';

import 'fall_detection_algorithm.dart';

/// Runs [FallDetectionAlgorithm] on the phone's accelerometer.
///
/// Works offline, but only while the app process is alive: Android and iOS may
/// suspend sensor delivery when the app is in the background.
class FallDetector {
  FallDetector({required this.onFall});

  final VoidCallback onFall;
  final _algorithm = FallDetectionAlgorithm();
  final _clock = Stopwatch();
  StreamSubscription<AccelerometerEvent>? _subscription;

  void start() {
    if (_subscription != null) return;
    _clock.start();
    // ~50 Hz. An impact lasts only tens of milliseconds, so slower rates miss it.
    _subscription = accelerometerEventStream(
      samplingPeriod: SensorInterval.gameInterval,
    ).listen(
      (event) {
        if (_algorithm.addSample(event.x, event.y, event.z, _clock.elapsed)) {
          onFall();
        }
      },
      onError: (Object error) => debugPrint('Accelerometer unavailable: $error'),
      cancelOnError: true,
    );
  }

  void stop() {
    _subscription?.cancel();
    _subscription = null;
    _algorithm.reset();
  }
}
