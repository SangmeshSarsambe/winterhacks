import assert from 'node:assert/strict';
import { readFileSync } from 'node:fs';
import { beforeEach, test } from 'node:test';
import { along, bearing } from '@turf/turf';
import { dispatchAlerts, forgetSentAlerts, withAlertLevels } from '../src/alerts.js';
import { addHazard, removeAllHazards } from '../src/hazards.js';
import { setVisibility } from '../src/visibility.js';

const road = JSON.parse(readFileSync(new URL('../../shared/roads/demo-road.geojson', import.meta.url), 'utf8'));
const HAZARD_AT_M = 10000;

function vehicle(vehicleId, metresBehind) {
  const here = along(road, HAZARD_AT_M - metresBehind, { units: 'meters' });
  const next = along(road, HAZARD_AT_M - metresBehind + 10, { units: 'meters' });
  const [lng, lat] = here.geometry.coordinates;
  return { vehicleId, lat, lng, heading: (bearing(here, next) + 360) % 360 };
}

function dispatch(...vehicles) {
  const sent = [];
  dispatchAlerts(vehicles, (vehicleId, alert) => sent.push({ vehicleId, ...alert }));
  return sent;
}

beforeEach(() => {
  setVisibility('dense'); // urgent within 1000 m
  removeAllHazards();
  forgetSentAlerts();
  addHazard({ type: 'crash', severity: 'high', ...vehicle('crashed', 0) });
});

test('sends urgent inside the warning distance and reminder up to 2 km', () => {
  const sent = dispatch(vehicle('near', 400), vehicle('far', 1500), vehicle('too-far', 2100));
  assert.deepEqual(sent.map(({ vehicleId, level, message }) => ({ vehicleId, level, message })), [
    { vehicleId: 'near', level: 'urgent', message: 'Accident 400 m ahead. Slow down.' },
    { vehicleId: 'far', level: 'reminder', message: 'Accident 1.5 km ahead.' },
  ]);
});

test('sends each level once as a vehicle approaches', () => {
  const levels = [2100, 1500, 1400, 900, 800, 50, -50].flatMap((m) => dispatch(vehicle('car', m)).map((a) => a.level));
  assert.deepEqual(levels, ['reminder', 'urgent']);
});

test('does not step back down to a reminder', () => {
  assert.equal(dispatch(vehicle('car', 900)).length, 1);
  setVisibility('clear');
  assert.deepEqual(dispatch(vehicle('car', 850)), []);
});

test('alertLevel is the current level and clears after passing', () => {
  const vehicles = [vehicle('near', 400), vehicle('far', 1500), vehicle('passed', -50)];
  assert.deepEqual(withAlertLevels(vehicles).map((v) => v.alertLevel), ['urgent', 'reminder', null]);
});

test('thicker fog upgrades a reminder to urgent, with the 30 km/h advice', () => {
  const car = vehicle('car', 1400);
  assert.equal(dispatch(car)[0].level, 'reminder');
  setVisibility('very_dense');
  const [alert] = dispatch(car);
  assert.equal(alert.level, 'urgent');
  assert.equal(alert.message, 'Accident 1.4 km ahead. Slow to 30 km/h.');
});
