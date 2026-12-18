import { config } from './config.js';
import { snapToRoad } from './roads.js';
import { getActiveTripId } from './trips.js';

const vehicles = new Map();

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
  return vehicle;
}

export function removeVehicle(vehicleId) {
  vehicles.delete(vehicleId);
}

// Forgets vehicles that have gone quiet, then returns the rest.
export function getActiveVehicles() {
  const oldest = Date.now() - config.vehicleTimeoutMs;
  for (const [vehicleId, vehicle] of vehicles) {
    if (Date.parse(vehicle.updatedAt) < oldest) vehicles.delete(vehicleId);
  }
  return [...vehicles.values()];
}
