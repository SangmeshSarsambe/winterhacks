# Socket and REST contract

This file is the source of truth for every message between the app, simulator, dashboard and server. Change it here first, then in code.

## Conventions

| Item | Rule |
|---|---|
| Format | JSON |
| Coordinates | WGS84 decimal degrees, as `lat` and `lng`. GeoJSON uses `[lng, lat]` order |
| Heading | Degrees clockwise from north, `0` to below `360` |
| Speed | km/h |
| Distance | Metres, in fields ending `M` |
| Time | ISO 8601 UTC string, e.g. `2026-12-18T06:02:11.000Z` |
| Privacy | Live positions carry only the anonymous `vehicleId`, never a name or phone number |
| Validation | The server validates every incoming message. Invalid socket messages are logged and dropped; invalid REST bodies get `400` |

### Shared values

| Name | Values |
|---|---|
| Hazard `type` | `crash`, `stopped` |
| `severity` | `high`, `medium`, `low` |
| Hazard `status` | `active`, `cleared` |
| Alert `level` | `headsup`, `reminder`, `urgent` |

## Socket.IO events

### Overview

| Event | Direction | Purpose |
|---|---|---|
| `trip:start` | App → Server | Driver starts a trip |
| `location:update` | App → Server | Position, every 1–2 seconds during a trip |
| `event:hardBrake` | App → Server | Hard brake detected |
| `event:crash` | App → Server | Crash detected |
| `event:driverOk` | App → Server | The driver pressed "I'm OK" after a crash, or drove on |
| `trip:end` | App → Server | Trip finished |
| `alert:ahead` | Server → App | Warn one vehicle about a hazard ahead |
| `hazard:new` | Server → All | New or renewed hazard |
| `hazard:cleared` | Server → All | Hazard cleared or expired |
| `dashboard:join` | Dashboard → Server | Subscribe to live vehicles |
| `vehicles:snapshot` | Server → Dashboard | All active vehicles, about once per second, dashboards only |
| `sim:command` | Dashboard → Server → Simulator | Trigger a simulated event |

The simulator sends and receives the same events as the app, so the server treats both alike.

### `trip:start`

`routeId` is optional. It is the `tripId` returned by `POST /api/trips` for the same `vehicleId`. An unknown `routeId` is logged and ignored.

```json
{ "vehicleId": "v_123", "routeId": "t_5" }
```

### `location:update`

```json
{ "vehicleId": "v_123", "lat": 28.41, "lng": 77.52, "speedKmh": 72, "heading": 135, "timestamp": "2026-12-18T06:02:11.000Z" }
```

### `event:hardBrake`

Speeds are in km/h. Creates a `stopped` hazard.

```json
{ "vehicleId": "v_123", "lat": 28.41, "lng": 77.52, "heading": 135, "speedBefore": 82, "speedAfter": 20, "timestamp": "2026-12-18T06:02:11.000Z" }
```

### `event:crash`

