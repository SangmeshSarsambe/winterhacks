import 'dotenv/config';

export const config = {
  port: Number(process.env.PORT ?? 3000),
  snapshotIntervalMs: Number(process.env.SNAPSHOT_INTERVAL_MS ?? 1000),
  vehicleTimeoutMs: Number(process.env.VEHICLE_TIMEOUT_MS ?? 10000),

  // Matching thresholds (shared/events.md, "Who is warned")
  maxHeadingDifferenceDeg: 45,
  maxBearingOffsetDeg: 30,
  maxSnapDistanceM: 50,
  warnDistanceM: {
    clear: 300,
    moderate: 500,
    dense: 1000,
    very_dense: 1500,
  },
  reminderDistanceM: 2000,
  defaultVisibility: process.env.DEFAULT_VISIBILITY ?? 'dense',

  hazardLifetimeMs: {
    stopped: 10 * 60 * 1000,
    crash: 60 * 60 * 1000,
  },
};
