import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';

class NotificationTester extends StatelessWidget {
  final String userId;
  
  const NotificationTester({Key? key, required this.userId}) : super(key: key);

  Future<void> _createTestNotification() async {
    try {
      print('🧪 Creating test notification for user: $userId');
      
      await FirebaseFirestore.instance
          .collection('users')
          .doc(userId)
          .collection('notifications')
          .add({
        'type': 'sos',
        'fromUserId': 'test-user',
        'fromUserName': 'Test User',
        'fromPhoneNumber': '+1234567890',
        'timestamp': FieldValue.serverTimestamp(),
        'message': 'This is a test SOS alert!',
        'location': GeoPoint(37.7749, -122.4194), // San Francisco coordinates
        'sosAlertId': 'test-sos-123',
        'read': false,
        'title': 'Test SOS Alert',
      });
      
      print('✅ Test notification created successfully');
    } catch (e) {
      print('❌ Error creating test notification: $e');
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text('Notification Tester')),
      body: Center(
        child: ElevatedButton(
          onPressed: _createTestNotification,
          child: Text('Create Test Notification'),
        ),
      ),
    );
  }
}
