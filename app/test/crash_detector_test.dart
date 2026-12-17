import 'package:dhundh_kavach/detection/crash_detector.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  DateTime at(int second) => DateTime(2026, 12, 18, 6, 0, second);

  /// Feeds one speed per second, with an impact of [g] at [impactSecond].
  Crash? drive(List<double> speedsKmh, {int? impactSecond, double g = 6}) {
    final detector = CrashDetector();
    Crash? found;
    for (final (second, speed) in speedsKmh.indexed) {
      if (second == impactSecond) detector.addAcceleration(at(second), g);
      found = detector.addSpeed(at(second), speed) ?? found;
    }
    return found;
  }

  test('detects an impact with a speed collapse', () {
    final crash = drive([80, 80, 30, 0], impactSecond: 2);
    expect(crash?.peakG, 6);
    expect(crash?.speedBeforeKmh, 80);
  });

  test('ignores a dropped phone while driving or parked', () {
    expect(drive([80, 80, 80, 80], impactSecond: 2), isNull);
    expect(drive([0, 0, 0, 0], impactSecond: 2), isNull);
  });

  test('ignores hard braking without an impact, or with a small bump', () {
    expect(drive([80, 80, 30, 0]), isNull);
    expect(drive([80, 80, 30, 0], impactSecond: 2, g: 2), isNull);
  });

  test('ignores an impact long before a normal stop', () {
    expect(drive([80, 80, 80, 80, 80, 80, 80, 80, 80, 40, 0], impactSecond: 1), isNull);
  });

  test('ignores a phone that falls from its holder while braking hard', () {
    Crash? brakeHard({required bool phoneFalls}) {
      final detector = CrashDetector();
      detector.addSpeed(at(0), 80);
      detector.addSpeed(at(1), 62);
      if (phoneFalls) {
        for (var ms = 0; ms <= 240; ms += 20) {
          detector.addAcceleration(at(1).add(Duration(milliseconds: ms)), 0.1);
        }
      }
      detector.addAcceleration(at(1).add(const Duration(milliseconds: 260)), 4.5);
      detector.addSpeed(at(2), 30);
      return detector.addSpeed(at(3).add(const Duration(milliseconds: 500)), 0);
    }

    expect(brakeHard(phoneFalls: true), isNull);
    expect(brakeHard(phoneFalls: false), isNotNull);
  });

  test('detects a violent crash even if the phone flies off or the GPS lags', () {
    final detector = CrashDetector()..addSpeed(at(0), 80);
    for (var ms = 0; ms <= 200; ms += 20) {
      detector.addAcceleration(at(0).add(Duration(milliseconds: ms)), 0.1);
    }
    detector.addAcceleration(at(0).add(const Duration(milliseconds: 220)), 9);
    expect(detector.addSpeed(at(1), 0), isNotNull);

    expect(drive([80, 80, 50, 35, 20, 10, 0], impactSecond: 2, g: 8), isNotNull);
  });

  test('detects a crash on a phone whose sensor tops out at 4 g', () {
    expect(drive([80, 80, 30, 0], impactSecond: 2, g: 3.95), isNotNull);
  });

  test('ignores a low speed bump', () {
    expect(drive([40, 40, 0], impactSecond: 1), isNull);
  });
}
