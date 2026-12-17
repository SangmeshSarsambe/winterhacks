import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:geolocator/geolocator.dart';

import '../config.dart';
import 'demo_location_service.dart';
import 'location_service.dart';
import 'socket_service.dart';

/// Follows the phone's position and, during a trip, streams it to the server.
class TripController extends ChangeNotifier {
  TripController({required this.vehicleId, required this.locationService, required this.socketService}) {
    socketService.connected.addListener(_onConnectionChanged);
  }

  final String vehicleId;
  final LocationService locationService;
  final SocketService socketService;

  Position? position;
  String? error;
  bool tripActive = false;
  bool demoDrive = false;
  bool get connected => socketService.connected.value;

  StreamSubscription<Position>? _subscription;
  Timer? _sendTimer;
  double _heading = 0;

  Future<void> watchPosition() async {
    error = null;
    notifyListeners();
    await _subscription?.cancel();
    _subscription = (demoDrive ? DemoLocationService() : locationService)
        .watchPosition(tripActive: tripActive)
        .listen(_onPosition, onError: _onError);
  }

  Future<void> setDemoDrive(bool enabled) async {
    demoDrive = enabled;
    position = null; // the old one belongs to the other mode
    await watchPosition();
  }

  Future<void> startTrip() async {
    tripActive = true;
    _sendTripStart();
    // On a timer, because a still device may not report new positions.
    _sendTimer = Timer.periodic(AppConfig.locationSendInterval, (_) => _sendLocation());
    await watchPosition();
  }

  Future<void> endTrip() async {
    tripActive = false;
    _sendTimer?.cancel();
    socketService.send('trip:end', {'vehicleId': vehicleId});
    await watchPosition();
  }

  void _onPosition(Position newPosition) {
    position = newPosition;
    error = null;
    // GPS heading is meaningless when barely moving, so keep the last good one.
    final heading = newPosition.heading;
    if (_speedKmh(newPosition) >= AppConfig.minHeadingSpeedKmh && heading.isFinite && heading >= 0) {
      _heading = heading % 360;
    }
    notifyListeners();
  }

  void _onError(Object problem) {
    error = problem is LocationException ? problem.message : 'Could not get your location.';
    notifyListeners();
  }

  void _onConnectionChanged() {
    if (connected && tripActive) _sendTripStart();
    notifyListeners();
  }

  void _sendTripStart() => socketService.send('trip:start', {'vehicleId': vehicleId});

  void _sendLocation() {
    final current = position;
    if (current == null || error != null) return;
    socketService.send('location:update', {
      'vehicleId': vehicleId,
      'lat': current.latitude,
      'lng': current.longitude,
      'speedKmh': _speedKmh(current),
      'heading': _heading,
      'timestamp': DateTime.now().toUtc().toIso8601String(),
    });
  }

  /// Speed is missing or negative on devices that cannot measure it.
  static double _speedKmh(Position position) =>
      position.speed.isFinite && position.speed > 0 ? position.speed * 3.6 : 0;

  @override
  void dispose() {
    _sendTimer?.cancel();
    _subscription?.cancel();
    socketService.connected.removeListener(_onConnectionChanged);
    super.dispose();
  }
}
