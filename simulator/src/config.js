import 'dotenv/config';

export const config = {
  serverUrl: process.env.SERVER_URL ?? 'http://localhost:3000',
  carCount: Number(process.env.CAR_COUNT ?? 20),
  oppositeCarCount: Number(process.env.OPPOSITE_CAR_COUNT ?? 4),
  carSpacingM: Number(process.env.CAR_SPACING_M ?? 150),
  minSpeedKmh: Number(process.env.MIN_SPEED_KMH ?? 60),
  maxSpeedKmh: Number(process.env.MAX_SPEED_KMH ?? 100),
  updateIntervalMs: 1000,
  oppositeCarriagewayM: 21, // measured gap between the two sides of the demo road
  slowSpeedKmh: 30,
  maxSpeedChangeKmh: 8, // per update, well below a hard brake
  resumeAfterM: 100, // past the hazard
};