Creates a `crash` hazard that is not [confirmed](#possible-and-confirmed-crashes) yet. `peakG` is the highest accelerometer magnitude, in g.

```json
{ "vehicleId": "v_123", "lat": 28.41, "lng": 77.52, "heading": 135, "peakG": 6.2, "speedBefore": 82, "timestamp": "2026-12-18T06:02:11.000Z" }
```

### `event:driverOk`

The driver's crash becomes a `stopped` hazard, sent as `hazard:new`, because the car may still block the road. It is cleared once that car is more than 100 m away. A crash that other vehicles also reported stays a crash.

```json
{ "vehicleId": "v_123" }
```

### `trip:end`

```json
{ "vehicleId": "v_123" }
```

### `alert:ahead`

Sent only to the matched vehicle, at most once per hazard per level, and once more when the crash is confirmed. The app plays a sound and speaks `message`. A `headsup` reads, for example, "Accident reported 12.3 km ahead on your route."

```json
{ "hazardId": "h_77", "type": "crash", "distanceM": 400, "message": "Accident 400 m ahead. Slow down.", "severity": "high", "confirmed": true, "level": "urgent" }
```

### `hazard:new`

The payload is a [Hazard](#hazard). A repeated `hazardId` means the hazard was merged or renewed: replace the old copy.

### `hazard:cleared`

```json
{ "hazardId": "h_77" }
```

### `dashboard:join`

No payload. The server adds the socket to the `dashboards` Socket.IO room. Send it again after every reconnect.

### `vehicles:snapshot`

Sent only to the `dashboards` room, on a fixed timer of about once per second. It is never triggered by a `location:update`. `vehicles` is a list of [VehicleState](#vehiclestate), each with one extra field, `alertLevel`: the most serious alert level that applies to the vehicle right now, or `null`.

```json
{ "vehicles": [] }
```

### `sim:command`

Accepted only from sockets that have sent `dashboard:join`, and validated with zod. Anything else is logged and dropped, not relayed.

`carNumber` starts at 1. It is required for `crash` and `hardBrake`, and omitted for `start` and `reset`. On `reset` the server also clears all hazards and sent-alert records.

```json
{ "action": "crash", "carNumber": 5 }
```

| `action` | Effect |
|---|---|
| `start` | All cars start driving. They wait at their starting places until then |
| `crash` | The car stops and sends `event:crash` |
| `hardBrake` | The car brakes and sends `event:hardBrake` |
| `reset` | All cars return to their starting places and wait for `start` |

## Warning rules

### Who is warned

All must be true:

1. The vehicle is going the same way as the hazard, within 45°, allowing for the 0/360 wrap.
2. The hazard is ahead of the vehicle, not passed.
3. The hazard is within 2 km, or anywhere ahead on the planned route.
4. Both are on the same road or route line, within 50 m.

This works on any road. The server finds the road behind a hazard from the path the reporting vehicle drove to it, up to about 2.5 km, so it follows bends. When that path is short, such as just after a trip starts, it also warns vehicles heading straight for the hazard.

### Warning distance

Vehicles within 1,500 m get an `urgent` alert. The system always assumes dense fog, so it never depends on a weather estimate.

### Possible and confirmed crashes

Warnings never wait for confirmation. `confirmed` changes only the colour and the wording: "Possible accident" until a crash is confirmed, "Accident" after.

A crash is confirmed when:

- the driver does not press "I'm OK" within about 12 seconds (the app's 10-second countdown, plus time for the message to arrive), or
- a second vehicle reports a crash or hard brake at the same spot.

The server does the timing, so it works even if the crashed phone breaks. A crash reported with the report button is confirmed only by a second vehicle.

### Alert levels

| Situation | `level` | App behaviour |
|---|---|---|
| On the planned route, over 2 km away | `headsup` | Quiet notification |
| From 2 km to 1.5 km away | `reminder` | Yellow pop-up, sound and voice |
| Within 1.5 km | `urgent` | Pop-up, loud alarm, voice and vibration. Red for a confirmed crash, yellow for a possible crash or stopped vehicle |

Pop-ups cover at most half the screen, so the map stays visible. If the driver is still fast within 1.5 km, the app repeats the alarm by itself.

### Hazard lifetime

- Events within about 100 m and 2 minutes, in the same direction, merge into one hazard. It keeps its `hazardId`.
- A merged hazard is at the rearmost event, which approaching drivers reach first. If any event was a crash, it is a `crash`. `reportedBy` is the latest reporter.
- `stopped` expires after about 10 minutes and `crash` after about 60 minutes. A merged event renews the hazard.
- Vehicles that reported a hazard are not warned about it.

## REST API

Errors use a matching HTTP status and this body:

```json
{ "error": "message" }
```

| Method | Path | Purpose |
|---|---|---|
| GET | `/api/health` | Server check |
| POST | `/api/trips` | Save a planned route |
| GET | `/api/places?q=text&near=lat,lng` | Search places to go to |
| GET | `/api/routes?from=lat,lng&to=lat,lng` | Route between two points |
| GET | `/api/hazards?bbox=minLng,minLat,maxLng,maxLat` | Active hazards in view |
| POST | `/api/reports` | Manual hazard report |
| POST | `/api/hazards/:id/clear` | Clear a hazard |
| POST | `/api/sos` | Send SOS |

### `GET /api/health`

Returns `200`:

```json
{ "ok": true }
```

### `POST /api/trips`

Returns `201` with the saved [Trip](#trip), or `400` for an invalid body.

```json
{ "vehicleId": "v_123", "from": [28.6, 77.2], "to": [27.2, 78.0], "routeLine": { "type": "LineString", "coordinates": [[77.2, 28.6], [78.0, 27.2]] } }
```

### `GET /api/routes`

Returns `200`, `400` for an invalid point, or `502` when the routing service has no route or is down. Routes are cached.

```json
{
  "routeLine": { "type": "LineString", "coordinates": [[77.2, 28.6], [78.0, 27.2]] },
  "distanceM": 185000,
  "durationS": 9900,
  "weather": {
    "source": "openmeteo",
    "updatedAt": "ISO",
    "points": [
      { "alongM": 0, "lat": 28.6, "lng": 77.2, "temperatureC": 9, "visibilityM": 180, "condition": "fog" }
    ]
  }
}
```

`weather` is the current weather at 5 points spread evenly from the start (`alongM` 0) to the end of the route. `condition` is `clear`, `cloudy`, `fog`, `rain`, `snow` or `storm`. It is cached for 15 minutes, and is `null` when the weather service is down: the route is still returned.

Weather is for showing to the driver only. It never changes who is warned or when.

### `GET /api/places?q=text&near=lat,lng`

Searches places by name or address, for choosing where to go. `q` is 2 to 100 characters; `near` is optional and puts places near the driver first. Returns `200` with up to 6 places, `400` for an invalid query, or `502` when the search service is down. Results are cached.

```json
{ "places": [{ "name": "Noida Sector 18", "address": "Thapar Marg, Noida, Uttar Pradesh", "lat": 28.57, "lng": 77.33 }] }
```

### `GET /api/hazards`

Returns `200`, where `hazards` is a list of [Hazard](#hazard). Without `bbox`, returns all active hazards. An invalid `bbox` returns `400`.

```json
{ "hazards": [] }
```

### `POST /api/reports`

A driver pressed the report button while passing. `type` is `stopped` or `crash`. Warns vehicles behind like any other hazard. Returns `201` with the [Hazard](#hazard), or `400` for an invalid body.

```json
{ "vehicleId": "v_123", "type": "stopped", "lat": 28.41, "lng": 77.52, "heading": 135 }
```

### `POST /api/hazards/:id/clear`

No body. Returns `200`, or `404` if the hazard is unknown. Also sends `hazard:cleared`.

```json
{ "hazardId": "h_77", "status": "cleared" }
```

### `POST /api/sos`

The only request that carries a name or contacts. Sent when the crash countdown ends without being cancelled. `emergencyContacts` are 1 to 5 email addresses (no SMS). Returns `202`, `400` for an invalid body, or `502` if the message could not be sent.

```json
{ "vehicleId": "v_123", "name": "Ravi", "lat": 28.41, "lng": 77.52, "emergencyContacts": ["family@example.com"], "timestamp": "2026-12-18T06:02:21.000Z" }
```

Response:

```json
{ "ok": true }
```

## Data models

### VehicleState

Held in memory only.

```json
{ "vehicleId": "v_123", "lat": 28.41, "lng": 77.52, "speedKmh": 72, "heading": 135, "roadId": "demo-road", "routeId": null, "updatedAt": "2026-12-18T06:02:11.000Z" }
```

### Hazard

```json
{ "hazardId": "h_77", "type": "crash", "lat": 28.40, "lng": 77.53, "heading": 135, "roadId": "demo-road", "severity": "high", "confirmed": false, "reportedBy": "v_123", "createdAt": "2026-12-18T06:02:11.000Z", "expiresAt": "2026-12-18T07:02:11.000Z", "status": "active" }
```

### Trip

```json
{ "tripId": "t_5", "vehicleId": "v_123", "from": [28.6, 77.2], "to": [27.2, 78.0], "routeLine": { "type": "LineString", "coordinates": [[77.2, 28.6], [78.0, 27.2]] }, "startedAt": "2026-12-18T06:00:00.000Z", "endedAt": null }
```

`from` and `to` are `[lat, lng]`; `routeLine` is GeoJSON, so its points are `[lng, lat]`.

### User

Minimal, and never linked to live positions.

```json
{ "userId": "u_1", "name": "Ravi", "language": "hi", "emergencyContacts": ["family@example.com"] }
```
