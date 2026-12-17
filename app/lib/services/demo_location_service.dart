import 'dart:convert';
import 'dart:math';

import 'package:flutter/services.dart';
import 'package:geolocator/geolocator.dart';
import 'package:latlong2/latlong.dart';

import '../config.dart';
import 'location_service.dart';

/// Pretends to drive along the demo road, for testing without moving.
class DemoLocationService extends LocationService {
  static const _distance = Distance();

  /// True from pressing the brake until driving on.
  bool braking = false;
  bool _crashed = false;

  /// Stops dead, as in a crash.
  void crash() => braking = _crashed = true;

  void driveOn() => braking = _crashed = false;

  /// Waits among the simulated cars' starting places, and drives off once the trip starts.
  @override
  Stream<Position> watchPosition({required bool tripActive}) async* {
    final road = await _loadRoad();
    if (!tripActive) {
      yield positionAt(road, AppConfig.demoStartM, speedKmh: 0);
      return;
    }
    driveOn();
    var travelledM = AppConfig.demoStartM;
    var speedKmh = AppConfig.demoSpeedKmh;
    final clock = Stopwatch()..start();
    while (true) {
      yield positionAt(road, travelledM, speedKmh: speedKmh);
      await Future<void>.delayed(AppConfig.locationSendInterval);
      final seconds = clock.elapsedMilliseconds / 1000;
      clock.reset();
      speedKmh = _crashed ? 0 : nextSpeedKmh(speedKmh, seconds, braking: braking);
      travelledM += speedKmh / 3.6 * seconds;
    }
  }

  static double nextSpeedKmh(double speedKmh, double seconds, {required bool braking}) => braking
      ? max(0, speedKmh - AppConfig.demoBrakingKmhPerSecond * seconds)
      : min(AppConfig.demoSpeedKmh, speedKmh + AppConfig.demoAccelerationKmhPerSecond * seconds);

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
