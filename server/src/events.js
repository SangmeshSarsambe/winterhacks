import { dispatchAlerts } from './alerts.js';
import { addHazard } from './hazards.js';
import { getActiveVehicles } from './tracker.js';

const HAZARD_FOR_EVENT = {
  'event:hardBrake': { type: 'stopped', severity: 'medium' },
  'event:crash': { type: 'crash', severity: 'high' },
};

// Turns a hard brake or crash into a hazard and warns everyone behind it.
export function handleDangerEvent(event, report, { io, sendAlert }) {
  const hazard = addHazard({ ...HAZARD_FOR_EVENT[event], ...report });
  console.log(`[events] ${event} from ${report.vehicleId} is ${hazard.type} hazard ${hazard.hazardId}`);
  dispatchAlerts(getActiveVehicles(), sendAlert);
  io.emit('hazard:new', hazard);
}
