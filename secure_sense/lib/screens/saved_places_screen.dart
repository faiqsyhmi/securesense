import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'package:geolocator/geolocator.dart';
import 'package:google_maps_flutter/google_maps_flutter.dart';
import 'package:secure_sense/screens/live_tracking_screen.dart';
import 'package:secure_sense/model/place.dart';

// Color scheme
const Color _primaryColor = Color(0xFF6C63FF);
const Color _accentColor = Color(0xFF00D1FF);
const Color _darkColor = Color(0xFF1A1A2E);
const Color _dangerColor = Color(0xFFFF4757);

class SavedPlacesScreen extends StatefulWidget {
  final String userId;

  const SavedPlacesScreen({required this.userId, super.key});

  @override
  SavedPlacesScreenState createState() => SavedPlacesScreenState();
}

class SavedPlacesScreenState extends State<SavedPlacesScreen> {
  List<Place> _savedPlaces = [];
  final TextEditingController _nameController = TextEditingController();
  final TextEditingController _radiusController = TextEditingController(text: '500');
  bool _isLoading = false;
  StreamSubscription<QuerySnapshot>? _placesSubscription;

  @override
  void initState() {
    super.initState();
    // Use real-time listener instead of loading repeatedly
    _setupRealtimeListener();
  }

  @override
  void dispose() {
    _nameController.dispose();
    _radiusController.dispose();
    _placesSubscription?.cancel();
    super.dispose();
  }

  // OPTIMIZED: Use real-time listener instead of repeated loading
  void _setupRealtimeListener() {
    _placesSubscription = FirebaseFirestore.instance
        .collection('users')
        .doc(widget.userId)
        .collection('savedPlaces')
        .orderBy('createdAt', descending: true)
        .snapshots()
        .listen(
      (snapshot) {
        if (mounted) {
          setState(() {
            _savedPlaces = snapshot.docs
                .map((doc) => Place.fromJson({...doc.data(), 'id': doc.id}))
                .toList();
          });
        }
      },
      onError: (error) {
        if (mounted) {
          _showSnackBar('Failed to load saved places: $error', isError: true);
        }
      },
    );
  }

  // OPTIMIZED: Async validation to prevent blocking
  Future<bool> _validateLocation(LatLng location, double radius) async {
    // Use local data instead of Firestore query for validation
    for (final place in _savedPlaces) {
      final distance = Geolocator.distanceBetween(
        location.latitude,
        location.longitude,
        place.location.latitude,
        place.location.longitude,
      );

      if (distance <= place.geofenceRadius) {
        _showSnackBar('This location is within ${place.name}\'s geofence area', isError: true);
        return false;
      }
    }
    return true;
  }

