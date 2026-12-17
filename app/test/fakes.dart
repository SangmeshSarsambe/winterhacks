import 'dart:async';

import 'package:dhundh_kavach/models/hazard_alert.dart';
import 'package:dhundh_kavach/services/announcer.dart';
import 'package:dhundh_kavach/services/location_service.dart';
import 'package:dhundh_kavach/services/socket_service.dart';
import 'package:geolocator/geolocator.dart';

class FakeLocationService extends LocationService {
  FakeLocationService(this.streams);

  final List<Stream<Position>> streams;

  @override
  Stream<Position> watchPosition({required bool tripActive}) {
    final source = streams.removeAt(0);
    late final StreamController<Position> controller;
    StreamSubscription<Position>? subscription;
    controller = StreamController(
      onListen: () => subscription = source.listen(controller.add, onError: controller.addError),
      // Awaiting a plain stream's cancel never finishes under the fake test clock.
      onCancel: () async => unawaited(subscription?.cancel()),
    );
    return controller.stream;
  }
}

class FakeAnnouncer implements Announcer {
  final messages = <String>[];

  @override
  Future<void> announce(HazardAlert alert) async => messages.add(alert.message);

  @override
  Future<void> stop() async {}
}

class FakeSocketService extends SocketService {
  final handlers = <String, void Function(dynamic)>{};
  final sent = <(String, Map<String, Object?>)>[];

  @override
  void on(String event, void Function(dynamic data) handler) => handlers[event] = handler;

  @override
  void send(String event, Map<String, Object?> payload) {
    if (connected.value) sent.add((event, payload));
  }
}

Position positionWith({double speed = 20, double heading = 170, double latitude = 28.2, DateTime? time}) =>
    Position(
      latitude: latitude,
      longitude: 77.56,
      timestamp: time ?? DateTime(2026, 12, 18),
      accuracy: 5,
      altitude: 0,
      altitudeAccuracy: 0,
      heading: heading,
      headingAccuracy: 0,
      speed: speed,
      speedAccuracy: 0,
    );
