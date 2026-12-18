import { config } from '../config.js';

// What WMO weather codes mean for a driver: https://open-meteo.com/en/docs (WMO Weather interpretation codes)
function conditionFor(code) {
  if (code <= 1) return 'clear';
  if (code <= 3) return 'cloudy';
  if (code === 45 || code === 48) return 'fog';
  if ((code >= 71 && code <= 77) || code === 85 || code === 86) return 'snow';
  if (code >= 95) return 'storm';
  return 'rain'; // drizzle, rain and showers
}

// Current weather at several [lat, lng] points, in one request to the free Open-Meteo API (no key needed).
export async function getWeather(points) {
  const params = new URLSearchParams({
    latitude: points.map(([lat]) => lat.toFixed(3)).join(','),
    longitude: points.map(([, lng]) => lng.toFixed(3)).join(','),
    current: 'temperature_2m,weather_code,visibility',
  });
  const response = await fetch(`${config.openMeteoUrl}/v1/forecast?${params}`, {
    headers: { 'User-Agent': config.userAgent },
    signal: AbortSignal.timeout(config.weatherTimeoutMs),
  });
  if (!response.ok) throw new Error(`Open-Meteo answered ${response.status}`);
  const body = await response.json();
  // One point gives one object, several give a list.
  return [body].flat().map(({ current }) => ({
    temperatureC: Math.round(current.temperature_2m),
    visibilityM: Math.round(current.visibility),
    condition: conditionFor(current.weather_code),
  }));
}
