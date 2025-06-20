import 'dart:async';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'package:vibration/vibration.dart';
import 'package:geolocator/geolocator.dart';
import '../services/notification_service.dart';

class PanicAlertScreen extends StatefulWidget {
  final String userId;
  const PanicAlertScreen({required this.userId, super.key});
  @override
  PanicAlertScreenState createState() => PanicAlertScreenState();
}

class PanicAlertScreenState extends State<PanicAlertScreen>
    with SingleTickerProviderStateMixin {
  late AnimationController _controller;
  bool _isExpanded = false;
  bool _alertActive = false;
  List<Map<String, dynamic>> _emergencyContacts = [];
  bool _isLoadingContacts = true;
  String? _sosAlertId;
  Timer? _periodicTimer;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 500),
    );
    _loadEmergencyContacts();
  }

  @override
  void dispose() {
    _controller.dispose();
    _periodicTimer?.cancel();
    super.dispose();
  }  Future<void> _loadEmergencyContacts() async {
    setState(() {
      _isLoadingContacts = true;
    });
    
    try {
      print('🔍 Loading emergency contacts for user: ${widget.userId}');
        // Use a single query with limit to improve performance
      QuerySnapshot friendsSnapshot;
      try {
        friendsSnapshot = await FirebaseFirestore.instance
            .collection('users')
            .doc(widget.userId)
            .collection('friends')
            .where('receiveAlerts', isEqualTo: true)
            .limit(20) // Limit contacts for performance
            .get(const GetOptions(source: Source.cache));
      } catch (e) {
        // If cache fails, get from server
        friendsSnapshot = await FirebaseFirestore.instance
            .collection('users')
            .doc(widget.userId)
            .collection('friends')
            .where('receiveAlerts', isEqualTo: true)
            .limit(20)
            .get();
      }
      
      print('� Found ${friendsSnapshot.docs.length} friends with receiveAlerts=true');
      
      // Use batch operations to reduce Firestore calls
      final List<String> friendIds = friendsSnapshot.docs.map((doc) => doc.id).toList();
      
      if (friendIds.isEmpty) {
        if (mounted) {
          setState(() {
            _emergencyContacts = [];
            _isLoadingContacts = false;
          });
        }
        return;
      }      // Batch fetch user data (max 10 at a time due to Firestore 'in' query limit)
      final List<Map<String, dynamic>> contacts = [];
      for (int i = 0; i < friendIds.length; i += 10) {
        final batch = friendIds.skip(i).take(10).toList();
        
        QuerySnapshot usersSnapshot;
        try {
          // Try cache first
          usersSnapshot = await FirebaseFirestore.instance
              .collection('users')
              .where(FieldPath.documentId, whereIn: batch)
              .get(const GetOptions(source: Source.cache));
        } catch (e) {
          // If cache fails, get from server
          usersSnapshot = await FirebaseFirestore.instance
              .collection('users')
              .where(FieldPath.documentId, whereIn: batch)
              .get();
        }
        
        for (var userDoc in usersSnapshot.docs) {
          final userData = userDoc.data() as Map<String, dynamic>;
          contacts.add({
            'id': userDoc.id,
            'name': userData['name'] ?? 'Unknown',
            'email': userData['email'] ?? '',
            'phoneNumber': userData['phoneNumber'] ?? '',
          });
        }
      }
      
      print('📊 Final emergency contacts count: ${contacts.length}');
      
      if (mounted) {
        setState(() {
          _emergencyContacts = contacts;
          _isLoadingContacts = false;
        });
      }
    } catch (e) {
      print('❌ Error loading contacts: $e');
      if (mounted) {
        setState(() {
          _isLoadingContacts = false;
        });
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Error loading contacts: $e')),
        );
      }
    }
  }

Future<void> _triggerSOS() async {
  if (_alertActive) {
    await _cancelSOS();
    return;
  }

  // Update UI immediately for better responsiveness
  setState(() {
    _isExpanded = true;
    _alertActive = true;
  });
  _controller.forward();

  // Vibrate device
  if (await Vibration.hasVibrator()) {
    Vibration.vibrate(duration: 1000);
  }

  // Show immediate feedback to user
  if (mounted) {
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('Triggering SOS alert...')),
    );
  }

  // Perform heavy operations asynchronously
  _performSOSOperations();
}