  Future<void> _savePlace(String name, LatLng location, double radius) async {
    if (_isLoading) return;
    
    setState(() => _isLoading = true);

    try {
      // Validate using local data (faster)
      final isValid = await _validateLocation(location, radius);
      if (!isValid) return;

      // Save the new place with batch operation
      final batch = FirebaseFirestore.instance.batch();
      final docRef = FirebaseFirestore.instance
          .collection('users')
          .doc(widget.userId)
          .collection('savedPlaces')
          .doc();

      batch.set(docRef, {
        'placeName': name,
        'latitude': location.latitude,
        'longitude': location.longitude,
        'geofenceRadius': radius,
        'createdAt': FieldValue.serverTimestamp(),
      });

      await batch.commit();

      if (mounted) {
        _showSnackBar('Place saved successfully');
      }
    } catch (e) {
      if (mounted) {
        _showSnackBar('Failed to save place: $e', isError: true);
      }
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  void _addPlace(String name, LatLng location, double radius) {
    _savePlace(name, location, radius);
  }

  void _showAddPlaceDialog(BuildContext context, LatLng? selectedLocation) {
    showDialog(
      context: context,
      builder: (context) {
        return Dialog(
          backgroundColor: _darkColor,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(20),
          ),
          child: Padding(
            padding: const EdgeInsets.all(20),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  'Add New Place',
                  style: TextStyle(
                    fontSize: 20,
                    fontWeight: FontWeight.bold,
                    color: Colors.white,
                  ),
                ),
                const SizedBox(height: 20),
                TextField(
                  controller: _nameController,
                  style: TextStyle(color: Colors.white),
                  decoration: InputDecoration(
                    labelText: 'Place Name',
                    labelStyle: TextStyle(color: Colors.white70),
                    enabledBorder: OutlineInputBorder(
                      borderSide: BorderSide(color: Colors.white30),
                      borderRadius: BorderRadius.circular(12),
                    ),
                    focusedBorder: OutlineInputBorder(
                      borderSide: BorderSide(color: _accentColor),
                      borderRadius: BorderRadius.circular(12),
                    ),
                    filled: true,
                    fillColor: Colors.white.withValues(alpha: 0.05),
                  ),
                ),
                const SizedBox(height: 16),
                TextField(
                  controller: _radiusController,
                  style: TextStyle(color: Colors.white),
                  keyboardType: TextInputType.number,
                  decoration: InputDecoration(
                    labelText: 'Geofence Radius (meters)',
                    labelStyle: TextStyle(color: Colors.white70),
                    enabledBorder: OutlineInputBorder(
                      borderSide: BorderSide(color: Colors.white30),
                      borderRadius: BorderRadius.circular(12),
                    ),
                    focusedBorder: OutlineInputBorder(
                      borderSide: BorderSide(color: _accentColor),
                      borderRadius: BorderRadius.circular(12),
                    ),
                    filled: true,
                    fillColor: Colors.white.withValues(alpha: 0.05),
                    suffixText: 'meters',
                    suffixStyle: TextStyle(color: Colors.white70),
                  ),
                ),
                const SizedBox(height: 24),
                Row(
                  mainAxisAlignment: MainAxisAlignment.end,
                  children: [
                    TextButton(
                      onPressed: () => Navigator.pop(context),
                      style: TextButton.styleFrom(
                        foregroundColor: Colors.white70,
                      ),
                      child: const Text('Cancel'),
                    ),
                    const SizedBox(width: 12),
                    ElevatedButton(
                      onPressed: _isLoading ? null : () {
                        final radius = double.tryParse(_radiusController.text) ?? 500.0;
                        if (_nameController.text.isNotEmpty && selectedLocation != null) {
                          _addPlace(_nameController.text, selectedLocation, radius);
                          Navigator.pop(context);
                          _nameController.clear();
                          _radiusController.text = '500';
                        }
                      },
                      style: ElevatedButton.styleFrom(
                        backgroundColor: _primaryColor,
                        foregroundColor: Colors.white,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12),
                        ),
                      ),
                      child: _isLoading 
                          ? SizedBox(
                              width: 16,
                              height: 16,
                              child: CircularProgressIndicator(
                                strokeWidth: 2,
                                valueColor: AlwaysStoppedAnimation(Colors.white),
                              ),
                            )
                          : const Text('Save Place'),
                    ),
                  ],
                ),
              ],
            ),
          ),
        );
      },
    );
  }
  
  void _navigateToSelectLocation() async {
    final LatLng? selectedLocation = await Navigator.push(
      context,
      MaterialPageRoute(
        builder: (context) => LiveTrackingScreen(
          selectLocationMode: true, 
          userId: widget.userId,
        ),
      ),
    );

    if (selectedLocation != null && mounted) {
      _showAddPlaceDialog(context, selectedLocation);
    }
  }

  // OPTIMIZED: Show error/success with better UX
  void _showSnackBar(String message, {bool isError = false}) {
    if (!mounted) return;
    
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(message),
        backgroundColor: isError ? _dangerColor : _primaryColor,
        behavior: SnackBarBehavior.floating,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(10),
        ),
        duration: Duration(seconds: isError ? 4 : 2),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: _darkColor,
      appBar: AppBar(
        title: const Text(
          'Saved Places',
          style: TextStyle(
            fontWeight: FontWeight.bold,
            fontSize: 20,
          ),
        ),
        backgroundColor: _darkColor,
        elevation: 0,
        centerTitle: false,
      ),
