import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/foundation.dart';
import 'package:geolocator/geolocator.dart';
import 'package:google_maps_flutter/google_maps_flutter.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'live_location.dart';

/// Shares the user's location with friends while tracking is on.
///
/// Lives outside the widget tree so tracking continues across screens.
class LocationTrackingService extends ChangeNotifier {
  LocationTrackingService._();
  static final LocationTrackingService instance = LocationTrackingService._();

  static const int _maxPathPoints = 1000;

  StreamSubscription<Position>? _positions;
  String? _userId;
  final List<LatLng> _path = [];
  LatLng? _currentPosition;

  bool get isTracking => _positions != null;
  LatLng? get currentPosition => _currentPosition;
  List<LatLng> get path => List.unmodifiable(_path);

  /// Resumes tracking if it was on when the app last closed.
  Future<void> initialize(String userId) async {
    if (_userId != null && _userId != userId) await stop(remember: true);
    _userId = userId;
    final prefs = await SharedPreferences.getInstance();
    if (prefs.getBool('isTracking_$userId') ?? false) await start();
  }

  Future<void> start() async {
    final userId = _userId;
    if (isTracking || userId == null) return;

    final live = liveLocationRef(FirebaseFirestore.instance, userId);
    _positions = Geolocator.getPositionStream(
      locationSettings: const LocationSettings(
        accuracy: LocationAccuracy.high,
        distanceFilter: 10,
      ),
    ).listen(
      (position) {
        final point = LatLng(position.latitude, position.longitude);
        _currentPosition = point;
        _path.add(point);
        if (_path.length > _maxPathPoints) _path.removeAt(0);
        notifyListeners();
        _save(live.set({'isSharing': true, ...locationFields(position)},
            SetOptions(merge: true)));
      },
      onError: (Object error) {
        debugPrint('Location tracking stopped: $error');
        stop();
      },
    );
    notifyListeners();

    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool('isTracking_$userId', true);
    // Earlier versions kept the location in the profile, readable by everyone.
    _save(FirebaseFirestore.instance.collection('users').doc(userId).update({
      for (final field in const [
        'lastLocation',
        'lastLocationTimestamp',
        'locationAccuracy',
        'isSharing',
      ])
        field: FieldValue.delete(),
    }));
  }

  /// Stops sharing. With [remember], tracking resumes at the next sign-in.
  Future<void> stop({bool remember = false}) async {
    final userId = _userId;
    if (!isTracking || userId == null) return;
    unawaited(_positions?.cancel());
    _positions = null;
    _path.clear();
    notifyListeners();

    _save(liveLocationRef(FirebaseFirestore.instance, userId)
        .set({'isSharing': false}, SetOptions(merge: true)));
    if (!remember) {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setBool('isTracking_$userId', false);
    }
  }

  // Not awaited by callers: offline writes complete only once reconnected.
  void _save(Future<void> write) {
    write.catchError((Object e) => debugPrint('Location not saved: $e'));
  }
}