Future<void> _performSOSOperations() async {
  try {
    // Get location and update user data in parallel
    final futures = <Future>[
      _getCurrentPositionSafely(),
      _createSOSRecord(),
    ];
    
    final results = await Future.wait(futures, eagerError: false);
    final Position? currentPosition = results[0] as Position?;
    
    // Update location if available
    if (currentPosition != null) {
      await _updateUserLocation(currentPosition);
      await _updateSOSLocationIfExists(currentPosition);
    }

    // Notify contacts asynchronously (don't wait for completion)
    _notifyContactsAsync(currentPosition);
    
    // Start location updates
    _startPeriodicLocationUpdates();
    
    print('📊 SOS Alert Summary:');
    print('   - Emergency contacts found: ${_emergencyContacts.length}');
    print('   - Location: ${currentPosition?.latitude}, ${currentPosition?.longitude}');
    print('   - SOS Alert ID: $_sosAlertId');
    
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('SOS alert active! Notifying ${_emergencyContacts.length} contacts.')),
      );
    }
  } catch (e) {
    print('Error in SOS operations: $e');
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('SOS alert active, but some operations failed: $e')),
      );
    }
  }
}

Future<Position?> _getCurrentPositionSafely() async {
  try {
    return await Geolocator.getCurrentPosition(
      desiredAccuracy: LocationAccuracy.high,
    ).timeout(const Duration(seconds: 10)); // Add timeout
  } catch (e) {
    print('Failed to get current position: $e');
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Could not get current location.')),
      );
    }
    return null;
  }
}

Future<void> _createSOSRecord() async {
  final sosRef = FirebaseFirestore.instance
      .collection('users')
      .doc(widget.userId)
      .collection('sosHistory')
      .doc();
  
  _sosAlertId = sosRef.id;
  
  await sosRef.set({
    'alertStart': FieldValue.serverTimestamp(),
    'alertEnd': null,
    'location': null, // Will be updated separately
  });
}

Future<void> _updateSOSLocationIfExists(Position position) async {
  if (_sosAlertId == null) return;
  
  try {
    await FirebaseFirestore.instance
        .collection('users')
        .doc(widget.userId)
        .collection('sosHistory')
        .doc(_sosAlertId)
        .update({
      'location': GeoPoint(position.latitude, position.longitude),
    });
  } catch (e) {
    print('Failed to update SOS location: $e');
  }
}

// Notify contacts without blocking the main thread
void _notifyContactsAsync(Position? position) {
  for (var contact in _emergencyContacts) {
    // Use Future.microtask to run notifications asynchronously
    Future.microtask(() => _notifyContact(contact, position));
  }
}

Future<void> _notifyContact(
  Map<String, dynamic> contact,
  Position? position,
) async {
  try {
    print('📤 Starting notification for contact: ${contact['id']}');
    
    // Try to get user data from cache first
    DocumentSnapshot userDoc;
    try {
      userDoc = await FirebaseFirestore.instance
          .collection('users')
          .doc(widget.userId)
          .get(const GetOptions(source: Source.cache));
    } catch (e) {
      // If cache fails, get from server
      userDoc = await FirebaseFirestore.instance
          .collection('users')
          .doc(widget.userId)
          .get();
    }
    
    if (!userDoc.exists) {
      print('❌ User document not found');
      return;
    }
    
    final userData = userDoc.data() as Map<String, dynamic>;
    final userName = userData['name'] ?? 'A user';

    print('👤 Sender info: $userName (${widget.userId})');
    print('🎯 Target contact: ${contact['name']} (${contact['id']})');

    // Use the notification service
    final success = await NotificationService.sendP2PNotification(
      fromUserId: widget.userId,
      toUserId: contact['id'],
      type: 'sos',
      message: '$userName has triggered an SOS alert!',
      additionalData: {
        'fromUserName': userName,
        'fromPhoneNumber': userData['phoneNumber'] ?? '',
        'sosAlertId': _sosAlertId ?? '',
        'latitude': position?.latitude.toString() ?? '',
        'longitude': position?.longitude.toString() ?? '',
        'timestamp': DateTime.now().millisecondsSinceEpoch.toString(),
      },
    );

    if (success) {
      print('✅ P2P notification sent to ${contact['name']}');
    } else {
      print('❌ Failed to send P2P notification to ${contact['name']}');
    }
    
  } catch (e) {
    print('❌ Error notifying contact ${contact['name']}: $e');
  }
}
  Future<void> _updateUserLocation(Position position) async {
  try {
    await FirebaseFirestore.instance
        .collection('users')
        .doc(widget.userId)
        .update({
      'lastLocation': GeoPoint(position.latitude, position.longitude),
      'lastLocationTimestamp': FieldValue.serverTimestamp(),
    });
  } catch (e) {
    print('Failed to update user location: $e');
  }
}

