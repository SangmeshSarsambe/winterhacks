import 'package:dhundh_kavach/models/planned_route.dart';
import 'package:dhundh_kavach/models/route_weather.dart';
import 'package:flutter_test/flutter_test.dart';

Map<String, Object> point(int alongM, String condition, {int visibilityM = 9000, int temperatureC = 17}) => {
  'alongM': alongM,
  'lat': 28.2,
  'lng': 77.56,
  'temperatureC': temperatureC,
  'visibilityM': visibilityM,
  'condition': condition,
};

String? summary(List<Map<String, Object>> points) =>
    RouteWeather.fromJson({'points': points}).summarize()?.text;

void main() {
  test('reads the weather sent with a route, and copes without it', () {
    final json = {
      'routeLine': {
        'type': 'LineString',
        'coordinates': [
          [77.56, 28.2],
          [77.56, 28.3],
        ],
      },
      'distanceM': 11000,
      'durationS': 600,
    };
    expect(PlannedRoute.fromJson({...json, 'weather': null}).weather, isNull);
    final weather = PlannedRoute.fromJson({
      ...json,
      'weather': {
        'source': 'openmeteo',
        'points': [point(0, 'fog', visibilityM: 180)],
      },
    }).weather!;
    expect(weather.points.single.condition, WeatherCondition.fog);
    expect(weather.points.single.visibilityM, 180);
  });

  test('names the thickest fog or smog first, and where it is', () {
    expect(
      summary([
        point(0, 'clear'),
        point(5200, 'fog', visibilityM: 400),
        point(10400, 'fog', visibilityM: 154),
      ]),
      'Fog 10 km into the route, visibility 150 m',
    );
    expect(
      summary([point(0, 'cloudy', visibilityM: 700), point(6000, 'rain')]),
      'Low visibility at the start, visibility 700 m',
    );
  });

  test('then storms, snow or rain, else says it is clear', () {
    expect(summary([point(0, 'rain'), point(2500, 'storm')]), 'Thunderstorm 2.5 km into the route');
    expect(summary([point(0, 'clear'), point(3000, 'rain')]), 'Rain 3.0 km into the route');
    expect(
      summary([point(0, 'clear', temperatureC: 9), point(3000, 'cloudy')]),
      'Cloudy along the route, 9°C',
    );
    expect(summary([point(0, 'clear', temperatureC: 9)]), 'Clear along the route, 9°C');
    expect(summary([]), isNull);
  });
}
