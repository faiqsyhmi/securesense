import 'package:connectivity_plus/connectivity_plus.dart';
import 'dart:async';

class NetworkConnectivity {
  static Timer? _connectivityTimer;
  static String _lastStatus = 'Unknown';
  static final _controller = StreamController<String>.broadcast();
  
  /// Checks the current connectivity status with caching
  static Future<String> checkConnectivity() async {
    try {
      final List<ConnectivityResult> results = await Connectivity()
          .checkConnectivity()
          .timeout(Duration(seconds: 5));
      final ConnectivityResult result = results.isNotEmpty ? results.first : ConnectivityResult.none;
      _lastStatus = _getConnectionStatus(result);
      return _lastStatus;
    } catch (e) {
      return _lastStatus.isNotEmpty ? _lastStatus : 'No Internet Connection';
    }
  }

  /// Optimized connectivity listener with rate limiting
  static Stream<String> listenToConnectivityChanges() {
    // Cancel any existing timer
    _connectivityTimer?.cancel();
    
    // Rate limit to check every 5 seconds instead of continuous
    _connectivityTimer = Timer.periodic(Duration(seconds: 5), (timer) async {
      try {
        final status = await checkConnectivity();
        if (status != _lastStatus) {
          _lastStatus = status;
          _controller.add(status);
        }
      } catch (e) {
        // Ignore errors to prevent spam
      }
    });
    
    return _controller.stream;
  }

  /// Dispose resources
  static void dispose() {
    _connectivityTimer?.cancel();
    _controller.close();
  }

  /// Converts ConnectivityResult to a string for easier use.
  static String _getConnectionStatus(ConnectivityResult result) {
    switch (result) {
      case ConnectivityResult.mobile:
        return 'Connected to Mobile Network';
      case ConnectivityResult.wifi:
        return 'Connected to WiFi';
      case ConnectivityResult.none:
      default:
        return 'No Internet Connection';
    }
  }
}