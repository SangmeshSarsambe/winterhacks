import 'dotenv/config';

export const config = {
  port: Number(process.env.PORT ?? 3000),
  snapshotIntervalMs: Number(process.env.SNAPSHOT_INTERVAL_MS ?? 1000),
  vehicleTimeoutMs: Number(process.env.VEHICLE_TIMEOUT_MS ?? 10000),
};
