import 'dart:async';

import 'package:dhundh_kavach/models/hazard.dart';
import 'package:dhundh_kavach/services/announcer.dart';
import 'package:dhundh_kavach/services/hazard_api.dart';
import 'package:dhundh_kavach/services/phrases.dart';
import 'package:dhundh_kavach/services/route_api.dart';
import 'package:dhundh_kavach/models/place.dart';
import 'package:dhundh_kavach/models/planned_route.dart';
import 'package:latlong2/latlong.dart';
import 'package:dhundh_kavach/services/location_service.dart';
import 'package:dhundh_kavach/services/crash_countdown.dart';
import 'package:dhundh_kavach/services/emergency_settings.dart';
import 'package:dhundh_kavach/services/sensor_service.dart';
import 'package:dhundh_kavach/services/sos_service.dart';
import 'package:dhundh_kavach/services/socket_service.dart';
import 'package:dhundh_kavach/services/trip_controller.dart';
import 'package:geolocator/geolocator.dart';

class FakeLocationService extends LocationService {
  FakeLocationService(this.streams);

  final List<Stream<Position>> streams;
  bool ready = true;

  @override
  Future<bool> isReady() async => ready;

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

class FakeHazardApi implements HazardApi {
  List<Hazard> hazards = [];
  int calls = 0;

  @override
  Future<List<Hazard>> fetchAll() async {
    calls++;
    return hazards;
  }

  final reports = <(String, LatLng, double)>[];

  @override
  Future<void> report({
    required String vehicleId,
    required String type,
    required LatLng at,
    required double heading,
  }) async => reports.add((type, at, heading));
}

class FakeRouteApi implements RouteApi {
  PlannedRoute? route;
  List<Place> places = const [];
  final routed = <(LatLng, LatLng)>[];
  final searches = <String>[];

  @override
  Future<List<Place>> searchPlaces(String query, {LatLng? near}) async {
    searches.add(query);
    return [
      for (final place in places)
        if (place.name.toLowerCase().contains(query.toLowerCase())) place,
    ];
  }

  final saved = <Map<String, Object?>>[];
  bool failSave = false;

  @override
  Future<PlannedRoute> getRoute(LatLng from, LatLng to) async {
    routed.add((from, to));
    return route ?? (throw Exception('No route'));
  }

  @override
  Future<String> saveTrip({
    required String vehicleId,
    required LatLng from,
    required LatLng to,
    required PlannedRoute route,
  }) async {
    if (failSave) throw Exception('Server down');
    saved.add({'vehicleId': vehicleId, 'from': from, 'to': to, 'route': route});
    return 't_test';
  }
}

class MemorySettingsStore implements SettingsStore {
  final values = <String, String>{};

  @override
  Future<String?> read(String key) async => values[key];

  @override
  Future<void> write(String key, String value) async => values[key] = value;
}

class FakeSosApi implements SosApi {
  final sent = <Map<String, Object?>>[];
  bool fail = false;

  @override
  Future<void> send(Map<String, Object?> body) async {
    if (fail) throw Exception('Server down');
    sent.add(body);
  }
}

class FakeAnnouncer implements Announcer {
  final messages = <String>[];

  @override
  Future<void> announce(Phrase phrase, {required bool urgent}) async => messages.add(phrase.english);

  @override
  Future<void> stop() async {}
}

class FakeSensorService extends SensorService {
  final acceleration = StreamController<double>.broadcast(sync: true);

  @override
  Stream<double> accelerationG() => acceleration.stream;
}

TripController fakeTrip({
  required List<Stream<Position>> positions,
  required SocketService socketService,
  SensorService? sensorService,
  SosService? sos,
}) => TripController(
  vehicleId: 'v_test',
  locationService: FakeLocationService(positions),
  sensorService: sensorService ?? FakeSensorService(),
  socketService: socketService,
  crashCountdown: CrashCountdown(announcer: FakeAnnouncer()),
  sos: sos,
);

class FakeSocketService extends SocketService {
  final handlers = <String, void Function(dynamic)>{};
  final sent = <(String, Map<String, Object?>)>[];

  @override
  void on(String event, void Function(dynamic data) handler) => handlers[event] = handler;

  @override
  void sendWhenConnected(String event, Map<String, Object?> payload) => sent.add((event, payload));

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
