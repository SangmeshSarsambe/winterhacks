import { readFileSync } from 'node:fs';
import { along, bearing, length } from '@turf/turf';
import { io } from 'socket.io-client';
import { config } from './config.js';

const road = JSON.parse(readFileSync(new URL('../../shared/roads/demo-road.geojson', import.meta.url), 'utf8'));
const roadLengthM = length(road, { units: 'meters' });

// Car 1 leads and the others follow, so crashing a low-numbered car leaves traffic behind it.
function createCar(index) {
  const carNumber = index + 1;
  const speedStep = ((index * 7) % config.carCount) / config.carCount; // mixed but repeatable speeds
  return {
    vehicleId: `sim_${carNumber}`,
    distanceM: (config.carCount - carNumber) * config.carSpacingM,
    speedKmh: Math.round(config.minSpeedKmh + speedStep * (config.maxSpeedKmh - config.minSpeedKmh)),
    // One connection per car, like a real phone.
    socket: io(config.serverUrl, { forceNew: true }),
  };
}

function positionAt(distanceM) {
  const here = along(road, distanceM, { units: 'meters' });
  // Look back near the end of the road, where there is nothing ahead to aim at.
  const ahead = distanceM + 10 <= roadLengthM;
  const other = along(road, ahead ? distanceM + 10 : distanceM - 10, { units: 'meters' });
  const degrees = ahead ? bearing(here, other) : bearing(other, here);
  const [lng, lat] = here.geometry.coordinates;
  return {
    lat: Number(lat.toFixed(6)),
    lng: Number(lng.toFixed(6)),
    heading: Math.round(degrees + 360) % 360,
  };
}

function tick(car) {
  const movedM = (car.speedKmh / 3.6) * (config.updateIntervalMs / 1000);
  car.distanceM = (car.distanceM + movedM) % roadLengthM; // back to the start at the end of the road
  // volatile: skip updates while disconnected instead of sending old positions later.
  car.socket.volatile.emit('location:update', {
    vehicleId: car.vehicleId,
    ...positionAt(car.distanceM),
    speedKmh: car.speedKmh,
    timestamp: new Date().toISOString(),
  });
}

const cars = Array.from({ length: config.carCount }, (_, index) => createCar(index));
cars[0].socket.on('connect', () => console.log(`[sim] connected to ${config.serverUrl}`));
cars[0].socket.on('connect_error', (error) => console.warn(`[sim] cannot reach ${config.serverUrl}: ${error.message}`));

setInterval(() => cars.forEach(tick), config.updateIntervalMs);
console.log(`[sim] ${cars.length} cars on ${road.properties.name} (${(roadLengthM / 1000).toFixed(1)} km)`);
