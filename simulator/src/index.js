import { readFileSync } from 'node:fs';
import { along, bearing, destination, length } from '@turf/turf';
import { io } from 'socket.io-client';
import { config } from './config.js';

const road = JSON.parse(readFileSync(new URL('../../shared/roads/demo-road.geojson', import.meta.url), 'utf8'));
const roadLengthM = length(road, { units: 'meters' });
const sameDirectionCount = config.carCount - config.oppositeCarCount;

// Car 1 leads and the others follow, so crashing a low-numbered car leaves traffic behind it.
// The highest-numbered cars start ahead of them and drive the other way.
function createCar(index) {
  const carNumber = index + 1;
  const speedStep = ((index * 7) % config.carCount) / config.carCount; // mixed but repeatable speeds
  const opposite = carNumber > sameDirectionCount;
  const car = {
    carNumber,
    vehicleId: `sim_${carNumber}`,
    direction: opposite ? -1 : 1,
    startM: opposite
      ? (sameDirectionCount + (carNumber - sameDirectionCount) * 4) * config.carSpacingM
      : (sameDirectionCount - carNumber) * config.carSpacingM,
    cruiseKmh: Math.round(config.minSpeedKmh + speedStep * (config.maxSpeedKmh - config.minSpeedKmh)),
    // One connection per car, like a real phone.
    socket: io(config.serverUrl, { forceNew: true }),
  };
  resetCar(car);

  car.socket.on('alert:ahead', (alert) => {
    if (alert.level === 'urgent') car.slowForM = Math.max(car.slowForM, alert.distanceM + config.resumeAfterM);
  });
  car.socket.on('sim:command', (command) => {
    if (command.action === 'reset') {
      resetCar(car);
      sendLocation(car);
    } else if (command.action === 'start') {
      car.started = true;
    } else if (command.carNumber === carNumber && !car.stopped) {
      stopSuddenly(car, command.action);
    }
  });
  return car;
}

function resetCar(car) {
  car.distanceM = car.startM;
  car.speedKmh = 0;
  car.started = false;
  car.slowForM = 0; // distance left to drive slowly after a warning
  car.stopped = false;
}

function positionOf({ distanceM, direction }) {
  const here = along(road, distanceM, { units: 'meters' });
  // Look back near the end of the road, where there is nothing ahead to aim at.
  const ahead = distanceM + 10 <= roadLengthM;
  const other = along(road, ahead ? distanceM + 10 : distanceM - 10, { units: 'meters' });
  const roadDegrees = ahead ? bearing(here, other) : bearing(other, here);
  // The road line is the southbound side. Northbound cars use the carriageway to its right.
  const spot =
    direction === 1 ? here : destination(here, config.oppositeCarriagewayM, roadDegrees + 90, { units: 'meters' });
  const [lng, lat] = spot.geometry.coordinates;
  return {
    lat: Number(lat.toFixed(6)),
    lng: Number(lng.toFixed(6)),
    heading: Math.round(roadDegrees + (direction === 1 ? 360 : 180)) % 360,
  };
}

function report(car) {
  return { vehicleId: car.vehicleId, ...positionOf(car), timestamp: new Date().toISOString() };
}

function sendLocation(car) {
  // volatile: skip updates while disconnected instead of sending old positions later.
  car.socket.volatile.emit('location:update', { ...report(car), speedKmh: car.speedKmh });
}

function stopSuddenly(car, action) {
  const speedBefore = car.speedKmh;
  car.speedKmh = 0;
  car.stopped = true;
  if (action === 'crash') car.socket.emit('event:crash', { ...report(car), peakG: 6, speedBefore });
  else car.socket.emit('event:hardBrake', { ...report(car), speedBefore, speedAfter: 0 });
  console.log(`[sim] car ${car.carNumber} ${action}`);
}

function tick(car) {
  if (car.started && !car.stopped) {
    const targetKmh = car.slowForM > 0 ? config.slowSpeedKmh : car.cruiseKmh;
    const changeKmh = targetKmh - car.speedKmh;
    car.speedKmh += Math.sign(changeKmh) * Math.min(Math.abs(changeKmh), config.maxSpeedChangeKmh);

    const movedM = (car.speedKmh / 3.6) * (config.updateIntervalMs / 1000);
    car.slowForM = Math.max(0, car.slowForM - movedM);
    // Off one end of the road, back on at the other.
    car.distanceM = (car.distanceM + car.direction * movedM + roadLengthM) % roadLengthM;
  }
  sendLocation(car);
}

const cars = Array.from({ length: config.carCount }, (_, index) => createCar(index));
cars[0].socket.on('connect', () => console.log(`[sim] connected to ${config.serverUrl}`));
cars[0].socket.on('connect_error', (error) => console.warn(`[sim] cannot reach ${config.serverUrl}: ${error.message}`));

setInterval(() => cars.forEach(tick), config.updateIntervalMs);
console.log(`[sim] ${cars.length} cars on ${road.properties.name} (${(roadLengthM / 1000).toFixed(1)} km), waiting for Start on the dashboard`);
