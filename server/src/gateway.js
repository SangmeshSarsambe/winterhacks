import { z } from 'zod';

const locationUpdate = z.object({
  vehicleId: z.string().min(1),
  lat: z.number().min(-90).max(90),
  lng: z.number().min(-180).max(180),
  speedKmh: z.number().min(0),
  heading: z.number().min(0).lt(360),
  timestamp: z.iso.datetime(),
});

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

export function registerGateway(io) {
  io.on('connection', (socket) => {
    console.log(`[gateway] connected ${socket.id}`);
    socket.on('disconnect', () => console.log(`[gateway] disconnected ${socket.id}`));

    onValid(socket, 'location:update', locationUpdate, (update) => {
      console.log(
        `[gateway] ${update.vehicleId} at ${update.lat},${update.lng} ${update.speedKmh} km/h heading ${update.heading}`,
      );
    });
  });
}
