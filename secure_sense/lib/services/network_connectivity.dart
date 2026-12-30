import 'package:connectivity_plus/connectivity_plus.dart';

/// Whether the device has a network interface that could reach the internet.
class NetworkConnectivity {
  static bool isOnlineFrom(List<ConnectivityResult> results) => results.any(
      (r) => r != ConnectivityResult.none && r != ConnectivityResult.bluetooth);

  /// Emits only when the state changes.
  static Stream<bool> get onStatusChange =>
      Connectivity().onConnectivityChanged.map(isOnlineFrom).distinct();

  static Future<bool> isOnline() async {
    try {
      return isOnlineFrom(await Connectivity().checkConnectivity());
    } catch (_) {
      return true; // Unknown: do not raise a false "offline" warning.
    }
  }
}
