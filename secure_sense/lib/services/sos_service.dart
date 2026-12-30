import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/foundation.dart';
import 'package:geolocator/geolocator.dart';

import 'live_location.dart';

enum DeliveryStatus {
  sending,

  /// Accepted by the server.
  sent,

  /// Stored on the phone; Firestore sends it when the connection returns.
  queued,
  failed,
}

class SosContact {
  SosContact(this.id, this.name, this.phoneNumber);

  final String id;
  final String name;
  final String phoneNumber;
  DeliveryStatus status = DeliveryStatus.sending;
}

/// Sends and tracks SOS alerts.
///
/// Lives outside the widget tree so an active alert keeps updating while the
/// user moves between screens.
class SosService extends ChangeNotifier {
  SosService({
    FirebaseFirestore? firestore,
    Future<Position?> Function()? currentPosition,
    Future<Position?> Function()? lastKnownPosition,
    this.networkTimeout = const Duration(seconds: 8),
    this.updateInterval = const Duration(minutes: 1),
  })  : _firestoreOverride = firestore,
        _currentPosition = currentPosition ?? _readCurrentPosition,
        _lastKnownPosition = lastKnownPosition ?? _readLastKnownPosition;

  static final SosService instance = SosService();

  final FirebaseFirestore? _firestoreOverride;
  final Future<Position?> Function() _currentPosition;
  final Future<Position?> Function() _lastKnownPosition;
  final Duration networkTimeout;
  final Duration updateInterval;

  FirebaseFirestore get _firestore =>
      _firestoreOverride ?? FirebaseFirestore.instance;

  String? _userId;
  DocumentReference<Map<String, dynamic>>? _record;
  Timer? _updateTimer;
  // Bumped on every start and stop so late async work from an old alert is dropped.
  int _generation = 0;

  bool get isActive => _userId != null;

  /// True until the contact list has been read.
  bool get isLoadingContacts => _isLoadingContacts;
  bool _isLoadingContacts = false;

  List<SosContact> get contacts => List.unmodifiable(_contacts);
  List<SosContact> _contacts = [];

  /// Starts an alert. Completes once every contact has been attempted.
  Future<void> trigger(String userId) async {
    if (isActive) return;
    final generation = ++_generation;
    bool stale() => generation != _generation;

    _userId = userId;
    _contacts = [];
    _isLoadingContacts = true;
    notifyListeners();

    final record = _record = _user(userId).collection('sosHistory').doc();
    unawaited(_write(record.set({
      'alertStart': FieldValue.serverTimestamp(),
      'alertEnd': null,
      'location': null,
    })));
    _updateTimer = Timer.periodic(
        updateInterval, (_) => _publishLocation(generation, notify: false));

    // Alert people with whatever is known right now. A fresh GPS fix can take
    // many seconds and follows as an update.
    final results = await Future.wait([
      _loadContacts(userId),
      _loadProfile(userId),
      _positionOrNull(_lastKnownPosition),
    ]);
    if (stale()) return;
    _contacts = results[0] as List<SosContact>;
    final profile = results[1] as Map<String, dynamic>;
    final position = results[2] as Position?;
    _isLoadingContacts = false;
    notifyListeners();

    final name = _displayName(profile);
    unawaited(_write(_setLive(userId, position, active: true, starting: true)));
    await _notifyContacts(generation, {
      'type': 'sos',
      'title': 'SOS Emergency Alert',
      'message': '$name has triggered an SOS alert!',
      'fromUserName': name,
      if (profile['phoneNumber'] case final String phone when phone.isNotEmpty)
        'fromPhoneNumber': phone,
      'sosAlertId': record.id,
      if (position != null)
        'location': GeoPoint(position.latitude, position.longitude),
    });
    unawaited(_publishLocation(generation, notify: true));
  }

  /// Ends the alert and tells everyone who was alerted.
  Future<void> cancel() async {
    final userId = _userId;
    if (userId == null) return;
    final generation = ++_generation;
    _updateTimer?.cancel();
    _userId = null;
    _isLoadingContacts = false;
    notifyListeners();

    await Future.wait([
      _write(_record!.update({'alertEnd': FieldValue.serverTimestamp()})),
      _write(_setLive(userId, null, active: false)),
      _notifyContacts(
        generation,
        {
          'type': 'sos_cancel',
          'title': 'SOS Cancelled',
          'message': 'SOS alert cancelled.',
        },
        from: userId,
        trackStatus: false,
      ),
    ]);
  }

  DocumentReference<Map<String, dynamic>> _user(String id) =>
      _firestore.collection('users').doc(id);

