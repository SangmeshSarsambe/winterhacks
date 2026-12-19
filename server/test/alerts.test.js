import assert from 'node:assert/strict';
import { readFileSync } from 'node:fs';
import { beforeEach, test } from 'node:test';
import { along, bearing } from '@turf/turf';
import { dispatchAlerts, forgetSentAlerts, withAlertLevels } from '../src/alerts.js';
import { addHazard, removeAllHazards } from '../src/hazards.js';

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
  removeAllHazards();
  forgetSentAlerts();
  addHazard({ type: 'crash', severity: 'high', ...vehicle('crashed', 0) });
  addHazard({ type: 'crash', severity: 'high', ...vehicle('crashed-too', 0) }); // so it is confirmed
});

test('sends urgent within 1.5 km and reminder up to 2 km', () => {
  const sent = dispatch(vehicle('near', 400), vehicle('far', 1700), vehicle('too-far', 2100));
  assert.deepEqual(sent.map(({ vehicleId, level, message }) => ({ vehicleId, level, message })), [
    { vehicleId: 'near', level: 'urgent', message: 'Accident 400 m ahead. Slow down.' },
    { vehicleId: 'far', level: 'reminder', message: 'Accident 1.7 km ahead.' },
  ]);
});

test('sends each level once as a vehicle approaches', () => {
  const levels = [2100, 1900, 1700, 1400, 800, 50, -50].flatMap((m) => dispatch(vehicle('car', m)).map((a) => a.level));
  assert.deepEqual(levels, ['reminder', 'urgent']);
});

test('does not step back down to a reminder', () => {
  assert.equal(dispatch(vehicle('car', 1490))[0].level, 'urgent');
  assert.deepEqual(dispatch(vehicle('car', 1510)), []);
});

test('says a crash is only possible, then alerts again once it is confirmed', () => {
  removeAllHazards();
  addHazard({ type: 'crash', severity: 'high', ...vehicle('crashed', 0) });
  const [possible] = dispatch(vehicle('car', 400));
  assert.equal(possible.level, 'urgent', 'the warning itself does not wait');
  assert.equal(possible.confirmed, false);
  assert.equal(possible.message, 'Possible accident 400 m ahead. Slow down.');
  assert.deepEqual(dispatch(vehicle('car', 350)), []);

  addHazard({ type: 'crash', severity: 'high', ...vehicle('crashed-too', 0) });
  const [confirmed] = dispatch(vehicle('car', 300));
  assert.equal(confirmed.confirmed, true);
  assert.equal(confirmed.message, 'Accident 300 m ahead. Slow down.');
  assert.deepEqual(dispatch(vehicle('car', 250)), []);
});

test('alertLevel is the current level and clears after passing', () => {
  const vehicles = [vehicle('near', 400), vehicle('far', 1700), vehicle('passed', -50)];
  assert.deepEqual(withAlertLevels(vehicles).map((v) => v.alertLevel), ['urgent', 'reminder', null]);
});

