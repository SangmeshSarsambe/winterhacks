import 'dart:async';

import 'package:dhundh_kavach/screens/home_map.dart';
import 'package:dhundh_kavach/services/alert_controller.dart';
import 'package:dhundh_kavach/services/route_planner.dart';
import 'package:dhundh_kavach/services/location_service.dart';

import 'package:dhundh_kavach/widgets/car_dot.dart';
import 'package:dhundh_kavach/widgets/hazard_marker.dart';
import 'package:dhundh_kavach/widgets/switch_row.dart';
import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:geolocator/geolocator.dart';
import 'package:latlong2/latlong.dart';

import 'fakes.dart';

void main() {
  late FakeSocketService socket;

  Future<void> pumpScreen(WidgetTester tester, List<Stream<Position>> streams) async {
    socket = FakeSocketService();
    final trip = fakeTrip(positions: streams, socketService: socket);
    trip.watchPosition();
    await tester.pumpWidget(
      MaterialApp(
        home: HomeMapScreen(
          trip: trip,
          planner: RoutePlanner(api: FakeRouteApi()),
          alerts: AlertController(socketService: socket, announcer: FakeAnnouncer()),
        ),
      ),
    );
    await tester.pump();
    await tester.pump();
  }

  testWidgets('shows the position on the map', (tester) async {
    await pumpScreen(tester, [Stream.value(positionWith())]);
    final layer = tester.widget<MarkerLayer>(
      find.ancestor(of: find.byType(CarDot), matching: find.byType(MarkerLayer)),
    );
    expect(layer.markers.single.point, const LatLng(28.2, 77.56));
    expect(find.text('Start trip'), findsOneWidget);
    expect(find.widgetWithText(SwitchRow, 'Demo drive'), findsOneWidget);
  });

  testWidgets('jumps to a position far away, but not after a small move', (tester) async {
    final positions = StreamController<Position>();
    await pumpScreen(tester, [positions.stream]);
    LatLng centre() => tester.widget<FlutterMap>(find.byType(FlutterMap)).mapController!.camera.center;

    Future<void> moveTo(double latitude) async {
      positions.add(positionWith(latitude: latitude));
      await tester.pump();
      await tester.pump();
    }

    await moveTo(19);
    await moveTo(28.2);
    expect(centre().latitude, closeTo(28.2, 0.0001));
    await moveTo(28.201);
    expect(centre().latitude, closeTo(28.2, 0.0001));
  });

  testWidgets('shows the new position when the map reopens somewhere else', (tester) async {
    final positions = StreamController<Position>();
    await pumpScreen(tester, [positions.stream]);
    positions.add(positionWith(latitude: 19));
    await tester.pump();
    await tester.pump();

    positions.addError(const LocationException('Lost'));
    await tester.pump();
    await tester.pump();
    expect(find.byType(FlutterMap), findsNothing);

    positions.add(positionWith());
    await tester.pump();
    await tester.pump();
    await tester.pump();
    final map = tester.widget<FlutterMap>(find.byType(FlutterMap));
    expect(map.mapController!.camera.center.latitude, closeTo(28.2, 0.0001));
  });

  testWidgets('marks a crash on the map until it is cleared', (tester) async {
    await pumpScreen(tester, [Stream.value(positionWith())]);
    socket.handlers['hazard:new']!({'hazardId': 'h_1', 'lat': 28.2, 'lng': 77.56});
    await tester.pump();
    expect(find.byType(HazardMarker), findsOneWidget);

    socket.handlers['hazard:cleared']!({'hazardId': 'h_1'});
    await tester.pump();
    expect(find.byType(HazardMarker), findsNothing);
  });

  testWidgets('explains a denied permission and can try again', (tester) async {
    await pumpScreen(tester, [
      Stream.error(const LocationException('Allow location access')),
      Stream.value(positionWith()),
    ]);
    expect(find.text('Allow location access'), findsOneWidget);

    await tester.tap(find.text('Try again'));
    await tester.pump();
    await tester.pump();
    expect(find.byType(FlutterMap), findsOneWidget);
  });
}
