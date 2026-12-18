import 'package:latlong2/latlong.dart';

/// A place found by `GET /api/places` (shared/events.md).
class Place {
  const Place({required this.name, required this.address, required this.position});

  factory Place.fromJson(Map<String, dynamic> json) => Place(
    name: json['name'] as String,
    address: json['address'] as String? ?? '',
    position: LatLng((json['lat'] as num).toDouble(), (json['lng'] as num).toDouble()),
  );

  final String name;
  final String address;
  final LatLng position;
}