  Future<void> _setLive(String userId, Position? position,
          {required bool active, bool starting = false}) =>
      liveLocationRef(_firestore, userId).set({
        'sosActive': active,
        if (starting) 'sosStartedAt': FieldValue.serverTimestamp(),
        if (position != null) ...locationFields(position),
      }, SetOptions(merge: true));

  /// Friends that receive alerts. Asks the server first: a query against an
  /// empty cache succeeds with no results, which would alert nobody.
  Future<List<SosContact>> _loadContacts(String userId) async {
    final query =
        _user(userId).collection('friends').where('receiveAlerts', isEqualTo: true);
    QuerySnapshot<Map<String, dynamic>> friends;
    try {
      friends = await query
          .get(const GetOptions(source: Source.server))
          .timeout(networkTimeout);
    } catch (e) {
      debugPrint('SOS contacts: falling back to cache: $e');
      try {
        friends = await query.get(const GetOptions(source: Source.cache));
      } catch (_) {
        return [];
      }
    }
    return Future.wait(friends.docs.map((friend) async {
      final profile = await _loadProfile(friend.id);
      return SosContact(friend.id, _displayName(profile, fallback: 'Contact'),
          profile['phoneNumber'] as String? ?? '');
    }));
  }

  /// Never throws: an unreadable profile must not stop an alert.
  Future<Map<String, dynamic>> _loadProfile(String userId) async {
    try {
      final doc = await _user(userId).get().timeout(networkTimeout);
      return doc.data() ?? {};
    } catch (e) {
      debugPrint('SOS: profile unavailable: $e');
      return {};
    }
  }

  static String _displayName(Map<String, dynamic> profile,
      {String fallback = 'A friend'}) {
    for (final key in ['fullName', 'name']) {
      final value = profile[key];
      if (value is String && value.trim().isNotEmpty) return value.trim();
    }
    return fallback;
  }

  /// Notifies each contact on its own, so one failure cannot affect the others.
  Future<void> _notifyContacts(
    int generation,
    Map<String, dynamic> notification, {
    String? from,
    bool trackStatus = true,
  }) async {
    final sender = from ?? _userId;
    await Future.wait(_contacts.map((contact) async {
      final write = _user(contact.id).collection('notifications').doc().set({
        ...notification,
        'fromUserId': sender,
        'timestamp': FieldValue.serverTimestamp(),
        'read': false,
      });
      void report(DeliveryStatus status) {
        if (!trackStatus || generation != _generation) return;
        contact.status = status;
        notifyListeners();
      }

      final status = await _write(write);
      report(status);
      if (status == DeliveryStatus.queued) {
        // Resolves when the connection returns.
        write.then((_) => report(DeliveryStatus.sent),
            onError: (Object _) => report(DeliveryStatus.failed));
      }
    }));
  }

  Future<void> _publishLocation(int generation, {required bool notify}) async {
    final position = await _positionOrNull(_currentPosition);
    if (position == null || generation != _generation) return;
    final location = GeoPoint(position.latitude, position.longitude);
    await Future.wait([
      _write(_setLive(_userId!, position, active: true)),
      _write(_record!.update({
        'location': location,
        'lastUpdated': FieldValue.serverTimestamp(),
      })),
      if (notify)
        _notifyContacts(
          generation,
          {
            'type': 'sos_update',
            'title': 'SOS Location Update',
            'message': 'Current SOS location received.',
            'location': location,
          },
          trackStatus: false,
        ),
    ]);
  }

  /// Waits for the server to confirm a write. Offline writes never complete but
  /// stay queued, so a timeout means "queued", not "failed".
  Future<DeliveryStatus> _write(Future<void> write) async {
    try {
      await write.timeout(networkTimeout);
      return DeliveryStatus.sent;
    } on TimeoutException {
      return DeliveryStatus.queued;
    } catch (e) {
      debugPrint('SOS write failed: $e');
      return DeliveryStatus.failed;
    }
  }

  /// Missing GPS or permission must not stop an alert.
  static Future<Position?> _positionOrNull(
      Future<Position?> Function() read) async {
    try {
      return await read();
    } catch (e) {
      debugPrint('SOS: location unavailable: $e');
      return null;
    }
  }

  static Future<Position?> _readCurrentPosition() =>
      Geolocator.getCurrentPosition(
        locationSettings: const LocationSettings(
          accuracy: LocationAccuracy.high,
          timeLimit: Duration(seconds: 20),
        ),
      );

  static Future<Position?> _readLastKnownPosition() async {
    final position = await Geolocator.getLastKnownPosition();
    if (position == null) return null;
    // An old position would send help to the wrong place.
    final age = DateTime.now().difference(position.timestamp);
    return age < const Duration(minutes: 10) ? position : null;
  }

  @override
  void dispose() {
    _updateTimer?.cancel();
    super.dispose();
  }
}
