import 'dart:async';

import 'package:dhundh_kavach/screens/crash_countdown.dart';
import 'package:dhundh_kavach/screens/settings.dart';
import 'package:dhundh_kavach/services/emergency_settings.dart';
import 'package:dhundh_kavach/services/sos_service.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:geolocator/geolocator.dart';

import 'fakes.dart';

void main() {
  test('checks the contacts', () {
    expect(EmergencySettings.checkContacts('a@example.com, b@example.org'), isNull);
    expect(EmergencySettings.parseContacts(' a@example.com,\n b@example.org; '), [
      'a@example.com',
      'b@example.org',
    ]);
    expect(EmergencySettings.checkContacts(''), contains('at least one'));
    expect(EmergencySettings.checkContacts('+911234567890'), contains('not an email'));
    expect(
      EmergencySettings.checkContacts(List.generate(6, (i) => 'p$i@example.com').join(' ')),
      contains('at most 5'),
    );
  });

  test('saves and loads the settings', () async {
    final store = MemorySettingsStore();
    await EmergencySettings(store: store).save(name: ' Ravi ', contacts: ['a@example.com', 'b@example.org']);
    final loaded = EmergencySettings(store: store);
    await loaded.load();
    expect(loaded.name, 'Ravi');
    expect(loaded.contacts, ['a@example.com', 'b@example.org']);
    expect(loaded.isComplete, isTrue);
  });

  group('when the countdown runs out', () {
    late FakeSosApi api;
    late EmergencySettings settings;
    late SosService sos;

    Future<void> runOut(WidgetTester tester, {bool withPosition = true}) async {
      final socket = FakeSocketService()..connected.value = true;
      final positions = StreamController<Position>.broadcast();
      final trip = fakeTrip(positions: [positions.stream], socketService: socket, sos: sos);
      trip.watchPosition();
      await tester.pump();
      if (withPosition) positions.add(positionWith(latitude: 28.25));
      await tester.pump();
      await tester.pumpWidget(
        MaterialApp(
          home: Stack(
            children: [CrashCountdownSheet(countdown: trip.crashCountdown, sos: sos)],
          ),
        ),
      );
      trip.crashCountdown.start();
      await tester.pump(const Duration(seconds: 9));
      expect(api.sent, isEmpty);
      await tester.pump(const Duration(seconds: 1));
      await tester.pump();
    }

    setUp(() {
      api = FakeSosApi();
      settings = EmergencySettings(store: MemorySettingsStore());
      sos = SosService(api: api, settings: settings, vehicleId: 'v_test');
    });

    testWidgets('sends the SOS once, with the location, and says so', (tester) async {
      await settings.save(name: 'Ravi', contacts: ['family@example.com']);
      await runOut(tester);
      expect(api.sent, hasLength(1));
      expect(api.sent.single, containsPair('lat', 28.25));
      expect(api.sent.single, containsPair('name', 'Ravi'));
      expect(api.sent.single, containsPair('emergencyContacts', ['family@example.com']));
      expect(find.textContaining('SOS sent to your emergency contacts.'), findsOneWidget);
      await tester.pump(const Duration(seconds: 5));
      expect(api.sent, hasLength(1));
    });

    testWidgets('explains when there are no contacts', (tester) async {
      await runOut(tester);
      expect(api.sent, isEmpty);
      expect(find.textContaining('No emergency contacts set'), findsOneWidget);
      expect(find.text('Call 112'), findsOneWidget);
    });

    testWidgets('explains when sending fails', (tester) async {
      await settings.save(name: 'Ravi', contacts: ['family@example.com']);
      api.fail = true;
      await runOut(tester);
      expect(find.textContaining('Could not send the SOS.'), findsOneWidget);
    });
  });

  testWidgets('asks over the lower half of the screen, and can call for help', (tester) async {
    final countdown = fakeTrip(positions: [], socketService: FakeSocketService()).crashCountdown;
    var calls = 0;
    await tester.binding.setSurfaceSize(const Size(360, 760));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(
      MaterialApp(
        home: CrashCountdownSheet(countdown: countdown, onCallForHelp: () => calls++),
      ),
    );
    countdown.start();
    await tester.pump();
    expect(tester.getRect(find.byType(Material).first).top, greaterThanOrEqualTo(380));
    await tester.tap(find.text('Call 112'));
    expect(calls, 1);
    await tester.tap(find.text("I'm OK"));
    await tester.pump();
    expect(find.text('Are you OK?'), findsNothing);
  });

  testWidgets('the settings screen saves valid contacts only', (tester) async {
    await tester.binding.setSurfaceSize(const Size(420, 900));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final settings = EmergencySettings(store: MemorySettingsStore());
    await tester.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (context) => TextButton(
            onPressed: () => Navigator.of(
              context,
            ).push(MaterialPageRoute<void>(builder: (_) => SettingsScreen(settings: settings))),
            child: const Text('open'),
          ),
        ),
      ),
    );
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();

    await tester.enterText(find.widgetWithText(TextFormField, 'Your name'), 'Ravi');
    await tester.enterText(find.widgetWithText(TextFormField, 'Email addresses'), '9876543210');
    await tester.tap(find.text('Save contacts'));
    await tester.pump();
    expect(find.textContaining('not an email address'), findsOneWidget);
    expect(settings.isComplete, isFalse);

    await tester.enterText(find.widgetWithText(TextFormField, 'Email addresses'), 'family@example.com');
    await tester.tap(find.text('Save contacts'));
    await tester.pumpAndSettle();
    expect(settings.contacts, ['family@example.com']);
    expect(find.text('open'), findsOneWidget);

    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Hindi voice alerts'));
    await tester.pump();
    expect(settings.hindiVoice, isTrue);
  });
}
