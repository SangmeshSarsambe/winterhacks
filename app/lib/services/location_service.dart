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
  /// Asked once per app run, so declining is not met with the same question every trip.
  static bool _askedAboutBattery = false;

  static const _turnedOff = LocationException('Location is turned off. Turn it on and try again.');

  /// Whether location is allowed and turned on. Never shows a prompt.
  Future<bool> isReady() async {
    final permission = await Geolocator.checkPermission();
    return (permission == LocationPermission.whileInUse || permission == LocationPermission.always) &&
        await Geolocator.isLocationServiceEnabled();
  }

  /// Asks for permission if needed, then streams the phone's position.
  ///
  /// During a trip, Android keeps streaming with the screen off,
  /// using a foreground service with a visible notification.
  Stream<Position> watchPosition({required bool tripActive}) async* {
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

    // On Android the position stream itself shows the system's "Turn on location" popup.
    final android = !kIsWeb && defaultTargetPlatform == TargetPlatform.android;
    if (!android && !await Geolocator.isLocationServiceEnabled()) throw _turnedOff;

    final useForegroundService = tripActive && android;
    if (useForegroundService) {
      await Permission.notification.request();
      // Some phones stop background apps to save battery, which would stop crash warnings mid-trip.
      if (!_askedAboutBattery && !await Permission.ignoreBatteryOptimizations.isGranted) {
        _askedAboutBattery = true;
        await Permission.ignoreBatteryOptimizations.request();
      }
    }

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
    ).handleError(
      (Object _) => throw _turnedOff,
      test: (problem) => problem is LocationServiceDisabledException,
    );
  }
}
