import 'dart:math';

import 'package:flutter/foundation.dart';
import 'package:latlong2/latlong.dart';

import '../config.dart';
import '../models/hazard.dart';
import '../models/place.dart';
import '../models/planned_route.dart';
import 'route_api.dart';

/// Finds the route to a place searched for or picked on the map.
class RoutePlanner extends ChangeNotifier {
  RoutePlanner({required this.api});

  final RouteApi api;

  /// True while the driver is choosing a destination or looking at the route.
  bool planning = false;
  LatLng? from;
  LatLng? destination;

  /// Where the route starts, when it is not the car's position.
  Place? start;

  /// The name of the destination, or null when it was picked on the map.
  String? destinationName;
  PlannedRoute? route;
  bool loading = false;
  String? error;
  int _request = 0;

  void begin({Place? start}) {
    planning = true;
    this.start = start;
    notifyListeners();
  }

  void cancel() {
    _request++;
    planning = loading = false;
    from = destination = route = error = null;
    start = null;
    destinationName = null;
    notifyListeners();
  }

  Future<void> routeTo(LatLng start, LatLng end, {String? destinationName}) async {
    final request = ++_request;
    from = start;
    destination = end;
    this.destinationName = destinationName;
    route = error = null;
    loading = true;
    notifyListeners();
    try {
      final found = await api.getRoute(start, end);
      if (request != _request) return;
      route = found;
    } catch (problem) {
      if (request != _request) return;
      debugPrint('No route: $problem');
      error = 'No route found. Tap somewhere else, or try again.';
    }
    loading = false;
    notifyListeners();
  }

  /// Saves the planned trip, returning its ID, or null if there is no route or it could not be saved.
  Future<String?> saveTrip(String vehicleId) async {
    final (start, end, planned) = (from, destination, route);
    if (start == null || end == null || planned == null) return null;
    try {
      return await api.saveTrip(vehicleId: vehicleId, from: start, to: end, route: planned);
    } catch (problem) {
      debugPrint('Could not save the trip: $problem');
      return null;
    }
  }
}

/// The hazards within [AppConfig.onRouteM] of the route, on the driver's side of the road.
List<Hazard> hazardsOnRoute(List<LatLng> route, Iterable<Hazard> hazards) => [
  for (final hazard in hazards)
    if (_isOnRoute(hazard, route)) hazard,
];

bool _isOnRoute(Hazard hazard, List<LatLng> route) {
  final (distanceM, headingDeg) = _nearestOnLine(hazard.position, route);
  if (distanceM > AppConfig.onRouteM) return false;
  final heading = hazard.heading;
  return heading == null || ((heading - headingDeg + 540) % 360 - 180).abs() < AppConfig.oppositeWayDeg;
}

/// How far [point] is from the line, and which way the line goes there.
(double, double) _nearestOnLine(LatLng point, List<LatLng> line) {
  // Flat metres around the point are accurate enough at these distances.
  const metresPerDegree = 111320.0;
  final xScale = metresPerDegree * cos(point.latitude * pi / 180);
  (double, double) flat(LatLng p) =>
      ((p.longitude - point.longitude) * xScale, (p.latitude - point.latitude) * metresPerDegree);
  var nearest = double.infinity;
  var headingDeg = 0.0;
  for (var i = 0; i < line.length - 1; i++) {
    final (ax, ay) = flat(line[i]);
    final (bx, by) = flat(line[i + 1]);
    final (dx, dy) = (bx - ax, by - ay);
    final lengthSquared = dx * dx + dy * dy;
    final t = lengthSquared == 0 ? 0.0 : ((-ax * dx - ay * dy) / lengthSquared).clamp(0.0, 1.0);
    final distanceM = sqrt(pow(ax + t * dx, 2) + pow(ay + t * dy, 2));
    if (distanceM >= nearest) continue;
    nearest = distanceM;
    headingDeg = atan2(dx, dy) * 180 / pi;
  }
  return (nearest, headingDeg);
}
