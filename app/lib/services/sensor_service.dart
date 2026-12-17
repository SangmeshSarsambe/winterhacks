import 'dart:math';

import 'package:sensors_plus/sensors_plus.dart';

class SensorService {
  static const _standardGravity = 9.80665;

  /// The total acceleration in g. A phone at rest reads about 1.
  Stream<double> accelerationG() => accelerometerEventStream(
    samplingPeriod: SensorInterval.gameInterval,
  ).map((event) => sqrt(event.x * event.x + event.y * event.y + event.z * event.z) / _standardGravity);
}
