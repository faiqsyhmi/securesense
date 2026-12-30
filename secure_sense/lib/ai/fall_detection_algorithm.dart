import 'dart:collection';
import 'dart:math';

/// Detects falls from raw accelerometer samples, entirely on-device.
///
/// A fall shows up as three phases in the acceleration magnitude:
/// 1. free fall: well below 1 g for a moment,
/// 2. impact: a spike within a second of the free fall,
/// 3. stillness: the person stays down, so the signal settles around 1 g.
///
/// Requiring all three keeps running, jumping and sitting down from raising
/// alarms. A dropped phone can still match, which is why the caller must give
/// the user a chance to cancel.
///
/// The thresholds are typical published values. They have not been tuned on
/// recordings from this app.
class FallDetectionAlgorithm {
  static const double gravity = 9.81;
  static const double freeFallThreshold = 0.6 * gravity;
  static const double impactThreshold = 2.5 * gravity;
  static const Duration minFreeFall = Duration(milliseconds: 80);
  static const Duration impactWindow = Duration(seconds: 1);

  /// Ignored after the impact, while the body and phone come to rest.
  static const Duration settleTime = Duration(seconds: 1);
  static const Duration stillnessWindow = Duration(seconds: 2);

  /// Give up if the person has not been still by this long after the impact.
  static const Duration maxWaitForStillness = Duration(seconds: 6);
  static const double stillnessMaxStdDev = 1.0;
  static const double stillnessMaxOffset = 2.0;

  Duration? _freeFallStart;
  Duration? _freeFallEnd;
  Duration? _impactAt;
  final Queue<(Duration, double)> _afterImpact = Queue();

  /// Feeds one sample (m/s², gravity included) taken at [time] on any monotonic
  /// clock. Returns true once, when a fall has been confirmed.
  bool addSample(double x, double y, double z, Duration time) {
    final magnitude = sqrt(x * x + y * y + z * z);

    if (_impactAt != null) return _checkStillness(magnitude, time);

    if (magnitude < freeFallThreshold) {
      _freeFallStart ??= time;
      if (time - _freeFallStart! >= minFreeFall) _freeFallEnd = time;
      return false;
    }
    _freeFallStart = null;

    final freeFallEnd = _freeFallEnd;
    if (freeFallEnd == null) return false;
    if (time - freeFallEnd > impactWindow) {
      _freeFallEnd = null;
    } else if (magnitude > impactThreshold) {
      _impactAt = time;
    }
    return false;
  }

  bool _checkStillness(double magnitude, Duration time) {
    final sinceImpact = time - _impactAt!;
    if (sinceImpact < settleTime) return false;

    _afterImpact.addLast((time, magnitude));
    // Keep the shortest run of samples that still spans the whole window.
    while (_afterImpact.length > 1 &&
        time - _afterImpact.elementAt(1).$1 >= stillnessWindow) {
      _afterImpact.removeFirst();
    }

    if (time - _afterImpact.first.$1 >= stillnessWindow && _isStill()) {
      reset();
      return true;
    }
    if (sinceImpact > maxWaitForStillness) reset();
    return false;
  }

  bool _isStill() {
    final n = _afterImpact.length;
    final mean = _afterImpact.fold(0.0, (sum, s) => sum + s.$2) / n;
    final variance =
        _afterImpact.fold(0.0, (sum, s) => sum + pow(s.$2 - mean, 2)) / n;
    return (mean - gravity).abs() < stillnessMaxOffset &&
        sqrt(variance) < stillnessMaxStdDev;
  }

  void reset() {
    _freeFallStart = null;
    _freeFallEnd = null;
    _impactAt = null;
    _afterImpact.clear();
  }
}
