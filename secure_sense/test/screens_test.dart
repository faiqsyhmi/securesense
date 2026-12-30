import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:secure_sense/ai/emergency_screen.dart';
import 'package:secure_sense/screens/panic_alert_screen.dart';
import 'package:secure_sense/services/sos_service.dart';

void main() {
  group('EmergencyScreen', () {
    Future<List<String>> open(WidgetTester tester) async {
      final calls = <String>[];
      await tester.pumpWidget(MaterialApp(
        home: Builder(
          builder: (context) => TextButton(
            onPressed: () => Navigator.push(
              context,
              MaterialPageRoute(
                builder: (_) => EmergencyScreen(
                  playAlarm: false,
                  countdown: const Duration(seconds: 3),
                  onSendSos: () => calls.add('sos'),
                ),
              ),
            ),
            child: const Text('open'),
          ),
        ),
      ));
      await tester.tap(find.text('open'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 500));
      return calls;
    }

    testWidgets('sends one SOS when nobody responds', (tester) async {
      final calls = await open(tester);
      expect(calls, isEmpty);
      for (var i = 0; i < 6; i++) {
        await tester.pump(const Duration(seconds: 1));
      }
      expect(calls, ['sos']);
      await tester.pumpAndSettle();
      expect(find.text('open'), findsOneWidget);
    });

    testWidgets("I'M SAFE cancels the countdown", (tester) async {
      final calls = await open(tester);
      await tester.tap(find.text("I'M SAFE"));
      await tester.pumpAndSettle();
      await tester.pump(const Duration(seconds: 10));
      expect(calls, isEmpty);
      expect(find.text('open'), findsOneWidget);
    });

    testWidgets('can be sent immediately', (tester) async {
      final calls = await open(tester);
      await tester.tap(find.text('Send SOS now'));
      await tester.pumpAndSettle();
      expect(calls, ['sos']);
    });
  });

  testWidgets('panic screen warns when nobody was alerted, and can cancel',
      (tester) async {
    final sos = SosService(
      firestore: FakeFirebaseFirestore(),
      currentPosition: () async => null,
      lastKnownPosition: () async => null,
    );
    await tester.pumpWidget(
        MaterialApp(home: PanicAlertScreen(userId: 'me', service: sos)));
    await tester.tap(find.text('HELP !!'));
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
    expect(sos.isActive, isTrue);
    expect(find.textContaining('Nobody was alerted'), findsOneWidget);

    await tester.tap(find.textContaining('SOS ACTIVE'));
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
    await tester.tap(find.text('Cancel SOS'));
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
    expect(sos.isActive, isFalse);
    expect(find.text('HELP !!'), findsOneWidget);
    await tester.pump(const Duration(seconds: 10));
  });
}
