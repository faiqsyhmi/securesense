import 'dart:async';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'package:google_maps_flutter/google_maps_flutter.dart';
import 'package:geolocator/geolocator.dart';

// Color scheme
const Color _primaryColor = Color(0xFF6C63FF);
const Color _accentColor = Color(0xFF00D1FF);
const Color _darkColor = Color(0xFF1A1A2E);

class FriendTrackingScreen extends StatefulWidget {
  final String userId;
  final LatLng? initialPosition;
  
  const FriendTrackingScreen({
    super.key, 
    required this.userId,
    this.initialPosition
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
  List<String> _activeFriendIds = [];
  final double _maxLocationAgeMinutes = 15.0;

  // Track active listeners
  List<StreamSubscription> _activeListeners = [];
  StreamSubscription? _friendsListSubscription;


  @override
  void initState() {
    super.initState();
    _initializeTracking();
    if (widget.initialPosition != null) {
      _userLocation = widget.initialPosition;
    }
  }

  Future<void> _initializeTracking() async {
    await _getCurrentLocation();
    _setupFriendListeners();
    _startMapTimeout();
  }

  Future<void> _getCurrentLocation() async {
    try {
      final position = await Geolocator.getCurrentPosition(
        desiredAccuracy: LocationAccuracy.best,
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

void _setupFriendListeners() {
  // Replace the existing _setupFriendListeners with this:
  _friendsListSubscription = FirebaseFirestore.instance
      .collection('users')
      .doc(widget.userId)
      .snapshots()
      .listen((userSnapshot) {
    if (userSnapshot.exists) {
      final friends = (userSnapshot.data()!['friends'] as List<dynamic>? ?? [])
          .whereType<String>()
          .toList();
      _processFriendList(friends);
    }
  });

  _activeListeners.add(_friendsListSubscription!);
}

void _processFriendList(List<String> friendIds) {
  // Remove outdated listeners
  _activeFriendIds
      .where((id) => !friendIds.contains(id))
      .forEach(_removeFriendListener);

  // Add new listeners
  friendIds
      .where((id) => !_activeFriendIds.contains(id))
      .forEach(_addFriendListener);

  _activeFriendIds = friendIds;
}

  void _addFriendListener(String friendId) {
    final subscription = FirebaseFirestore.instance
        .collection('users')
        .doc(friendId)
        .snapshots()
        .listen((snapshot) => _handleFriendUpdate(friendId, snapshot));

    _activeListeners.add(subscription);
  }

  void _removeFriendListener(String friendId) {
    if (mounted) {
      setState(() {
        _friendMarkers.removeWhere((m) => m.markerId.value == friendId);
        _accuracyCircles.removeWhere((c) => c.circleId.value == friendId);
      });
    }
  }

void _handleFriendUpdate(String friendId, DocumentSnapshot snapshot) {
  try {
    final data = snapshot.data() as Map<String, dynamic>? ?? {};
    final sharingStatus = data['isSharingLocation'] as bool? ?? false; // Changed field name
    final geoPoint = data['location'] as GeoPoint?; // Changed field name
    final timestamp = data['locationTimestamp']?.toDate(); // Changed field name

    if (!sharingStatus || geoPoint == null) {
      _removeFriendMarker(friendId);
      return;
    }

    if (_isLocationStale(timestamp)) {
      _removeFriendMarker(friendId);
      return;
    }

    final accuracy = _parseAccuracy(data['locationAccuracy']);
    _updateFriendMarker(friendId, geoPoint, accuracy, data['name'], timestamp);
  } catch (e) {
    debugPrint('Error processing friend data: $e');
  }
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
      fillColor: _primaryColor.withOpacity(0.2),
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
                color: _primaryColor.withOpacity(0.2),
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
                color: _primaryColor.withOpacity(0.2),
                borderRadius: BorderRadius.circular(12),
              ),
              child: const Icon(Icons.refresh),
            ),
            onPressed: _initializeTracking,
            tooltip: 'Refresh Data',
          ),
        ],
      ),
      body: Stack(
  children: [
    GoogleMap(
      initialCameraPosition: CameraPosition(
        target: _userLocation ?? const LatLng(3.1390, 101.6869),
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
                  color: _darkColor.withOpacity(0.92), // Use _darkColor for background
                  borderRadius: BorderRadius.circular(16),
                  boxShadow: [
                    BoxShadow(
                      color: Colors.black.withOpacity(0.08),
                      blurRadius: 12,
                    ),
                  ],
                  border: Border.all(
                    color: Colors.blue.withOpacity(0.12),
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
                  color: _darkColor.withOpacity(0.8),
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
                    color: Colors.white.withOpacity(0.1),
                    width: 1,
                  ),
                ),
              ),
              child: Center(
                child: Text(
                  'No friends currently sharing location',
                  style: TextStyle(
                    color: Colors.white.withOpacity(0.7),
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
    for (var sub in _activeListeners) {
      sub.cancel();
    }
    super.dispose();
  }
}