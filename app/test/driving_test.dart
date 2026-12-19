import 'dart:async';

import 'package:dhundh_kavach/models/hazard.dart';
import 'package:dhundh_kavach/screens/home_map.dart';
import 'package:dhundh_kavach/services/alert_controller.dart';
import 'package:dhundh_kavach/services/route_planner.dart';
import 'package:dhundh_kavach/services/slow_down_reminder.dart';
import 'package:dhundh_kavach/widgets/alert_overlay.dart';
import 'package:dhundh_kavach/widgets/driving.dart';
import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:geolocator/geolocator.dart';
import 'package:latlong2/latlong.dart';

import 'fakes.dart';

void main() {
  late FakeSocketService socket;
  late FakeHazardApi api;
  late FakeAnnouncer announcer;
  late AlertController alerts;
  late StreamController<Position> positions;

  // Heading 180 is due south, so hazards at lower latitudes are ahead.
  Position at(double latitude, {double speed = 22.2, int second = 0}) => positionWith(
    latitude: latitude,
    heading: 180,
    speed: speed,
    time: DateTime(2026, 12, 18, 8, 0, second),
  );

  void warn(String hazardId, double latitude, {String level = 'urgent', String type = 'crash'}) {
    final confirmed = type == 'crash';
    socket.handlers['hazard:new']!({
      'hazardId': hazardId,
      'type': type,
      'confirmed': confirmed,
      'lat': latitude,
      'lng': 77.56,
      'heading': 180,
    });
    socket.handlers['alert:ahead']!({
      'hazardId': hazardId,
      'type': type,
      'distanceM': 900,
      'message': 'Warning',
      'severity': 'high',
      'confirmed': confirmed,
      'level': level,
    });
  }

  Future<void> pumpApp(WidgetTester tester) async {
    socket = FakeSocketService();
    api = FakeHazardApi();
    alerts = AlertController(socketService: socket, announcer: announcer = FakeAnnouncer(), hazardApi: api);
    positions = StreamController<Position>.broadcast();
    final trip = fakeTrip(positions: List.filled(3, positions.stream, growable: true), socketService: socket);
    trip.watchPosition();
    SlowDownReminder(trip: trip, alerts: alerts);
    await tester.binding.setSurfaceSize(const Size(420, 860));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(
      MaterialApp(
        builder: (context, child) => AlertOverlay(alerts: alerts, trip: trip, child: child!),
        home: HomeMapScreen(
          trip: trip,
          planner: RoutePlanner(api: FakeRouteApi()),
          alerts: alerts,
        ),
      ),
    );
    positions.add(at(28.2));
    await tester.pump();
    await tester.pump();
  }

  Future<void> startTrip(WidgetTester tester) async {
    socket.connected.value = true;
    await tester.tap(find.text('Start trip'));
    await tester.pump();
    positions.add(at(28.2));
    await tester.pump();
  }

  testWidgets('loads the hazards reported earlier on every connection', (tester) async {
    await pumpApp(tester);
    api.hazards = [const Hazard(hazardId: 'h_old', position: LatLng(28.19, 77.56))];
    socket.connected.value = true;
    await tester.pump();
    await tester.pump();
    expect(alerts.hazards.keys, ['h_old']);

    socket.connected.value = false;
    api.hazards = [];
    socket.connected.value = true;
    await tester.pump();
    expect(alerts.hazards, isEmpty);
    expect(api.calls, 2);
  });

  testWidgets('keeps the map open during a trip, with speed and all clear', (tester) async {
    await pumpApp(tester);
    await startTrip(tester);
    expect(find.byType(FlutterMap), findsOneWidget);
    expect(find.byType(DrivingPanel), findsOneWidget);
    expect(find.text('80'), findsOneWidget);
    expect(find.text('All clear'), findsOneWidget);

    await tester.tap(find.text('End trip'));
    await tester.pump();
    expect(find.byType(DrivingPanel), findsNothing);
    expect(find.text('Start trip'), findsOneWidget);
  });

  testWidgets('shows the nearest warned hazard ahead until it is passed or cleared', (tester) async {
    await pumpApp(tester);
    await startTrip(tester);
    warn('h_far', 28.18, level: 'reminder');
    warn('h_near', 28.195, type: 'stopped');
    warn('h_behind', 28.21);
    warn('h_route', 28.1, level: 'headsup');
    await tester.pump();
    expect(find.byType(StatusCard), findsOneWidget, reason: 'the pop-up is about a hazard already passed');
    expect(find.text('Vehicle stopped ahead'), findsOneWidget);
    expect(find.text('550 m'), findsOneWidget);

    positions.add(at(28.19));
    await tester.pump();
    expect(find.text('Accident ahead'), findsOneWidget);
    expect(find.text('1.1 km'), findsOneWidget);

    socket.handlers['hazard:cleared']!({'hazardId': 'h_far'});
    await tester.pump();
    expect(find.text('Accident on your route'), findsOneWidget);
    expect(find.text('About 10.0 km ahead'), findsOneWidget);

    socket.handlers['hazard:cleared']!({'hazardId': 'h_route'});
    await tester.pump();
    expect(find.text('All clear'), findsOneWidget);
    await tester.tap(find.text('End trip'));
    await tester.pump(const Duration(seconds: 15));
  });

  testWidgets('an alert covers only the lower half, and the map stays', (tester) async {
    await pumpApp(tester);
    await startTrip(tester);
    warn('h_1', 28.195);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.byType(FlutterMap), findsOneWidget);
    expect(tester.getSize(find.byType(FlutterMap)).width, 420);
    expect(find.byType(StatusCard), findsNothing, reason: 'the pop-up says it');
    final popup = find.ancestor(of: find.text('Got it'), matching: find.byType(Material)).last;
    expect(tester.getRect(popup).top, greaterThanOrEqualTo(430));

    await tester.tap(find.text('Got it'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.text('Got it'), findsNothing);
    expect(find.text('Accident ahead'), findsOneWidget, reason: 'the status card still shows it');
    await tester.tap(find.text('End trip'));
    await tester.pump(const Duration(seconds: 15));
  });

  testWidgets('repeats the alarm only while the driver is close and still fast', (tester) async {
    await pumpApp(tester);
    await startTrip(tester);
    warn('h_1', 28.19);
    await tester.pump();
    Future<void> drive(double latitude, int second, {double speed = 22.2}) async {
      positions.add(at(latitude, second: second, speed: speed));
      await tester.pump();
    }

    await drive(28.2, 1);
    await drive(28.198, 10);
    expect(announcer.messages, hasLength(1));
    await drive(28.195, 17);
    expect(announcer.messages, hasLength(2));
    expect(announcer.messages.last, 'Accident 550 m ahead. You are still at 80. Slow down.');

    await drive(28.1945, 18);
    await drive(28.193, 35, speed: 11);
    expect(announcer.messages, hasLength(2), reason: '40 km/h is slow enough');
    await drive(28.185, 55);
    expect(announcer.messages, hasLength(2), reason: 'already past it');
    await tester.tap(find.text('End trip'));
    await tester.pump(const Duration(seconds: 15));
  });

  testWidgets('keeps the car in the centre with the road ahead up, and recentres after a drag', (
    tester,
  ) async {
    await pumpApp(tester);
    await startTrip(tester);
    MapCamera camera() => tester.widget<FlutterMap>(find.byType(FlutterMap)).mapController!.camera;
    Future<void> settle(int seconds) async {
      for (var i = 0; i < seconds * 10; i++) {
        await tester.pump(const Duration(milliseconds: 100));
      }
    }

    // How far the car is from the centre of the map on screen.
    double offCentre() =>
        (camera().latLngToScreenOffset(const LatLng(28.2, 77.56)) -
                camera().nonRotatedSize.center(Offset.zero))
            .distance;

    await settle(10);
    expect(camera().rotation.abs() % 360, closeTo(180, 1), reason: 'driving south, so south is up');
    expect(offCentre(), lessThan(2));
    expect(find.text('Recentre'), findsNothing);

    await tester.drag(find.byType(FlutterMap), const Offset(0, 150));
    await settle(1);
    expect(offCentre(), greaterThan(100), reason: 'stays where the driver moved it');
    await tester.tap(find.text('Recentre'));
    await settle(8);
    expect(offCentre(), lessThan(2));

    await tester.drag(find.byType(FlutterMap), const Offset(0, 150));
    await settle(20);
    expect(offCentre(), lessThan(2), reason: 'recentres by itself');

    // The pop-up covers part of the map: the car and the crash stay above it.
    warn('h_1', 28.19);
    await settle(8);
    final car = camera().latLngToScreenOffset(const LatLng(28.2, 77.56));
    final crash = camera().latLngToScreenOffset(const LatLng(28.19, 77.56));
    expect(car.dx, closeTo(210, 3));
    expect(car.dy, lessThan(430));
    expect(crash.dy, inExclusiveRange(40, car.dy));

    await tester.tap(find.text('Got it'));
    await tester
        .pumpAndSettle(
          const Duration(milliseconds: 100),
          EnginePhase.sendSemanticsUpdate,
          const Duration(seconds: 1),
        )
        .catchError((_) => 0);
    await tester.tap(find.text('End trip'));
    await tester.pump();
    expect(camera().rotation, 0, reason: 'north up again');
    await tester.pump(const Duration(seconds: 15));
  });

  testWidgets('reports what the driver saw, where they are', (tester) async {
    await pumpApp(tester);
    await startTrip(tester);
    await tester.tap(find.text('Report'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));
    await tester.tap(find.text('Stopped vehicle'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));
    expect(api.reports, [('stopped', const LatLng(28.2, 77.56), 180.0)]);
    expect(find.text('Reported. Cars behind you are being warned.'), findsOneWidget);
    await tester.tap(find.text('End trip'));
    await tester.pump(const Duration(seconds: 15));
  });
}
