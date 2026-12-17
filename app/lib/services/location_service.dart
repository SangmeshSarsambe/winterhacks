import 'package:geolocator/geolocator.dart';

/// A location problem, with a message the driver can act on.
class LocationException implements Exception {
  const LocationException(this.message);

  final String message;
}

class LocationService {
  /// Asks for permission if needed, then streams the phone's position.
  Stream<Position> watchPosition() async* {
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

    yield* Geolocator.getPositionStream(
      locationSettings: const LocationSettings(accuracy: LocationAccuracy.bestForNavigation),
    );
  }
}
