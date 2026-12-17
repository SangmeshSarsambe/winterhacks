import { randomUUID } from 'node:crypto';
import { bearing, distance } from '@turf/turf';
import { config } from './config.js';
import { angleBetween } from './matcher.js';
import { snapToRoad } from './roads.js';

const entries = new Map(); // hazardId -> { hazard, reporters, lastEventAt }

// Adds a hazard, or merges the event into a recent one at the same spot.
export function addHazard({ type, severity, vehicleId, lat, lng, heading }) {
  const now = Date.now();
  const event = { type, severity, lat, lng, heading, roadId: snapToRoad({ lat, lng })?.roadId ?? null };
  const expiresAt = new Date(now + config.hazardLifetimeMs[type]).toISOString();

  const entry = [...entries.values()].find((candidate) => isSameIncident(candidate, event, now));
  if (entry) {
    entry.hazard = merge(entry.hazard, { ...event, reportedBy: vehicleId, expiresAt });
    entry.reporters.add(vehicleId);
    entry.lastEventAt = now;
    return entry.hazard;
  }

  const hazard = {
    hazardId: `h_${randomUUID().slice(0, 8)}`,
    ...event,
    reportedBy: vehicleId,
    createdAt: new Date(now).toISOString(),
    expiresAt,
    status: 'active',
  };
  entries.set(hazard.hazardId, { hazard, reporters: new Set([vehicleId]), lastEventAt: now });
  return hazard;
}

function isSameIncident({ hazard, lastEventAt }, event, now) {
  return (
    now - lastEventAt <= config.mergeWindowMs &&
    hazard.roadId === event.roadId &&
    angleBetween(hazard.heading, event.heading) < config.maxHeadingDifferenceDeg &&
    distance([hazard.lng, hazard.lat], [event.lng, event.lat], { units: 'meters' }) <= config.mergeDistanceM
  );
}

function merge(hazard, event) {
  const merged = { ...hazard, reportedBy: event.reportedBy };
  // A crash stays a crash when someone brakes hard behind it.
  if (event.type === 'crash') Object.assign(merged, { type: event.type, severity: event.severity });
  if (event.expiresAt > hazard.expiresAt) merged.expiresAt = event.expiresAt;
  // Keep the rearmost position, because that is what approaching drivers reach first.
  const bearingToEvent = bearing([hazard.lng, hazard.lat], [event.lng, event.lat]);
  if (angleBetween(bearingToEvent, hazard.heading) > 90) {
    Object.assign(merged, { lat: event.lat, lng: event.lng, heading: event.heading });
  }
  return merged;
}

export function getActiveHazards() {
  return [...entries.values()].map((entry) => entry.hazard);
}

export function hasReported(hazardId, vehicleId) {
  return entries.get(hazardId)?.reporters.has(vehicleId) ?? false;
}

// Returns false if there is no such hazard.
export function removeHazard(hazardId) {
  return entries.delete(hazardId);
}

export function removeExpiredHazards() {
  const now = Date.now();
  const expired = getActiveHazards().filter((hazard) => Date.parse(hazard.expiresAt) <= now);
  return expired.map(({ hazardId }) => {
    entries.delete(hazardId);
    return hazardId;
  });
}

export function removeAllHazards() {
  const hazardIds = [...entries.keys()];
  entries.clear();
  return hazardIds;
}
