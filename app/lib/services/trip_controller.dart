import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:geolocator/geolocator.dart';

import '../config.dart';
import '../detection/crash_detector.dart';
import '../detection/hard_brake_detector.dart';
import 'crash_countdown.dart';
import 'demo_location_service.dart';
import 'location_service.dart';
import 'sensor_service.dart';
import 'socket_service.dart';
import 'sos_service.dart';

/// Follows the phone's position and, during a trip, streams it to the server.
class TripController extends ChangeNotifier {
  TripController({
    required this.vehicleId,
    required this.locationService,
    required this.sensorService,
    required this.socketService,
    required this.crashCountdown,
    this.sos,
  }) {
    socketService.connected.addListener(_onConnectionChanged);
    crashCountdown.addListener(_onCountdown);
  }

  final String vehicleId;
  final LocationService locationService;
  final SensorService sensorService;
  final SocketService socketService;
  final CrashCountdown crashCountdown;

  /// Sends the SOS when the countdown runs out. Optional in tests.
  final SosService? sos;
  bool _sosSent = false;
  bool _askingIfOk = false;

  Position? position;
  String? error;
  bool tripActive = false;

  /// The saved trip with a planned route, if any (`POST /api/trips`).
  String? routeId;
  bool demoDrive = false;

  /// A short message about something the app just did.
  String? notice;
  bool get connected => socketService.connected.value;

  StreamSubscription<Position>? _subscription;
  Timer? _sendTimer;
  double _heading = 0;
  final _demo = DemoLocationService();
  var _hardBrakes = HardBrakeDetector();
  var _crashes = CrashDetector();
  StreamSubscription<double>? _accelerationSubscription;
  Timer? _noticeTimer;
  final _jolts = <DateTime>[];
  bool _inJolt = false;

  bool get demoBraking => _demo.braking;

  /// The direction of travel, kept from when the car last moved.
  double get heading => _heading;

  double get speedKmh => switch (position) {
    final at? => _speedKmh(at),
    null => 0,
  };

  /// Moving fast enough for the heading to mean something.
  bool get isMoving => speedKmh >= AppConfig.minHeadingSpeedKmh;

  Future<void> watchPosition() async {
    error = null;
    notifyListeners();
    await _subscription?.cancel();
    _subscription = (demoDrive ? _demo : locationService)
        .watchPosition(tripActive: tripActive)
        .listen(_onPosition, onError: _onError);
  }

  /// Picks up by itself after the driver turns location on or allows it in settings.
  Future<void> retryIfLocationFixed() async {
    if (error != null && await locationService.isReady()) await watchPosition();
  }

  Future<void> setDemoDrive(bool enabled) async {
    demoDrive = enabled;
    position = null; // the old one belongs to the other mode
    await watchPosition();
  }

  // Demo drive controls. Detection then works as it would on a real drive.
  void demoBrake() {
    _demo.braking = true;
    notifyListeners();
  }

  void demoCrash() {
    _crashes.addAcceleration(DateTime.now(), AppConfig.demoCrashG);
    _demo.crash();
    notifyListeners();
  }

  void demoDriveOn() {
    _demo.driveOn();
    notifyListeners();
  }

  Future<void> startTrip({String? routeId}) async {
    tripActive = true;
    this.routeId = routeId;
    _hardBrakes = HardBrakeDetector();
    _crashes = CrashDetector();
    _accelerationSubscription = sensorService.accelerationG().listen(
      _onAcceleration,
      onError: (Object problem) => debugPrint('No accelerometer, so no crash detection: $problem'),
    );
    _sendTripStart();
    // On a timer, because a still device may not report new positions.
    _sendTimer = Timer.periodic(AppConfig.locationSendInterval, (_) => _sendLocation());
    await watchPosition();
  }

  Future<void> endTrip() async {
    tripActive = false;
    routeId = null;
    _sendTimer?.cancel();
    unawaited(_accelerationSubscription?.cancel());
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
    // A missing speed is not a stop.
    if (tripActive && newPosition.speed.isFinite && newPosition.speed >= 0) _detectDanger(newPosition);
    notifyListeners();
  }

  void _onAcceleration(double g) {
    final now = DateTime.now();
    _crashes.addAcceleration(now, g);
    if (demoDrive && !_demo.braking && _isHardShake(now, g)) demoCrash();
  }

  /// Several jolts in a row, because one sudden movement is not a crash.
  bool _isHardShake(DateTime now, double g) {
    final wasInJolt = _inJolt;
    _inJolt = g >= AppConfig.crashImpactG;
    if (!_inJolt || wasInJolt) return false;
    _jolts
      ..removeWhere((jolt) => now.difference(jolt) > AppConfig.demoShakeWindow)
      ..add(now);
    if (_jolts.length < AppConfig.demoShakeJolts) return false;
    _jolts.clear();
    return true;
  }

  void _detectDanger(Position newPosition) {
    final speedKmh = _speedKmh(newPosition);
    // Driving again means it was a false alarm.
    if (crashCountdown.isCounting && speedKmh > AppConfig.minDetectionSpeedKmh) crashCountdown.cancel();

    final crash = _crashes.addSpeed(newPosition.timestamp, speedKmh);
    final brake = _hardBrakes.add(newPosition.timestamp, speedKmh);
    if (crash != null) {
      socketService.sendWhenConnected('event:crash', {
        ..._report(newPosition),
        'peakG': crash.peakG,
        'speedBefore': crash.speedBeforeKmh,
      });
      crashCountdown.start();
      return;
    }
    if (brake == null || !connected) return;
    socketService.send('event:hardBrake', {
      ..._report(newPosition),
      'speedBefore': brake.speedBeforeKmh,
      'speedAfter': brake.speedAfterKmh,
    });
    showNotice('Hard brake detected. Warning cars behind you.');
  }

  /// Shows [message] in the trip panel for a few seconds.
  void showNotice(String message) {
    notice = message;
    _noticeTimer?.cancel();
    _noticeTimer = Timer(AppConfig.noticeDuration, () {
      notice = null;
      notifyListeners();
    });
    notifyListeners();
  }

  void _onError(Object problem) {
    error = problem is LocationException ? problem.message : 'Could not get your location.';
    notifyListeners();
  }

  void _onCountdown() {
    final secondsLeft = crashCountdown.secondsLeft;
    // Cars behind are then told about a stopped vehicle, not a crash.
    if (_askingIfOk && secondsLeft == null) {
      socketService.sendWhenConnected('event:driverOk', {'vehicleId': vehicleId});
    }
    _askingIfOk = secondsLeft != null;
    if (secondsLeft == AppConfig.crashCountdownSeconds) {
      _sosSent = false;
      sos?.reset();
    }
    final at = position;
    if (secondsLeft != 0 || _sosSent || at == null) return;
    _sosSent = true;
    sos?.send(lat: at.latitude, lng: at.longitude);
  }

  void _onConnectionChanged() {
    if (connected && tripActive) _sendTripStart();
    notifyListeners();
  }

  void _sendTripStart() =>
      socketService.send('trip:start', {'vehicleId': vehicleId, if (routeId != null) 'routeId': routeId});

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
    _accelerationSubscription?.cancel();
    _subscription?.cancel();
    socketService.connected.removeListener(_onConnectionChanged);
    crashCountdown.removeListener(_onCountdown);
    super.dispose();
  }
}
