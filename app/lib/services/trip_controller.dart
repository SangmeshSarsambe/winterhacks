import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:geolocator/geolocator.dart';

import '../config.dart';
import '../detection/hard_brake_detector.dart';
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

  /// A short message about something the app just did.
  String? notice;
  bool get connected => socketService.connected.value;

  StreamSubscription<Position>? _subscription;
  Timer? _sendTimer;
  double _heading = 0;
  final _demo = DemoLocationService();
  var _hardBrakes = HardBrakeDetector();
  Timer? _noticeTimer;

  bool get demoBraking => _demo.braking;

  Future<void> watchPosition() async {
    error = null;
    notifyListeners();
    await _subscription?.cancel();
    _subscription = (demoDrive ? _demo : locationService)
        .watchPosition(tripActive: tripActive)
        .listen(_onPosition, onError: _onError);
  }

  Future<void> setDemoDrive(bool enabled) async {
    demoDrive = enabled;
    position = null; // the old one belongs to the other mode
    await watchPosition();
  }

  /// Brakes or drives on in demo drive. Detection then works as it would on a real drive.
  void setDemoBraking(bool braking) {
    _demo.braking = braking;
    notifyListeners();
  }

  Future<void> startTrip() async {
    tripActive = true;
    _hardBrakes = HardBrakeDetector();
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
    if (tripActive) _checkHardBrake(newPosition);
    notifyListeners();
  }

  void _checkHardBrake(Position newPosition) {
    // A missing speed is not a stop.
    if (!newPosition.speed.isFinite || newPosition.speed < 0) return;
    final brake = _hardBrakes.add(newPosition.timestamp, _speedKmh(newPosition));
    if (brake == null || !connected) return;
    socketService.send('event:hardBrake', {
      ..._report(newPosition),
      'speedBefore': brake.speedBeforeKmh,
      'speedAfter': brake.speedAfterKmh,
    });
    _showNotice('Hard brake detected. Warning cars behind you.');
  }

  void _showNotice(String message) {
    notice = message;
    _noticeTimer?.cancel();
    _noticeTimer = Timer(AppConfig.noticeDuration, () {
      notice = null;
      notifyListeners();
    });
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
    socketService.send('location:update', {..._report(current), 'speedKmh': _speedKmh(current)});
  }

  Map<String, Object?> _report(Position at) => {
    'vehicleId': vehicleId,
    'lat': at.latitude,
    'lng': at.longitude,
    'heading': _heading,
    'timestamp': DateTime.now().toUtc().toIso8601String(),
  };

  /// Speed is missing or negative on devices that cannot measure it.
  static double _speedKmh(Position position) =>
      position.speed.isFinite && position.speed > 0 ? position.speed * 3.6 : 0;

  @override
  void dispose() {
    _sendTimer?.cancel();
    _noticeTimer?.cancel();
    _subscription?.cancel();
    socketService.connected.removeListener(_onConnectionChanged);
    super.dispose();
  }
}
