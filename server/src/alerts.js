import { config } from './config.js';
import { getActiveHazards, hasReported } from './hazards.js';
import { findVehiclesBehind, findVehiclesOnRoute } from './matcher.js';
import { getRouteLine } from './trips.js';
import { getVisibility } from './visibility.js';

const LEVELS = ['headsup', 'reminder', 'urgent']; // least to most serious
const HAZARD_NAMES = { crash: 'Accident', stopped: 'Vehicle stopped' };

const sentLevels = new Map(); // "hazardId vehicleId" -> most serious level sent

// Vehicles behind the hazard on the same road, or heading for it on their planned route,
// each with its shortest distance. Leaves out vehicles that are part of the incident themselves.
function vehiclesToWarn(hazard, vehicles) {
  const others = vehicles.filter((vehicle) => !hasReported(hazard.hazardId, vehicle.vehicleId));
  const nearest = new Map();
  for (const match of [
    ...findVehiclesBehind(hazard, others, config.reminderDistanceM),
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
  const advice = getVisibility() === 'very_dense' ? 'Slow to 30 km/h.' : 'Slow down.';
  const name = HAZARD_NAMES[hazard.type];
  const warning =
    level === 'headsup'
      ? `${name} reported ${formatDistance(distanceM)} ahead on your route.`
      : `${name} ${formatDistance(distanceM)} ahead.`;
  return {
    hazardId: hazard.hazardId,
    type: hazard.type,
    distanceM,
    message: level === 'urgent' ? `${warning} ${advice}` : warning,
    severity: hazard.severity,
    level,
  };
}

// Sends each vehicle one alert per hazard per level, and never a less serious one later.
export function dispatchAlerts(vehicles, send) {
  for (const hazard of getActiveHazards()) {
    let sentCount = 0;
    for (const { vehicle, distanceM } of vehiclesToWarn(hazard, vehicles)) {
      const key = `${hazard.hazardId} ${vehicle.vehicleId}`;
      const level = levelFor(distanceM);
      if (LEVELS.indexOf(level) <= LEVELS.indexOf(sentLevels.get(key))) continue;
      sentLevels.set(key, level);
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
  sentLevels.clear();
}
