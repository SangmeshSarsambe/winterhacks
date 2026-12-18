import 'package:dhundh_kavach/config.dart';
import 'package:dhundh_kavach/services/alert_controller.dart';
import 'package:dhundh_kavach/widgets/alert_overlay.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'fakes.dart';

void main() {
  late FakeSocketService socket;
  late FakeAnnouncer announcer;

  const urgent = 'Accident 400 m ahead. Slow down.';
  const reminder = 'Accident 1.5 km ahead.';

  Future<void> receive(WidgetTester tester, String level, String message) async {
    socket.handlers['alert:ahead']!({
      'hazardId': 'h_1',
      'type': 'crash',
      'distanceM': 400,
      'message': message,
      'severity': 'high',
      'level': level,
    });
    await tester.pump();
  }

  Future<void> pumpOverlay(WidgetTester tester) async {
    socket = FakeSocketService();
    announcer = FakeAnnouncer();
    final alerts = AlertController(socketService: socket, announcer: announcer);
    addTearDown(alerts.dispose);
    await tester.pumpWidget(
      MaterialApp(
        home: AlertOverlay(alerts: alerts, child: const Text('map')),
      ),
    );
  }

  testWidgets('an urgent alert shows at the top without covering the map, speaks, then hides', (
    tester,
  ) async {
    await pumpOverlay(tester);
    await receive(tester, 'urgent', urgent);
    await tester.pump(AppConfig.bannerSlideDuration);
    expect(tester.getRect(find.byType(Material)).bottom, lessThan(300));
    expect(find.text(urgent), findsOneWidget);
    expect(announcer.messages, [urgent]);

    await tester.pump(AppConfig.alertDuration);
    await tester.pumpAndSettle();
    expect(find.text(urgent), findsNothing);
  });

  testWidgets('a heads-up shows quietly, and never replaces a louder alert', (tester) async {
    await pumpOverlay(tester);
    await receive(tester, 'headsup', 'Accident reported 12 km ahead on your route.');
    expect(find.text('Accident reported 12 km ahead on your route.'), findsOneWidget);
    expect(announcer.messages, isEmpty);

    await receive(tester, 'reminder', reminder);
    await receive(tester, 'headsup', 'Again');
    expect(find.text(reminder), findsOneWidget);
    expect(announcer.messages, [reminder]);
    await tester.pump(AppConfig.alertDuration);
  });

  testWidgets('a reminder also speaks, but never replaces an urgent alert', (tester) async {
    await pumpOverlay(tester);
    await receive(tester, 'reminder', reminder);
    expect(find.text(reminder), findsOneWidget);
    expect(announcer.messages, [reminder]);

    await receive(tester, 'urgent', urgent);
    await receive(tester, 'reminder', reminder);
    await tester.pumpAndSettle();
    expect(find.text(urgent), findsOneWidget);
    expect(announcer.messages, [reminder, urgent]);
    expect(find.text(reminder), findsNothing);
    await tester.pump(AppConfig.alertDuration); // let the hide timer finish
  });

  testWidgets('hides when that hazard is cleared', (tester) async {
    await pumpOverlay(tester);
    await receive(tester, 'urgent', urgent);
    socket.handlers['hazard:cleared']!({'hazardId': 'other'});
    await tester.pump();
    expect(find.text(urgent), findsOneWidget);

    socket.handlers['hazard:cleared']!({'hazardId': 'h_1'});
    await tester.pumpAndSettle();
    expect(find.text(urgent), findsNothing);
  });
}
