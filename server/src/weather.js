import { along, length } from '@turf/turf';
import { config } from './config.js';
import * as openMeteo from './providers/openMeteo.js';

const providers = { openmeteo: openMeteo };
const provider = providers[config.weatherProvider];
if (!provider) throw new Error(`Unknown WEATHER_PROVIDER "${config.weatherProvider}"`);

const cache = new Map(); // points -> { weather, expires }, oldest first

// The weather at a few points along a route line, start to end. For showing only: it never changes who is warned.
export async function getRouteWeather(routeLine) {
  const totalM = length(routeLine, { units: 'meters' });
  const samples = Array.from({ length: config.weatherSamples }, (_, i) => {
    const alongM = Math.round((totalM * i) / (config.weatherSamples - 1));
    const [lng, lat] = along(routeLine, alongM, { units: 'meters' }).geometry.coordinates;
    return { alongM, lat: Number(lat.toFixed(5)), lng: Number(lng.toFixed(5)) };
  });
  const key = samples.map(({ lat, lng }) => `${lat.toFixed(2)},${lng.toFixed(2)}`).join(';');
  const cached = cache.get(key);
  if (cached && cached.expires > Date.now()) return cached.weather;

  const readings = await provider.getWeather(samples.map(({ lat, lng }) => [lat, lng]));
  const weather = {
    source: config.weatherProvider,
    updatedAt: new Date().toISOString(),
    points: samples.map((sample, i) => ({ ...sample, ...readings[i] })),
  };
  cache.delete(key);
  cache.set(key, { weather, expires: Date.now() + config.weatherCacheMs });
  if (cache.size > config.routeCacheSize) cache.delete(cache.keys().next().value);
  return weather;
}
