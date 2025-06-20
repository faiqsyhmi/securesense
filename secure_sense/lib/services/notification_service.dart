import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';

class NotificationService {
  static final FirebaseFirestore _firestore = FirebaseFirestore.instance;
  static final FlutterLocalNotificationsPlugin _localNotifications = 
      FlutterLocalNotificationsPlugin();

  /// Initialize local notifications
  static Future<void> initializeLocalNotifications() async {
    const AndroidInitializationSettings initializationSettingsAndroid =
        AndroidInitializationSettings('@mipmap/ic_launcher');
    
    const InitializationSettings initializationSettings =
        InitializationSettings(android: initializationSettingsAndroid);
    
    await _localNotifications.initialize(initializationSettings);
  }

  /// Send a local push notification (works without server)
  static Future<void> sendLocalNotification({
    required String title,
    required String body,
    Map<String, String>? payload,
  }) async {
    const AndroidNotificationDetails androidNotificationDetails =
        AndroidNotificationDetails(
      'sos_channel',
      'SOS Alerts',
      channelDescription: 'Emergency SOS notifications',
      importance: Importance.max,
      priority: Priority.high,
      showWhen: true,
    );

    const NotificationDetails notificationDetails =
        NotificationDetails(android: androidNotificationDetails);

    await _localNotifications.show(
      DateTime.now().millisecondsSinceEpoch.remainder(100000),
      title,
      body,
      notificationDetails,
      payload: payload?.toString(),
    );
  }

  /// Initialize notification listening for current user
  static Future<void> initializeNotificationListener(String userId) async {
    try {
      // Initialize local notifications
      await initializeLocalNotifications();
      
      // Listen to new notifications in Firestore
      _firestore
          .collection('users')
          .doc(userId)
          .collection('notifications')
          .where('read', isEqualTo: false)
          .snapshots()
          .listen((snapshot) {
        for (var change in snapshot.docChanges) {
          if (change.type == DocumentChangeType.added) {
            final notification = change.doc.data() as Map<String, dynamic>;
            _handleNewNotification(notification);
          }
        }
      });

      print('✅ Notification listener initialized for user: $userId');
    } catch (e) {
      print('❌ Error initializing notification listener: $e');
    }
  }

  /// Handle new notification with local push notification
  static Future<void> _handleNewNotification(Map<String, dynamic> notificationData) async {
    print('🔔 New notification received: ${notificationData['message']}');
    
    final title = notificationData['title'] ?? 'SecureSense Alert';
    final message = notificationData['message'] ?? 'You have a new notification';
    
    // Show local notification
    await sendLocalNotification(
      title: title,
      body: message,
      payload: {
        'type': notificationData['type'] ?? '',
        'fromUserId': notificationData['fromUserId'] ?? '',
      },
    );
  }

  /// Peer-to-peer notification using Firestore only (no Cloud Functions needed)
  static Future<bool> sendP2PNotification({
    required String fromUserId,
    required String toUserId,
    required String type,
    required String message,
    required Map<String, dynamic> additionalData,
  }) async {
    try {
      // Create a notification document that both users can access
      final notificationId = _firestore.collection('notifications').doc().id;
      
      // Store in global notifications collection
      await _firestore.collection('notifications').doc(notificationId).set({
        'fromUserId': fromUserId,
        'toUserId': toUserId,
        'type': type,
        'message': message,
        'timestamp': FieldValue.serverTimestamp(),
        'read': false,
        'data': additionalData,
      });

      // Also add to recipient's personal notifications collection
      // This will trigger the real-time listener above
      await _firestore
          .collection('users')
          .doc(toUserId)
          .collection('notifications')
          .add({
        'fromUserId': fromUserId,
        'type': type,
        'title': _getTitleForType(type),
        'message': message,
        'timestamp': FieldValue.serverTimestamp(),
        'read': false,
        'data': additionalData,
        'globalNotificationId': notificationId,
      });

      print('✅ P2P notification sent from $fromUserId to $toUserId');
      return true;
    } catch (e) {
      print('❌ Error sending P2P notification: $e');
      return false;
    }
  }

  /// Get appropriate title for notification type
  static String _getTitleForType(String type) {
    switch (type) {
      case 'sos':
        return 'SOS Emergency Alert';
      case 'friend_request':
        return 'Friend Request';
      case 'location_update':
        return 'Location Update';
      default:
        return 'SecureSense Notification';
    }
  }

  /// Mark notification as read
  static Future<void> markNotificationAsRead(String userId, String notificationId) async {
    try {
      await _firestore
          .collection('users')
          .doc(userId)
          .collection('notifications')
          .doc(notificationId)
          .update({'read': true});
    } catch (e) {
      print('❌ Error marking notification as read: $e');
    }
  }
}
