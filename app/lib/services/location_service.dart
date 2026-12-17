import 'package:flutter/foundation.dart';
import 'package:geolocator/geolocator.dart';
import 'package:permission_handler/permission_handler.dart';

import '../config.dart';

/// A location problem, with a message the driver can act on.
class LocationException implements Exception {
  const LocationException(this.message);

  final String message;
}

class LocationService {
  /// Asks for permission if needed, then streams the phone's position.
  ///
  /// With [keepAliveInBackground], Android keeps streaming with the screen off,
  /// using a foreground service with a visible notification.
  Stream<Position> watchPosition({bool keepAliveInBackground = false}) async* {
    if (!await Geolocator.isLocationServiceEnabled()) {
      throw const LocationException('Location is turned off. Turn it on and try again.');
    }

    var permission = await Geolocator.checkPermission();
    if (permission == LocationPermission.denied) {
      permission = await Geolocator.requestPermission();
    }
    if (permission == LocationPermission.denied || permission == LocationPermission.deniedForever) {
      throw const LocationException(
        'Dhundh Kavach needs your location to warn you about crashes ahead. '
        'Allow location access in your settings, then try again.',
      );
    }

    final useForegroundService =
        keepAliveInBackground && !kIsWeb && defaultTargetPlatform == TargetPlatform.android;
    if (useForegroundService) await Permission.notification.request();

    yield* Geolocator.getPositionStream(
      locationSettings: useForegroundService
          ? AndroidSettings(
              accuracy: LocationAccuracy.bestForNavigation,
              intervalDuration: AppConfig.locationSendInterval,
              foregroundNotificationConfig: const ForegroundNotificationConfig(
                notificationTitle: 'Dhundh Kavach trip active',
                notificationText: 'Sharing your position to warn you about crashes ahead.',
                enableWakeLock: true,
                setOngoing: true,
              ),
            )
          : const LocationSettings(accuracy: LocationAccuracy.bestForNavigation),
    );
  }
}
