import 'package:dhundh_kavach/detection/hard_brake_detector.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  /// Feeds one speed per second and returns the seconds at which a brake was detected.
  List<int> brakesAt(List<double> speedsKmh) {
    final detector = HardBrakeDetector();
    return [
      for (final (second, speed) in speedsKmh.indexed)
        if (detector.add(DateTime(2026, 12, 18, 6, 0, second), speed) != null) second,
    ];
  }

  test('detects hard braking once', () {
    expect(brakesAt([80, 80, 40, 0, 0, 0]), hasLength(1));
    expect(brakesAt([80, 80, 65, 50, 35, 20, 5, 0]), hasLength(1));
  });

  test('ignores normal slowing and steady driving', () {
    expect(brakesAt([80, 80, 79, 81, 80, 80]), isEmpty);
    expect(brakesAt([80, 72, 64, 56, 48, 40, 32, 24, 16, 8, 0]), isEmpty);
  });

  test('ignores one bad GPS reading', () {
    expect(brakesAt([80, 80, 45, 80, 80]), isEmpty);
  });

  test('ignores stopping from low speed', () {
    expect(brakesAt([24, 24, 0, 0]), isEmpty);
  });

  test('detects a second brake later', () {
    expect(brakesAt([80, 80, 20, 0, ...List.filled(10, 80.0), 20, 0]), hasLength(2));
  });
}
