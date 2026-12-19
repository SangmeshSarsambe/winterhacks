import { distance } from '@turf/turf';
import { config } from './config.js';
import { snapToRoad } from './roads.js';
import { getActiveTripId } from './trips.js';

const vehicles = new Map();
const trails = new Map(); // vehicleId -> recent [lng, lat] points, oldest first

function addToTrail(vehicleId, point) {
  const trail = trails.get(vehicleId);
  const movedM = trail ? distance(trail.at(-1), point, { units: 'meters' }) : Infinity;
  if (movedM > config.trailMaxJumpM) {
    trails.set(vehicleId, [point]);
  } else if (movedM >= config.trailSpacingM) {
    trail.push(point);
    if (trail.length > config.trailMaxPoints) trail.shift();
  }
}

// The path the vehicle drove to where it is, which is the road behind it.
export function getTrail(vehicleId) {
  return [...(trails.get(vehicleId) ?? [])];
}

export function updateVehicle({ vehicleId, lat, lng, speedKmh, heading }) {
  const vehicle = {
    vehicleId,
    lat,
    lng,
    speedKmh,
    heading,
    roadId: snapToRoad({ lat, lng })?.roadId ?? null,
    routeId: getActiveTripId(vehicleId),
    updatedAt: new Date().toISOString(),
  };
  vehicles.set(vehicleId, vehicle);
  addToTrail(vehicleId, [lng, lat]);
  return vehicle;
}

export function removeVehicle(vehicleId) {
  vehicles.delete(vehicleId);
  trails.delete(vehicleId);
}

// Forgets vehicles that have gone quiet, then returns the rest.
export function getActiveVehicles() {
  const oldest = Date.now() - config.vehicleTimeoutMs;
  for (const [vehicleId, vehicle] of vehicles) {
    if (Date.parse(vehicle.updatedAt) < oldest) removeVehicle(vehicleId);
  }
  return [...vehicles.values()];
}
