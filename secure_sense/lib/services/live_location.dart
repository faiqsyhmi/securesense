import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:geolocator/geolocator.dart';

/// The document holding a user's live location.
///
/// It is separate from the profile so that firestore.rules can restrict it to
/// friends the user shares with, or to alert contacts during an SOS.
DocumentReference<Map<String, dynamic>> liveLocationRef(
        FirebaseFirestore firestore, String userId) =>
    firestore.collection('users').doc(userId).collection('live').doc('location');

Map<String, dynamic> locationFields(Position position) => {
      'location': GeoPoint(position.latitude, position.longitude),
      'accuracy': position.accuracy,
      'updatedAt': FieldValue.serverTimestamp(),
    };
