import { createServer } from 'node:http';
import { fileURLToPath } from 'node:url';
import express from 'express';
import { Server } from 'socket.io';
import { z } from 'zod';
import { config } from './config.js';
import { registerGateway } from './gateway.js';
import { getActiveHazards, removeHazard } from './hazards.js';

const app = express();
const httpServer = createServer(app);
// The Flutter web app and the dashboard are served from other origins.
const io = new Server(httpServer, { cors: { origin: '*' } });

// The Flutter web app is served from another origin.
app.use('/api', (req, res, next) => {
  res.set('Access-Control-Allow-Origin', '*');
  next();
});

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

app.use(express.static(fileURLToPath(new URL('../../dashboard', import.meta.url))));

registerGateway(io);

httpServer.listen(config.port, () => {
  console.log(`[server] listening on http://localhost:${config.port}`);
});
