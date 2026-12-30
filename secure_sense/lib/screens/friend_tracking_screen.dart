import 'dart:async';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'package:google_maps_flutter/google_maps_flutter.dart';
import 'package:geolocator/geolocator.dart';

import '../services/live_location.dart';

// Color scheme
const Color _primaryColor = Color(0xFF6C63FF);
const Color _accentColor = Color(0xFF00D1FF);
const Color _darkColor = Color(0xFF1A1A2E);

class FriendTrackingScreen extends StatefulWidget {
  final String userId;
  final LatLng? initialPosition;

  /// Set when opened from an SOS: marks [initialPosition] with this name.
  final String? sosContactName;
  
  const FriendTrackingScreen({
    super.key, 
    required this.userId,
    this.initialPosition,
    this.sosContactName,
  });

  @override
  FriendTrackingScreenState createState() => FriendTrackingScreenState();
}

class FriendTrackingScreenState extends State<FriendTrackingScreen> {
  GoogleMapController? _mapController;
  final Set<Marker> _friendMarkers = {};
  final Set<Circle> _accuracyCircles = {};
  bool _isLoading = true;
  bool _mapReady = false;
  LatLng? _userLocation;
  static const int _maxLocationAgeMinutes = 15;
  static const Duration _retryInterval = Duration(seconds: 30);

  StreamSubscription? _friendsListSubscription;
  final Map<String, StreamSubscription> _locationSubscriptions = {};
  final Map<String, String> _friendNames = {};
  Timer? _retryTimer;

  CollectionReference<Map<String, dynamic>> get _users =>
      FirebaseFirestore.instance.collection('users');

  @override
  void initState() {
    super.initState();
    final sosPosition = widget.initialPosition;
    if (sosPosition != null) {
      _friendMarkers.add(Marker(
        markerId: const MarkerId('sos'),
        position: sosPosition,
        infoWindow: InfoWindow(
            title: widget.sosContactName ?? 'SOS',
            snippet: 'Location when the alert was sent'),
      ));
    }
    _listenToFriends();
    _getCurrentLocation();
    _startMapTimeout();
    // Access is refused while a friend is not sharing, which ends the listener.
    // Ask again now and then so they appear once they start.
    _retryTimer = Timer.periodic(_retryInterval, (_) => _listenToLocations());
  }

