import 'dart:async';

import 'package:dhundh_kavach/config.dart';
import 'package:dhundh_kavach/models/hazard_alert.dart';
import 'package:dhundh_kavach/services/alert_controller.dart';
import 'package:dhundh_kavach/services/phrases.dart';
import 'package:dhundh_kavach/theme.dart';
import 'package:dhundh_kavach/widgets/alert_overlay.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:geolocator/geolocator.dart';

import 'fakes.dart';

void main() {
  late FakeSocketService socket;
  late FakeAnnouncer announcer;

  const urgent = 'Accident 400 m ahead. Slow down.';
  const reminder = 'Accident 1.5 km ahead.';

  Future<void> receive(WidgetTester tester, String level, String message, {bool confirmed = true}) async {
    socket.handlers['alert:ahead']!({
      'hazardId': 'h_1',
      'type': 'crash',
      'distanceM': level == 'urgent' ? 400 : 1500,
      'message': message,
      'severity': 'high',
      'confirmed': confirmed,
      'level': level,
    });
    await tester.pump();
    await tester.pump(AppConfig.popupSlideDuration);
  }

  Future<void> pumpOverlay(WidgetTester tester) async {
    socket = FakeSocketService();
    announcer = FakeAnnouncer();
    final alerts = AlertController(socketService: socket, announcer: announcer);
    addTearDown(alerts.dispose);
    final trip = fakeTrip(positions: [const Stream<Position>.empty()], socketService: socket);
    await tester.pumpWidget(
      MaterialApp(
        home: AlertOverlay(alerts: alerts, trip: trip, child: const Text('map')),
      ),
    );
  }

  Material popup(WidgetTester tester) =>
      tester.widget(find.ancestor(of: find.text('Got it'), matching: find.byType(Material)).last);

  testWidgets('a confirmed crash shows in red, speaks, then hides', (tester) async {
    await pumpOverlay(tester);
    await receive(tester, 'urgent', urgent);
    expect(find.text('Entering crash zone'), findsOneWidget);
    expect(find.text('400 m'), findsOneWidget);
    expect(popup(tester).color, AlertLook.crash.background);
    expect(announcer.messages, ['Entering crash zone. $urgent']);

    await tester.pump(AppConfig.alertDuration);
    await tester.pumpAndSettle();
    expect(find.text('Entering crash zone'), findsNothing);
  });

  testWidgets('a possible crash is yellow at once, then red when confirmed', (tester) async {
    await pumpOverlay(tester);
    await receive(tester, 'urgent', 'Possible accident 400 m ahead. Slow down.', confirmed: false);
    expect(find.text('Possible accident ahead'), findsOneWidget);
    expect(find.text('Slow down'), findsOneWidget);
    expect(popup(tester).color, AlertLook.caution.background);

    await receive(tester, 'urgent', urgent);
    await tester.pumpAndSettle();
    expect(popup(tester).color, AlertLook.crash.background);
    expect(announcer.messages, hasLength(2));
    await tester.pump(AppConfig.alertDuration);
  });

  testWidgets('a heads-up is quiet, without a pop-up', (tester) async {
    await pumpOverlay(tester);
    await receive(tester, 'headsup', 'Accident reported 12 km ahead on your route.');
    expect(find.text('Got it'), findsNothing);
    expect(announcer.messages, isEmpty);
  });

  testWidgets('a reminder also speaks, but never replaces an urgent alert', (tester) async {
    await pumpOverlay(tester);
    await receive(tester, 'reminder', reminder);
    expect(find.text('Get ready to slow down'), findsOneWidget);
    expect(announcer.messages, [reminder]);

    await receive(tester, 'urgent', urgent);
    await receive(tester, 'reminder', reminder);
    await tester.pumpAndSettle();
    expect(find.text('Entering crash zone'), findsOneWidget);
    expect(announcer.messages, hasLength(2));
    await tester.pump(AppConfig.alertDuration); // let the hide timer finish
  });

  testWidgets('hides when that hazard is cleared', (tester) async {
    await pumpOverlay(tester);
    await receive(tester, 'urgent', urgent);
    socket.handlers['hazard:cleared']!({'hazardId': 'other'});
    await tester.pump();
    expect(find.text('Got it'), findsOneWidget);

    socket.handlers['hazard:cleared']!({'hazardId': 'h_1'});
    await tester.pumpAndSettle();
    expect(find.text('Got it'), findsNothing);
  });

  test('says alerts in Hindi too', () {
    String hindi(String type, {bool confirmed = false, int distanceM = 400, String level = 'urgent'}) =>
        alertPhrase(
          HazardAlert(
            hazardId: 'h_1',
            type: type,
            distanceM: distanceM,
            message: 'English',
            confirmed: confirmed,
            level: level,
          ),
        ).hindi;
    expect(
      hindi('crash', confirmed: true),
      'आप दुर्घटना क्षेत्र में जा रहे हैं। आगे 400 मीटर पर दुर्घटना हुई है। धीमे चलें।',
    );
    expect(hindi('crash'), 'आगे 400 मीटर पर दुर्घटना की आशंका है। धीमे चलें।');
    expect(hindi('stopped', distanceM: 1800, level: 'reminder'), 'आगे 1.8 किलोमीटर पर गाड़ी रुकी है।');
  });
}
