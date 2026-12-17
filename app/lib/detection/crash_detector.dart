import '../config.dart';

class Crash {
  const Crash({required this.peakG, required this.speedBeforeKmh});

  final double peakG;
  final double speedBeforeKmh;
}

/// Declares a crash only when a strong impact and a collapse from high speed to
/// almost nothing happen together, so a dropped phone or a pothole does not count.
class CrashDetector {
  final _speeds = <({DateTime time, double speedKmh})>[];
  DateTime? _impactAt;
  double _peakG = 0;

  void addAcceleration(DateTime time, double g) {
    if (g < AppConfig.crashImpactG) return;
    if (!_isRecent(_impactAt, time)) _peakG = 0;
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
    final crash = Crash(peakG: _peakG, speedBeforeKmh: fastest);
    _impactAt = null;
    _speeds.clear();
    return crash;
  }

  static bool _isRecent(DateTime? time, DateTime now) =>
      time != null && now.difference(time) <= AppConfig.crashWindow;
}
