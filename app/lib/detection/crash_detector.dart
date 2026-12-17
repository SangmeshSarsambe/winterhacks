import 'dart:ui';

import '../config.dart';

class Crash {
  const Crash({required this.peakG, required this.speedBeforeKmh});

  final double peakG;
  final double speedBeforeKmh;
}

/// Declares a crash only when a strong impact and a collapse from high speed to
/// almost nothing happen together, so a dropped phone or a pothole does not count.
/// A confidence score then rules out weak evidence, such as a phone falling from
/// its holder while the driver brakes hard.
class CrashDetector {
  final _speeds = <({DateTime time, double speedKmh})>[];
  DateTime? _impactAt;
  double _peakG = 0;
  DateTime? _fallStartedAt;
  DateTime? _fellAt;
  bool _phoneFell = false;

  void addAcceleration(DateTime time, double g) {
    _trackFall(time, g);
    if (g < AppConfig.crashImpactG) return;
    if (!_isRecent(_impactAt, time)) {
      _peakG = 0;
      _phoneFell = false;
    }
    final fellAt = _fellAt;
    if (fellAt != null && time.difference(fellAt) <= AppConfig.freeFallBeforeImpact) _phoneFell = true;
    _impactAt = time;
    if (g > _peakG) _peakG = g;
  }

  /// Adds a speed reading, and returns the crash if this reading completes one.
  Crash? addSpeed(DateTime time, double speedKmh) {
    _speeds.removeWhere((reading) => !_isRecent(reading.time, time));
    _speeds.add((time: time, speedKmh: speedKmh));

    final fastest = _speeds.map((reading) => reading.speedKmh).reduce((a, b) => a > b ? a : b);
    if (!_isRecent(_impactAt, time) ||
        fastest < AppConfig.crashMinSpeedKmh ||
        speedKmh > AppConfig.crashStoppedKmh) {
      return null;
    }
    final lastFast = _speeds.lastWhere((reading) => reading.speedKmh >= AppConfig.crashMinSpeedKmh);
    if (_confidence(time.difference(lastFast.time)) < AppConfig.crashMinConfidence) return null;

    final crash = Crash(peakG: _peakG, speedBeforeKmh: fastest);
    _impactAt = null;
    _speeds.clear();
    return crash;
  }

  void _trackFall(DateTime time, double g) {
    if (g >= AppConfig.freeFallG) {
      _fallStartedAt = null;
      return;
    }
    final startedAt = _fallStartedAt ??= time;
    if (time.difference(startedAt) >= AppConfig.freeFallMinTime) _fellAt = time;
  }

  /// From 0 to 100, given how long the car took to stop.
  double _confidence(Duration stopTime) {
    final strength =
        (_peakG - AppConfig.crashImpactG) / (AppConfig.crashStrongImpactG - AppConfig.crashImpactG);
    final slowness =
        (stopTime - AppConfig.crashSuddenStop).inMilliseconds /
        (AppConfig.crashSlowStop - AppConfig.crashSuddenStop).inMilliseconds;
    return lerpDouble(
          AppConfig.crashWeakImpactPoints,
          AppConfig.crashStrongImpactPoints,
          strength.clamp(0, 1),
        )! +
        AppConfig.crashSuddenStopPoints * (1 - slowness.clamp(0, 1)) +
        (_phoneFell ? 0 : AppConfig.crashNoFallPoints);
  }

  static bool _isRecent(DateTime? time, DateTime now) =>
      time != null && now.difference(time) <= AppConfig.crashWindow;
}