void _startPeriodicLocationUpdates() {
  const Duration interval = Duration(minutes: 10); // Increased frequency for performance
  _periodicTimer = Timer.periodic(interval, (timer) async {
    if (!_alertActive) {
      timer.cancel();
      return;
    }
    try {
      Position position = await Geolocator.getCurrentPosition(
        desiredAccuracy: LocationAccuracy.low, // Lower accuracy for better performance
      ).timeout(const Duration(seconds: 5)); // Shorter timeout
      
      await _updateSOSLocation(position);
      
      // Reduce notification frequency for location updates - every 20 minutes
      if (timer.tick % 2 == 0) {
        await _notifyContactsLocationUpdate(position);
      }
    } catch (e) {
      print('Failed to update location: $e');
    }
  });
}

Future<void> _updateSOSLocation(Position position) async {
  if (_sosAlertId == null) return;
  try {
    await FirebaseFirestore.instance
        .collection('users')
        .doc(widget.userId)
        .collection('sosHistory')
        .doc(_sosAlertId)
        .update({
      'location': GeoPoint(position.latitude, position.longitude),
      'lastUpdated': FieldValue.serverTimestamp(),
    });
  } catch (e) {
    print('Failed to update SOS location: $e');
  }
}

Future<void> _notifyContactsLocationUpdate(Position position) async {
  // Use batch operations for better performance
  final batch = FirebaseFirestore.instance.batch();
  
  for (var contact in _emergencyContacts) {
    final notificationRef = FirebaseFirestore.instance
        .collection('users')
        .doc(contact['id'])
        .collection('notifications')
        .doc();
    
    batch.set(notificationRef, {
      'type': 'sos_update',
      'fromUserId': widget.userId,
      'timestamp': FieldValue.serverTimestamp(),
      'message': 'Location updated.',
      'location': GeoPoint(position.latitude, position.longitude),
      'read': false,
    });
  }
  
  try {
    await batch.commit();
  } catch (e) {
    print('Failed to send location updates: $e');
  }
}



Future<void> _cancelSOS() async {
  if (mounted) {
    setState(() {
      _alertActive = false;
      _isExpanded = false;
    });
    _controller.reverse();
  }
  
  if (await Vibration.hasVibrator()) {
    Vibration.cancel();
  }
  _periodicTimer?.cancel();
  _periodicTimer = null;

  // Perform cancellation operations asynchronously
  _performCancellationOperations();
  
  if (mounted) {
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('SOS alert canceled.')),
    );
  }
}

Future<void> _performCancellationOperations() async {
  try {
    final futures = <Future>[];
    
    // Update SOS record
    if (_sosAlertId != null) {
      futures.add(
        FirebaseFirestore.instance
            .collection('users')
            .doc(widget.userId)
            .collection('sosHistory')
            .doc(_sosAlertId)
            .update({'alertEnd': FieldValue.serverTimestamp()})
      );
    }

    // Notify contacts with batch operation
    if (_emergencyContacts.isNotEmpty) {
      futures.add(_notifyContactsCancellation());
    }

    await Future.wait(futures, eagerError: false);
  } catch (e) {
    print('Error in cancellation operations: $e');
  }
}

