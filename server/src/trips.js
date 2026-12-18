import { randomUUID } from 'node:crypto';

const trips = new Map(); // tripId -> Trip
const activeTripIds = new Map(); // vehicleId -> tripId

export function saveTrip({ vehicleId, from, to, routeLine }) {
  const trip = {
    tripId: `t_${randomUUID().slice(0, 8)}`,
    vehicleId,
    from,
    to,
    routeLine,
    startedAt: new Date().toISOString(),
    endedAt: null,
  };
  trips.set(trip.tripId, trip);
  return trip;
}

// Links a vehicle to its planned route. Returns false for an unknown trip or someone else's.
export function startTrip(vehicleId, tripId) {
  const trip = trips.get(tripId);
  if (trip?.vehicleId !== vehicleId) return false;
  activeTripIds.set(vehicleId, tripId);
  return true;
}

export function endTrip(vehicleId) {
  const trip = trips.get(activeTripIds.get(vehicleId));
  if (trip) trip.endedAt = new Date().toISOString();
  activeTripIds.delete(vehicleId);
}

export function getActiveTripId(vehicleId) {
  return activeTripIds.get(vehicleId) ?? null;
}

export function getRouteLine(tripId) {
  return trips.get(tripId)?.routeLine ?? null;
}
