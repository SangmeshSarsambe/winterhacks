import { config } from './config.js';
import { getActiveHazards, getApproach, hasReported } from './hazards.js';
import {
  findVehiclesBehind,
  findVehiclesOnPath,
  findVehiclesOnRoute,
  findVehiclesStraightBehind,
} from './matcher.js';
import { getRouteLine } from './trips.js';

const LEVELS = ['headsup', 'reminder', 'urgent']; // least to most serious

const sentRanks = new Map(); // "hazardId vehicleId" -> most serious rank sent

function nameOf({ type, confirmed }) {
  if (type === 'stopped') return 'Vehicle stopped';
  return confirmed ? 'Accident' : 'Possible accident';
}

// A confirmed crash outranks the same level for a possible one, so drivers hear when it is confirmed.
const rankOf = (level, confirmed) => LEVELS.indexOf(level) * 2 + (confirmed ? 1 : 0);

// Vehicles behind the hazard on the same road, or heading for it on their planned route, each
// with its shortest distance. Leaves out vehicles that are part of the incident themselves.
function vehiclesToWarn(hazard, vehicles) {
  const others = vehicles.filter((vehicle) => !hasReported(hazard.hazardId, vehicle.vehicleId));
  const approach = getApproach(hazard.hazardId);
  const nearest = new Map();
  for (const match of [
    ...findVehiclesBehind(hazard, others, config.reminderDistanceM),
    ...findVehiclesOnPath(hazard, others, approach, config.reminderDistanceM),
    ...(approach.length < config.trailMaxPoints
      ? findVehiclesStraightBehind(hazard, others, config.reminderDistanceM)
      : []),
    ...findVehiclesOnRoute(hazard, others, getRouteLine),
  ]) {
    const known = nearest.get(match.vehicle.vehicleId);
    if (!known || match.distanceM < known.distanceM) nearest.set(match.vehicle.vehicleId, match);
  }
  return [...nearest.values()];
}

function levelFor(distanceM) {
  if (distanceM <= config.warnDistanceM) return 'urgent';
  return distanceM <= config.reminderDistanceM ? 'reminder' : 'headsup';
}

function formatDistance(distanceM) {
  if (distanceM >= 1000) return `${(distanceM / 1000).toFixed(1)} km`;
  return `${Math.max(10, Math.round(distanceM / 10) * 10)} m`;
}

function buildAlert(hazard, distanceM, level) {
  const name = nameOf(hazard);
  const warning =
    level === 'headsup'
      ? `${name} reported ${formatDistance(distanceM)} ahead on your route.`
      : `${name} ${formatDistance(distanceM)} ahead.`;
  return {
    hazardId: hazard.hazardId,
    type: hazard.type,
    distanceM,
    message: level === 'urgent' ? `${warning} Slow down.` : warning,
    severity: hazard.severity,
    confirmed: hazard.confirmed,
    level,
  };
}

// Sends each vehicle one alert per hazard per level, one more if the crash is confirmed,
// and never a less serious one later.
export function dispatchAlerts(vehicles, send) {
  for (const hazard of getActiveHazards()) {
    let sentCount = 0;
    for (const { vehicle, distanceM } of vehiclesToWarn(hazard, vehicles)) {
      const key = `${hazard.hazardId} ${vehicle.vehicleId}`;
      const level = levelFor(distanceM);
      const rank = rankOf(level, hazard.confirmed);
      if (rank <= (sentRanks.get(key) ?? -1)) continue;
      sentRanks.set(key, rank);
      send(vehicle.vehicleId, buildAlert(hazard, distanceM, level));
      sentCount += 1;
    }
    if (sentCount > 0) {
      console.log(`[matcher] warned ${sentCount} vehicles for ${hazard.hazardId}`);
    }
  }
}

// Adds the most serious level that applies to each vehicle right now, for the dashboard.
export function withAlertLevels(vehicles) {
  const current = new Map();
  for (const hazard of getActiveHazards()) {
    for (const { vehicle, distanceM } of vehiclesToWarn(hazard, vehicles)) {
      const level = levelFor(distanceM);
      if (LEVELS.indexOf(level) > LEVELS.indexOf(current.get(vehicle.vehicleId))) current.set(vehicle.vehicleId, level);
    }
  }
  return vehicles.map((vehicle) => ({ ...vehicle, alertLevel: current.get(vehicle.vehicleId) ?? null }));
}

export function forgetSentAlerts() {
  sentRanks.clear();
}
