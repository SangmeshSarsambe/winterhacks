import { dispatchAlerts } from './alerts.js';
import { addHazard } from './hazards.js';
import { getActiveVehicles, getTrail } from './tracker.js';

const SEVERITY = { stopped: 'medium', crash: 'high' };
const TYPE_FOR_EVENT = { 'event:hardBrake': 'stopped', 'event:crash': 'crash' };

// Turns a hard brake or crash into a hazard and warns everyone behind it.
export function handleDangerEvent(event, report, context) {
  const type = TYPE_FOR_EVENT[event];
  // After a crash the app asks the driver "Are you OK?".
  return warnAbout(event, type, { ...report, awaitReply: type === 'crash' }, context);
}

// A driver pressed the report button as they passed.
export function handleDriverReport({ type, ...report }, context) {
  return warnAbout('report', type, report, context);
}

function warnAbout(source, type, report, { io, sendAlert }) {
  const approach = getTrail(report.vehicleId);
  const hazard = addHazard({ type, severity: SEVERITY[type], approach, ...report });
  console.log(`[events] ${source} from ${report.vehicleId} is ${hazard.type} hazard ${hazard.hazardId}`);
  dispatchAlerts(getActiveVehicles(), sendAlert);
  io.emit('hazard:new', hazard);
  return hazard;
}
