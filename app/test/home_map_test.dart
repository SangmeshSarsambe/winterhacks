import 'package:dhundh_kavach/screens/home_map.dart';
import 'package:dhundh_kavach/services/location_service.dart';
import 'package:dhundh_kavach/services/trip_controller.dart';
import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:geolocator/geolocator.dart';
import 'package:latlong2/latlong.dart';

import 'fakes.dart';

void main() {
  Future<void> pumpScreen(WidgetTester tester, List<Stream<Position>> streams) async {
    final trip = TripController(
      vehicleId: 'v_test',
      locationService: FakeLocationService(streams),
      socketService: FakeSocketService(),
    );
    trip.watchPosition();
    await tester.pumpWidget(MaterialApp(home: HomeMapScreen(trip: trip)));
    await tester.pump();
    await tester.pump();
  }

  testWidgets('shows the position on the map', (tester) async {
    await pumpScreen(tester, [Stream.value(positionWith())]);
    final layer = tester.widget<CircleLayer>(find.byType(CircleLayer));
    expect(layer.circles.single.point, const LatLng(28.2, 77.56));
    expect(find.text('Start trip'), findsOneWidget);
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
