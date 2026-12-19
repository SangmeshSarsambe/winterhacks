import assert from 'node:assert/strict';
import { readFileSync } from 'node:fs';
import { test } from 'node:test';
import { along, bearing, destination } from '@turf/turf';
import { config } from '../src/config.js';
import { angleBetween, findVehiclesBehind, findVehiclesOnPath, findVehiclesStraightBehind } from '../src/matcher.js';

const road = JSON.parse(readFileSync(new URL('../../shared/roads/demo-road.geojson', import.meta.url), 'utf8'));
const HAZARD_AT_M = 10000;

// A point on the demo road, facing along it. offsetM moves it sideways off the road.
function onRoad(alongM, { offsetM = 0 } = {}) {
  const here = along(road, alongM, { units: 'meters' });
  const heading = (bearing(here, along(road, alongM + 10, { units: 'meters' })) + 360) % 360;
  const [lng, lat] = destination(here, offsetM, heading + 90, { units: 'meters' }).geometry.coordinates;
  return { lat, lng, heading };
}

function vehicle(vehicleId, alongM, changes = {}) {
  return { vehicleId, ...onRoad(alongM), ...changes };
}

const hazard = { hazardId: 'h_1', reportedBy: 'crashed', ...onRoad(HAZARD_AT_M) };
const warnedIds = (vehicles, maxDistanceM = 1000) =>
  findVehiclesBehind(hazard, vehicles, maxDistanceM).map((match) => match.vehicle.vehicleId);

test('warns a vehicle behind in the same direction, with its distance', () => {
  const [match] = findVehiclesBehind(hazard, [vehicle('behind', HAZARD_AT_M - 400)], 1000);
  assert.equal(match.vehicle.vehicleId, 'behind');
  assert.ok(Math.abs(match.distanceM - 400) <= 2, `distance was ${match.distanceM}`);
});

test('ignores the opposite direction, on either side of the hazard', () => {
  const reversed = (alongM) => ({ heading: (onRoad(alongM).heading + 180) % 360 });
  const before = HAZARD_AT_M - 400;
  const after = HAZARD_AT_M + 400;
  assert.deepEqual(warnedIds([vehicle('a', before, reversed(before)), vehicle('b', after, reversed(after))]), []);
});

test('ignores a vehicle that has already passed', () => {
  assert.deepEqual(warnedIds([vehicle('passed', HAZARD_AT_M + 100)]), []);
});

test('ignores the vehicle that reported the hazard', () => {
  assert.deepEqual(warnedIds([vehicle('crashed', HAZARD_AT_M - 5)]), []);
});

test('ignores a vehicle on another road, but allows for GPS error', () => {
  const offset = (offsetM) => onRoad(HAZARD_AT_M - 400, { offsetM });
  assert.deepEqual(warnedIds([vehicle('other-road', 0, offset(150)), vehicle('gps-error', 0, offset(15))]), ['gps-error']);
});

test('stops at the given distance', () => {
  const limitM = config.warnDistanceM;
  const vehicles = [vehicle('inside', HAZARD_AT_M - limitM + 20), vehicle('outside', HAZARD_AT_M - limitM - 20)];
  assert.deepEqual(warnedIds(vehicles, limitM), ['inside']);
});

test('compares headings across north', () => {
  assert.equal(angleBetween(350, 10), 20);
  assert.equal(angleBetween(10, 350), 20);
  assert.equal(angleBetween(0, 180), 180);
  assert.equal(angleBetween(175, -175), 10);
});

test('warns nobody when the hazard is not on a known road', () => {
  const offRoad = { ...hazard, ...onRoad(HAZARD_AT_M, { offsetM: 500 }) };
  assert.deepEqual(findVehiclesBehind(offRoad, [vehicle('behind', HAZARD_AT_M - 400)], 1000), []);
});

// A road the server does not know: 800 m east, then a sharp bend and 600 m south.
const bend = { lat: 26.9, lng: 75.8 };
const onBend = (metres, sidewaysM = 0) => {
  const east = Math.min(metres, 800);
  const south = metres - east;
  const start = destination([bend.lng, bend.lat], east, 90, { units: 'meters' });
  const spot = destination(destination(start, south, 180, { units: 'meters' }), sidewaysM, south > 0 ? 270 : 180, { units: 'meters' });
  const [lng, lat] = spot.geometry.coordinates;
  return { lat, lng, heading: south > 0 ? 180 : 90 };
};
const bendPath = Array.from({ length: 56 }, (_, i) => onBend(i * 25)).map(({ lat, lng }) => [lng, lat]);
const bendHazard = { hazardId: 'h_2', ...onBend(1400) };
const onPath = (...vehicles) =>
  findVehiclesOnPath(bendHazard, vehicles, bendPath, 2000).map(({ vehicle: { vehicleId }, distanceM }) => [vehicleId, distanceM]);

test('follows the path the crashed car drove, around a bend', () => {
  const [[id, distanceM], ...others] = onPath({ vehicleId: 'before-bend', ...onBend(500) });
  assert.equal(id, 'before-bend');
  assert.ok(Math.abs(distanceM - 900) < 5, `distance was ${distanceM}`);
  assert.deepEqual(others, []);
});

test('on that path, ignores the other direction, other roads and cars already past', () => {
  assert.deepEqual(
    onPath(
      { vehicleId: 'opposite', ...onBend(500), heading: 270 },
      { vehicleId: 'other-road', ...onBend(500, 80) },
      { vehicleId: 'just-past', ...onBend(1430) },
      { vehicleId: 'past', ...onBend(1600) },
    ),
    [],
  );
  assert.deepEqual(findVehiclesOnPath(bendHazard, [{ vehicleId: 'a', ...onBend(500) }], [], 2000), []);
});

test('without a path, warns only cars heading straight for the hazard', () => {
  const ids = findVehiclesStraightBehind(
    { hazardId: 'h_3', ...onBend(700) },
    [
      { vehicleId: 'behind', ...onBend(100) },
      { vehicleId: 'parallel', ...onBend(100, 120) },
      { vehicleId: 'past', ...onBend(790) },
      { vehicleId: 'opposite', ...onBend(100), heading: 270 },
    ],
    500 + 200,
  ).map(({ vehicle: { vehicleId } }) => vehicleId);
  assert.deepEqual(ids, ['behind']);
});
