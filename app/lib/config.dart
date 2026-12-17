/// App settings. Tunable values live here, not in widgets.
class AppConfig {
  /// Set with --dart-define=SERVER_URL=...
  static const serverUrl = String.fromEnvironment('SERVER_URL', defaultValue: 'http://localhost:3000');

  static const locationSendInterval = Duration(seconds: 1);
  static const minHeadingSpeedKmh = 5.0;

  static const tileUrl = 'https://tile.openstreetmap.org/{z}/{x}/{y}.png';

  /// Identifies the app to the OpenStreetMap tile servers.
  static const userAgent = 'com.dhundhkavach.dhundh_kavach';

  static const mapZoom = 15.0;
}
