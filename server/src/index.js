import { createServer } from 'node:http';
import { setDefaultAutoSelectFamilyAttemptTimeout } from 'node:net';
import { fileURLToPath } from 'node:url';
import express from 'express';
import { Server } from 'socket.io';
import { z } from 'zod';
import { config } from './config.js';
import { handleDriverReport } from './events.js';
import { registerGateway } from './gateway.js';
import { getActiveHazards, removeHazard, restoreHazards } from './hazards.js';
import { getRoute } from './routes.js';
import { getRouteWeather } from './weather.js';
import { searchPlaces } from './places.js';
import { sendSos } from './sos.js';
import { restoreTrips, saveTrip } from './trips.js';

setDefaultAutoSelectFamilyAttemptTimeout(config.connectAttemptMs);

const app = express();
const httpServer = createServer(app);
// The Flutter web app and the dashboard are served from other origins.
const io = new Server(httpServer, { cors: { origin: '*' } });

// The Flutter web app is served from another origin.
app.use('/api', (req, res, next) => {
  res.set('Access-Control-Allow-Origin', '*');
  if (req.method !== 'OPTIONS') return next();
  // A browser asks first before sending JSON to another origin.
  res.set('Access-Control-Allow-Methods', 'GET, POST');
  res.set('Access-Control-Allow-Headers', 'Content-Type');
  res.sendStatus(204);
});

app.use(express.json({ limit: '5mb' })); // long routes have many points

app.get('/api/health', (req, res) => {
  res.json({ ok: true });
});

const number = z.string().trim().min(1).pipe(z.coerce.number());
const bboxQuery = z
  .string()
  .transform((text) => text.split(','))
  .pipe(z.tuple([number, number, number, number]))
  .optional();

app.get('/api/hazards', (req, res) => {
  const bbox = bboxQuery.safeParse(req.query.bbox);
  if (!bbox.success) {
    res.status(400).json({ error: 'bbox must be minLng,minLat,maxLng,maxLat' });
    return;
  }
  const [minLng, minLat, maxLng, maxLat] = bbox.data ?? [-180, -90, 180, 90];
  const hazards = getActiveHazards().filter(
    ({ lat, lng }) => lng >= minLng && lng <= maxLng && lat >= minLat && lat <= maxLat,
  );
  res.json({ hazards });
});

app.post('/api/hazards/:id/clear', (req, res) => {
  const hazardId = req.params.id;
  if (!removeHazard(hazardId)) {
    res.status(404).json({ error: 'Unknown hazard' });
    return;
  }
  io.emit('hazard:cleared', { hazardId });
  console.log(`[hazards] ${hazardId} cleared`);
  res.json({ hazardId, status: 'cleared' });
});

const reportBody = z.object({
  vehicleId: z.string().min(1),
  type: z.enum(['stopped', 'crash']),
  lat: z.number().min(-90).max(90),
  lng: z.number().min(-180).max(180),
  heading: z.number().min(0).lt(360),
});

app.post('/api/reports', (req, res) => {
  const body = reportBody.safeParse(req.body);
  if (!body.success) {
    res.status(400).json({ error: body.error.issues.map((i) => `${i.path.join('.') || 'body'}: ${i.message}`).join('; ') });
    return;
  }
  res.status(201).json(handleDriverReport(body.data, { io, sendAlert }));
});

const latLngText = z
  .string()
  .transform((text) => text.split(','))
  .pipe(z.tuple([number.pipe(z.number().min(-90).max(90)), number.pipe(z.number().min(-180).max(180))]));
const routeQuery = z.object({ from: latLngText, to: latLngText });

app.get('/api/routes', async (req, res) => {
  const query = routeQuery.safeParse(req.query);
  if (!query.success) {
    res.status(400).json({ error: 'from and to must be lat,lng' });
    return;
  }
  try {
    const route = await getRoute(query.data.from, query.data.to);
    // A route is still useful without the weather.
    const weather = await getRouteWeather(route.routeLine).catch((problem) => {
      console.warn(`[weather] none for the route: ${problem.message}`);
      return null;
    });
    res.json({ ...route, weather });
  } catch (problem) {
    console.warn(`[routes] no route: ${problem.message}`);
    res.status(502).json({ error: 'No route found. Try again later.' });
  }
});

const placeQuery = z.object({ q: z.string().trim().min(2).max(100), near: latLngText.optional() });

app.get('/api/places', async (req, res) => {
  const query = placeQuery.safeParse(req.query);
  if (!query.success) {
    res.status(400).json({ error: 'q must be 2 to 100 characters, and near must be lat,lng' });
    return;
  }
  try {
    res.json({ places: await searchPlaces(query.data.q, query.data.near) });
  } catch (problem) {
    console.warn(`[places] search failed: ${problem.message}`);
    res.status(502).json({ error: 'Place search is not available. Try again later.' });
  }
});

const latLng = z.tuple([z.number().min(-90).max(90), z.number().min(-180).max(180)]);
const tripBody = z.object({
  vehicleId: z.string().min(1),
  from: latLng,
  to: latLng,
  routeLine: z.object({
    type: z.literal('LineString'),
    coordinates: z.array(z.tuple([z.number().min(-180).max(180), z.number().min(-90).max(90)])).min(2),
  }),
});

app.post('/api/trips', (req, res) => {
  const body = tripBody.safeParse(req.body);
  if (!body.success) {
    res.status(400).json({ error: body.error.issues.map((i) => `${i.path.join('.') || 'body'}: ${i.message}`).join('; ') });
    return;
  }
  const trip = saveTrip(body.data);
  console.log(`[trips] saved ${trip.tripId} for ${trip.vehicleId}`);
  res.status(201).json(trip);
});

const sosBody = z.object({
  vehicleId: z.string().min(1),
  name: z.string().trim().min(1).max(100),
  lat: z.number().min(-90).max(90),
  lng: z.number().min(-180).max(180),
  emergencyContacts: z.array(z.email()).min(1).max(config.maxEmergencyContacts),
  timestamp: z.iso.datetime(),
});

app.post('/api/sos', async (req, res) => {
  const body = sosBody.safeParse(req.body);
  if (!body.success) {
    res.status(400).json({ error: body.error.issues.map((i) => `${i.path.join('.') || 'body'}: ${i.message}`).join('; ') });
    return;
  }
  console.log(`[sos] from ${body.data.vehicleId} at ${body.data.lat},${body.data.lng}`);
  try {
    await sendSos(body.data);
    res.status(202).json({ ok: true });
  } catch (problem) {
    console.error(`[sos] could not send: ${problem.message}`);
    res.status(502).json({ error: 'Could not send the SOS. Call 112.' });
  }
});

app.use(express.static(fileURLToPath(new URL('../../dashboard', import.meta.url))));

const { sendAlert } = registerGateway(io);

const [hazardCount, tripCount] = await Promise.all([restoreHazards(), restoreTrips()]);
if (hazardCount + tripCount > 0) console.log(`[store] restored ${hazardCount} hazards and ${tripCount} trips`);

httpServer.listen(config.port, () => {
  console.log(`[server] listening on http://localhost:${config.port}`);
});
