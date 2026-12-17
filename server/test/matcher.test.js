import assert from 'node:assert/strict';
import { readFileSync } from 'node:fs';
import { test } from 'node:test';
import { along, bearing, destination } from '@turf/turf';
import { config } from '../src/config.js';
import { angleBetween, findVehiclesBehind } from '../src/matcher.js';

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

for (const [category, limitM] of Object.entries({ clear: 300, moderate: 500, dense: 1000, very_dense: 1500 })) {
  test(`warns up to ${limitM} m in ${category} visibility`, () => {
    const vehicles = [vehicle('inside', HAZARD_AT_M - limitM + 20), vehicle('outside', HAZARD_AT_M - limitM - 20)];
    assert.deepEqual(warnedIds(vehicles, config.warnDistanceM[category]), ['inside']);
  });
}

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
