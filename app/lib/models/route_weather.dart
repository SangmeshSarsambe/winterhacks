import 'package:latlong2/latlong.dart';

enum WeatherCondition { clear, cloudy, fog, rain, snow, storm }

/// The weather at one point along a route.
class WeatherPoint {
  const WeatherPoint({
    required this.alongM,
    required this.position,
    required this.temperatureC,
    required this.visibilityM,
    required this.condition,
  });

  factory WeatherPoint.fromJson(Map<String, dynamic> json) => WeatherPoint(
    alongM: (json['alongM'] as num).toInt(),
    position: LatLng((json['lat'] as num).toDouble(), (json['lng'] as num).toDouble()),
    temperatureC: (json['temperatureC'] as num).toInt(),
    visibilityM: (json['visibilityM'] as num).toInt(),
    condition: WeatherCondition.values.asNameMap()[json['condition']] ?? WeatherCondition.cloudy,
  );

  final int alongM;
  final LatLng position;
  final int temperatureC;
  final int visibilityM;
  final WeatherCondition condition;
}

/// The worst weather on a route, in one line.
typedef WeatherSummary = ({WeatherCondition condition, String text, bool warning});

/// The weather along a planned route (`weather` in `GET /api/routes`). For showing only:
/// it never changes who is warned.
class RouteWeather {
  const RouteWeather(this.points);

  factory RouteWeather.fromJson(Map<String, dynamic> json) => RouteWeather([
    for (final point in json['points'] as List) WeatherPoint.fromJson(point as Map<String, dynamic>),
  ]);

  /// Below this, fog or smog makes the road hard to see.
  static const lowVisibilityM = 1000;

  final List<WeatherPoint> points;

  WeatherSummary? summarize() {
    if (points.isEmpty) return null;
    final murky = [
      for (final point in points)
        if (point.condition == WeatherCondition.fog || point.visibilityM < lowVisibilityM) point,
    ]..sort((a, b) => a.visibilityM.compareTo(b.visibilityM));
    if (murky.firstOrNull case final worst?) {
      final what = worst.condition == WeatherCondition.fog ? 'Fog' : 'Low visibility';
      return (
        condition: WeatherCondition.fog,
        text: '$what ${_where(worst)}, visibility ${_distance(worst.visibilityM)}',
        warning: true,
      );
    }
    for (final (condition, name) in [
      (WeatherCondition.storm, 'Thunderstorm'),
      (WeatherCondition.snow, 'Snow'),
      (WeatherCondition.rain, 'Rain'),
    ]) {
      if (points.where((point) => point.condition == condition).firstOrNull case final point?) {
        return (condition: condition, text: '$name ${_where(point)}', warning: true);
      }
    }
    final cloudy = points.any((point) => point.condition == WeatherCondition.cloudy);
    return (
      condition: cloudy ? WeatherCondition.cloudy : WeatherCondition.clear,
      text: '${cloudy ? 'Cloudy' : 'Clear'} along the route, ${points.first.temperatureC}°C',
      warning: false,
    );
  }

  static String _where(WeatherPoint point) =>
      point.alongM < 500 ? 'at the start' : '${_distance(point.alongM)} into the route';

  static String _distance(int metres) => metres < 1000
      ? '${(metres / 10).round() * 10} m'
      : '${(metres / 1000).toStringAsFixed(metres < 10000 ? 1 : 0)} km';
}
