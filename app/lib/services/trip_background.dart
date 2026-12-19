import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:permission_handler/permission_handler.dart';

import 'alert_controller.dart';
import 'danger.dart';
import 'emergency_settings.dart';
import 'trip_controller.dart';

/// Keeps a trip running behind other apps on Android, real or demo, with a notification that
/// shows the road ahead. Leaving the app shrinks the map into a small floating window.
class TripBackground {
  TripBackground({required this.trip, required this.alerts, this.askPermission = _ask}) {
    _channel.setMethodCallHandler(_onCall);
    trip.addListener(_update);
    alerts.addListener(_update);
    trip.crashCountdown.addListener(_update);
  }

  static const _channel = MethodChannel('dhundh_kavach/trip');
  static bool get _isAndroid => !kIsWeb && defaultTargetPlatform == TargetPlatform.android;

  /// Asked at most once per app run, so declining is not met with the same question every trip.
  static bool _asked = false;

  final TripController trip;
  final AlertController alerts;
  final Future<void> Function() askPermission;

  /// Whether the app is now the small floating window.
  final floating = ValueNotifier(false);

  bool _active = false;
  bool _running = false;
  bool _wasCounting = false;
  (String, String)? _shown;

  /// Asks to run in the background when the app is first opened, before any trip needs it.
  static Future<void> askOnFirstLaunch() async {
    if (!_isAndroid) return;
    final store = PhoneSettingsStore();
    if (await store.read('askedBackground') != null) return;
    await store.write('askedBackground', 'yes');
    await _ask();
  }

  static Future<void> _ask() async {
    if (_asked) return;
    _asked = true;
    await Permission.notification.request();
    // Some phones stop background apps to save battery, which would stop crash warnings mid-trip.
    if (!await Permission.ignoreBatteryOptimizations.isGranted) {
      await Permission.ignoreBatteryOptimizations.request();
    }
  }

  /// The back button during a trip: the trip goes on, in the floating window or behind other apps.
  Future<void> leaveApp() => _call('leave');

  void _update() {
    if (!_isAndroid) return;
    if (trip.tripActive != _active) {
      _active = trip.tripActive;
      _active ? _start() : _stop();
    }
    final counting = trip.crashCountdown.secondsLeft != null;
    // The floating window has no buttons, so bring the question back to full size.
    if (counting && !_wasCounting && floating.value) _call('open');
    _wasCounting = counting;

    final status = _status();
    if (!_running || status == _shown) return;
    _shown = status;
    _call('update', status);
  }

  Future<void> _start() async {
    await askPermission();
    if (!_active) return;
    _shown = _status();
    await _call('start', _shown);
    _running = _active;
  }

  Future<void> _stop() async {
    _running = false;
    await _call('stop');
  }

  (String, String) _status() {
    if (trip.crashCountdown.secondsLeft != null) return ('Are you OK?', 'Tap to answer');
    final (title, detail) = describeRoad(nearestDangerAhead(trip, alerts), connected: trip.connected);
    return (title, detail ?? 'Trip on. You will be warned about crashes ahead.');
  }

  Future<void> _call(String method, [(String, String)? status]) async {
    if (!_isAndroid) return;
    try {
      await _channel.invokeMethod<void>(method, switch (status) {
        (final title, final text) => {'title': title, 'text': text},
        null => null,
      });
    } on PlatformException catch (problem) {
      debugPrint('Background trip: $method failed: ${problem.message}');
    }
  }

  Future<void> _onCall(MethodCall call) async {
    switch (call.method) {
      case 'floating':
        floating.value = call.arguments as bool;
      case 'endTrip':
        if (trip.tripActive) await trip.endTrip();
    }
  }
}
