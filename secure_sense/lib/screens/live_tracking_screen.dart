import 'dart:async';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'package:google_maps_flutter/google_maps_flutter.dart';
import 'package:geolocator/geolocator.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:secure_sense/screens/friend_add_screen.dart';
import 'package:secure_sense/services/friend_service.dart';

import '../services/location_tracking_service.dart';

// Color scheme
const Color _primaryColor = Color(0xFF6C63FF);
const Color _secondaryColor = Color(0xFF4D44DB);
const Color _accentColor = Color(0xFF00D1FF);
const Color _darkColor = Color(0xFF1A1A2E);
const Color _dangerColor = Color(0xFFFF4757);

class LiveTrackingScreen extends StatefulWidget {
  final bool selectLocationMode;
  final String userId;
  final LatLng? initialLocation;

  const LiveTrackingScreen({
    super.key,
    this.selectLocationMode = false,
    required this.userId,
    this.initialLocation,
  });

  @override
  LiveTrackingScreenState createState() => LiveTrackingScreenState();
}

class LiveTrackingScreenState extends State<LiveTrackingScreen> {
  GoogleMapController? _mapController;
  LatLng? _currentPosition;
  bool _isTracking = false;
  bool _isFriendListExpanded = false;

  final Set<Marker> _markers = {};
  final Set<Circle> _circles = {};
  final Set<Polyline> _polylines = {};
  List<LatLng> _polylineCoordinates = [];
  
  List<Map<String, dynamic>> _friends = [];
  bool _isLoadingFriends = false;
  String? _currentGeofenceId;

  Timer? _geofenceCheckTimer;
  DateTime _lastGeofenceCheck = DateTime.now();

  final _trackingService = LocationTrackingService.instance;

