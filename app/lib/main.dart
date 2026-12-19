import 'package:flutter/material.dart';

import 'config.dart';
import 'screens/crash_countdown.dart';
import 'screens/home_map.dart';
import 'services/alert_controller.dart';
import 'services/announcer.dart';
import 'services/crash_countdown.dart';
import 'services/emergency_settings.dart';
import 'services/hazard_api.dart';
import 'services/route_api.dart';
import 'services/route_planner.dart';
import 'services/location_service.dart';
import 'services/sensor_service.dart';
import 'services/slow_down_reminder.dart';
import 'services/socket_service.dart';
import 'services/sos_service.dart';
import 'services/trip_background.dart';
import 'services/trip_controller.dart';
import 'services/vehicle_id.dart';
import 'theme.dart';
import 'widgets/alert_overlay.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final socketService = SocketService()..connect(AppConfig.serverUrl);
  final vehicleId = await loadVehicleId();
  final settings = EmergencySettings();
  await settings.load();
  final announcer = Announcer(settings);
  final trip = TripController(
    vehicleId: vehicleId,
    locationService: LocationService(),
    sensorService: SensorService(),
    socketService: socketService,
    crashCountdown: CrashCountdown(announcer: announcer),
    sos: SosService(api: SosApi(AppConfig.serverUrl), settings: settings, vehicleId: vehicleId),
  );
  final alerts = AlertController(
    socketService: socketService,
    announcer: announcer,
    hazardApi: HazardApi(AppConfig.serverUrl),
  );
  SlowDownReminder(trip: trip, alerts: alerts);
  final background = TripBackground(trip: trip, alerts: alerts);
  runApp(
    DhundhKavachApp(
      trip: trip,
      settings: settings,
      background: background,
      planner: RoutePlanner(api: RouteApi(AppConfig.serverUrl)),
      alerts: alerts,
    ),
  );
  // Android can only show the permission prompt once the app is on screen.
  WidgetsBinding.instance.addPostFrameCallback((_) => trip.watchPosition());
  AppLifecycleListener(onResume: trip.retryIfLocationFixed);
}

class DhundhKavachApp extends StatelessWidget {
  const DhundhKavachApp({
    super.key,
    required this.trip,
    required this.planner,
    required this.alerts,
    required this.settings,
    required this.background,
  });

  final TripController trip;
  final EmergencySettings settings;
  final TripBackground background;
  final RoutePlanner planner;
  final AlertController alerts;

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Dhundh Kavach',
      debugShowCheckedModeBanner: false,
      theme: buildTheme(),
      // The phone's larger text setting still works, up to what fits while driving.
      builder: (context, child) => MediaQuery.withClampedTextScaling(
        maxScaleFactor: AppConfig.maxTextScale,
        child: ValueListenableBuilder(
          valueListenable: background.floating,
          builder: (context, floating, _) => Stack(
            children: [
              AlertOverlay(alerts: alerts, trip: trip, hidden: floating, child: child!),
              if (!floating) CrashCountdownSheet(countdown: trip.crashCountdown, sos: trip.sos),
            ],
          ),
        ),
      ),
      home: HomeMapScreen(
        trip: trip,
        planner: planner,
        alerts: alerts,
        settings: settings,
        background: background,
      ),
    );
  }
}
