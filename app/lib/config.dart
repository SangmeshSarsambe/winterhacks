/// App settings. Tunable values live here, not in widgets.
class AppConfig {
  /// Set with --dart-define=SERVER_URL=...
  static const serverUrl = String.fromEnvironment('SERVER_URL', defaultValue: 'http://localhost:3000');

  static const locationSendInterval = Duration(seconds: 1);
  static const minHeadingSpeedKmh = 5.0;
  static const demoSpeedKmh = 80.0;

  static const alertDuration = Duration(seconds: 10);
  static const alertVibrationPattern = [0, 600, 200, 600, 200, 600]; // wait, buzz, ... in ms
  static const voiceLanguage = 'en-IN';
  static const bannerSlideDuration = Duration(milliseconds: 350);

  // The voice starts when the sound ends.
  static const reminderSoundLength = Duration(milliseconds: 600);
  static const urgentSoundLength = Duration(milliseconds: 1200);

  static const tileUrl = 'https://tile.openstreetmap.org/{z}/{x}/{y}.png';

  /// Identifies the app to the OpenStreetMap tile servers.
  static const userAgent = 'com.dhundhkavach.dhundh_kavach';

  static const mapZoom = 15.0;

  /// How quickly the map catches up with the car each frame, from 0 to 1.
  static const cameraEasing = 0.08;

  /// Longer moves, such as a restarted demo drive, jump instead of sliding.
  static const maxSlideM = 500.0;
}