body: Stack(
  children: [
    // Main content with optimized ListView
    _savedPlaces.isEmpty
        ? Center(
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Icon(
                  Icons.place,
                  size: 60,
                  color: Colors.white.withValues(alpha: 0.3),
                ),
                const SizedBox(height: 16),
                Text(
                  'No saved places yet',
                  style: TextStyle(
                    fontSize: 18,
                    color: Colors.white.withValues(alpha: 0.7),
                  ),
                ),
                const SizedBox(height: 8),
                Text(
                  'Tap the + button to add a new place',
                  style: TextStyle(
                    fontSize: 14,
                    color: Colors.white.withValues(alpha: 0.5),
                  ),
                ),
              ],
            ),
          )
        : Column(
            children: [
              // Info message only if there are saved places
              Container(
                width: double.infinity,
                margin: const EdgeInsets.fromLTRB(16, 16, 16, 0),
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: Colors.blue.shade50.withValues(alpha: 0.15),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Row(
                  children: [
                    Icon(Icons.info_outline, color: Colors.blue[200]),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        'Press + to add your own places and set the radius.',
                        style: TextStyle(
                          color: Colors.blue[100],
                          fontSize: 15,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              Expanded(
                child: ListView.builder(
                  padding: const EdgeInsets.all(16),
                  itemCount: _savedPlaces.length,
                  cacheExtent: 1000,
                  addAutomaticKeepAlives: false,
                  addRepaintBoundaries: false,
                  itemBuilder: (context, index) {
                    final place = _savedPlaces[index];
                    return Container(
                      margin: const EdgeInsets.only(bottom: 12),
                      decoration: BoxDecoration(
                        color: Colors.white.withValues(alpha: 0.05),
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(
                          color: Colors.white.withValues(alpha: 0.1),
                        ),
                      ),
                      child: ListTile(
                        contentPadding: const EdgeInsets.symmetric(
                          horizontal: 16,
                          vertical: 8,
                        ),
                        leading: Container(
                          padding: const EdgeInsets.all(10),
                          decoration: BoxDecoration(
                            color: _primaryColor.withValues(alpha: 0.2),
                            shape: BoxShape.circle,
                          ),
                          child: Icon(
                            Icons.place,
                            color: _accentColor,
                          ),
                        ),
                        title: Text(
                          place.name,
                          style: TextStyle(
                            color: Colors.white,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                        subtitle: Text(
                          'Radius: ${place.geofenceRadius.toStringAsFixed(0)}m',
                          style: TextStyle(
                            color: Colors.white.withValues(alpha: 0.7),
                          ),
                        ),
                        trailing: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            IconButton(
                              icon: Icon(
                                Icons.edit,
                                color: _accentColor,
                              ),
                              onPressed: () => _showEditPlaceDialog(context, place),
                            ),
                            IconButton(
                              icon: Icon(
                                Icons.delete,
                                color: _dangerColor,
                              ),
                              onPressed: () => _deletePlace(place),
                            ),
                          ],
                        ),
                      ),
                    );
                  },
                ),
              ),
            ],
          ),
          // Loading overlay
          if (_isLoading)
            Positioned.fill(
              child: Container(
                color: Colors.black.withValues(alpha: 0.3),
                child: Center(
                  child: CircularProgressIndicator(
                    valueColor: AlwaysStoppedAnimation(_primaryColor),
                  ),
                ),
              ),
            ),
          
          // Custom positioned FAB above bottom navigation center
          Positioned(
            bottom: 100,
            left: MediaQuery.of(context).size.width / 2 - 28,
            child: FloatingActionButton(
              onPressed: _isLoading ? null : _navigateToSelectLocation,
              backgroundColor: _isLoading ? Colors.grey : _primaryColor,
              foregroundColor: Colors.white,
              elevation: 8,
              child: _isLoading 
                  ? SizedBox(
                      width: 20,
                      height: 20,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        valueColor: AlwaysStoppedAnimation(Colors.white),
                      ),
                    )
                  : const Icon(Icons.add, size: 28),
            ),
          ),
        ],
      ),
    );
  }

  // OPTIMIZED: Edit place with better error handling
  void _showEditPlaceDialog(BuildContext context, Place place) {
    _nameController.text = place.name;
    _radiusController.text = place.geofenceRadius.toStringAsFixed(0);

    showDialog(
      context: context,
      builder: (context) {
        return Dialog(
          backgroundColor: _darkColor,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(20),
          ),
          child: Padding(
            padding: const EdgeInsets.all(20),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  'Edit Place',
                  style: TextStyle(
                    fontSize: 20,
                    fontWeight: FontWeight.bold,
                    color: Colors.white,
                  ),
                ),
                const SizedBox(height: 20),
                TextField(
                  controller: _nameController,
                  style: TextStyle(color: Colors.white),
                  decoration: InputDecoration(
                    labelText: 'Place Name',
                    labelStyle: TextStyle(color: Colors.white70),
                    enabledBorder: OutlineInputBorder(
                      borderSide: BorderSide(color: Colors.white30),
                      borderRadius: BorderRadius.circular(12),
                    ),
                    focusedBorder: OutlineInputBorder(
                      borderSide: BorderSide(color: _accentColor),
                      borderRadius: BorderRadius.circular(12),
                    ),
                    filled: true,
                    fillColor: Colors.white.withValues(alpha: 0.05),
                  ),
                ),
                const SizedBox(height: 16),
                TextField(
                  controller: _radiusController,
                  style: TextStyle(color: Colors.white),
                  keyboardType: TextInputType.number,
                  decoration: InputDecoration(
                    labelText: 'Geofence Radius (meters)',
                    labelStyle: TextStyle(color: Colors.white70),
                    enabledBorder: OutlineInputBorder(
                      borderSide: BorderSide(color: Colors.white30),
                      borderRadius: BorderRadius.circular(12),
                    ),
                    focusedBorder: OutlineInputBorder(
                      borderSide: BorderSide(color: _accentColor),
                      borderRadius: BorderRadius.circular(12),
                    ),
                    filled: true,
                    fillColor: Colors.white.withValues(alpha: 0.05),
                    suffixText: 'meters',
                    suffixStyle: TextStyle(color: Colors.white70),
                  ),
                ),
                const SizedBox(height: 24),
                Row(
                  mainAxisAlignment: MainAxisAlignment.end,
                  children: [
                    TextButton(
                      onPressed: () => Navigator.pop(context),
                      style: TextButton.styleFrom(
                        foregroundColor: Colors.white70,
                      ),
                      child: const Text('Cancel'),
                    ),
                    const SizedBox(width: 12),
                    ElevatedButton(
                      onPressed: _isLoading ? null : () {
                        final radius = double.tryParse(_radiusController.text) ?? place.geofenceRadius;
                        _editPlace(place, _nameController.text, radius);
                        Navigator.pop(context);
                      },
                      style: ElevatedButton.styleFrom(
                        backgroundColor: _primaryColor,
                        foregroundColor: Colors.white,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12),
                        ),
                      ),
                      child: const Text('Save Changes'),
                    ),
                  ],
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  // OPTIMIZED: Use document ID for faster updates
  void _editPlace(Place oldPlace, String newName, double newGeofenceRadius) async {
    if (_isLoading) return;
    
    setState(() => _isLoading = true);

    try {
      await FirebaseFirestore.instance
          .collection('users')
          .doc(widget.userId)
          .collection('savedPlaces')
          .doc(oldPlace.id)
          .update({
        'placeName': newName,
        'geofenceRadius': newGeofenceRadius,
        'updatedAt': FieldValue.serverTimestamp(),
      });

      if (mounted) {
        _showSnackBar('Place updated successfully');
      }
    } catch (e) {
      if (mounted) {
        _showSnackBar('Failed to edit place: $e', isError: true);
      }
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  Future<void> _deletePlace(Place place) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) {
        return Dialog(
          backgroundColor: _darkColor,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(20),
          ),
          child: Padding(
            padding: const EdgeInsets.all(20),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  'Delete Place?',
                  style: TextStyle(
                    fontSize: 20,
                    fontWeight: FontWeight.bold,
                    color: Colors.white,
                  ),
                ),
                const SizedBox(height: 20),
                Text(
                  'Are you sure you want to delete ${place.name}?',
                  style: TextStyle(
                    color: Colors.white70,
                  ),
                ),
                const SizedBox(height: 24),
                Row(
                  mainAxisAlignment: MainAxisAlignment.end,
                  children: [
                    TextButton(
                      onPressed: () => Navigator.pop(context, false),
                      style: TextButton.styleFrom(
                        foregroundColor: Colors.white70,
                      ),
                      child: const Text('Cancel'),
                    ),
                    const SizedBox(width: 12),
                    ElevatedButton(
                      onPressed: () => Navigator.pop(context, true),
                      style: ElevatedButton.styleFrom(
                        backgroundColor: _dangerColor,
                        foregroundColor: Colors.white,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12),
                        ),
                      ),
                      child: const Text('Delete'),
                    ),
                  ],
                ),
              ],
            ),
          ),
        );
      },
    );

    if (confirmed != true || _isLoading) return;

    setState(() => _isLoading = true);

    try {
      await FirebaseFirestore.instance
          .collection('users')
          .doc(widget.userId)
          .collection('savedPlaces')
          .doc(place.id)
          .delete();

      if (mounted) {
        _showSnackBar('${place.name} deleted successfully');
      }
    } catch (e) {
      if (mounted) {
        _showSnackBar('Failed to delete place: $e', isError: true);
      }
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }
}