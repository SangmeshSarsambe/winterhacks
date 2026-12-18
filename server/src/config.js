import 'dotenv/config';

export const config = {
  port: Number(process.env.PORT ?? 3000),
  snapshotIntervalMs: Number(process.env.SNAPSHOT_INTERVAL_MS ?? 1000),
  vehicleTimeoutMs: Number(process.env.VEHICLE_TIMEOUT_MS ?? 10000),

  // Matching thresholds (shared/events.md, "Who is warned")
  maxHeadingDifferenceDeg: 45,
  maxBearingOffsetDeg: 30,
  maxSnapDistanceM: 50,
  warnDistanceM: 1500, // always, as if in dense fog
  reminderDistanceM: 2000,

  // Routing (shared/events.md, GET /api/routes)
  routingProvider: process.env.ROUTING_PROVIDER ?? 'osrm',
  osrmUrl: process.env.OSRM_URL ?? 'https://router.project-osrm.org',
  routingTimeoutMs: 10000,
  routeCacheSize: 200,
  userAgent: 'dhundh-kavach-server',

  // Notifications, such as SOS messages: console locally, SNS email on AWS later.
  notifyProvider: process.env.NOTIFY_PROVIDER ?? 'console',
  maxEmergencyContacts: 5,

  // Events this close together are one incident.
  mergeDistanceM: 100,
  mergeWindowMs: 2 * 60 * 1000,
  hazardLifetimeMs: {
    stopped: 10 * 60 * 1000,
    crash: 60 * 60 * 1000,
  },
};
