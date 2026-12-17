import 'dart:async';

import 'package:dhundh_kavach/config.dart';
import 'package:dhundh_kavach/services/trip_controller.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:geolocator/geolocator.dart';

import 'fakes.dart';

void main() {
  late FakeSocketService socket;
  late StreamController<Position> positions;
  late TripController trip;

  setUp(() {
    socket = FakeSocketService()..connected.value = true;
    positions = StreamController<Position>.broadcast();
    trip = TripController(
      vehicleId: 'v_test',
      locationService: FakeLocationService(List.filled(3, positions.stream, growable: true)),
      socketService: socket,
    );
  });

  List<String> sentEvents() => socket.sent.map((message) => message.$1).toList();

  testWidgets('sends the position every second during a trip only', (tester) async {
    await trip.startTrip();
    positions.add(positionWith(speed: 20, heading: 170));
    await tester.pump(const Duration(seconds: 3));
    expect(sentEvents(), ['trip:start', 'location:update', 'location:update', 'location:update']);
    final (_, payload) = socket.sent.last;
    expect(payload, containsPair('vehicleId', 'v_test'));
    expect(payload, containsPair('speedKmh', 72.0));
    expect(payload, containsPair('heading', 170.0));

    await trip.endTrip();
    await tester.pump(const Duration(seconds: 3));
    expect(sentEvents().sublist(4), ['trip:end']);
  });

  testWidgets('keeps the last heading after stopping, and copes with missing values', (tester) async {
    await trip.startTrip();
    positions.add(positionWith(speed: 20, heading: 170));
    await tester.pump();
    positions.add(positionWith(speed: double.nan, heading: double.nan));
    await tester.pump(const Duration(seconds: 1));
    final (_, payload) = socket.sent.last;
    expect(payload['speedKmh'], 0);
    expect(payload['heading'], 170);
    expect(sentEvents(), isNot(contains('event:hardBrake')));
    await trip.endTrip();
  });

  testWidgets('reports a hard brake once, with the last heading', (tester) async {
    trip.startTrip();
    await tester.pump();
    final speeds = [20.0, 20.0, 9.0, 0.0, 0.0, 0.0]; // m/s
    for (final (second, speed) in speeds.indexed) {
      positions.add(positionWith(speed: speed, time: DateTime(2026, 12, 18, 6, 0, second)));
      await tester.pump();
    }
    final brakes = socket.sent.where((message) => message.$1 == 'event:hardBrake').toList();
    expect(brakes, hasLength(1));
    expect(brakes.single.$2, containsPair('speedBefore', 72.0));
    expect(brakes.single.$2, containsPair('heading', 170.0));
    expect(trip.notice, isNotNull);
    trip.endTrip();
    await tester.pump(AppConfig.noticeDuration);
    expect(trip.notice, isNull);
  });

  testWidgets('announces the trip again after reconnecting', (tester) async {
    await trip.startTrip();
    socket.connected.value = false;
    await tester.pump(const Duration(seconds: 2));
    socket.connected.value = true;
    expect(sentEvents(), ['trip:start', 'trip:start']);
    await trip.endTrip();
  });
}
