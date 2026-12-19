import 'package:flutter/foundation.dart';
import 'package:geolocator/geolocator.dart';

import '../config.dart';
import 'trip_background.dart';

/// A location problem, with a message the driver can act on.
class LocationException implements Exception {
  const LocationException(this.message);

  final String message;
}

class LocationService {
  static const _turnedOff = LocationException('Location is turned off. Turn it on and try again.');

  /// Whether location is allowed and turned on. Never shows a prompt.
  Future<bool> isReady() async {
    final permission = await Geolocator.checkPermission();
    return (permission == LocationPermission.whileInUse || permission == LocationPermission.always) &&
        await Geolocator.isLocationServiceEnabled();
  }

  /// Asks for permission if needed, then streams the phone's position.
  ///
  /// During a trip it keeps streaming with the screen off, see [TripBackground].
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

    // One question after the other: location first, then running in the background.
    if (!tripActive) await TripBackground.askOnFirstLaunch();

    yield* Geolocator.getPositionStream(
      locationSettings: tripActive && android
          ? AndroidSettings(
              accuracy: LocationAccuracy.bestForNavigation,
              intervalDuration: AppConfig.locationSendInterval,
            )
          : const LocationSettings(accuracy: LocationAccuracy.bestForNavigation),
    ).handleError(
      (Object _) => throw _turnedOff,
      test: (problem) => problem is LocationServiceDisabledException,
    );
  }
}
