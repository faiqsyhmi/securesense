// ignore_for_file: avoid_print

import 'package:vibration/vibration.dart';

/// A service to handle device vibration functionality.
class VibrationService {
  /// Checks if the device supports vibration.
  ///
  /// Returns `true` if the device has a vibrator, otherwise `false`.
  static Future<bool> canVibrate() async {
    try {
      final hasVibrator = await Vibration.hasVibrator();
      return hasVibrator;
    } catch (e) {
      // Log any errors for debugging purposes
      print('Error checking vibration support: $e');
      return false;
    }
  }

  /// Triggers a simple vibration for a specified duration in milliseconds.
  ///
  /// [duration] specifies the vibration duration in milliseconds.
  /// Defaults to 500ms if no value is provided.
  static void vibrate({int duration = 500}) {
    if (duration <= 0) {
      print('Invalid duration: $duration. Vibration duration must be positive.');
      return;
    }

    Vibration.vibrate(duration: duration);
  }

  /// Triggers a pattern-based vibration with alternating on/off intervals.
  ///
  /// [pattern] defines the vibration intervals in milliseconds.
  /// Example: `[0, 500, 200, 500]` means:
  /// - Wait 0ms, vibrate for 500ms, pause for 200ms, then vibrate for 500ms.
  ///
  /// Throws an error if the pattern is invalid or empty.
  static void vibratePattern(List<int> pattern) {
    if (pattern.isEmpty) {
      throw ArgumentError('Vibration pattern cannot be empty.');
    }

    if (pattern.any((interval) => interval < 0)) {
      throw ArgumentError('Vibration pattern intervals must be non-negative.');
    }

    Vibration.vibrate(pattern: pattern);
  }

  /// Cancels any ongoing vibration.
  ///
  /// This method ensures that vibrations are stopped immediately.
  static void cancelVibration() {
    Vibration.cancel();
  }
}