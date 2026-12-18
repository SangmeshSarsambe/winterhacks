import { config } from './config.js';
import * as photon from './providers/photon.js';

const providers = { photon };
const provider = providers[config.placesProvider];
if (!provider) throw new Error(`Unknown PLACES_PROVIDER "${config.placesProvider}"`);

const cache = new Map(); // "query|near" -> places, oldest first

// Places matching what the driver typed, nearest first when [lat, lng] is given. Cached, to go easy on the free service.
export async function searchPlaces(query, near) {
  const text = query.trim().toLowerCase();
  const key = `${text}|${near ? near.map((n) => n.toFixed(1)).join(',') : ''}`;
  if (cache.has(key)) return cache.get(key);
  const seen = new Set();
  const places = (await provider.searchPlaces(text, near))
    .filter(({ name, address }) => !seen.has(`${name}|${address}`) && seen.add(`${name}|${address}`))
    .slice(0, config.placeResultLimit);
  cache.set(key, places);
  if (cache.size > config.placeCacheSize) cache.delete(cache.keys().next().value);
  return places;
}
