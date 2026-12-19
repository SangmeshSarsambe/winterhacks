import { z } from 'zod';
import { dispatchAlerts, forgetSentAlerts, withAlertLevels } from './alerts.js';
import { config } from './config.js';
import { handleDangerEvent } from './events.js';
import {
  confirmUnansweredCrashes,
  markDriverOk,
  removeAllHazards,
  removeExpiredHazards,
  removeHazardsLeftBy,
} from './hazards.js';
import { getActiveVehicles, removeVehicle, updateVehicle } from './tracker.js';
import { endTrip, startTrip } from './trips.js';

const DASHBOARDS = 'dashboards';

const vehicleId = z.string().min(1);
const tripStart = z.object({ vehicleId, routeId: z.string().min(1).nullish() });
const tripEnd = z.object({ vehicleId });
const driverOk = z.object({ vehicleId });

const speed = z.number().min(0);
const vehicleReport = z.object({
  vehicleId,
  lat: z.number().min(-90).max(90),
  lng: z.number().min(-180).max(180),
  heading: z.number().min(0).lt(360),
  timestamp: z.iso.datetime(),
});
const locationUpdate = vehicleReport.extend({ speedKmh: speed });
const hardBrake = vehicleReport.extend({ speedBefore: speed, speedAfter: speed });
const crash = vehicleReport.extend({ peakG: z.number().min(0), speedBefore: speed });

const carNumber = z.number().int().min(1);
const simCommand = z.discriminatedUnion('action', [
  z.object({ action: z.literal('crash'), carNumber }),
  z.object({ action: z.literal('hardBrake'), carNumber }),
  z.object({ action: z.literal('start') }),
  z.object({ action: z.literal('reset') }),
]);

const vehicleRoom = (vehicleId) => `vehicle:${vehicleId}`;

// Runs the handler only when the payload matches the schema (see shared/events.md).
function onValid(socket, event, schema, handler) {
  socket.on(event, (payload) => {
    const result = schema.safeParse(payload);
    if (!result.success) {
      const reasons = result.error.issues.map((i) => `${i.path.join('.') || 'payload'}: ${i.message}`);
      console.warn(`[gateway] dropped invalid ${event} from ${socket.id}: ${reasons.join('; ')}`);
      return;
    }
    handler(result.data);
  });
}

// Returns what the REST API needs to send alerts too.
export function registerGateway(io) {
  const sendAlert = (vehicleId, alert) => io.to(vehicleRoom(vehicleId)).emit('alert:ahead', alert);

  io.on('connection', (socket) => {
    console.log(`[gateway] connected ${socket.id}`);
    socket.on('disconnect', () => console.log(`[gateway] disconnected ${socket.id}`));

    socket.on('dashboard:join', () => {
      socket.join(DASHBOARDS);
      console.log(`[gateway] dashboard joined ${socket.id}`);
    });

    onValid(socket, 'trip:start', tripStart, (trip) => {
      const route = trip.routeId ?? null;
      const linked = route !== null && startTrip(trip.vehicleId, route);
      if (route !== null && !linked) console.warn(`[gateway] ${trip.vehicleId} started unknown trip ${route}`);
      console.log(`[gateway] trip started by ${trip.vehicleId}${linked ? ` on route ${route}` : ''}`);
    });
    onValid(socket, 'trip:end', tripEnd, (trip) => {
      endTrip(trip.vehicleId);
      removeVehicle(trip.vehicleId);
      console.log(`[gateway] trip ended by ${trip.vehicleId}`);
    });

    onValid(socket, 'location:update', locationUpdate, (update) => {
      socket.join(vehicleRoom(update.vehicleId));
      const vehicle = updateVehicle(update);
      if (config.logLocations) {
        console.log(
          `[gateway] ${update.vehicleId} at ${update.lat},${update.lng} ${update.speedKmh} km/h heading ${update.heading}`,
        );
      }
      for (const hazardId of removeHazardsLeftBy(vehicle)) {
        io.emit('hazard:cleared', { hazardId });
        console.log(`[hazards] ${hazardId} cleared, ${vehicle.vehicleId} drove on`);
      }
      // Checked on every update so vehicles that arrive later are warned too.
      dispatchAlerts([vehicle], sendAlert);
    });

    onValid(socket, 'event:hardBrake', hardBrake, (report) =>
      handleDangerEvent('event:hardBrake', report, { io, sendAlert }),
    );
    onValid(socket, 'event:crash', crash, (report) =>
      handleDangerEvent('event:crash', report, { io, sendAlert }),
    );

    onValid(socket, 'event:driverOk', driverOk, ({ vehicleId }) => {
      for (const hazard of markDriverOk(vehicleId)) {
        io.emit('hazard:new', hazard);
        console.log(`[hazards] ${hazard.hazardId} is a stopped vehicle, ${vehicleId} is OK`);
      }
    });

    onValid(socket, 'sim:command', simCommand, (command) => {
      if (!socket.rooms.has(DASHBOARDS)) {
        console.warn(`[gateway] dropped sim:command from ${socket.id}: not a dashboard`);
        return;
      }
      if (command.action === 'reset') {
        forgetSentAlerts();
        for (const hazardId of removeAllHazards()) io.emit('hazard:cleared', { hazardId });
      }
      io.except(DASHBOARDS).emit('sim:command', command);
      console.log(`[gateway] sim:command ${JSON.stringify(command)}`);
    });
  });

  setInterval(() => {
    for (const hazardId of removeExpiredHazards()) {
      io.emit('hazard:cleared', { hazardId });
      console.log(`[hazards] ${hazardId} expired`);
    }
    const confirmed = confirmUnansweredCrashes();
    for (const hazard of confirmed) {
      io.emit('hazard:new', hazard);
      console.log(`[hazards] ${hazard.hazardId} confirmed, no reply from the driver`);
    }
    if (confirmed.length > 0) dispatchAlerts(getActiveVehicles(), sendAlert);
    io.to(DASHBOARDS).emit('vehicles:snapshot', { vehicles: withAlertLevels(getActiveVehicles()) });
  }, config.snapshotIntervalMs);

  return { sendAlert };
}
