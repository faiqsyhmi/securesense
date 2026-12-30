import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';

import '../utils/app_constants.dart';
import 'friend_service.dart';

/// Shows system notifications for alerts that arrive while the app is running.
class NotificationService {
  static final _plugin = FlutterLocalNotificationsPlugin();
  static StreamSubscription<QuerySnapshot>? _inbox;
  static StreamSubscription<List<FriendRequest>>? _friendRequests;
  static StreamSubscription<String>? _tokenRefresh;

  static const _details = NotificationDetails(
    android: AndroidNotificationDetails(
      AppConstants.notificationChannelId,
      AppConstants.notificationChannelName,
      channelDescription: AppConstants.notificationChannelDescription,
      importance: Importance.max,
      priority: Priority.high,
      playSound: true,
      sound: RawResourceAndroidNotificationSound('alarm'),
      icon: '@mipmap/launcher_icon',
    ),
    iOS: DarwinNotificationDetails(),
  );

  // Alarm sound is for emergencies only; everything else uses a quiet channel.
  static const _quietDetails = NotificationDetails(
    android: AndroidNotificationDetails(
      'general',
      'General',
      channelDescription: 'Friend and account notifications',
      icon: '@mipmap/launcher_icon',
    ),
    iOS: DarwinNotificationDetails(),
  );

  /// [onTap] receives the notification type, e.g. `sos`.
  static Future<void> initialize({required void Function(String?) onTap}) async {
    await _plugin.initialize(
      const InitializationSettings(
        android: AndroidInitializationSettings('@mipmap/launcher_icon'),
        iOS: DarwinInitializationSettings(),
        macOS: DarwinInitializationSettings(),
      ),
      onDidReceiveNotificationResponse: (response) => onTap(response.payload),
    );
    await _plugin
        .resolvePlatformSpecificImplementation<
            AndroidFlutterLocalNotificationsPlugin>()
        ?.createNotificationChannel(const AndroidNotificationChannel(
          AppConstants.notificationChannelId,
          AppConstants.notificationChannelName,
          description: AppConstants.notificationChannelDescription,
          importance: Importance.max,
          playSound: true,
          sound: RawResourceAndroidNotificationSound('alarm'),
        ));
  }

  static Future<void> show({
    required int id,
    required String title,
    required String body,
    String? type,
  }) =>
      _plugin.show(id, title, body, type == 'sos' ? _details : _quietDetails,
          payload: type);

  /// Listens for [userId]'s unread notifications and keeps the push token fresh.
  static Future<void> start(String userId) async {
    await stop();
    final user = FirebaseFirestore.instance.collection('users').doc(userId);

    _inbox = user
        .collection('notifications')
        .where('read', isEqualTo: false)
        .snapshots()
        .listen(
      (snapshot) {
        for (final change in snapshot.docChanges) {
          if (change.type != DocumentChangeType.added) continue;
          final data = change.doc.data() ?? {};
          show(
            id: change.doc.id.hashCode & 0x7fffffff,
            title: data['title'] as String? ?? 'SecureSense',
            body: data['message'] as String? ?? 'You have a new notification',
            type: data['type'] as String?,
          ).catchError((Object e) => debugPrint('Notification not shown: $e'));
        }
      },
      onError: (Object e) => debugPrint('Notification listener stopped: $e'),
    );

    final shown = <String>{};
    _friendRequests = FriendService.requests(userId).listen(
      (requests) {
        // Forget answered requests, so that a new one is announced again.
        shown.retainAll(requests.map((r) => r.senderId).toSet());
        for (final request in requests) {
          if (!shown.add(request.senderId)) continue;
          show(
            id: 'friend_request_${request.senderId}'.hashCode & 0x7fffffff,
            title: 'New friend request',
            body: '${request.name} (${request.contact}) wants to be your friend',
            type: 'friend_request',
          ).catchError((Object e) => debugPrint('Notification not shown: $e'));
        }
      },
      onError: (Object e) => debugPrint('Friend request listener stopped: $e'),
    );

    Future<void> saveToken(String token) =>
        user.set({'fcmToken': token}, SetOptions(merge: true));
    _tokenRefresh = FirebaseMessaging.instance.onTokenRefresh.listen((token) {
      saveToken(token)
          .catchError((Object e) => debugPrint('Push token not saved: $e'));
    });
    try {
      final token = await FirebaseMessaging.instance.getToken();
      if (token != null) await saveToken(token);
    } catch (e) {
      debugPrint('Push token unavailable: $e');
    }
  }

  static Future<void> stop() async {
    await _inbox?.cancel();
    await _friendRequests?.cancel();
    await _tokenRefresh?.cancel();
    _inbox = null;
    _friendRequests = null;
    _tokenRefresh = null;
  }
}
