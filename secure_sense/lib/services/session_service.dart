import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/foundation.dart';
import 'package:google_sign_in/google_sign_in.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'location_tracking_service.dart';
import 'notification_service.dart';
import 'sos_service.dart';

/// Ends the session and everything that runs on the user's behalf.
Future<void> signOutEverywhere() async {
  // These write to Firestore, so they must run while still signed in.
  await SosService.instance.cancel();
  await LocationTrackingService.instance.stop();
  await NotificationService.stop();
  final uid = FirebaseAuth.instance.currentUser?.uid;
  if (uid != null) {
    try {
      // This device must not receive the account's pushes any more.
      await FirebaseFirestore.instance
          .collection('users')
          .doc(uid)
          .update({'fcmToken': FieldValue.delete()}).timeout(
              const Duration(seconds: 3));
    } catch (e) {
      debugPrint('Could not clear the push token: $e');
    }
  }

  await FirebaseAuth.instance.signOut();
  try {
    await GoogleSignIn().signOut();
  } catch (e) {
    debugPrint('Google sign-out failed: $e');
  }
  await (await SharedPreferences.getInstance()).clear();
}
