import 'package:dhundh_kavach/screens/home_map.dart';
import 'package:dhundh_kavach/services/location_service.dart';
import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:geolocator/geolocator.dart';
import 'package:latlong2/latlong.dart';

class FakeLocationService extends LocationService {
  FakeLocationService(this.streams);

  final List<Stream<Position>> streams;

  @override
  Stream<Position> watchPosition() => streams.removeAt(0);
}

final position = Position(
  latitude: 28.2,
  longitude: 77.56,
  timestamp: DateTime(2026, 12, 18),
  accuracy: 5,
  altitude: 0,
  altitudeAccuracy: 0,
  heading: 170,
  headingAccuracy: 0,
  speed: 20,
  speedAccuracy: 0,
);

void main() {
  testWidgets('shows the position on the map', (tester) async {
    final service = FakeLocationService([Stream.value(position)]);
    await tester.pumpWidget(MaterialApp(home: HomeMapScreen(locationService: service)));
    expect(find.text('Finding your location…'), findsOneWidget);

    await tester.pump();
    await tester.pump();
    final layer = tester.widget<CircleLayer>(find.byType(CircleLayer));
    expect(layer.circles.single.point, const LatLng(28.2, 77.56));
  });

  testWidgets('explains a denied permission and can try again', (tester) async {
    final service = FakeLocationService([
      Stream.error(const LocationException('Allow location access')),
      Stream.value(position),
    ]);
    await tester.pumpWidget(MaterialApp(home: HomeMapScreen(locationService: service)));
    await tester.pump();
    expect(find.text('Allow location access'), findsOneWidget);

    await tester.tap(find.text('Try again'));
    await tester.pump();
    await tester.pump();
    expect(find.byType(FlutterMap), findsOneWidget);
  });
}
