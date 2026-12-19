import 'package:latlong2/latlong.dart';

/// A crash or stopped vehicle on the road (`hazard:new` in shared/events.md).
class Hazard {
  const Hazard({
    required this.hazardId,
    required this.position,
    this.type = 'crash',
    this.confirmed = false,
    this.heading,
  });

  factory Hazard.fromJson(Map<String, dynamic> json) => Hazard(
    hazardId: json['hazardId'] as String,
    position: LatLng((json['lat'] as num).toDouble(), (json['lng'] as num).toDouble()),
    type: json['type'] as String? ?? 'crash',
    confirmed: json['confirmed'] as bool? ?? false,
    heading: (json['heading'] as num?)?.toDouble(),
  );

  final String hazardId;
  final LatLng position;

  /// `crash` or `stopped`.
  final String type;

  /// Whether a crash is certain. Only then is it shown in red.
  final bool confirmed;

  /// The direction of traffic on that side of the road, if known.
  final double? heading;

  bool get isConfirmedCrash => type == 'crash' && confirmed;

  String get name => switch ((type, confirmed)) {
    ('stopped', _) => 'Vehicle stopped',
    (_, true) => 'Accident',
    _ => 'Possible accident',
  };
}
