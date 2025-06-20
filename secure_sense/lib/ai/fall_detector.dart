import 'dart:async';
import 'dart:convert';
import 'dart:math';
import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'package:audioplayers/audioplayers.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:secure_sense/ai/emergency_screen.dart';
import 'package:sensors_plus/sensors_plus.dart';

final GlobalKey<NavigatorState> navigatorKey = GlobalKey<NavigatorState>();

class FallDetector {
  static const String _serverUrl = 'http://192.168.0.105:5000/predict';
  static const int _requiredAccelSamples = 3;
  static const int _requiredGyroSamples = 2;
  static const double _confidenceThreshold = 0.5;
  static const Duration _cooldownDuration = Duration(seconds: 30);
  static const Duration _checkInterval = Duration(milliseconds: 500); // Rate limiting

  final List<double> _accelBuffer = [];
  final List<double> _gyroBuffer = [];
  final AudioPlayer _audioPlayer = AudioPlayer();
  bool _inCooldown = false;
  bool _isProcessing = false; // Prevent concurrent processing
  StreamSubscription<AccelerometerEvent>? _accelSubscription;
  StreamSubscription<GyroscopeEvent>? _gyroSubscription;
  Timer? _checkTimer;
  DateTime _lastCheck = DateTime.now();

  Future<void> _checkPermissions() async {
    final status = await [
      Permission.sensors,
      Permission.activityRecognition,
    ].request();
    
    if (status[Permission.sensors]!.isDenied ||
        status[Permission.activityRecognition]!.isDenied) {
      throw Exception('Required sensor permissions not granted');
    }
  }

Future<void> startMonitoring() async {
  await _checkPermissions();
  
  try {
    await _audioPlayer.setSource(AssetSource('sounds/alarm.mp3'));
  } catch (e) {
    debugPrint('Error loading audio: $e');
  }
  
  // Use lower frequency sensor sampling to reduce CPU load
  _accelSubscription = accelerometerEventStream(
    samplingPeriod: SensorInterval.normalInterval, // Reduce frequency
  ).listen((event) {
    _addSensorData(event.x, event.y, event.z, isAccel: true);
  });
  
  _gyroSubscription = gyroscopeEventStream(
    samplingPeriod: SensorInterval.normalInterval, // Reduce frequency
  ).listen((event) {
    _addSensorData(event.x, event.y, event.z, isAccel: false);
  });

  // Increased interval to reduce processing load
  _checkTimer = Timer.periodic(Duration(seconds: 1), (_) => _periodicFallCheck());
}

  Future<void> stopMonitoring() async {
    await _accelSubscription?.cancel();
    await _gyroSubscription?.cancel();
    _checkTimer?.cancel();
    
    try {
      await _audioPlayer.stop();
    } catch (e) {
      debugPrint('Error stopping audio: $e');
    }
    
    _accelBuffer.clear();
    _gyroBuffer.clear();
    _isProcessing = false;
  }

  void _addSensorData(double x, double y, double z, {required bool isAccel}) {
    final buffer = isAccel ? _accelBuffer : _gyroBuffer;
    buffer.addAll([x, y, z]);
    
    // Keep buffer size manageable
    final maxSize = isAccel ? 30 : 20; // Reduced buffer sizes
    if (buffer.length > maxSize) {
      buffer.removeRange(0, buffer.length - maxSize);
    }
  }

  // NEW: Periodic checking instead of on every sensor event
  void _periodicFallCheck() {
    if (_isProcessing || _inCooldown) return;
    
    // Only check if we have enough data
    if (_accelBuffer.length >= _requiredAccelSamples * 3 &&
        _gyroBuffer.length >= _requiredGyroSamples * 3) {
      _checkForFall();
    }
  }

  double _calculateStdDev(List<double> values) {
    if (values.isEmpty) return 0.0;
    final mean = values.reduce((a, b) => a + b) / values.length;
    final variance = values.map((x) => pow(x - mean, 2)).reduce((a, b) => a + b) / values.length;
    return sqrt(variance);
  }

  double _calculateMean(List<double> values) {
    if (values.isEmpty) return 0.0;
    return values.reduce((a, b) => a + b) / values.length;
  }

