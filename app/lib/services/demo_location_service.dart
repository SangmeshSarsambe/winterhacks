import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:geolocator/geolocator.dart';
import 'package:latlong2/latlong.dart';

import '../config.dart';
import 'location_service.dart';

/// Pretends to drive along the demo road, for testing without moving.
class DemoLocationService extends LocationService {
  static const _distance = Distance();

  /// Waits at the start of the road, and drives from there once the trip starts.
  @override
  Stream<Position> watchPosition({required bool tripActive}) async* {
    final road = await _loadRoad();
    if (!tripActive) {
      yield positionAt(road, 0, speedKmh: 0);
      return;
    }
    const metresPerSecond = AppConfig.demoSpeedKmh / 3.6;
    final clock = Stopwatch()..start();
    while (true) {
      final travelledM = metresPerSecond * clock.elapsedMilliseconds / 1000;
      yield positionAt(road, travelledM, speedKmh: AppConfig.demoSpeedKmh);
      await Future<void>.delayed(AppConfig.locationSendInterval);
    }
  }

  static Future<List<LatLng>> _loadRoad() async {
    final geoJson = jsonDecode(await rootBundle.loadString('assets/demo-road.geojson'));
    final coordinates = geoJson['geometry']['coordinates'] as List;
    return [
      for (final point in coordinates) LatLng((point[1] as num).toDouble(), (point[0] as num).toDouble()),
    ];
  }

  /// The position [metres] along the road, stopping at its end.
  static Position positionAt(List<LatLng> road, double metres, {required double speedKmh}) {
    var remainingM = metres;
    var point = road.last;
    var heading = _distance.bearing(road[road.length - 2], road.last);
    for (var i = 0; i < road.length - 1; i++) {
      final segmentM = _distance.as(LengthUnit.Meter, road[i], road[i + 1]);
      if (remainingM <= segmentM) {
        heading = _distance.bearing(road[i], road[i + 1]);
        point = _distance.offset(road[i], remainingM, heading);
        break;
      }
      remainingM -= segmentM;
    }
    return Position(
      latitude: point.latitude,
      longitude: point.longitude,
      timestamp: DateTime.now(),
      accuracy: 5,
      altitude: 0,
      altitudeAccuracy: 0,
      heading: (heading + 360) % 360,
      headingAccuracy: 0,
      speed: speedKmh / 3.6,
      speedAccuracy: 0,
    );
  }
}
