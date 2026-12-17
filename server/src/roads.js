import { readFileSync } from 'node:fs';
import { nearestPointOnLine } from '@turf/turf';
import { config } from './config.js';

const demoRoad = JSON.parse(readFileSync(new URL('../../shared/roads/demo-road.geojson', import.meta.url), 'utf8'));

// Returns the road a point is on and how far along it, or null when it is not on a known road.
export function snapToRoad({ lat, lng }) {
  const { lineDistance, pointDistance } = nearestPointOnLine(demoRoad, [lng, lat], { units: 'meters' }).properties;
  if (pointDistance > config.maxSnapDistanceM) return null;
  return { roadId: demoRoad.properties.roadId, alongM: lineDistance };
}
