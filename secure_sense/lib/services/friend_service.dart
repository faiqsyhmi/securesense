import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/foundation.dart';

enum FriendRequestResult {
  sent,
  accepted,
  notFound,
  self,
  alreadyFriends,
  alreadySent
}

class FriendRequest {
  const FriendRequest(this.senderId, this.name, this.contact);

  final String senderId;
  final String name;

  /// The sender's sign-in e-mail or phone number, which the rules verify.
  /// [name] is free text, so show both.
  final String contact;
}

/// Friendships exist only after the other person accepts a request.
/// `firestore.rules` enforces the same steps.
class FriendService {
  FriendService({
    required this.userId,
    required this.name,
    required this.contact,
    FirebaseFirestore? firestore,
  }) : _firestore = firestore ?? FirebaseFirestore.instance;

  factory FriendService.forCurrentUser() {
    final user = FirebaseAuth.instance.currentUser!;
    String? filled(String? value) =>
        value == null || value.trim().isEmpty ? null : value.trim();
    final contact = filled(user.email) ?? filled(user.phoneNumber) ?? '';
    return FriendService(
      userId: user.uid,
      name: filled(user.displayName) ?? (contact.isEmpty ? 'Someone' : contact),
      contact: contact,
    );
  }

  final String userId;
  final String name;
  final String contact;
  final FirebaseFirestore _firestore;

  DocumentReference<Map<String, dynamic>> _user(String id) =>
      _firestore.collection('users').doc(id);
  DocumentReference<Map<String, dynamic>> _friend(String of, String id) =>
      _user(of).collection('friends').doc(id);
  DocumentReference<Map<String, dynamic>> _request(String to, String from) =>
      _user(to).collection('friendRequests').doc(from);

  static Stream<List<FriendRequest>> requests(String userId,
          {FirebaseFirestore? firestore}) =>
      (firestore ?? FirebaseFirestore.instance)
          .collection('users')
          .doc(userId)
          .collection('friendRequests')
          .snapshots()
          .map((snapshot) => [
                for (final doc in snapshot.docs)
                  FriendRequest(
                    doc.id,
                    doc.data()['name'] as String? ?? '',
                    doc.data()['contact'] as String? ?? '',
                  ),
              ]);

  Future<FriendRequestResult> sendRequest(String email) async {
    final found = await _firestore
        .collection('users')
        .where('email', isEqualTo: email.trim().toLowerCase())
        .limit(1)
        .get();
    if (found.docs.isEmpty) return FriendRequestResult.notFound;
    final otherId = found.docs.first.id;
    if (otherId == userId) return FriendRequestResult.self;
    if ((await _friend(userId, otherId).get()).exists) {
      return FriendRequestResult.alreadyFriends;
    }
    // They asked first, so both sides have now agreed.
    if ((await _request(userId, otherId).get()).exists) {
      await accept(otherId);
      return FriendRequestResult.accepted;
    }
    final request = _request(otherId, userId);
    if ((await request.get()).exists) return FriendRequestResult.alreadySent;
    await request.set({
      'name': name.length > 100 ? name.substring(0, 100) : name,
      'contact': contact,
      'createdAt': FieldValue.serverTimestamp(),
    });
    return FriendRequestResult.sent;
  }

  Future<void> accept(String senderId) async {
    final friendship = {
      'addedAt': FieldValue.serverTimestamp(),
      'isSharing': false,
      'receiveAlerts': true,
    };
    final batch = _firestore.batch()
      ..set(_friend(userId, senderId), friendship)
      ..set(_friend(senderId, userId), friendship)
      ..delete(_request(userId, senderId))
      ..delete(_request(senderId, userId));
    await batch.commit();
    try {
      await _user(senderId).collection('notifications').add({
        'type': 'friend_added',
        'message': '$name accepted your friend request.',
        'fromUserId': userId,
        'fromUserName': name,
        'timestamp': FieldValue.serverTimestamp(),
        'read': false,
      });
    } catch (e) {
      // The friendship itself is saved.
      debugPrint('Friend not notified: $e');
    }
  }

  Future<void> decline(String senderId) => _request(userId, senderId).delete();

  /// Ends the friendship on both sides.
  Future<void> remove(String friendId) => (_firestore.batch()
        ..delete(_friend(userId, friendId))
        ..delete(_friend(friendId, userId)))
      .commit();
}