  Future<void> _checkForFall() async {
    if (_isProcessing || _inCooldown) return;
    
    // Rate limiting: Don't check more than once every 500ms
    final now = DateTime.now();
    if (now.difference(_lastCheck) < _checkInterval) return;
    
    _lastCheck = now;
    _isProcessing = true;

    try {
      final features = _extractFeatures();
      if (features == null) return;

      // FIXED: Proper timeout with cancellation
      final response = await _makeRequestWithTimeout(features);
      
      if (response != null) {
        _handleResponse(response);
      }
    } catch (e) {
      debugPrint("Error in fall detection: $e");
    } finally {
      _isProcessing = false;
    }
  }

  List<double>? _extractFeatures() {
    if (_accelBuffer.length < 9 || _gyroBuffer.length < 6) return null;

    try {
      return [
        sqrt(pow(_accelBuffer[_accelBuffer.length - 1], 2) +
            pow(_accelBuffer[_accelBuffer.length - 2], 2) +
            pow(_accelBuffer[_accelBuffer.length - 3], 2)),
        sqrt(pow(_gyroBuffer[_gyroBuffer.length - 1], 2) +
            pow(_gyroBuffer[_gyroBuffer.length - 2], 2) +
            pow(_gyroBuffer[_gyroBuffer.length - 3], 2)),
        _accelBuffer[_accelBuffer.length - 1] - _accelBuffer[_accelBuffer.length - 4],
        _accelBuffer[_accelBuffer.length - 2] - _accelBuffer[_accelBuffer.length - 5],
        _accelBuffer[_accelBuffer.length - 3] - _accelBuffer[_accelBuffer.length - 6],
        _calculateStdDev(_accelBuffer.sublist(max(0, _accelBuffer.length - 9))),
        _calculateMean(_gyroBuffer.sublist(max(0, _gyroBuffer.length - 6))),
      ];
    } catch (e) {
      debugPrint("Error extracting features: $e");
      return null;
    }
  }

  // FIXED: Proper timeout implementation
  Future<http.Response?> _makeRequestWithTimeout(List<double> features) async {
    try {
      final response = await http.post(
        Uri.parse(_serverUrl),
        headers: {'Content-Type': 'application/json'},
        body: json.encode({'features': features}),
      ).timeout(
        const Duration(seconds: 5),
        onTimeout: () {
          debugPrint("Request timeout - server took too long");
          return http.Response('{"error": "timeout"}', 408);
        },
      );
      
      return response;
    } catch (e) {
      debugPrint("Network error: $e");
      return null;
    }
  }

  void _handleResponse(http.Response response) {
    if (response.statusCode == 200) {
      try {
        final result = json.decode(response.body);
        
        // Handle different response formats
        bool isFall = false;
        double confidence = 0.0;
        
        if (result.containsKey('is_fall')) {
          isFall = result['is_fall'] == true;
          confidence = (result['confidence'] ?? 0.0).toDouble();
        } else if (result.containsKey('prediction')) {
          isFall = result['prediction'] == 1;
          confidence = (result['confidence'] ?? 0.0).toDouble();
        }
        
        if (isFall && confidence > _confidenceThreshold) {
          _triggerEmergency();
        }
      } catch (e) {
        debugPrint("Error parsing response: $e");
      }
    } else if (response.statusCode == 408) {
      debugPrint("Server timeout occurred");
    } else {
      debugPrint("Server error: ${response.statusCode}");
    }
  }

  void _triggerEmergency() async {
    if (_inCooldown) return;

    _inCooldown = true;
    debugPrint("EMERGENCY: Fall detected!");

    try {
      // Play alarm sound
      await _audioPlayer.setReleaseMode(ReleaseMode.loop);
      await _audioPlayer.resume();

      // Navigate to emergency screen
      if (navigatorKey.currentState?.mounted ?? false) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          navigatorKey.currentState?.pushAndRemoveUntil(
            MaterialPageRoute(builder: (_) => const EmergencyScreen()),
            (route) => false,
          );
        });
      }

      // Setup cooldown
      Timer(_cooldownDuration, () async {
        try {
          await _audioPlayer.stop();
          await _audioPlayer.setReleaseMode(ReleaseMode.release);
        } catch (e) {
          debugPrint('Error stopping audio: $e');
        } finally {
          _inCooldown = false;
        }
      });
    } catch (e) {
      debugPrint('Error in emergency trigger: $e');
      _inCooldown = false;
    }
  }

  void dispose() {
    stopMonitoring();
    _audioPlayer.dispose();
  }
}