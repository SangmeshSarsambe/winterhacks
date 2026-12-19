import 'package:latlong2/latlong.dart';

import '../config.dart';
import '../models/hazard.dart';
import '../models/hazard_alert.dart';
import 'alert_controller.dart';
import 'trip_controller.dart';

/// A hazard the driver was warned about, and how far ahead it is now.
class DangerAhead {
  const DangerAhead({required this.alert, required this.hazard, required this.distanceM});

  final HazardAlert alert;
  final Hazard hazard;
  final double distanceM;

  /// Red means one thing only: inside the zone of a confirmed crash.
  bool get isCrashZone => alert.isUrgent && hazard.isConfirmedCrash;

  String get title => isCrashZone ? 'Entering crash zone' : '${hazard.name} ahead';
}

/// The closest hazard the driver was warned about that is still ahead, if any.
DangerAhead? nearestDangerAhead(TripController trip, AlertController alerts) {
  DangerAhead? nearest;
  for (final alert in alerts.warnings.values) {
    final danger = dangerAhead(trip, alerts, alert);
    if (danger != null && (nearest == null || danger.distanceM < nearest.distanceM)) nearest = danger;
  }
  return nearest;
}

/// Where the hazard in [alert] is now, or null once it is passed or cleared.
DangerAhead? dangerAhead(TripController trip, AlertController alerts, HazardAlert alert) {
  final position = trip.position;
  final hazard = alerts.hazards[alert.hazardId];
  if (position == null || hazard == null) return null;
  final car = LatLng(position.latitude, position.longitude);
  const distance = Distance();
  final distanceM = distance.as(LengthUnit.Meter, car, hazard.position);
  final offset = (distance.bearing(car, hazard.position) - trip.heading + 540) % 360 - 180;
  if (offset.abs() > AppConfig.aheadAngleDeg) return null;
  // Heads-ups are about hazards far ahead on the route, so any distance counts.
  if (distanceM > AppConfig.dangerShownWithinM && !alert.isHeadsUp) return null;
  return DangerAhead(alert: alert, hazard: hazard, distanceM: distanceM);
}

/// What the pop-up shows, or null if it is closed or its hazard is already passed.
DangerAhead? popupDanger(TripController trip, AlertController alerts) {
  final alert = alerts.current;
  if (alert == null) return null;
  if (alerts.hazards.containsKey(alert.hazardId)) return dangerAhead(trip, alerts, alert);
  // The alert can arrive a moment before the hazard itself.
  return DangerAhead(
    alert: alert,
    hazard: Hazard(
      hazardId: alert.hazardId,
      position: AppConfig.unknownPosition,
      type: alert.type,
      confirmed: alert.confirmed,
    ),
    distanceM: alert.distanceM.toDouble(),
  );
}

/// One line about the road ahead and its detail, the same on screen and in the notification.
(String, String?) describeRoad(DangerAhead? danger, {required bool connected}) => switch (danger) {
  final danger? when danger.alert.isHeadsUp => (
    '${danger.hazard.name} on your route',
    'About ${formatDistance(danger.distanceM)} ahead',
  ),
  final danger? => ('${danger.hazard.name} ahead', formatDistance(danger.distanceM)),
  null when !connected => ('No connection', 'You will not get warnings until it is back'),
  null => ('All clear', null),
};

String formatDistance(double metres) =>
    metres >= 1000 ? '${(metres / 1000).toStringAsFixed(1)} km' : '${(metres / 10).round() * 10} m';