  @override
  void initState() {
    super.initState();
    
    _trackingService.addListener(_onTrackingChanged);
    _trackingService.initialize(widget.userId);
    _isTracking = _trackingService.isTracking;
    _currentPosition = _trackingService.currentPosition;
    _polylineCoordinates = _trackingService.path;
    
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _initializeLocationAsync();
    });
  }

  void _onTrackingChanged() {
    if (!mounted) return;
    setState(() => _isTracking = _trackingService.isTracking);
    final position = _trackingService.currentPosition;
    if (_isTracking && position != null && position != _currentPosition) {
      _onLocationUpdate(position, _trackingService.path);
    }
  }

  void _onLocationUpdate(LatLng newPosition, List<LatLng> polylineCoordinates) {
    if (!mounted) return;

    setState(() {
      _currentPosition = newPosition;
      _polylineCoordinates = polylineCoordinates;

      _markers.clear();
      _markers.add(
        Marker(
          markerId: const MarkerId('currentLocation'),
          position: newPosition,
          infoWindow: const InfoWindow(title: 'Your Location'),
        ),
      );

      _polylines.clear();
      if (_polylineCoordinates.isNotEmpty) {
        _polylines.add(
          Polyline(
            polylineId: const PolylineId('trackingPath'),
            color: Colors.blue,
            width: 4,
            points: _polylineCoordinates,
          ),
        );
      }
    });

    _mapController?.animateCamera(CameraUpdate.newLatLng(newPosition));
    
    // Check geofence
    final now = DateTime.now();
    if (now.difference(_lastGeofenceCheck).inSeconds >= 3) {
      _lastGeofenceCheck = now;
      _checkGeofenceThrottled(newPosition);
    }
  }

  Future<void> _initializeLocationAsync() async {
    try {
      await _initializeLocation();
      if (!widget.selectLocationMode && mounted) {
        await Future.wait([
          _loadGeofencesFromFirestore(),
          _loadFriends(),
        ]);
      }
    } catch (e) {
      debugPrint('Error initializing location: $e');
    }
  }

  Future<void> _initializeLocation() async {
    final status = await Permission.locationWhenInUse.request();
    if (status.isGranted) {
      LatLng newPos;
      
      // If tracking service has current position, use it
      if (_trackingService.currentPosition != null) {
        newPos = _trackingService.currentPosition!;
      } else if (widget.initialLocation != null) {
        newPos = widget.initialLocation!;
      } else {
        try {
          final position = await Geolocator.getCurrentPosition(
            locationSettings: const LocationSettings(
              accuracy: LocationAccuracy.high,
              timeLimit: Duration(seconds: 20),
            ),
          );
          newPos = LatLng(position.latitude, position.longitude);
        } on TimeoutException {
          final lastKnown = await Geolocator.getLastKnownPosition();
          if (lastKnown != null) {
            newPos = LatLng(lastKnown.latitude, lastKnown.longitude);
            _showSnackBar(
              'Could not get current location in time. Using last known location.',
              isError: true,
            );
          } else {
            newPos = const LatLng(3.1390, 101.6869);
            _showSnackBar(
              'Could not get location. Please check your GPS and try again.',
              isError: true,
            );
          }
        } catch (e) {
          final lastKnown = await Geolocator.getLastKnownPosition();
          if (lastKnown != null) {
            newPos = LatLng(lastKnown.latitude, lastKnown.longitude);
            _showSnackBar('Location error. Using last known location.', isError: true);
          } else {
            newPos = const LatLng(3.1390, 101.6869);
            _showSnackBar('Location error. Please check your GPS.', isError: true);
          }
        }
      }

      if (!mounted) return;

      setState(() {
        _currentPosition = newPos;
        
        // Update markers and polylines based on current tracking state
        _markers.clear();
        _markers.add(
          Marker(
            markerId: const MarkerId('currentLocation'),
            position: newPos,
            infoWindow: InfoWindow(
              title: _isTracking ? 'Your Location' : 'Last Known Location'
            ),
          ),
        );

        if (_polylineCoordinates.isNotEmpty) {
          _polylines.clear();
          _polylines.add(
            Polyline(
              polylineId: const PolylineId('trackingPath'),
              color: Colors.blue,
              width: 4,
              points: _polylineCoordinates,
            ),
          );
        }
      });

      await Future.delayed(Duration(milliseconds: 100));
      _mapController?.animateCamera(CameraUpdate.newLatLngZoom(newPos, 15));
    } else if (status.isPermanentlyDenied) {
      _showSnackBar('Location permission is off. Enable it in Settings.', isError: true);
    } else {
      if (!mounted) return;
      _showSnackBar('Location permission is required', isError: true);
    }
  }

  Future<void> _loadFriends() async {
    if (!mounted || _isLoadingFriends) return;
    
    setState(() => _isLoadingFriends = true);
    
    try {
      final friendsSnapshot = await FirebaseFirestore.instance
          .collection('users')
          .doc(widget.userId)
          .collection('friends')
          .get();
          
      if (!mounted) return;

      final List<Map<String, dynamic>> friendsList = [];
      
      final friendIds = friendsSnapshot.docs.map((doc) => doc.id).toList();
      if (friendIds.isNotEmpty) {
        final profiles = await Future.wait(friendIds.map((id) async {
          try {
            return (await FirebaseFirestore.instance
                    .collection('users')
                    .doc(id)
                    .get())
                .data();
          } catch (e) {
            // One unreadable profile must not hide the other friends.
            debugPrint('Friend profile unavailable: $e');
            return <String, dynamic>{};
          }
        }));
        
        for (int i = 0; i < friendsSnapshot.docs.length; i++) {
          final friendData = friendsSnapshot.docs[i].data();
          final userData = profiles[i];
          
          if (userData != null) {
            friendsList.add({
              'id': friendIds[i],
              'name': userData['name'] ?? 'Unknown',
              'email': userData['email'] ?? '',
              'isSharing': friendData['isSharing'] ?? false,
              'receiveAlerts': friendData['receiveAlerts'] ?? false,
              'canSeeMyLocation': friendData['canSeeMyLocation'] ?? false,
            });
          }
        }
      }
      
      if (mounted) {
        setState(() {
          _friends = friendsList;
          _isLoadingFriends = false;
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() => _isLoadingFriends = false);
        _showSnackBar('Error loading friends: $e', isError: true);
      }
    }
  }

  Future<void> _removeFriend(Map<String, dynamic> friend) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text('Remove ${friend['name']}?'),
        content: const Text(
            'You will stop getting each other\'s SOS alerts and locations.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancel'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Remove'),
          ),
        ],
      ),
    );
    if (confirmed != true) return;
    try {
      await FriendService.forCurrentUser().remove(friend['id'] as String);
      if (!mounted) return;
      setState(() => _friends.removeWhere((f) => f['id'] == friend['id']));
    } catch (e) {
      if (mounted) _showSnackBar('Could not remove friend: $e', isError: true);
    }
  }

  Future<void> _loadGeofencesFromFirestore() async {
    try {
      final snapshot = await FirebaseFirestore.instance
          .collection('users')
          .doc(widget.userId)
          .collection('savedPlaces')
          .get();
          
      if (!mounted) return;
      
      final Set<Circle> newCircles = {};
      
      for (var doc in snapshot.docs) {
        final data = doc.data();
        final latitude = (data['latitude'] as num?)?.toDouble();
        final longitude = (data['longitude'] as num?)?.toDouble();
        final geofenceRadius = (data['geofenceRadius'] as num?)?.toDouble() ?? 300.0;

        if (latitude == null || longitude == null) {
          debugPrint('Invalid location data for document: ${doc.id}');
          continue;
        }

        newCircles.add(
          Circle(
            circleId: CircleId(doc.id),
            center: LatLng(latitude, longitude),
            radius: geofenceRadius,
            fillColor: Colors.blue.withValues(alpha: 0.2),
            strokeColor: Colors.blue,
            strokeWidth: 2,
          ),
        );
      }
      
      if (mounted) {
        setState(() {
          _circles.clear();
          _circles.addAll(newCircles);
        });
      }
    } catch (e) {
      if (mounted) {
        _showSnackBar('Error loading geofences: $e', isError: true);
      }
    }
  }

  void _toggleTracking() {
    if (_isTracking) {
      _trackingService.stop();
    } else {
      _trackingService.start();
    }
  }

  void _checkGeofenceThrottled(LatLng currentPosition) {
    _geofenceCheckTimer?.cancel();
    _geofenceCheckTimer = Timer(Duration(milliseconds: 1000), () {
      if (mounted) {
        _checkGeofence(currentPosition);
      }
    });
  }

  void _checkGeofence(LatLng currentPosition) async {
    if (!mounted) return;
    
    bool insideAnyGeofence = false;
    String? placeName;

    for (var circle in _circles) {
      final distance = Geolocator.distanceBetween(
        currentPosition.latitude,
        currentPosition.longitude,
        circle.center.latitude,
        circle.center.longitude,
      );

      if (distance <= circle.radius) {
        insideAnyGeofence = true;
        if (!mounted) return;
        
        try {
          final doc = await FirebaseFirestore.instance
              .collection('users')
              .doc(widget.userId)
              .collection('savedPlaces')
              .doc(circle.circleId.value)
              .get();
          
          placeName = doc.data()?['placeName'] ?? 'unknown location';

          if (_currentGeofenceId != circle.circleId.value) {
            _currentGeofenceId = circle.circleId.value;
            _showGeofenceNotification('You are in $placeName');
          }
        } catch (e) {
          debugPrint('Error getting place name: $e');
        }
        break;
      }
    }

    if (!insideAnyGeofence && _currentGeofenceId != null) {
      if (!mounted) return;
      
      try {
        final doc = await FirebaseFirestore.instance
            .collection('users')
            .doc(widget.userId)
            .collection('savedPlaces')
            .doc(_currentGeofenceId!)
            .get();
        
        placeName = doc.data()?['placeName'] ?? 'the area';
        _showGeofenceNotification('You left $placeName');
        _currentGeofenceId = null;
      } catch (e) {
        debugPrint('Error getting place name: $e');
      }
    }
  }

  void _showGeofenceNotification(String message) {
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(message),
          duration: const Duration(seconds: 3),
          backgroundColor: Colors.green,
        ),
      );
    }
  }

  void _onMapTap(LatLng position) {
    if (widget.selectLocationMode) {
      bool isWithinGeofence = false;
      for (Circle circle in _circles) {
        double distance = Geolocator.distanceBetween(
          position.latitude,
          position.longitude,
          circle.center.latitude,
          circle.center.longitude,
        );
        if (distance <= circle.radius) {
          isWithinGeofence = true;
          break;
        }
      }

      if (isWithinGeofence) {
        _showSnackBar('This location is within an existing geofence area. Choose another.', isError: true);
        setState(() => _markers.clear());
        return;
      }

      setState(() {
        _markers.clear();
        _markers.add(
          Marker(
            markerId: const MarkerId('selectedLocation'),
            position: position,
            icon: BitmapDescriptor.defaultMarkerWithHue(BitmapDescriptor.hueGreen),
            infoWindow: InfoWindow(
              title: 'Selected Location',
              snippet: '${position.latitude.toStringAsFixed(6)}, ${position.longitude.toStringAsFixed(6)}',
            ),
          ),
        );
      });

      Future.delayed(const Duration(milliseconds: 200), () {
        if (mounted) {
          Navigator.pop(context, position);
        }
      });
    }
  }

  void _showSnackBar(String message, {bool isError = false}) {
    if (!mounted) return;
    
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(message),
        backgroundColor: isError ? _dangerColor : Colors.green,
        behavior: SnackBarBehavior.floating,
        duration: Duration(seconds: isError ? 4 : 2),
      ),
    );
  }

  @override
  void dispose() {
    _trackingService.removeListener(_onTrackingChanged);
    _geofenceCheckTimer?.cancel();
    _mapController?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final fallbackPosition = const LatLng(3.1390, 101.6869);

    return Scaffold(
      extendBody: true,
      appBar: AppBar(
        title: Text(
          widget.selectLocationMode ? 'Select Location' : 'Live Tracking',
          style: const TextStyle(
            fontWeight: FontWeight.bold,
            fontSize: 20,
          ),
        ),
        backgroundColor: _darkColor,
        elevation: 0,
        centerTitle: false,
        actions: [
          if (!widget.selectLocationMode)
            IconButton(
              icon: Container(
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(
                  color: _primaryColor.withValues(alpha: 0.2),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: const Icon(Icons.people_alt_outlined),
              ),
              onPressed: () {
                setState(() {
                  _isFriendListExpanded = !_isFriendListExpanded;
                });
              },
              tooltip: 'Friend List',
            ),
        ],
      ),
      body: Stack(
        children: [
          // Google Map as background
          GoogleMap(
            initialCameraPosition: CameraPosition(
              target: _currentPosition ?? fallbackPosition,
              zoom: 15,
            ),
            onMapCreated: (controller) {
              _mapController = controller;
            },
            myLocationEnabled: _isTracking,
            myLocationButtonEnabled: true,
            markers: _markers,
            circles: _circles,
            polylines: _polylines,
            onTap: _onMapTap,
            trafficEnabled: true,
            compassEnabled: true,
            mapToolbarEnabled: true,
            zoomControlsEnabled: false,
            buildingsEnabled: true,
            rotateGesturesEnabled: true,
            tiltGesturesEnabled: true,
          ),

          // Info overlay
          if (!widget.selectLocationMode && !_isTracking)
            Positioned(
              top: 28,
              left: 24,
              right: 24,
              child: IgnorePointer(
                child: Container(
                  decoration: BoxDecoration(
                    color: _darkColor.withValues(alpha: 0.92),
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
                          'Start live tracking to share your real-time location with friends. Tracking continues even when you navigate to other screens.',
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

          // Friend list overlay
          if (_isFriendListExpanded && !widget.selectLocationMode)
            Positioned.fill(
              child: GestureDetector(
                onTap: () => setState(() => _isFriendListExpanded = false),
                child: Container(
                  color: Colors.black.withValues(alpha: 0.35),
                  child: Center(
                    child: Container(
                      width: MediaQuery.of(context).size.width * 0.92,
                      height: MediaQuery.of(context).size.height * 0.62,
                      decoration: BoxDecoration(
                        color: _darkColor.withValues(alpha: 0.97),
                        borderRadius: BorderRadius.circular(24),
                        boxShadow: [
                          BoxShadow(
                            color: Colors.black.withValues(alpha: 0.25),
                            blurRadius: 24,
                            spreadRadius: 6,
                          ),
                        ],
                        border: Border.all(
                          color: Colors.white.withValues(alpha: 0.08),
                          width: 1,
                        ),
                      ),
                      child: Column(
                        children: [
                          Padding(
                            padding: const EdgeInsets.fromLTRB(20, 18, 12, 8),
                            child: Row(
                              children: [
                                const Icon(Icons.people_alt_outlined, color: Colors.white, size: 26),
                                const SizedBox(width: 10),
                                Text(
                                  'Friends',
                                  style: TextStyle(
                                    color: Colors.white,
                                    fontWeight: FontWeight.bold,
                                    fontSize: 20,
                                    letterSpacing: 0.2,
                                  ),
                                ),
                                const Spacer(),
                                IconButton(
                                  icon: const Icon(Icons.close, color: Colors.white, size: 26),
                                  onPressed: () => setState(() => _isFriendListExpanded = false),
                                ),
                              ],
                            ),
                          ),
                          const Divider(height: 1, color: Colors.white24),
                          Expanded(
                            child: _isLoadingFriends
                                ? Center(
                                    child: CircularProgressIndicator(
                                      valueColor: AlwaysStoppedAnimation(_accentColor),
                                    ),
                                  )
                                : _friends.isEmpty
                                    ? Center(
                                        child: Text(
                                          'No friends added yet.\nAdd friends to share your location.',
                                          textAlign: TextAlign.center,
                                          style: TextStyle(
                                            color: Colors.white.withValues(alpha: 0.7),
                                            fontSize: 16,
                                          ),
                                        ),
                                      )
                                    : ListView.builder(
                                        itemCount: _friends.length,
                                        cacheExtent: 500,
                                        addAutomaticKeepAlives: false,
                                        itemBuilder: (context, index) {
                                          final friend = _friends[index];
                                          return Container(
                                            margin: const EdgeInsets.symmetric(
                                              horizontal: 16,
                                              vertical: 7,
                                            ),
                                            decoration: BoxDecoration(
                                              color: Colors.white.withValues(alpha: 0.07),
                                              borderRadius: BorderRadius.circular(14),
                                              border: Border.all(
                                                color: Colors.white.withValues(alpha: 0.09),
                                              ),
                                            ),
                                            child: ListTile(
                                              leading: Container(
                                                padding: const EdgeInsets.all(8),
                                                decoration: BoxDecoration(
                                                  color: _primaryColor.withValues(alpha: 0.18),
                                                  shape: BoxShape.circle,
                                                ),
                                                child: const Icon(
                                                  Icons.person_outline,
                                                  color: Colors.white,
                                                ),
                                              ),
                                              title: Text(
                                                friend['name'],
                                                style: const TextStyle(
                                                  fontWeight: FontWeight.bold,
                                                  fontSize: 16,
                                                  color: Colors.white,
                                                ),
                                              ),
                                              subtitle: Text(
                                                friend['email'],
                                                style: TextStyle(
                                                  color: Colors.white.withValues(alpha: 0.6),
                                                  fontSize: 14,
                                                ),
                                              ),
                                              trailing: Row(mainAxisSize: MainAxisSize.min, children: [Switch(
                                                value: friend['canSeeMyLocation'] ?? false,
                                                onChanged: (value) async {
                                                  try {
                                                    await FirebaseFirestore.instance
                                                        .collection('users')
                                                        .doc(widget.userId)
                                                        .collection('friends')
                                                        .doc(friend['id'])
                                                        .update({'canSeeMyLocation': value});
                                                    if (!mounted) return;
                                                    setState(() {
                                                      _friends[index]['canSeeMyLocation'] = value;
                                                    });
                                                  } catch (e) {
                                                    if (mounted) {
                                                      _showSnackBar('Failed to update sharing: $e', isError: true);
                                                    }
                                                  }
                                                },
                                                activeColor: _accentColor,
                                              ),
                                              IconButton(
                                                tooltip: 'Remove friend',
                                                icon: const Icon(Icons.person_remove_outlined, color: Colors.white70),
                                                onPressed: () => _removeFriend(friend),
                                              )]),
                                            ),
                                          );
                                        },
                                      ),
                          ),
                          Padding(
                            padding: const EdgeInsets.fromLTRB(20, 8, 20, 18),
                            child: SizedBox(
                              width: double.infinity,
                              child: ElevatedButton.icon(
                                style: ElevatedButton.styleFrom(
                                  backgroundColor: _primaryColor,
                                  foregroundColor: Colors.white,
                                  shape: RoundedRectangleBorder(
                                    borderRadius: BorderRadius.circular(14),
                                  ),
                                  padding: const EdgeInsets.symmetric(vertical: 14),
                                  elevation: 2,
                                ),
                                icon: const Icon(Icons.person_add_alt_1),
                                label: const Text('Add Friend', style: TextStyle(fontSize: 16)),
                                onPressed: () async {
                                  final result = await Navigator.push<bool>(
                                    context,
                                    MaterialPageRoute(
                                      builder: (_) => AddFriendScreen(userId: widget.userId),
                                    ),
                                  );
                                  if (result == true && mounted) {
                                    await _loadFriends();
                                  }
                                },
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ),

          // Tracking button with persistent state indication
          if (!widget.selectLocationMode && !_isFriendListExpanded)
            Positioned(
              bottom: MediaQuery.of(context).padding.bottom + 28,
              left: 0,
              right: 0,
              child: Center(
                child: GestureDetector(
                  onTap: _toggleTracking,
                  child: AnimatedContainer(
                    duration: const Duration(milliseconds: 300),
                    width: 200,
                    height: 62,
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        colors: _isTracking
                            ? [_dangerColor, const Color(0xFFFF6B81)]
                            : [_primaryColor, _secondaryColor],
                        begin: Alignment.topLeft,
                        end: Alignment.bottomRight,
                      ),
                      borderRadius: BorderRadius.circular(32),
                      boxShadow: [
                        BoxShadow(
                          color: (_isTracking ? _dangerColor : _primaryColor)
                              .withValues(alpha: 0.32),
                          blurRadius: 18,
                          spreadRadius: 2,
                          offset: const Offset(0, 6),
                        ),
                      ],
                    ),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        AnimatedContainer(
                          duration: const Duration(milliseconds: 300),
                          width: _isTracking ? 14 : 10,
                          height: _isTracking ? 14 : 10,
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            color: Colors.white,
                            boxShadow: [
                              BoxShadow(
                                color: Colors.white.withValues(alpha: 0.8),
                                blurRadius: _isTracking ? 10 : 5,
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(width: 14),
                        Text(
                          _isTracking ? 'STOP TRACKING' : 'START TRACKING',
                          style: const TextStyle(
                            fontSize: 17,
                            fontWeight: FontWeight.bold,
                            color: Colors.white,
                            letterSpacing: 0.6,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}