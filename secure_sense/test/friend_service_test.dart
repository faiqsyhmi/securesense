import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:secure_sense/services/friend_service.dart';
import 'package:secure_sense/widgets/friend_request_list.dart';

void main() {
  late FakeFirebaseFirestore db;
  FriendService as(String id) =>
      FriendService(userId: id, name: id, contact: '$id@x.com', firestore: db);
  Future<List<String>> ids(String user, String collection) async =>
      (await db.collection('users/$user/$collection').get())
          .docs
          .map((d) => d.id)
          .toList();

  setUp(() async {
    db = FakeFirebaseFirestore();
    for (final id in ['ana', 'ben']) {
      await db.doc('users/$id').set({'email': '$id@x.com'});
    }
  });

  test('a request creates no friendship until it is accepted', () async {
    expect(
        await as('ana').sendRequest(' Ben@x.com '), FriendRequestResult.sent);
    expect(await ids('ana', 'friends'), isEmpty);
    expect(await ids('ben', 'friends'), isEmpty);
    expect(await as('ana').sendRequest('ben@x.com'),
        FriendRequestResult.alreadySent);

    await as('ben').accept('ana');
    expect(await ids('ana', 'friends'), ['ben']);
    expect(await ids('ben', 'friends'), ['ana']);
    expect(await ids('ben', 'friendRequests'), isEmpty);
    expect(await ids('ana', 'notifications'), hasLength(1));
    expect(await as('ana').sendRequest('ben@x.com'),
        FriendRequestResult.alreadyFriends);

    await as('ana').remove('ben');
    expect(await ids('ana', 'friends'), isEmpty);
    expect(await ids('ben', 'friends'), isEmpty);
  });

  test('asking someone who already asked you accepts their request', () async {
    await as('ana').sendRequest('ben@x.com');
    expect(
        await as('ben').sendRequest('ana@x.com'), FriendRequestResult.accepted);
    expect(await ids('ana', 'friends'), ['ben']);
    expect(await ids('ben', 'friendRequests'), isEmpty);
  });

  test('rejects unknown addresses and your own', () async {
    expect(
        await as('ana').sendRequest('no@x.com'), FriendRequestResult.notFound);
    expect(await as('ana').sendRequest('ana@x.com'), FriendRequestResult.self);
  });

  for (final accept in [true, false]) {
    testWidgets('list: ${accept ? 'Accept' : 'Decline'}', (tester) async {
      await as('ana').sendRequest('ben@x.com');
      await tester.pumpWidget(MaterialApp(
        home: Scaffold(
            body: FriendRequestList(service: as('ben'), firestore: db)),
      ));
      await tester.pumpAndSettle();
      expect(find.text('ana wants to be your friend'), findsOneWidget);
      expect(find.text('ana@x.com'), findsOneWidget);
      await tester.tap(find.text(accept ? 'Accept' : 'Decline'));
      await tester.pumpAndSettle();
      expect(find.text('ana@x.com'), findsNothing);
      expect(await ids('ben', 'friends'), accept ? ['ana'] : isEmpty);
    });
  }
}
