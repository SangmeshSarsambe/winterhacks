import 'dart:async';

import 'package:dhundh_kavach/config.dart';
import 'package:dhundh_kavach/main.dart';
import 'package:dhundh_kavach/services/alert_controller.dart';
import 'package:dhundh_kavach/services/emergency_settings.dart';
import 'package:dhundh_kavach/services/route_planner.dart';
import 'package:dhundh_kavach/services/trip_background.dart';
import 'package:dhundh_kavach/services/trip_controller.dart';
import 'package:dhundh_kavach/widgets/driving.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:geolocator/geolocator.dart';

import 'fakes.dart';

void main() {
  const channel = MethodChannel('dhundh_kavach/trip');
  late FakeSocketService socket;
  late TripController trip;
  late StreamController<Position> positions;
  late List<(String, Object?)> calls;
  var asked = 0;

  Future<void> fromAndroid(WidgetTester tester, String method, [Object? arguments]) async {
    await tester.binding.defaultBinaryMessenger.handlePlatformMessage(
      channel.name,
      const StandardMethodCodec().encodeMethodCall(MethodCall(method, arguments)),
      (_) {},
    );
    await tester.pump();
  }

  Future<void> pumpApp(WidgetTester tester, {Size size = const Size(420, 860), double textScale = 1}) async {
    calls = [];
    asked = 0;
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(channel, (call) async {
      calls.add((call.method, call.arguments));
      return null;
    });
    socket = FakeSocketService()..connected.value = true;
    positions = StreamController<Position>.broadcast();
    trip = fakeTrip(positions: List.filled(3, positions.stream, growable: true), socketService: socket);
    final alerts = AlertController(socketService: socket, announcer: FakeAnnouncer());
    tester.platformDispatcher.textScaleFactorTestValue = textScale;
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    await tester.binding.setSurfaceSize(size);
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(
      DhundhKavachApp(
        trip: trip,
        planner: RoutePlanner(api: FakeRouteApi()),
        alerts: alerts,
        settings: EmergencySettings(store: MemorySettingsStore()),
        background: TripBackground(trip: trip, alerts: alerts, askPermission: () async => asked++),
      ),
    );
    await trip.watchPosition();
    positions.add(positionWith(heading: 180, speed: 22.2));
    await tester.pump();
    await tester.pump();
  }

  Future<void> startTrip(WidgetTester tester) async {
    await tester.tap(find.text('Start trip'));
    await tester.pump();
    positions.add(positionWith(heading: 180, speed: 22.2));
    await tester.pump();
    await tester.pump();
  }

  void crashAhead() {
    const crash = {'hazardId': 'h_1', 'type': 'crash', 'confirmed': true};
    socket.handlers['hazard:new']!({...crash, 'lat': 28.19, 'lng': 77.56, 'heading': 180});
    socket.handlers['alert:ahead']!({...crash, 'distanceM': 1100, 'message': 'Accident', 'level': 'urgent'});
  }

  Future<void> finish(WidgetTester tester) async {
    if (trip.tripActive) await trip.endTrip();
    await tester.pump(const Duration(seconds: 15));
  }

  testWidgets('a trip runs with a notification that follows the road ahead', (tester) async {
    await pumpApp(tester);
    expect(calls, isEmpty);
    await startTrip(tester);
    expect(asked, 1);
    expect(calls.first.$1, 'start');
    expect(calls.first.$2, containsPair('title', 'All clear'));

    crashAhead();
    await tester.pump();
    expect(calls.last.$1, 'update');
    expect(calls.last.$2, {'title': 'Accident ahead', 'text': '1.1 km'});
    final count = calls.length;
    trip.notifyListeners();
    await tester.pump();
    expect(calls, hasLength(count), reason: 'nothing new to show');

    await fromAndroid(tester, 'endTrip');
    await tester.pump();
    expect(trip.tripActive, isFalse, reason: 'the End trip button in the notification');
    expect(calls.last.$1, 'stop');
    await finish(tester);
  });

  testWidgets('back keeps the trip running, in a floating window with the map', (tester) async {
    await pumpApp(tester);
    await startTrip(tester);
    await tester.binding.handlePopRoute();
    await tester.pump();
    expect(calls.last.$1, 'leave');
    expect(trip.tripActive, isTrue);

    await fromAndroid(tester, 'floating', true);
    await tester.binding.setSurfaceSize(const Size(160, 213));
    crashAhead();
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
    expect(find.byType(FlutterMap), findsOneWidget);
    expect(find.byType(FloatingStatus), findsOneWidget);
    expect(find.text('1.1 km'), findsOneWidget);
    expect(find.byType(DrivingPanel), findsNothing);
    expect(find.text('Got it'), findsNothing);

    trip.crashCountdown.start();
    await tester.pump();
    expect(calls.map((call) => call.$1), contains('open'), reason: 'only the full app can ask "Are you OK?"');

    await tester.binding.setSurfaceSize(const Size(420, 860));
    await fromAndroid(tester, 'floating', false);
    expect(find.text("I'm OK"), findsOneWidget);
    expect(find.byType(DrivingPanel), findsOneWidget);
    trip.crashCountdown.cancel();
    await finish(tester);
  });

  testWidgets('two fingers turn the map, and the compass puts north back up', (tester) async {
    await pumpApp(tester);
    final map = find.byType(FlutterMap);
    double rotation() => tester.widget<FlutterMap>(map).mapController!.camera.rotation;
    final centre = tester.getCenter(map);
    expect(find.byTooltip('Turn north up'), findsNothing);

    final first = await tester.startGesture(centre + const Offset(-80, 0), pointer: 1);
    final second = await tester.startGesture(centre + const Offset(80, 0), pointer: 2);
    for (var degrees = 5.0; degrees <= 60; degrees += 5) {
      final turned = Offset.fromDirection(degrees * 3.14159 / 180, 80);
      await first.moveTo(centre - turned);
      await second.moveTo(centre + turned);
      await tester.pump(const Duration(milliseconds: 16));
    }
    await first.up();
    await second.up();
    await tester.pump(const Duration(seconds: 1));
    expect(rotation(), greaterThan(25), reason: 'clockwise');

    await tester.tap(find.byTooltip('Turn north up'));
    await tester.pump();
    expect(rotation(), 0);
    expect(find.byTooltip('Turn north up'), findsNothing);
    await finish(tester);
  });

  // Anything that does not fit fails the test by itself.
  for (final size in const [Size(320, 640), Size(360, 720)]) {
    testWidgets('everything fits on a ${size.width.round()} px phone with the largest text', (tester) async {
      await pumpApp(tester, size: size, textScale: 2);
      void fits(String label) {
        final text = tester.getRect(find.text(label));
        final button = tester.getRect(
          find.ancestor(of: find.text(label), matching: find.byType(FilledButton)),
        );
        expect(button.contains(text.topLeft) && button.contains(text.bottomRight), isTrue, reason: label);
        final paragraph = tester.renderObject<RenderBox>(find.text(label));
        expect(
          paragraph.size.height,
          lessThan(17 * AppConfig.maxTextScale * 2),
          reason: '$label is on one line',
        );
      }

      ['Directions', 'Start trip'].forEach(fits);
      await startTrip(tester);
      trip.demoDrive = true; // shows its two extra buttons
      trip.notifyListeners();
      await tester.pump();
      ['Report', 'End trip', 'Brake hard', 'Crash'].forEach(fits);

      crashAhead();
      await tester.pump(const Duration(seconds: 1));
      expect(find.text('Entering crash zone'), findsOneWidget);
      trip.crashCountdown.start();
      await tester.pump(const Duration(seconds: 1));
      expect(tester.getRect(find.text("I'm OK")).bottom, lessThan(size.height));
      await tester.pump(const Duration(seconds: 12));
      expect(find.text('Call 112'), findsOneWidget);
      trip.crashCountdown.cancel();
      await finish(tester);
    });
  }
}
