import 'package:flutter/material.dart';

import 'config.dart';
import 'screens/crash_countdown.dart';
import 'screens/home_map.dart';
import 'services/alert_controller.dart';
import 'services/announcer.dart';
import 'services/crash_countdown.dart';
import 'services/hazard_api.dart';
import 'services/route_api.dart';
import 'services/route_planner.dart';
import 'services/location_service.dart';
import 'services/sensor_service.dart';
import 'services/socket_service.dart';
import 'services/trip_controller.dart';
import 'services/vehicle_id.dart';
import 'theme.dart';
import 'widgets/alert_overlay.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final socketService = SocketService()..connect(AppConfig.serverUrl);
  final announcer = Announcer();
  final trip = TripController(
    vehicleId: await loadVehicleId(),
    locationService: LocationService(),
    sensorService: SensorService(),
    socketService: socketService,
    crashCountdown: CrashCountdown(announcer: announcer),
  );
  runApp(
    DhundhKavachApp(
      trip: trip,
      planner: RoutePlanner(api: RouteApi(AppConfig.serverUrl)),
      alerts: AlertController(
        socketService: socketService,
        announcer: announcer,
        hazardApi: HazardApi(AppConfig.serverUrl),
      ),
    ),
  );
  // Android can only show the permission prompt once the app is on screen.
  WidgetsBinding.instance.addPostFrameCallback((_) => trip.watchPosition());
  AppLifecycleListener(onResume: trip.retryIfLocationFixed);
}

class DhundhKavachApp extends StatelessWidget {
  const DhundhKavachApp({super.key, required this.trip, required this.planner, required this.alerts});

  final TripController trip;
  final RoutePlanner planner;
  final AlertController alerts;

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Dhundh Kavach',
      debugShowCheckedModeBanner: false,
      theme: buildTheme(),
      builder: (context, child) => Stack(
        children: [
          AlertOverlay(alerts: alerts, child: child!),
          CrashCountdownScreen(countdown: trip.crashCountdown),
        ],
      ),
      home: HomeMapScreen(trip: trip, planner: planner, alerts: alerts),
    );
  }
}
