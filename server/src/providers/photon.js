import { config } from '../config.js';

// Place search from Photon (OpenStreetMap data), which allows search as you type. Free, with fair use.
export async function searchPlaces(query, near) {
  const params = new URLSearchParams({ q: query, limit: String(config.placeResultLimit * 2) });
  if (near) {
    params.set('lat', near[0].toFixed(3));
    params.set('lon', near[1].toFixed(3));
  }
  const response = await fetch(`${config.photonUrl}/api/?${params}`, {
    headers: { 'User-Agent': config.userAgent },
    signal: AbortSignal.timeout(config.placesTimeoutMs),
  });
  if (!response.ok) throw new Error(`Photon answered ${response.status}`);
  const body = await response.json();
  return body.features.map(({ geometry, properties: p }) => {
    const parts = [p.housenumber && p.street ? `${p.housenumber} ${p.street}` : p.street, p.district, p.city, p.state];
    const name = p.name ?? parts.find(Boolean) ?? 'Unnamed place';
    return {
      name,
      address: [...new Set(parts.filter((part) => part && part !== name))].join(', '),
      lat: geometry.coordinates[1],
      lng: geometry.coordinates[0],
    };
  });
}
