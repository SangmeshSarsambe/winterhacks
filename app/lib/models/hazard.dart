import 'package:latlong2/latlong.dart';

/// A crash or stopped vehicle on the road (`hazard:new` in shared/events.md).
class Hazard {
  const Hazard({required this.hazardId, required this.position});

  factory Hazard.fromJson(Map<String, dynamic> json) => Hazard(
    hazardId: json['hazardId'] as String,
    position: LatLng((json['lat'] as num).toDouble(), (json['lng'] as num).toDouble()),
  );

  final String hazardId;
  final LatLng position;
}
