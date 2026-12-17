import 'package:flutter/material.dart';

import 'config.dart';
import 'screens/home_map.dart';
import 'services/location_service.dart';
import 'services/socket_service.dart';
import 'services/trip_controller.dart';
import 'services/vehicle_id.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final trip = TripController(
    vehicleId: await loadVehicleId(),
    locationService: LocationService(),
    socketService: SocketService()..connect(AppConfig.serverUrl),
  );
  trip.watchPosition();
  runApp(DhundhKavachApp(trip: trip));
}

class DhundhKavachApp extends StatelessWidget {
  const DhundhKavachApp({super.key, required this.trip});

  final TripController trip;

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Dhundh Kavach',
      theme: ThemeData(colorScheme: ColorScheme.fromSeed(seedColor: const Color(0xFF16202B))),
      home: HomeMapScreen(trip: trip),
    );
  }
}
