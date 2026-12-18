import 'package:dio/dio.dart';
import 'package:latlong2/latlong.dart';

import '../models/place.dart';
import '../models/planned_route.dart';

/// The server's REST API for routes and trips (shared/events.md).
class RouteApi {
  RouteApi(String serverUrl) : _dio = Dio(BaseOptions(baseUrl: serverUrl));

  final Dio _dio;

  Future<PlannedRoute> getRoute(LatLng from, LatLng to) async {
    final response = await _dio.get<Map<String, dynamic>>(
      '/api/routes',
      queryParameters: {'from': _text(from), 'to': _text(to)},
    );
    return PlannedRoute.fromJson(response.data!);
  }

  /// Places matching a name or address, nearest to [near] first.
  Future<List<Place>> searchPlaces(String query, {LatLng? near}) async {
    final response = await _dio.get<Map<String, dynamic>>(
      '/api/places',
      queryParameters: {'q': query, if (near != null) 'near': _text(near)},
    );
    return [
      for (final place in response.data!['places'] as List) Place.fromJson(place as Map<String, dynamic>),
    ];
  }

  /// Saves the trip and returns its ID, to send with `trip:start`.
  Future<String> saveTrip({
    required String vehicleId,
    required LatLng from,
    required LatLng to,
    required PlannedRoute route,
  }) async {
    final response = await _dio.post<Map<String, dynamic>>(
      '/api/trips',
      data: {
        'vehicleId': vehicleId,
        'from': [from.latitude, from.longitude],
        'to': [to.latitude, to.longitude],
        'routeLine': route.toGeoJson(),
      },
    );
    return response.data!['tripId'] as String;
  }

  static String _text(LatLng point) => '${point.latitude},${point.longitude}';
}
