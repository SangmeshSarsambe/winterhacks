import 'dotenv/config';

export const config = {
  awsRegion: process.env.AWS_REGION ?? 'ap-southeast-2',
  logLocations: process.env.LOG_LOCATIONS !== 'false', // about 20 lines a second
  port: Number(process.env.PORT ?? 3000),
  snapshotIntervalMs: Number(process.env.SNAPSHOT_INTERVAL_MS ?? 1000),
  vehicleTimeoutMs: Number(process.env.VEHICLE_TIMEOUT_MS ?? 10000),

  // Matching thresholds (shared/events.md, "Who is warned")
  maxHeadingDifferenceDeg: 45,
  maxBearingOffsetDeg: 30,
  maxSnapDistanceM: 50,
  warnDistanceM: 1500, // always, as if in dense fog
  reminderDistanceM: 2000,

  // Node gives up on each address after 250 ms, but Sydney to the routing server in Europe takes about 270 ms.
  connectAttemptMs: 2000,

  // Routing (shared/events.md, GET /api/routes)
  routingProvider: process.env.ROUTING_PROVIDER ?? 'osrm',
  osrmUrl: process.env.OSRM_URL ?? 'https://router.project-osrm.org',
  routingTimeoutMs: 10000,
  routeCacheSize: 200,
  userAgent: 'dhundh-kavach-server',

  // Place search for choosing where to go (shared/events.md, GET /api/places)
  placesProvider: process.env.PLACES_PROVIDER ?? 'photon',
  photonUrl: process.env.PHOTON_URL ?? 'https://photon.komoot.io',
  placeResultLimit: 6,
  placeCacheSize: 500,
  placesTimeoutMs: 5000,

  // Weather along a planned route, for showing only (shared/events.md, GET /api/routes)
  weatherProvider: process.env.WEATHER_PROVIDER ?? 'openmeteo',
  openMeteoUrl: process.env.OPEN_METEO_URL ?? 'https://api.open-meteo.com',
  weatherSamples: 5,
  weatherCacheMs: 15 * 60 * 1000,
  weatherTimeoutMs: 5000,

  // Where hazards and trips are saved: only in memory, or also in DynamoDB to survive a restart.
  dbProvider: process.env.DB ?? 'memory',
  hazardsTable: process.env.HAZARDS_TABLE ?? 'dhundh-kavach-hazards',
  tripsTable: process.env.TRIPS_TABLE ?? 'dhundh-kavach-trips',
  tripLifetimeMs: 24 * 60 * 60 * 1000,

  // SOS messages: console locally, SES email on AWS.
  notifyProvider: process.env.NOTIFY_PROVIDER ?? 'console',
  sesFrom: process.env.SES_FROM, // an address verified in SES
  maxEmergencyContacts: 5,

  // A crash is confirmed if the driver does not press "I'm OK": the app's 10 s countdown, plus time to arrive.
  crashConfirmMs: Number(process.env.CRASH_CONFIRM_MS ?? 12000),

  // The path each vehicle drove, so cars behind a crash are found on any road.
  trailSpacingM: 20,
  trailMaxPoints: 125, // at least 2.5 km
  trailMaxJumpM: 500, // a bigger jump is a new place, not driving

  // Events this close together are one incident.
  mergeDistanceM: 100,
  mergeWindowMs: 2 * 60 * 1000,
  hazardLifetimeMs: {
    stopped: 10 * 60 * 1000,
    crash: 60 * 60 * 1000,
  },
};
