import 'package:latlong2/latlong.dart';

import 'route_weather.dart';

/// A route from `GET /api/routes` (shared/events.md).
class PlannedRoute {
  const PlannedRoute({required this.points, required this.distanceM, required this.durationS, this.weather});

  factory PlannedRoute.fromJson(Map<String, dynamic> json) => PlannedRoute(
    points: [
      for (final point in json['routeLine']['coordinates'] as List)
        LatLng((point[1] as num).toDouble(), (point[0] as num).toDouble()),
    ],
    distanceM: (json['distanceM'] as num).toInt(),
    durationS: (json['durationS'] as num).toInt(),
    weather: switch (json['weather']) {
      final Map<String, dynamic> weather => RouteWeather.fromJson(weather),
      _ => null,
    },
  );

  final List<LatLng> points;
  final int distanceM;
  final int durationS;

  /// Null when the weather service was down.
  final RouteWeather? weather;

  /// GeoJSON, which lists longitude first.
  Map<String, Object> toGeoJson() => {
    'type': 'LineString',
    'coordinates': [
      for (final point in points) [point.longitude, point.latitude],
    ],
  };
}
