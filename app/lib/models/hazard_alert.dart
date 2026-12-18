/// A warning from the server (`alert:ahead` in shared/events.md).
class HazardAlert {
  const HazardAlert({
    required this.hazardId,
    required this.type,
    required this.distanceM,
    required this.message,
    required this.level,
  });

  factory HazardAlert.fromJson(Map<String, dynamic> json) => HazardAlert(
    hazardId: json['hazardId'] as String,
    type: json['type'] as String,
    distanceM: (json['distanceM'] as num).toInt(),
    message: json['message'] as String,
    level: json['level'] as String,
  );

  final String hazardId;
  final String type;
  final int distanceM;
  final String message;
  final String level;

  bool get isUrgent => level == 'urgent';

  /// A quiet early warning about a hazard far ahead on the planned route.
  bool get isHeadsUp => level == 'headsup';

  /// Higher is more serious.
  int get rank => const ['headsup', 'reminder', 'urgent'].indexOf(level);
}
