import 'package:latlong2/latlong.dart';

/// A route from `GET /api/routes` (shared/events.md).
class PlannedRoute {
  const PlannedRoute({required this.points, required this.distanceM, required this.durationS});

  factory PlannedRoute.fromJson(Map<String, dynamic> json) => PlannedRoute(
    points: [
      for (final point in json['routeLine']['coordinates'] as List)
        LatLng((point[1] as num).toDouble(), (point[0] as num).toDouble()),
    ],
    distanceM: (json['distanceM'] as num).toInt(),
    durationS: (json['durationS'] as num).toInt(),
  );

  final List<LatLng> points;
  final int distanceM;
  final int durationS;

  /// GeoJSON, which lists longitude first.
  Map<String, Object> toGeoJson() => {
    'type': 'LineString',
    'coordinates': [
      for (final point in points) [point.longitude, point.latitude],
    ],
  };
}
