import { randomUUID } from 'node:crypto';
import { config } from './config.js';
import { snapToRoad } from './roads.js';

const hazards = new Map();

export function addHazard({ type, severity, vehicleId, lat, lng, heading }) {
  const now = Date.now();
  const hazard = {
    hazardId: `h_${randomUUID().slice(0, 8)}`,
    type,
    lat,
    lng,
    heading,
    roadId: snapToRoad({ lat, lng })?.roadId ?? null,
    severity,
    reportedBy: vehicleId,
    createdAt: new Date(now).toISOString(),
    expiresAt: new Date(now + config.hazardLifetimeMs[type]).toISOString(),
    status: 'active',
  };
  hazards.set(hazard.hazardId, hazard);
  return hazard;
}

export function getActiveHazards() {
  return [...hazards.values()];
}

export function removeAllHazards() {
  const hazardIds = [...hazards.keys()];
  hazards.clear();
  return hazardIds;
}
