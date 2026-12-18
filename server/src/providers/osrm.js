import { config } from '../config.js';

// Routes from an OSRM server, by default the free public demo (light use only).
export async function getRoute(from, to) {
  const points = [from, to].map(([lat, lng]) => `${lng},${lat}`).join(';');
  const url = `${config.osrmUrl}/route/v1/driving/${points}?overview=full&geometries=geojson`;
  const response = await fetch(url, {
    headers: { 'User-Agent': config.userAgent },
    signal: AbortSignal.timeout(config.routingTimeoutMs),
  });
  const body = await response.json().catch(() => ({}));
  const route = body.routes?.[0];
  if (!response.ok || body.code !== 'Ok' || !route) {
    throw new Error(`OSRM answered ${response.status} ${body.code ?? ''}`.trim());
  }
  return { routeLine: route.geometry, distanceM: Math.round(route.distance), durationS: Math.round(route.duration) };
}
