import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:geolocator/geolocator.dart';
import 'package:secure_sense/services/sos_service.dart';

Position position(double latitude) => Position(
      latitude: latitude,
      longitude: 101,
      timestamp: DateTime(2025),
      accuracy: 5,
      altitude: 0,
      altitudeAccuracy: 0,
      heading: 0,
      headingAccuracy: 0,
      speed: 0,
      speedAccuracy: 0,
    );

void main() {
  late FakeFirebaseFirestore db;

  setUp(() async {
    db = FakeFirebaseFirestore();
    await db.doc('users/me').set({'name': 'Aina', 'phoneNumber': '+60123'});
    await db.doc('users/mum').set({'name': 'Mum'});
    await db.doc('users/me/friends/mum').set({'receiveAlerts': true});
    // Profile unreadable (missing): must still be alerted.
    await db.doc('users/me/friends/ghost').set({'receiveAlerts': true});
    await db.doc('users/me/friends/muted').set({'receiveAlerts': false});
  });

  SosService service({
    Future<Position?> Function()? current,
    Future<Position?> Function()? lastKnown,
  }) {
    final sos = SosService(
      firestore: db,
      currentPosition: current ?? () async => position(3),
      lastKnownPosition: lastKnown ?? () async => null,
      networkTimeout: const Duration(milliseconds: 200),
    );
    addTearDown(sos.dispose);
    return sos;
  }

  Future<List<Map<String, dynamic>>> inbox(String user) async =>
      (await db.collection('users/$user/notifications').get())
          .docs
          .map((d) => d.data())
          .toList();

  Future<void> settle() => Future.delayed(const Duration(milliseconds: 50));

  test('alerts every contact, and only contacts', () async {
    final sos = service();
    await sos.trigger('me');

    expect(sos.isActive, isTrue);
    expect(sos.contacts.map((c) => c.status), everyElement(DeliveryStatus.sent));
    for (final id in ['mum', 'ghost']) {
      final alert = (await inbox(id)).firstWhere((n) => n['type'] == 'sos');
      expect(alert['fromUserId'], 'me');
      expect(alert['fromUserName'], 'Aina');
      expect(alert['fromPhoneNumber'], '+60123');
      expect(alert['read'], isFalse);
    }
    expect(await inbox('muted'), isEmpty);
  });

  test('does not wait for GPS, and sends the fix when it arrives', () async {
    final gps = Completer<Position?>();
    final sos = service(current: () => gps.future, lastKnown: () async => position(1));
    await sos.trigger('me');
    expect((await inbox('mum')).single['location'], const GeoPoint(1, 101));

    gps.complete(position(2));
    await settle();
    final update =
        (await inbox('mum')).firstWhere((n) => n['type'] == 'sos_update');
    expect(update['location'], const GeoPoint(2, 101));
    final live = (await db.doc('users/me/live/location').get()).data()!;
    expect(live['sosActive'], isTrue);
    expect(live['location'], const GeoPoint(2, 101));
  });

  test('still alerts when location is unavailable', () async {
    final sos = service(
      current: () async => throw Exception('no GPS'),
      lastKnown: () async => throw Exception('no permission'),
    );
    await sos.trigger('me');
    await settle();
    final alert = (await inbox('mum')).single;
    expect(alert['type'], 'sos');
    expect(alert.containsKey('location'), isFalse);
  });

  test('reports when there is nobody to alert', () async {
    final sos = service();
    await sos.trigger('ghost');
    expect(sos.isLoadingContacts, isFalse);
    expect(sos.contacts, isEmpty);
  });

  test('a second trigger while active does nothing', () async {
    final sos = service();
    await Future.wait([sos.trigger('me'), sos.trigger('me')]);
    expect((await inbox('mum')).where((n) => n['type'] == 'sos'), hasLength(1));
    expect((await db.collection('users/me/sosHistory').get()).docs, hasLength(1));
  });

  test('cancel closes the record, stops sharing and tells contacts', () async {
    final sos = service();
    await sos.trigger('me');
    await settle();
    await sos.cancel();

    expect(sos.isActive, isFalse);
    final record = (await db.collection('users/me/sosHistory').get()).docs.single;
    expect(record['alertEnd'], isNotNull);
    expect((await db.doc('users/me/live/location').get())['sosActive'], isFalse);
    expect((await inbox('mum')).last['type'], 'sos_cancel');
  });

  test('cancelling before contacts load sends no alert', () async {
    final slow = Completer<Position?>();
    final sos = service(lastKnown: () => slow.future);
    final sending = sos.trigger('me');
    await sos.cancel();
    slow.complete(null);
    await sending;
    await settle();
    expect(await inbox('mum'), isEmpty);
    expect((await db.doc('users/me/live/location').get())['sosActive'], isFalse);
  });

  test('can be triggered again after cancelling', () async {
    final sos = service();
    await sos.trigger('me');
    await sos.cancel();
    await sos.trigger('me');
    expect((await inbox('mum')).where((n) => n['type'] == 'sos'), hasLength(2));
  });
}
