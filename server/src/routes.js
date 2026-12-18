import { config } from './config.js';
import * as osrm from './providers/osrm.js';

const providers = { osrm };
const provider = providers[config.routingProvider];
if (!provider) throw new Error(`Unknown ROUTING_PROVIDER "${config.routingProvider}"`);

const cache = new Map(); // "lat,lng;lat,lng" -> route, oldest first

// A route between two [lat, lng] points. Results are cached, to go easy on the free routing server.
export async function getRoute(from, to) {
  const key = [from, to].map((point) => point.map((n) => n.toFixed(4)).join(',')).join(';');
  if (cache.has(key)) return cache.get(key);
  const route = await provider.getRoute(from, to);
  cache.set(key, route);
  if (cache.size > config.routeCacheSize) cache.delete(cache.keys().next().value);
  return route;
}
