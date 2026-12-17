import 'dart:io';

import 'package:dhundh_kavach/services/demo_location_service.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:latlong2/latlong.dart';

void main() {
  test('the bundled demo road matches the shared one', () {
    String read(String path) => File(path).readAsStringSync().replaceAll('\r\n', '\n');
    expect(read('assets/demo-road.geojson'), read('../shared/roads/demo-road.geojson'));
  });

  test('positions follow the road and stop at its end', () {
    const road = [LatLng(28.30, 77.56), LatLng(28.29, 77.56), LatLng(28.29, 77.57)];
    final start = DemoLocationService.positionAt(road, 0, speedKmh: 72);
    expect((start.latitude, start.heading, start.speed), (28.30, 180.0, 20.0));

    final later = DemoLocationService.positionAt(road, 500, speedKmh: 72);
    expect(later.latitude, closeTo(28.2955, 0.0002));

    final end = DemoLocationService.positionAt(road, 99999, speedKmh: 72);
    expect((end.latitude, end.longitude), (28.29, 77.57));
  });
}
