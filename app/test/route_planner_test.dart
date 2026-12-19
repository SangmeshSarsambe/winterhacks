import 'dart:async';

import 'package:dhundh_kavach/models/hazard.dart';
import 'package:dhundh_kavach/models/place.dart';
import 'package:dhundh_kavach/models/planned_route.dart';
import 'package:dhundh_kavach/models/route_weather.dart';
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
  const route = PlannedRoute(
    points: [LatLng(28.2, 77.56), LatLng(28.1, 77.56), LatLng(28.1, 77.66)],
    distanceM: 21100,
    durationS: 1080,
    weather: RouteWeather([
      WeatherPoint(
        alongM: 8000,
        position: LatLng(28.13, 77.56),
        temperatureC: 9,
        visibilityM: 120,
        condition: WeatherCondition.fog,
      ),
    ]),
  );

  test('finds the hazards on a route', () {
    final onIt = Hazard(hazardId: 'on', position: const LatLng(28.15, 77.5603)); // about 30 m away
    final offIt = Hazard(hazardId: 'off', position: const LatLng(28.15, 77.562)); // about 200 m away
    final atCorner = Hazard(hazardId: 'corner', position: const LatLng(28.1, 77.61));
    final found = hazardsOnRoute(route.points, [onIt, offIt, atCorner]).map((hazard) => hazard.hazardId);
    expect(found, ['on', 'corner']);
  });

  test('ignores hazards on the opposite side of the road', () {
    // The route goes due south here.
    Hazard going(double heading) =>
        Hazard(hazardId: '$heading', position: const LatLng(28.15, 77.5602), heading: heading);
    final found = hazardsOnRoute(route.points, [going(0), going(175), going(350), going(200)]);
    expect(found.map((hazard) => hazard.heading), [175, 200]);
  });

  test('keeps only the latest route, and explains a failure', () async {
    final api = FakeRouteApi();
    final planner = RoutePlanner(api: api)..begin();
    await planner.routeTo(const LatLng(28.2, 77.56), const LatLng(28.1, 77.66));
    expect(planner.route, isNull);
    expect(planner.error, isNotNull);

    api.route = route;
    await planner.routeTo(const LatLng(28.2, 77.56), const LatLng(28.1, 77.66));
    expect(planner.route, route);
    expect(planner.error, isNull);
    expect(await planner.saveTrip('v_test'), 't_test');
    expect(api.saved.single['to'], const LatLng(28.1, 77.66));

    planner.cancel();
    expect((planner.planning, planner.route, planner.destination), (false, null, null));
    expect(await planner.saveTrip('v_test'), isNull);
  });

  for (final failSave in [false, true]) {
    testWidgets(
      failSave
          ? 'starts the trip anyway if the route cannot be saved, and says so'
          : 'plans a route on the map and starts the trip on it',
      (tester) async {
        final socket = FakeSocketService()..connected.value = true;
        final api = FakeRouteApi()
          ..route = route
          ..failSave = failSave;
        final planner = RoutePlanner(api: api);
        final alerts = AlertController(socketService: socket, announcer: FakeAnnouncer());
        final positions = StreamController<Position>.broadcast();
        final trip = fakeTrip(
          positions: List.filled(3, positions.stream, growable: true),
          socketService: socket,
        );
        trip.watchPosition();
        await tester.binding.setSurfaceSize(const Size(420, 900));
        addTearDown(() => tester.binding.setSurfaceSize(null));
        await tester.pumpWidget(
          MaterialApp(
            home: HomeMapScreen(trip: trip, planner: planner, alerts: alerts),
          ),
        );
        positions.add(positionWith());
        await tester.pump();
        await tester.pump();
        socket.handlers['hazard:new']!({'hazardId': 'h_1', 'lat': 28.15, 'lng': 77.56});

        await tester.tap(find.text('Directions'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Choose on map'));
        await tester.pumpAndSettle();
        expect(find.text('Tap the map to set your destination'), findsOneWidget);
        FilledButton startButton() =>
            tester.widget(find.ancestor(of: find.text('Start'), matching: find.byType(FilledButton)));
        expect(startButton().onPressed, isNull, reason: 'no destination yet');
        await tester.tapAt(tester.getCenter(find.byType(FlutterMap)));
        await tester.pump(const Duration(milliseconds: 500)); // the map waits to rule out a double tap
        await tester.pump();
        expect(find.text('Dropped pin'), findsOneWidget);
        expect(find.textContaining('18 min', findRichText: true), findsOneWidget);
        expect(find.textContaining('(21.1 km)', findRichText: true), findsOneWidget);
        expect(find.text('1 crash or stopped vehicle on this route'), findsOneWidget);
        expect(find.text('Fog 8.0 km into the route, visibility 120 m'), findsOneWidget);
        expect(find.text('Weather by Open-Meteo.com'), findsOneWidget);
        expect(find.byType(PolylineLayer), findsOneWidget);

        await tester.tap(find.text('Start'));
        await tester.pump();
        await tester.pump();
        final (event, payload) = socket.sent.first;
        expect(event, 'trip:start');
        if (failSave) {
          expect(trip.routeId, isNull);
          expect(payload, {'vehicleId': 'v_test'});
          expect(trip.notice, startsWith('Could not save your route.'));
        } else {
          expect(trip.routeId, 't_test');
          expect(find.byType(PolylineLayer), findsOneWidget, reason: 'the map stays open with the route');
          expect(payload, {'vehicleId': 'v_test', 'routeId': 't_test'});
        }

        await tester.tap(find.text('End trip'));
        await tester.pump();
        expect(planner.planning, isFalse);
        expect(trip.routeId, isNull);
        await tester.pump(const Duration(seconds: 10));
      },
    );
  }

  testWidgets('searches by name for where to start and where to go', (tester) async {
    final socket = FakeSocketService()..connected.value = true;
    final api = FakeRouteApi()
      ..route = route
      ..places = const [
        Place(name: 'Jewar Toll Plaza', address: 'Jewar, Uttar Pradesh', position: LatLng(28.15, 77.56)),
        Place(name: 'Noida Sector 18', address: 'Noida, Uttar Pradesh', position: LatLng(28.57, 77.33)),
      ];
    final planner = RoutePlanner(api: api);
    final alerts = AlertController(socketService: socket, announcer: FakeAnnouncer());
    final positions = StreamController<Position>.broadcast();
    final trip = fakeTrip(positions: [positions.stream], socketService: socket);
    trip.watchPosition();
    await tester.binding.setSurfaceSize(const Size(420, 900));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(
      MaterialApp(
        home: HomeMapScreen(trip: trip, planner: planner, alerts: alerts),
      ),
    );
    positions.add(positionWith());
    await tester.pump();
    await tester.pump();

    await tester.tap(find.text('Where to?'));
    await tester.pumpAndSettle();
    Future<void> type(String field, String text) async {
      await tester.enterText(find.widgetWithText(TextField, field), text);
      await tester.pump(const Duration(milliseconds: 400)); // searches after a pause in typing
      await tester.pump();
    }

    await type('Your location', 'jew');
    await tester.tap(find.text('Jewar Toll Plaza'));
    await tester.pump();
    await type('Search for a place or address', 'no');
    expect(api.searches, ['jew'], reason: 'too short to search');
    await type('Search for a place or address', 'noida');
    expect(find.text('Noida, Uttar Pradesh'), findsOneWidget);
    await tester.tap(find.text('Noida Sector 18'));
    await tester.pumpAndSettle();

    expect(api.routed.single, (const LatLng(28.15, 77.56), const LatLng(28.57, 77.33)));
    expect(find.text('Noida Sector 18'), findsOneWidget, reason: 'shown in the search bar');
    expect(find.text('From Jewar Toll Plaza'), findsOneWidget);
    expect(find.byType(CircleLayer), findsNWidgets(2), reason: 'danger zones, and the start');
  });
}
