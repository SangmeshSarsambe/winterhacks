import { randomUUID } from 'node:crypto';
import { bearing, distance } from '@turf/turf';
import { config } from './config.js';
import { angleBetween } from './matcher.js';
import { snapToRoad } from './roads.js';
import { deleteHazard, loadHazards, saveHazard } from './store.js';

// hazardId -> { hazard, reporters, lastEventAt, approach, confirmAt, okBy }
// approach: the path the reporter drove to get there, as [lng, lat] points
// confirmAt: when a crash counts as confirmed if the driver has not said they are OK
// okBy: the driver who said they are OK
const entries = new Map();

// Brings back the hazards saved before a restart.
export async function restoreHazards() {
  for (const entry of await loadHazards()) {
    if (Date.parse(entry.hazard.expiresAt) > Date.now()) entries.set(entry.hazard.hazardId, entry);
  }
  return entries.size;
}

function remove(hazardId) {
  const known = entries.delete(hazardId);
  if (known) deleteHazard(hazardId);
  return known;
}

// Adds a hazard, or merges the event into a recent one at the same spot.
// awaitReply: the driver is being asked "Are you OK?", so silence confirms the crash.
export function addHazard({ type, severity, vehicleId, lat, lng, heading, approach = [], awaitReply = false }) {
  const now = Date.now();
  const event = { type, severity, lat, lng, heading, roadId: snapToRoad({ lat, lng })?.roadId ?? null };
  const expiresAt = new Date(now + config.hazardLifetimeMs[type]).toISOString();
  const confirmAt = awaitReply ? now + config.crashConfirmMs : null;

  const entry = [...entries.values()].find((candidate) => isSameIncident(candidate, event, now));
  if (entry) {
    const merged = merge(entry.hazard, { ...event, reportedBy: vehicleId, expiresAt });
    if (entry.approach.length === 0 || merged.lat !== entry.hazard.lat || merged.lng !== entry.hazard.lng) {
      entry.approach = approach;
    }
    entry.reporters.add(vehicleId);
    entry.lastEventAt = now;
    entry.okBy = null;
    // A second vehicle at the same spot means the crash is real.
    merged.confirmed = merged.type === 'crash' && (merged.confirmed || entry.reporters.size > 1);
    entry.confirmAt = merged.confirmed ? null : (entry.confirmAt ?? confirmAt);
    entry.hazard = merged;
    saveHazard(entry);
    return entry.hazard;
  }

  const hazard = {
    hazardId: `h_${randomUUID().slice(0, 8)}`,
    ...event,
    confirmed: false,
    reportedBy: vehicleId,
    createdAt: new Date(now).toISOString(),
    expiresAt,
    status: 'active',
  };
  const created = { hazard, reporters: new Set([vehicleId]), lastEventAt: now, approach, confirmAt, okBy: null };
  entries.set(hazard.hazardId, created);
  saveHazard(created);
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

// Confirms crashes whose driver did not say they are OK in time, and returns them.
export function confirmUnansweredCrashes() {
  const due = [...entries.values()].filter(({ confirmAt }) => confirmAt !== null && confirmAt <= Date.now());
  return due.map((entry) => {
    entry.confirmAt = null;
    entry.hazard = { ...entry.hazard, confirmed: true };
    saveHazard(entry);
    return entry.hazard;
  });
}

// The driver is OK, but the car may still block the road: the crash becomes a stopped vehicle.
// Leaves crashes that other vehicles also reported. Returns the changed hazards.
export function markDriverOk(vehicleId) {
  const own = [...entries.values()].filter(
    ({ hazard, reporters }) => hazard.type === 'crash' && reporters.size === 1 && reporters.has(vehicleId),
  );
  return own.map((entry) => {
    entry.confirmAt = null;
    entry.okBy = vehicleId;
    const expiresAt = new Date(Date.now() + config.hazardLifetimeMs.stopped).toISOString();
    entry.hazard = { ...entry.hazard, type: 'stopped', severity: 'medium', confirmed: false, expiresAt };
    saveHazard(entry);
    return entry.hazard;
  });
}

// Removes hazards whose driver said they are OK and has driven away. Returns their IDs.
export function removeHazardsLeftBy({ vehicleId, lat, lng }) {
  const left = [...entries.values()].filter(
    ({ hazard, okBy }) =>
      okBy === vehicleId &&
      distance([hazard.lng, hazard.lat], [lng, lat], { units: 'meters' }) > config.mergeDistanceM,
  );
  return left.map(({ hazard: { hazardId } }) => {
    remove(hazardId);
    return hazardId;
  });
}

export function getActiveHazards() {
  return [...entries.values()].map((entry) => entry.hazard);
}

export function getApproach(hazardId) {
  return entries.get(hazardId)?.approach ?? [];
}

export function hasReported(hazardId, vehicleId) {
  return entries.get(hazardId)?.reporters.has(vehicleId) ?? false;
}

// Returns false if there is no such hazard.
export function removeHazard(hazardId) {
  return remove(hazardId);
}

export function removeExpiredHazards() {
  const now = Date.now();
  const expired = getActiveHazards().filter((hazard) => Date.parse(hazard.expiresAt) <= now);
  return expired.map(({ hazardId }) => {
    remove(hazardId);
    return hazardId;
  });
}

export function removeAllHazards() {
  const hazardIds = [...entries.keys()];
  hazardIds.forEach(remove);
  return hazardIds;
}
