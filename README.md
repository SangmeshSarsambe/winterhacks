# Dhundh Kavach

A phone-based crash warning network for fog and smog.

When a vehicle brakes hard, stops suddenly or crashes, app users behind it on the same road and in the same direction get an instant voice alert and red screen. The worse the visibility, the further back the warning reaches.

> Status: early development. The features above are being built.

## Repository layout

| Folder | Contents |
|---|---|
| `shared/` | Socket and REST contract, demo road data |
| `server/` | Node.js backend (Express, Socket.IO) |
| `simulator/` | Simulated cars on the demo road |
| `dashboard/` | Live map (HTML, JS, Leaflet) |
| `app/` | Flutter mobile app (Android first) |

## Setup

Needs Node.js 20 or newer.

### Server

```bash
cd server
cp .env.example .env
npm install
npm run dev
```

Check it at http://localhost:3000/api/health, which returns `{"ok":true}`.

### Simulator

With the server running, in a second terminal:

```bash
cd simulator
cp .env.example .env
npm install
npm start
```

This drives 20 cars along the demo road.

### Dashboard

The server also serves the dashboard. Open http://localhost:3000 to see the cars moving on a live map.

Enter a car number and press **Crash** or **Hard brake**. Cars behind it turn red or yellow, and the red ones slow down. Cars ahead and cars going the other way are not affected. **Reset** starts again.

Change **Visibility** to see the fog-aware warning distance: the thicker the fog, the further back cars are warned.

### Tests

```bash
cd server
npm test
```

Setup for the other components will be added as they land.

## Credits and licences

| Name | Used for | Licence |
|---|---|---|
| [Express](https://expressjs.com) | HTTP server | MIT |
| [Socket.IO](https://socket.io) | Live connection | MIT |
| [Turf.js](https://turfjs.org) | Distances and positions along the road | MIT |
| [Zod](https://zod.dev) | Input validation | MIT |
| [dotenv](https://github.com/motdotla/dotenv) | Configuration | BSD-2-Clause |
| [Leaflet](https://leafletjs.com) | Dashboard map | BSD-2-Clause |
| [OpenStreetMap](https://www.openstreetmap.org/copyright) | Map tiles and road data, © OpenStreetMap contributors | ODbL 1.0 |
| [OSRM](https://project-osrm.org) | Demo road line, from its public demo server | BSD-2-Clause |
