import 'package:latlong2/latlong.dart';

/// App settings. Tunable values live here, not in widgets.
class AppConfig {
  /// Set with --dart-define=SERVER_URL=...
  static const serverUrl = String.fromEnvironment('SERVER_URL', defaultValue: 'http://localhost:3000');

  static const locationSendInterval = Duration(seconds: 1);
  static const minHeadingSpeedKmh = 5.0;
  static const demoSpeedKmh = 80.0;

  /// Demo drive starts between simulated cars 9 and 10, so there is traffic ahead and behind.
  static const demoStartM = 975.0;
  static const demoBrakingKmhPerSecond = 40.0;
  static const demoAccelerationKmhPerSecond = 10.0;

  // Hard brake: speed drops by more than this within the window.
  static const hardBrakeDropKmh = 25.0;
  static const hardBrakeWindow = Duration(milliseconds: 2200); // 2 s, plus some GPS timing slack
  static const hardBrakeCooldown = Duration(seconds: 10);
  static const minDetectionSpeedKmh = 25.0;
  static const speedReadingsToAverage = 2;

  // Crash: a strong impact and a collapse from high speed, close together.
  static const crashImpactG = 3.9; // just under 4, where some phone sensors max out
  static const crashMinSpeedKmh = 60.0;
  static const crashStoppedKmh = 5.0;
  static const crashWindow = Duration(seconds: 6);

  // Confidence: up to 100 points for a strong impact, a sudden stop and a phone that did not just fall.
  static const crashMinConfidence = 50;
  static const crashWeakImpactPoints = 10;
  static const crashStrongImpactPoints = 30;
  static const crashStrongImpactG = 6.0;
  static const crashSuddenStopPoints = 40;
  static const crashSuddenStop = Duration(milliseconds: 1500); // full points up to here
  static const crashSlowStop = Duration(seconds: 5); // no points from here
  static const crashNoFallPoints = 30;

  /// A falling phone is weightless until it lands.
  static const freeFallG = 0.4;
  static const freeFallMinTime = Duration(milliseconds: 100);
  static const freeFallBeforeImpact = Duration(milliseconds: 500);

  static const maxEmergencyContacts = 5;

  static const crashCountdownSeconds = 10;
  static const demoCrashG = 6.0;

  /// In demo drive, this many separate jolts within the window crash the pretend car.
  static const demoShakeJolts = 3;
  static const demoShakeWindow = Duration(seconds: 2);

  // A trip shows a warned hazard while it is this close and roughly ahead.
  static const dangerShownWithinM = 2500.0;
  static const aheadAngleDeg = 90.0;

  /// A hazard this close to a planned route is on it, unless it is on the opposite side of the road.
  static const onRouteM = 50.0;
  static const oppositeWayDeg = 90.0;

  static const noticeDuration = Duration(seconds: 8);

  static const alertDuration = Duration(seconds: 10);
  static const alertVibrationPattern = [0, 600, 200, 600, 200, 600]; // wait, buzz, ... in ms

  /// Alerts cover at most this much of the screen, so the map stays visible.
  static const popupMaxHeight = 0.5;

  /// The circle drawn around a hazard. The same distance as the server's urgent alert.
  static const dangerZoneM = 1500.0;

  // Inside that distance, repeat the alarm for a driver who is still fast.
  static const slowEnoughKmh = 50.0;
  static const repeatAlarmAfter = Duration(seconds: 15);

  static const emergencyNumber = '112';
  static const maxTextScale = 1.25;

  /// For a hazard whose place has not arrived yet. Never drawn on the map.
  static const unknownPosition = LatLng(0, 0);

  // Place search
  static const placeSearchMinLength = 3;
  static const placeSearchDelay = Duration(milliseconds: 350); // wait for a pause in typing
  static const popupSlideDuration = Duration(milliseconds: 350);

  // The voice starts when the sound ends.
  static const reminderSoundLength = Duration(milliseconds: 600);
  static const urgentSoundLength = Duration(milliseconds: 1200);

  static const tileUrl = 'https://tile.openstreetmap.org/{z}/{x}/{y}.png';

  /// Identifies the app to the OpenStreetMap tile servers.
  static const userAgent = 'com.dhundhkavach.dhundh_kavach';

  static const mapZoom = 15.0;

  // During a trip the map turns so the road ahead points up, with the car in the centre.
  static const drivingZoom = 16.0;

  /// Follow the car again this long after the driver last moved the map.
  static const recentreAfter = Duration(seconds: 10);

  /// Space left above a hazard when the map zooms out to show it, clear of the status bar.
  static const hazardTopMarginPx = 80.0;
  static const minRoomAheadPx = 60.0;

  /// For the small floating window over other apps.
  static const floatingZoom = 14.5;

  /// How far two fingers must turn before the map turns, so zooming does not tilt it by accident.
  static const rotationThresholdDeg = 12.0;

  /// How quickly the map catches up with the car each frame, from 0 to 1.
  static const cameraEasing = 0.08;

  /// Longer moves, such as a restarted demo drive, jump instead of sliding.
  static const maxSlideM = 500.0;
}
