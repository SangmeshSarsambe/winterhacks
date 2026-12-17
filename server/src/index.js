import { createServer } from 'node:http';
import { fileURLToPath } from 'node:url';
import express from 'express';
import { Server } from 'socket.io';
import { config } from './config.js';
import { registerGateway } from './gateway.js';
import { getActiveHazards } from './hazards.js';

const app = express();
const httpServer = createServer(app);
// The Flutter web app and the dashboard are served from other origins.
const io = new Server(httpServer, { cors: { origin: '*' } });

app.get('/api/health', (req, res) => {
  res.json({ ok: true });
});

app.get('/api/hazards', (req, res) => {
  res.json({ hazards: getActiveHazards() });
});

app.use(express.static(fileURLToPath(new URL('../../dashboard', import.meta.url))));

registerGateway(io);

httpServer.listen(config.port, () => {
  console.log(`[server] listening on http://localhost:${config.port}`);
});
