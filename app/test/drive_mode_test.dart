import 'dart:async';

import 'package:dhundh_kavach/models/hazard.dart';
import 'package:dhundh_kavach/screens/drive_mode.dart';
import 'package:dhundh_kavach/screens/home_map.dart';
import 'package:dhundh_kavach/services/alert_controller.dart';
import 'package:dhundh_kavach/services/route_planner.dart';
import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:geolocator/geolocator.dart';
import 'package:latlong2/latlong.dart';

import 'fakes.dart';

void main() {
  late FakeSocketService socket;
  late FakeHazardApi api;
  late AlertController alerts;
  late StreamController<Position> positions;

  // Heading 180 is due south, so hazards at lower latitudes are ahead.
  Position at(double latitude) => positionWith(latitude: latitude, heading: 180, speed: 22.2);

  void warn(String hazardId, double latitude, {String level = 'urgent', String type = 'crash'}) {
    socket.handlers['hazard:new']!({'hazardId': hazardId, 'lat': latitude, 'lng': 77.56});
    socket.handlers['alert:ahead']!({
      'hazardId': hazardId,
      'type': type,
      'distanceM': 900,
      'message': 'Warning',
      'severity': 'high',
      'level': level,
    });
  }

  Future<void> pumpApp(WidgetTester tester) async {
    socket = FakeSocketService();
    api = FakeHazardApi();
    alerts = AlertController(socketService: socket, announcer: FakeAnnouncer(), hazardApi: api);
    positions = StreamController<Position>.broadcast();
    final trip = fakeTrip(positions: List.filled(3, positions.stream, growable: true), socketService: socket);
    trip.watchPosition();
    await tester.binding.setSurfaceSize(const Size(420, 860));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(
      MaterialApp(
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

  testWidgets('opens on a trip, with speed and all clear', (tester) async {
    await pumpApp(tester);
    await startTrip(tester);
    expect(find.byType(DriveModeScreen), findsOneWidget);
    expect(find.text('80'), findsOneWidget);
    expect(find.text('All clear'), findsOneWidget);

    await tester.tap(find.text('Map'));
    await tester.pump();
    expect(find.byType(FlutterMap), findsOneWidget);
    await tester.tap(find.text('Drive mode'));
    await tester.pump();
    expect(find.byType(DriveModeScreen), findsOneWidget);

    await tester.tap(find.text('End trip'));
    await tester.pump();
    expect(find.byType(DriveModeScreen), findsNothing);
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
    expect(find.text('Vehicle stopped ahead'), findsOneWidget);
    expect(find.text('550 m · Slow down'), findsOneWidget);

    positions.add(at(28.19));
    await tester.pump();
    expect(find.text('Accident ahead'), findsOneWidget);
    expect(find.text('1.1 km · Slow down'), findsOneWidget);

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
}
