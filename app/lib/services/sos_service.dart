import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';

import 'emergency_settings.dart';

enum SosStatus { idle, sending, sent, noContacts, failed }

/// `POST /api/sos` (shared/events.md).
class SosApi {
  SosApi(String serverUrl) : _dio = Dio(BaseOptions(baseUrl: serverUrl));

  final Dio _dio;

  Future<void> send(Map<String, Object?> body) => _dio.post<void>('/api/sos', data: body);
}

/// Tells the emergency contacts after a crash, if the driver did not say they are OK.
class SosService extends ChangeNotifier {
  SosService({required this.api, required this.settings, required this.vehicleId});

  final SosApi api;
  final EmergencySettings settings;
  final String vehicleId;
  SosStatus status = SosStatus.idle;

  Future<void> send({required double lat, required double lng}) async {
    if (!settings.isComplete) return _setStatus(SosStatus.noContacts);
    _setStatus(SosStatus.sending);
    try {
      await api.send({
        'vehicleId': vehicleId,
        'name': settings.name,
        'lat': lat,
        'lng': lng,
        'emergencyContacts': settings.contacts,
        'timestamp': DateTime.now().toUtc().toIso8601String(),
      });
      _setStatus(SosStatus.sent);
    } catch (problem) {
      debugPrint('SOS failed: $problem');
      _setStatus(SosStatus.failed);
    }
  }

  void reset() => _setStatus(SosStatus.idle);

  void _setStatus(SosStatus newStatus) {
    status = newStatus;
    notifyListeners();
  }
}
