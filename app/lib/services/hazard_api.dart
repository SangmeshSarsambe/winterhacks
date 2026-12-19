import 'package:dio/dio.dart';
import 'package:latlong2/latlong.dart';

import '../models/hazard.dart';

/// The server's REST API for hazards (shared/events.md).
class HazardApi {
  HazardApi(String serverUrl) : _dio = Dio(BaseOptions(baseUrl: serverUrl));

  final Dio _dio;

  /// Every active hazard.
  Future<List<Hazard>> fetchAll() async {
    final response = await _dio.get<Map<String, dynamic>>('/api/hazards');
    final hazards = response.data!['hazards'] as List;
    return [for (final hazard in hazards) Hazard.fromJson(hazard as Map<String, dynamic>)];
  }

  /// Reports something the driver saw. [type] is `stopped` or `crash`.
  Future<void> report({
    required String vehicleId,
    required String type,
    required LatLng at,
    required double heading,
  }) => _dio.post<void>(
    '/api/reports',
    data: {'vehicleId': vehicleId, 'type': type, 'lat': at.latitude, 'lng': at.longitude, 'heading': heading},
  );
}