Future<void> _notifyContactsCancellation() async {
  final batch = FirebaseFirestore.instance.batch();
  
  for (var contact in _emergencyContacts) {
    final notificationRef = FirebaseFirestore.instance
        .collection('users')
        .doc(contact['id'])
        .collection('notifications')
        .doc();
    
    batch.set(notificationRef, {
      'type': 'sos_cancel',
      'fromUserId': widget.userId,
      'timestamp': FieldValue.serverTimestamp(),
      'message': 'SOS alert canceled.',
      'read': false,
    });
  }
  
  await batch.commit();
}

@override
Widget build(BuildContext context) {
  return Scaffold(
    appBar: AppBar(
      title: const Text("Panic Alert"),
    ),
body: SingleChildScrollView(
  child: Padding(
    padding: const EdgeInsets.all(20.0),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.center,
      children: [
        const SizedBox(height: 12),
        // Info message styled like Saved Places
        Container(
          width: double.infinity,
          margin: const EdgeInsets.only(bottom: 0),
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: Colors.blue.shade50.withOpacity(0.15),
            borderRadius: BorderRadius.circular(8),
          ),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Icon(Icons.info_outline, color: Colors.blue[200]),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  'When you activate the panic alert, your friends will be notified immediately.',
                  style: TextStyle(
                    color: Colors.blue[100],
                    fontSize: 15,
                  ),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 32),
            // Animated Panic Button
            Center(
              child: GestureDetector(
                onTap: _triggerSOS,
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 500),
                  curve: Curves.easeInOut,
                  width: _isExpanded ? 250 : 200,
                  height: _isExpanded ? 250 : 200,
                  decoration: BoxDecoration(
                    color: _alertActive
                        ? Colors.redAccent
                        : const Color.fromARGB(255, 255, 89, 43),
                    shape: BoxShape.circle,
                    boxShadow: [
                      BoxShadow(
                        color: Colors.black.withOpacity(0.3),
                        spreadRadius: 4,
                        blurRadius: 10,
                        offset: const Offset(0, 3),
                      ),
                    ],
                  ),
                  child: Center(
                    child: Text(
                      _alertActive ? 'SOS ACTIVE!' : 'HELP !!',
                      style: TextStyle(
                        fontSize: _isExpanded ? 30 : 24,
                        fontWeight: FontWeight.bold,
                        color: Colors.black,
                      ),
                    ),
                  ),
                ),
              ),
            ),
            const SizedBox(height: 24),
            // Status indicator
            Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Icon(
                  _alertActive ? Icons.warning : Icons.check_circle,
                  color: _alertActive ? Colors.red : Colors.green,
                ),
                const SizedBox(width: 10),
                Text(
                  _alertActive ? 'Emergency Alert Active' : 'Ready',
                  style: TextStyle(
                    fontSize: 18,
                    color: _alertActive ? Colors.red : Colors.green,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 28),
            // Emergency contacts section
            AnimatedSize(
              duration: const Duration(milliseconds: 300),
              child: _isExpanded
                  ? _isLoadingContacts
                      ? const Center(child: CircularProgressIndicator())
                      : Card(
                          elevation: 2,
                          margin: EdgeInsets.zero,
                          child: Padding(
                            padding: const EdgeInsets.all(12.0),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                const Text(
                                  "Emergency Contacts Notified:",
                                  style: TextStyle(
                                    fontSize: 16,
                                    fontWeight: FontWeight.bold,
                                  ),
                                ),
                                const SizedBox(height: 8),
                                ..._emergencyContacts.map((contact) => ListTile(
                                      leading: const Icon(Icons.person),
                                      title: Text(contact['name']),
                                      subtitle: Text(contact['phoneNumber']),
                                    )),
                                if (_emergencyContacts.isEmpty)
                                  const Padding(
                                    padding: EdgeInsets.symmetric(vertical: 8.0),
                                    child: Text(
                                      "No emergency contacts found.",
                                      style: TextStyle(color: Colors.grey),
                                    ),
                                  ),
                              ],
                            ),
                          ),
                        )
                  : Container(),
            ),
          ],
        ),
      ),
    ),
  );
}
}