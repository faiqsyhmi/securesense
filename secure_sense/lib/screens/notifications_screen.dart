import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'package:google_maps_flutter/google_maps_flutter.dart';
import 'package:intl/intl.dart';
import 'package:secure_sense/screens/friend_tracking_screen.dart';
import 'package:url_launcher/url_launcher.dart';
import 'dart:async';

const Color _darkColor = Color(0xFF1A1A2E);

class NotificationsScreen extends StatefulWidget {
  final String userId;
  const NotificationsScreen({super.key, required this.userId});

  @override
  State<NotificationsScreen> createState() => _NotificationsScreenState();
}

class _NotificationsScreenState extends State<NotificationsScreen>
    with WidgetsBindingObserver {
  final FirebaseFirestore _firestore = FirebaseFirestore.instance;
  bool _isLoading = true;
  StreamSubscription<QuerySnapshot>? _notificationSubscription;
  int _unreadCount = 0;
  final List<String> _shownNotificationIds = []; // Track shown popups
  final ScrollController _scrollController = ScrollController();

  // Add a cache for user emails
  final Map<String, String> _userEmailCache = {};

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _setupRealtimeListener();
    // Do not mark all as read on open; let user control this
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _notificationSubscription?.cancel();
    _scrollController.dispose();
    super.dispose();
  }

  void _setupRealtimeListener() {
    _notificationSubscription = _firestore
        .collection('users')
        .doc(widget.userId)
        .collection('notifications')
        .orderBy('timestamp', descending: true)
        .snapshots()
        .listen(
      (snapshot) {
        _handleRealtimeUpdate(snapshot);
      },
      onError: (error) {
        debugPrint("Error listening to notifications: $error");
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text('Error loading notifications: $error'),
              backgroundColor: Colors.red,
            ),
          );
        }
      },
    );
  }

  void _handleRealtimeUpdate(QuerySnapshot snapshot) {
    if (!mounted) return;

    final currentNotifications = snapshot.docs;

    // Only show popup for new, unread notifications
    for (final doc in currentNotifications) {
      final data = doc.data() as Map<String, dynamic>;
      final isRead = data['read'] ?? false;
      if (!isRead && !_shownNotificationIds.contains(doc.id)) {
        _shownNotificationIds.add(doc.id);
        _showNewNotificationPopup(data);
      }
    }

    // Update unread count
    final unreadCount = currentNotifications
        .where((doc) => !((doc.data() as Map<String, dynamic>)['read'] ?? false))
        .length;

    setState(() {
      _unreadCount = unreadCount;
      _isLoading = false;
    });
  }

  void _showNewNotificationPopup(Map<String, dynamic> notification) {
    if (!mounted) return;

    final message = notification['message'] ?? 'New notification';
    final type = notification['type'] ?? '';
    final fromUser = notification['fromUserName'] ?? 'Unknown';

    // Only show one dialog/snackbar at a time
    if (type == 'sos') {
      if (ModalRoute.of(context)?.isCurrent ?? true) {
        _showSOSNotificationDialog(notification, fromUser);
      }
    } else {
      _showSnackBarNotification(message, type);
    }
  }

  void _showSOSNotificationDialog(
      Map<String, dynamic> notification, String fromUser) {
    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (context) => AlertDialog(
        backgroundColor: _darkColor,
        icon: Icon(Icons.warning, color: Colors.red, size: 48),
        title: Text(
          'SOS ALERT!',
          style: TextStyle(
            color: Colors.red,
            fontWeight: FontWeight.bold,
            fontSize: 24,
          ),
          textAlign: TextAlign.center,
        ),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              padding: EdgeInsets.all(16),
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(8),
              ),
              child: Column(
                children: [
                  Text(
                    '$fromUser needs immediate help!',
                    style: TextStyle(
                      fontWeight: FontWeight.bold,
                      fontSize: 18,
                      color: Colors.red[800],
                    ),
                    textAlign: TextAlign.center,
                  ),
                  SizedBox(height: 12),
                  Text(
                    notification['message'] ?? 'Emergency situation detected',
                    style: TextStyle(fontSize: 16),
                    textAlign: TextAlign.center,
                  ),
                ],
              ),
            ),
            SizedBox(height: 20),
            Text(
              'What would you like to do?',
              style: TextStyle(
                fontWeight: FontWeight.w500,
                fontSize: 16,
              ),
            ),
            SizedBox(height: 16),
            Row(
              children: [
                if (notification['fromPhoneNumber'] != null)
                  Expanded(
                    child: ElevatedButton.icon(
                      onPressed: () {
                        Navigator.pop(context);
                        _launchCall(notification['fromPhoneNumber'].toString());
                      },
                      icon: Icon(Icons.call, size: 20),
                      label: Text('CALL'),
                      style: ElevatedButton.styleFrom(
                        backgroundColor: Colors.green,
                        foregroundColor: Colors.white,
                        padding: EdgeInsets.symmetric(vertical: 12),
                      ),
                    ),
                  ),
                if (notification['fromPhoneNumber'] != null) SizedBox(width: 8),
                Expanded(
                  child: ElevatedButton.icon(
                    onPressed: () {
                      Navigator.pop(context);
                      _handleNotificationTap(notification);
                    },
                    icon: Icon(Icons.location_on, size: 20),
                    label: Text('LOCATE'),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: Colors.blue,
                      foregroundColor: Colors.white,
                      padding: EdgeInsets.symmetric(vertical: 12),
                    ),
                  ),
                ),
              ],
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: Text(
              'Dismiss',
              style: TextStyle(color: Colors.grey[700]),
            ),
          ),
        ],
      ),
    );
  }

  void _showSnackBarNotification(String message, String type) {
    Color backgroundColor;
    IconData iconData;
    String typeLabel;

    switch (type) {
      case 'sos_cancel':
        backgroundColor = Colors.green;
        iconData = Icons.check_circle;
        typeLabel = 'SOS Cancelled';
        break;
      case 'sos_update':
        backgroundColor = Colors.blue;
        iconData = Icons.location_on;
        typeLabel = 'Location Update';
        break;
      case 'friend_added':
        backgroundColor = Colors.blueAccent;
        iconData = Icons.person_add_alt_1;
        typeLabel = 'Friend Added';
        break;
      default:
        backgroundColor = Colors.grey[800]!;
        iconData = Icons.notifications;
        typeLabel = 'Notification';
    }

    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Row(
          children: [
            Icon(iconData, color: Colors.white, size: 24),
            SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    typeLabel,
                    style: TextStyle(
                      fontWeight: FontWeight.bold,
                      fontSize: 14,
                    ),
                  ),
                  Text(
                    message,
                    style: TextStyle(fontSize: 13),
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                  ),
                ],
              ),
            ),
          ],
        ),
        backgroundColor: backgroundColor,
        duration: Duration(seconds: 5),
        behavior: SnackBarBehavior.floating,
        action: SnackBarAction(
          label: 'VIEW',
          textColor: Colors.white,
          onPressed: () {
            // Scroll to top to show the new notification
            if (_scrollController.hasClients) {
              _scrollController.animateTo(
                0,
                duration: Duration(milliseconds: 300),
                curve: Curves.easeInOut,
              );
            }
          },
        ),
      ),
    );
  }

  // Helper to get sender email, with cache
  Future<String> _getSenderEmail(Map<String, dynamic> data) async {
    if (data['fromUserEmail'] != null) {
      return data['fromUserEmail'];
    }
    final fromUserId = data['fromUserId'];
    if (fromUserId == null) return 'Unknown User';
    if (_userEmailCache.containsKey(fromUserId)) {
      return _userEmailCache[fromUserId]!;
    }
    try {
      final doc = await _firestore.collection('users').doc(fromUserId).get();
      final email = doc.data()?['email'];
      if (email != null) {
        _userEmailCache[fromUserId] = email;
        return email;
      }
    } catch (_) {}
    return 'Unknown User';
  }

  Future<void> _markAllAsRead() async {
    final confirm = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Row(
          children: [
            Icon(Icons.mark_email_read, color: Colors.blue),
            SizedBox(width: 8),
            Text('Mark All as Read?'),
          ],
        ),
        content: Text(
          'Are you sure you want to mark all notifications as read?',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: Text('Cancel'),
          ),
          ElevatedButton(
            onPressed: () => Navigator.pop(context, true),
            style: ElevatedButton.styleFrom(backgroundColor: Colors.blue),
            child: Text('Mark All', style: TextStyle(color: Colors.white)),
          ),
        ],
      ),
    );

    if (confirm != true) return;

    try {
      final unreadDocs = await _firestore
          .collection('users')
          .doc(widget.userId)
          .collection('notifications')
          .where('read', isEqualTo: false)
          .get();

      if (unreadDocs.docs.isNotEmpty) {
        final batch = _firestore.batch();
        for (final doc in unreadDocs.docs) {
          batch.update(doc.reference, {'read': true});
        }
        await batch.commit();
      }
      if (!mounted) return;
      // Update unread count immediately
      setState(() {
        _unreadCount = 0;
      });
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Error marking as read: $e')),
      );
    }
  }

  Future<void> _handleNotificationTap(Map<String, dynamic> notification,
      {String? docId}) async {
    // Mark as read if not already
    if (!(notification['read'] ?? false) && docId != null) {
      try {
        await _firestore
            .collection('users')
            .doc(widget.userId)
            .collection('notifications')
            .doc(docId)
            .update({'read': true});
      } catch (e) {
        // Optionally handle error
      }
    }

    if (!mounted) return;
    if (notification['type'] == 'sos' || notification['type'] == 'sos_update') {
      final location = notification['location'] as GeoPoint?;
      if (location != null) {
        Navigator.push(
          context,
          MaterialPageRoute(
            builder: (_) => FriendTrackingScreen(
              userId: widget.userId,
              sosContactName: notification['fromUserName'] as String? ?? 'SOS',
              initialPosition: LatLng(location.latitude, location.longitude),
            ),
          ),
        );
      } else {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
              content: Text(
                  'No location was available when this alert was sent. Check Track Friends for live updates.')),
        );
      }
    } else if (notification['type'] == 'friend_added') {
      // Show a more detailed message with sender's email if available
      String sender = notification['fromUserEmail'] ??
          notification['fromUserName'] ??
          'A user';
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('$sender added you as a friend!')),
      );
    }
  }

  Future<void> _launchCall(String phoneNumber) async {
    try {
      final Uri uri = Uri.parse('tel:$phoneNumber');
      if (await canLaunchUrl(uri)) {
        await launchUrl(uri);
      } else {
        throw 'Could not launch $phoneNumber';
      }
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Could not launch call: $e'),
          backgroundColor: Colors.red,
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Row(
          children: [
            Text('Notifications'),
            if (_unreadCount > 0) ...[
              SizedBox(width: 8),
              Container(
                padding: EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                decoration: BoxDecoration(
                  color: Colors.red,
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Text(
                  '$_unreadCount',
                  style: TextStyle(
                    color: Colors.white,
                    fontSize: 12,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ),
            ],
          ],
        ),
        actions: [
          IconButton(
            icon: const Icon(Icons.mark_email_read),
            onPressed: _unreadCount > 0 ? _markAllAsRead : null,
            tooltip: 'Mark All Read',
          ),
          IconButton(
            icon: const Icon(Icons.delete_outline),
            onPressed: () => _confirmClearAll(),
            tooltip: 'Clear All',
          ),
        ],
      ),
      body: StreamBuilder<QuerySnapshot>(
        stream: _firestore
            .collection('users')
            .doc(widget.userId)
            .collection('notifications')
            .orderBy('timestamp', descending: true)
            .snapshots(),
        builder: (context, snapshot) {
          if (_isLoading) {
            return const Center(
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  CircularProgressIndicator(),
                  SizedBox(height: 16),
                  Text('Loading notifications...'),
                ],
              ),
            );
          }

          if (snapshot.hasError) {
            return Center(
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(Icons.error_outline, size: 64, color: Colors.red),
                  SizedBox(height: 16),
                  Text(
                    'Error loading notifications',
                    style: TextStyle(fontSize: 18, color: Colors.red),
                  ),
                  SizedBox(height: 8),
                  Text(
                    '${snapshot.error}',
                    style: TextStyle(color: Colors.grey[600]),
                    textAlign: TextAlign.center,
                  ),
                  SizedBox(height: 16),
                  ElevatedButton.icon(
                    onPressed: _refreshNotifications,
                    icon: Icon(Icons.refresh),
                    label: Text('Retry'),
                  ),
                ],
              ),
            );
          }

          if (!snapshot.hasData || snapshot.data!.docs.isEmpty) {
            return Center(
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(Icons.notifications_none, size: 64, color: Colors.grey),
                  SizedBox(height: 16),
                  Text(
                    'No notifications yet',
                    style: TextStyle(fontSize: 18, color: Colors.grey),
                  ),
                  SizedBox(height: 8),
                  Text(
                    'You\'ll see friend requests and alerts here',
                    style: TextStyle(color: Colors.grey[600]),
                    textAlign: TextAlign.center,
                  ),
                  SizedBox(height: 24),
                  ElevatedButton.icon(
                    onPressed: _refreshNotifications,
                    icon: Icon(Icons.refresh),
                    label: Text('Refresh'),
                  ),
                ],
              ),
            );
          }

          final notifications = snapshot.data!.docs;

          return RefreshIndicator(
            onRefresh: _refreshNotifications,
            child: ListView.builder(
              controller: _scrollController,
              itemCount: notifications.length,
              padding: EdgeInsets.symmetric(vertical: 8),
              itemBuilder: (context, index) {
                final doc = notifications[index];
                final data = doc.data() as Map<String, dynamic>;
                final isRead = data['read'] ?? false;
                final timestamp = (data['timestamp'] as Timestamp?)?.toDate();
                final phone = data['fromPhoneNumber']?.toString() ?? '';
                final type = data['type'] ?? '';

                return FutureBuilder<String>(
                  future: _getSenderEmail(data),
                  builder: (context, snapshot) {
                    final fromUser = snapshot.data ?? '...';
                    return Padding(
                      padding: EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                      child: Card(
                        elevation: isRead ? 1 : 4,
                        color: isRead
                            ? null
                            : const Color.fromARGB(255, 124, 135, 253),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12),
                          side: BorderSide(
                            color: isRead ? Colors.grey[300]! : Colors.blue,
                            width: isRead ? 0.5 : 2,
                          ),
                        ),
                        child: Dismissible(
                          key: Key(doc.id),
                          background: Container(
                            decoration: BoxDecoration(
                              color: Colors.red,
                              borderRadius: BorderRadius.circular(12),
                            ),
                            alignment: Alignment.centerRight,
                            padding: EdgeInsets.only(right: 20),
                            child: Column(
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: [
                                Icon(Icons.delete,
                                    color: Colors.white, size: 28),
                                Text(
                                  'Delete',
                                  style: TextStyle(
                                    color: Colors.white,
                                    fontWeight: FontWeight.bold,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          direction: DismissDirection.endToStart,
                          confirmDismiss: (direction) async {
                            return await showDialog<bool>(
                                  context: context,
                                  builder: (context) => AlertDialog(
                                    title: Text('Delete Notification?'),
                                    content:
                                        Text('This action cannot be undone.'),
                                    actions: [
                                      TextButton(
                                        onPressed: () =>
                                            Navigator.pop(context, false),
                                        child: Text('Cancel'),
                                      ),
                                      TextButton(
                                        onPressed: () =>
                                            Navigator.pop(context, true),
                                        style: TextButton.styleFrom(
                                            foregroundColor: Colors.red),
                                        child: Text('Delete'),
                                      ),
                                    ],
                                  ),
                                ) ??
                                false;
                          },
                          onDismissed: (direction) =>
                              _deleteNotification(doc.id),
                          child: ListTile(
                            contentPadding: EdgeInsets.all(16),
                            leading: _getNotificationIcon(type),
                            title: Text(
                              data['message'] ?? 'Notification',
                              style: TextStyle(
                                fontWeight: isRead
                                    ? FontWeight.normal
                                    : FontWeight.bold,
                                fontSize: 16,
                              ),
                            ),
                            subtitle: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                SizedBox(height: 4),
                                Row(
                                  children: [
                                    Icon(
                                      Icons.person,
                                      size: 14,
                                      color: Colors.white,
                                    ),
                                    SizedBox(width: 4),
                                    Text(
                                      fromUser,
                                      style: TextStyle(
                                        fontSize: 14,
                                        color: Colors.white,
                                        fontWeight: FontWeight.w500,
                                      ),
                                    ),
                                  ],
                                ),
                                if (timestamp != null) ...[
                                  SizedBox(height: 4),
                                  Row(
                                    children: [
                                      Icon(
                                        Icons.access_time,
                                        size: 14,
                                        color: Colors.white,
                                      ),
                                      SizedBox(width: 4),
                                      Text(
                                        DateFormat('MMM dd, yyyy - hh:mm a')
                                            .format(timestamp),
                                        style: TextStyle(
                                          fontSize: 12,
                                          color: Colors.white,
                                        ),
                                      ),
                                    ],
                                  ),
                                ],
                              ],
                            ),
                            trailing: phone.isNotEmpty
                                ? Container(
                                    decoration: BoxDecoration(
                                      color: Colors.green[100],
                                      shape: BoxShape.circle,
                                    ),
                                    child: IconButton(
                                      icon: const Icon(Icons.call,
                                          color: Colors.green),
                                      onPressed: () => _launchCall(phone),
                                      tooltip: 'Call $fromUser',
                                    ),
                                  )
                                : _getNotificationTrailing(type),
                            onTap: () =>
                                _handleNotificationTap(data, docId: doc.id),
                          ),
                        ),
                      ),
                    );
                  },
                );
              },
            ),
          );
        },
      ),
    );
  }

  Widget _getNotificationIcon(String? type) {
    const defaultIcon = Icon(Icons.notifications);
    if (type == null) return defaultIcon;

    switch (type) {
      case 'sos':
        return Container(
          padding: EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: Colors.red[100],
            shape: BoxShape.circle,
          ),
          child: Icon(Icons.warning, color: Colors.red, size: 24),
        );
      case 'sos_cancel':
        return Container(
          padding: EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: Colors.green[100],
            shape: BoxShape.circle,
          ),
          child: Icon(Icons.check_circle, color: Colors.green, size: 24),
        );
      case 'sos_update':
        return Container(
          padding: EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: Colors.blue[100],
            shape: BoxShape.circle,
          ),
          child: Icon(Icons.location_on, color: Colors.blue, size: 24),
        );
      case 'friend_added':
        return Container(
          padding: EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: Colors.blue[100],
            shape: BoxShape.circle,
          ),
          child:
              Icon(Icons.person_add_alt_1, color: Colors.blueAccent, size: 24),
        );
      default:
        return Container(
          padding: EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: Colors.grey[200],
            shape: BoxShape.circle,
          ),
          child: Icon(Icons.notifications, color: Colors.grey[700], size: 24),
        );
    }
  }

  Widget? _getNotificationTrailing(String? type) {
    if (type == 'sos' || type == 'sos_update') {
      return Icon(
        Icons.arrow_forward_ios,
        size: 16,
        color: Colors.grey[600],
      );
    }
    return null;
  }

  Future<void> _deleteNotification(String docId) async {
    try {
      await _firestore
          .collection('users')
          .doc(widget.userId)
          .collection('notifications')
          .doc(docId)
          .delete();

      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Row(
            children: [
              Icon(Icons.check, color: Colors.white),
              SizedBox(width: 8),
              Text('Notification deleted'),
            ],
          ),
          backgroundColor: Colors.green,
        ),
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Row(
            children: [
              Icon(Icons.error, color: Colors.white),
              SizedBox(width: 8),
              Text('Failed to delete: $e'),
            ],
          ),
          backgroundColor: Colors.red,
        ),
      );
    }
  }

  Future<void> _refreshNotifications() async {
    setState(() => _isLoading = true);
    await Future.delayed(Duration(milliseconds: 500));
    if (!mounted) return;
    setState(() => _isLoading = false);
  }

  Future<void> _confirmClearAll() async {
    final confirm = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Row(
          children: [
            Icon(Icons.warning, color: Colors.orange),
            SizedBox(width: 8),
            Text('Clear All Notifications?'),
          ],
        ),
        content: Text(
          'This will permanently remove all notifications. This action cannot be undone.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: Text('Cancel'),
          ),
          ElevatedButton(
            onPressed: () => Navigator.pop(context, true),
            style: ElevatedButton.styleFrom(backgroundColor: Colors.red),
            child: Text('Clear All', style: TextStyle(color: Colors.white)),
          ),
        ],
      ),
    );

    if (confirm == true) {
      try {
        setState(() => _isLoading = true);

        final batch = _firestore.batch();
        final notifications = await _firestore
            .collection('users')
            .doc(widget.userId)
            .collection('notifications')
            .get();

        for (final doc in notifications.docs) {
          batch.delete(doc.reference);
        }

        await batch.commit();

        if (!mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Row(
              children: [
                Icon(Icons.check, color: Colors.white),
                SizedBox(width: 8),
                Text('All notifications cleared'),
              ],
            ),
            backgroundColor: Colors.green,
          ),
        );
      } catch (e) {
      if (!mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Row(
              children: [
                Icon(Icons.error, color: Colors.white),
                SizedBox(width: 8),
                Text('Failed to clear notifications: $e'),
              ],
            ),
            backgroundColor: Colors.red,
          ),
        );
      } finally {
        setState(() => _isLoading = false);
      }
    }
  }
}
