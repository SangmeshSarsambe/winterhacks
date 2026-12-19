import '../config.dart';
import 'alert_controller.dart';
import 'danger.dart';
import 'trip_controller.dart';

/// Repeats the alarm while the driver is close to a danger and has not slowed down.
class SlowDownReminder {
  SlowDownReminder({required this.trip, required this.alerts}) {
    trip.addListener(_check);
  }

  final TripController trip;
  final AlertController alerts;
  String? _hazardId;
  int _spoken = 0;
  DateTime? _lastAt;

  void _check() {
    final position = trip.position;
    final danger = trip.tripActive ? nearestDangerAhead(trip, alerts) : null;
    final ownCrash = trip.crashCountdown.secondsLeft != null;
    if (position == null || danger == null || !danger.alert.isUrgent || ownCrash) {
      _hazardId = null;
      return;
    }
    final now = position.timestamp;
    final last = _lastAt;
    // Count from the latest warning of any kind, so they never talk over each other.
    if (last == null || danger.hazard.hazardId != _hazardId || alerts.spokenCount != _spoken) {
      _hazardId = danger.hazard.hazardId;
      _spoken = alerts.spokenCount;
      _lastAt = now;
      return;
    }
    if (trip.speedKmh <= AppConfig.slowEnoughKmh || now.difference(last) < AppConfig.repeatAlarmAfter) return;
    alerts.repeat(danger, trip.speedKmh.round());
  }
}
