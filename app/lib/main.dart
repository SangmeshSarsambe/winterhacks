import 'package:flutter/material.dart';

import 'config.dart';
import 'screens/home_map.dart';
import 'services/alert_controller.dart';
import 'services/announcer.dart';
import 'services/location_service.dart';
import 'services/socket_service.dart';
import 'services/trip_controller.dart';
import 'services/vehicle_id.dart';
import 'widgets/alert_overlay.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final socketService = SocketService()..connect(AppConfig.serverUrl);
  final trip = TripController(
    vehicleId: await loadVehicleId(),
    locationService: LocationService(),
    socketService: socketService,
  );
  trip.watchPosition();
  runApp(
    DhundhKavachApp(
      trip: trip,
      alerts: AlertController(socketService: socketService, announcer: Announcer()),
    ),
  );
}

class DhundhKavachApp extends StatelessWidget {
  const DhundhKavachApp({super.key, required this.trip, required this.alerts});

  final TripController trip;
  final AlertController alerts;

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Dhundh Kavach',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(colorScheme: ColorScheme.fromSeed(seedColor: const Color(0xFF16202B))),
      builder: (context, child) => AlertOverlay(alerts: alerts, child: child!),
      home: HomeMapScreen(trip: trip, alerts: alerts),
    );
  }
}