  Future<void> _getCurrentLocation() async {
    try {
      final position = await Geolocator.getCurrentPosition(
        locationSettings:
            const LocationSettings(accuracy: LocationAccuracy.high),
      );
      if (mounted) {
        setState(() {
          _userLocation = LatLng(position.latitude, position.longitude);
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() => _isLoading = false);
      }
    }
  }

  void _listenToFriends() {
    _friendsListSubscription =
        _users.doc(widget.userId).collection('friends').snapshots().listen(
      (snapshot) {
        final ids = snapshot.docs.map((doc) => doc.id).toSet();
        for (final id in _friendNames.keys.toSet().difference(ids)) {
          _friendNames.remove(id);
          _locationSubscriptions.remove(id)?.cancel();
          _removeFriendMarker(id);
        }
        for (final id in ids.difference(_friendNames.keys.toSet())) {
          _friendNames[id] = 'Friend';
          _loadName(id);
        }
        _listenToLocations();
      },
      onError: (Object e) => debugPrint('Friends list unavailable: $e'),
    );
  }

  Future<void> _loadName(String friendId) async {
    try {
      final data = (await _users.doc(friendId).get()).data();
      final name = data?['fullName'] ?? data?['name'];
      if (name is String && name.isNotEmpty) _friendNames[friendId] = name;
    } catch (e) {
      debugPrint('Friend name unavailable: $e');
    }
  }

  /// Subscribes to every friend that has no working listener.
  void _listenToLocations() {
    if (!mounted) return;
    for (final id in _friendNames.keys) {
      if (_locationSubscriptions.containsKey(id)) continue;
      _locationSubscriptions[id] =
          liveLocationRef(FirebaseFirestore.instance, id).snapshots().listen(
        (snapshot) => _handleFriendUpdate(id, snapshot.data()),
        onError: (Object _) {
          _locationSubscriptions.remove(id)?.cancel();
          _removeFriendMarker(id);
        },
      );
    }
  }

  void _handleFriendUpdate(String friendId, Map<String, dynamic>? data) {
    final geoPoint = data?['location'];
    // Null for a moment on the writing device only; a friend always sees a value.
    final timestamp = (data?['updatedAt'] as Timestamp?)?.toDate();
    final visible = data?['isSharing'] == true || data?['sosActive'] == true;
    if (!visible || geoPoint is! GeoPoint || _isLocationStale(timestamp)) {
      _removeFriendMarker(friendId);
      return;
    }
    _updateFriendMarker(friendId, geoPoint, _parseAccuracy(data?['accuracy']),
        _friendNames[friendId], timestamp);
  }

  bool _isLocationStale(DateTime? timestamp) {
    if (timestamp == null) return true;
    final age = DateTime.now().difference(timestamp);
    return age.inMinutes > _maxLocationAgeMinutes;
  }

  double _parseAccuracy(dynamic rawAccuracy) {
    try {
      return (rawAccuracy is num) ? rawAccuracy.toDouble() : 50.0;
    } catch (e) {
      return 50.0;
    }
  }

  void _updateFriendMarker(String friendId, GeoPoint geoPoint, double accuracy,
      String? name, DateTime? timestamp) {
    final position = LatLng(geoPoint.latitude, geoPoint.longitude);

    final marker = Marker(
      markerId: MarkerId(friendId),
      position: position,
      infoWindow: InfoWindow(
        title: name ?? 'Friend',
        snippet: 'Accuracy: ${accuracy.toStringAsFixed(1)}m\nUpdated: ${_formatTime(timestamp)}',
      ),
      icon: BitmapDescriptor.defaultMarkerWithHue(BitmapDescriptor.hueViolet),
    );

    final circle = Circle(
      circleId: CircleId(friendId),
      center: position,
      radius: accuracy,
      fillColor: _primaryColor.withValues(alpha: 0.2),
      strokeColor: _primaryColor,
      strokeWidth: 1,
    );

    if (mounted) {
      setState(() {
        _friendMarkers.removeWhere((m) => m.markerId.value == friendId);
        _accuracyCircles.removeWhere((c) => c.circleId.value == friendId);
        _friendMarkers.add(marker);
        _accuracyCircles.add(circle);
        _isLoading = false;
      });
    }
  }

  void _removeFriendMarker(String friendId) {
    if (mounted) {
      setState(() {
        _friendMarkers.removeWhere((m) => m.markerId.value == friendId);
        _accuracyCircles.removeWhere((c) => c.circleId.value == friendId);
      });
    }
  }

  String _formatTime(DateTime? timestamp) {
    if (timestamp == null) return 'Unknown';
    final now = DateTime.now();
    final difference = now.difference(timestamp);

    if (difference.inSeconds < 60) return 'Just now';
    if (difference.inMinutes < 60) return '${difference.inMinutes}m ago';
    if (difference.inHours < 24) return '${difference.inHours}h ago';
    return '${difference.inDays}d ago';
  }

  void _zoomToUserLocation() {
    if (_userLocation != null && _mapController != null && mounted) {
      _mapController!.animateCamera(
        CameraUpdate.newLatLngZoom(_userLocation!, 14),
      );
    }
  }

  void _startMapTimeout() {
    Future.delayed(const Duration(seconds: 10), () {
      if (!_mapReady && mounted) {
        setState(() => _isLoading = false);
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: _darkColor,
      appBar: AppBar(
        title: const Text(
          'Friend Tracking',
          style: TextStyle(
            fontWeight: FontWeight.bold,
            fontSize: 20,
          ),
        ),
        backgroundColor: _darkColor,
        elevation: 0,
        centerTitle: false,
        actions: [
          IconButton(
            icon: Container(
              padding: const EdgeInsets.all(8),
              decoration: BoxDecoration(
                color: _primaryColor.withValues(alpha: 0.2),
                borderRadius: BorderRadius.circular(12),
              ),
              child: const Icon(Icons.my_location),
            ),
            onPressed: _zoomToUserLocation,
            tooltip: 'Center on Me',
          ),
          IconButton(
            icon: Container(
              padding: const EdgeInsets.all(8),
              decoration: BoxDecoration(
                color: _primaryColor.withValues(alpha: 0.2),
                borderRadius: BorderRadius.circular(12),
              ),
              child: const Icon(Icons.refresh),
            ),
            onPressed: () {
              _getCurrentLocation();
              _listenToLocations();
            },
            tooltip: 'Refresh Data',
          ),
        ],
      ),
      body: Stack(
  children: [
    GoogleMap(
      initialCameraPosition: CameraPosition(
        target: widget.initialPosition ?? _userLocation ?? const LatLng(3.1390, 101.6869),
        zoom: 12,
      ),
      markers: _friendMarkers,
      circles: _accuracyCircles,
      myLocationEnabled: true,
      myLocationButtonEnabled: false,
      onMapCreated: (controller) {
        _mapController = controller;
        if (mounted) {
          setState(() {
            _mapReady = true;
            _isLoading = false;
          });
        }
      },
      compassEnabled: true,
      mapToolbarEnabled: false,
      zoomControlsEnabled: false,
    ),
          // Info overlay - styled to match other screens, using _darkColor for background
          Positioned(
            top: 28,
            left: 24,
            right: 24,
            child: IgnorePointer(
              child: Container(
                decoration: BoxDecoration(
                  color: _darkColor.withValues(alpha: 0.92), // Use _darkColor for background
                  borderRadius: BorderRadius.circular(16),
                  boxShadow: [
                    BoxShadow(
                      color: Colors.black.withValues(alpha: 0.08),
                      blurRadius: 12,
                    ),
                  ],
                  border: Border.all(
                    color: Colors.blue.withValues(alpha: 0.12),
                    width: 1.2,
                  ),
                ),
                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Icon(Icons.info_outline, color: Colors.blue[200], size: 26),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Text(
                        'View your friends\' real-time locations here. Only friends who are sharing their location with you will appear on the map.',
                        style: TextStyle(
                          color: Colors.blue[100],
                          fontSize: 15.5,
                          fontWeight: FontWeight.w500,
                          letterSpacing: 0.1,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
          if (_isLoading)
            Center(
              child: Container(
                padding: const EdgeInsets.all(20),
                decoration: BoxDecoration(
                  color: _darkColor.withValues(alpha: 0.8),
                  borderRadius: BorderRadius.circular(20),
                ),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    CircularProgressIndicator(
                      valueColor: AlwaysStoppedAnimation(_accentColor),
                    ),
                    const SizedBox(height: 16),
                    Text(
                      'Loading friend locations...',
                      style: TextStyle(
                        color: Colors.white,
                        fontSize: 16,
                      ),
                    ),
                  ],
                ),
              ),
            ),
        ],
      ),
      bottomNavigationBar: _friendMarkers.isEmpty && !_isLoading
          ? Container(
              height: 80,
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: _darkColor,
                border: Border(
                  top: BorderSide(
                    color: Colors.white.withValues(alpha: 0.1),
                    width: 1,
                  ),
                ),
              ),
              child: Center(
                child: Text(
                  'No friends currently sharing location',
                  style: TextStyle(
                    color: Colors.white.withValues(alpha: 0.7),
                    fontSize: 16,
                  ),
                ),
              ),
            )
          : null,
    );
  }

  @override
  void dispose() {
    _mapController?.dispose();
    _friendsListSubscription?.cancel();
    _retryTimer?.cancel();
    for (final sub in _locationSubscriptions.values) {
      sub.cancel();
    }
    super.dispose();
  }
}