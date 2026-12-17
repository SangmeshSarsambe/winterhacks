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

  test('ignores a low speed bump', () {
    expect(drive([40, 40, 0], impactSecond: 1), isNull);
  });
}
