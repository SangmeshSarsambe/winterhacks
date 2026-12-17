import '../config.dart';

class HardBrake {
  const HardBrake({required this.speedBeforeKmh, required this.speedAfterKmh});

  final double speedBeforeKmh;
  final double speedAfterKmh;
}

typedef _Reading = ({DateTime time, double speedKmh, double averageKmh});

/// Spots a sudden drop in GPS speed. Averages readings so one bad one is not a brake.
class HardBrakeDetector {
  final _recent = <_Reading>[];
  DateTime? _lastBrake;

  /// Adds a reading, and returns the hard brake if this reading completes one.
  HardBrake? add(DateTime time, double speedKmh) {
    _recent.removeWhere((reading) => time.difference(reading.time) > AppConfig.hardBrakeWindow);
    final averaged = [
      ..._recent.reversed.take(AppConfig.speedReadingsToAverage - 1).map((reading) => reading.speedKmh),
      speedKmh,
    ];
    final averageKmh = averaged.reduce((a, b) => a + b) / averaged.length;
    _recent.add((time: time, speedKmh: speedKmh, averageKmh: averageKmh));

    final fastest = _recent.reduce((a, b) => a.averageKmh >= b.averageKmh ? a : b);
    final lastBrake = _lastBrake;
    if (fastest.averageKmh < AppConfig.minDetectionSpeedKmh ||
        fastest.averageKmh - averageKmh <= AppConfig.hardBrakeDropKmh ||
        (lastBrake != null && time.difference(lastBrake) < AppConfig.hardBrakeCooldown)) {
      return null;
    }
    _lastBrake = time;
    return HardBrake(speedBeforeKmh: fastest.averageKmh, speedAfterKmh: speedKmh);
  }
}
