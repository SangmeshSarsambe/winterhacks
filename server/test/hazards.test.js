import assert from 'node:assert/strict';
import { readFileSync } from 'node:fs';
import { afterEach, beforeEach, mock, test } from 'node:test';
import { along, bearing } from '@turf/turf';
import { dispatchAlerts, forgetSentAlerts } from '../src/alerts.js';
import {
  addHazard,
  confirmUnansweredCrashes,
  getActiveHazards,
  markDriverOk,
  removeAllHazards,
  removeExpiredHazards,
  removeHazard,
  removeHazardsLeftBy,
} from '../src/hazards.js';

const road = JSON.parse(readFileSync(new URL('../../shared/roads/demo-road.geojson', import.meta.url), 'utf8'));
const MINUTE = 60 * 1000;

function at(metres) {
  const here = along(road, metres, { units: 'meters' });
  const next = along(road, metres + 10, { units: 'meters' });
  const [lng, lat] = here.geometry.coordinates;
  return { lat, lng, heading: (bearing(here, next) + 360) % 360 };
}

const crash = (vehicleId, metres) => addHazard({ type: 'crash', severity: 'high', vehicleId, ...at(metres) });
const brake = (vehicleId, metres) => addHazard({ type: 'stopped', severity: 'medium', vehicleId, ...at(metres) });

beforeEach(() => {
  mock.timers.enable({ apis: ['Date'], now: Date.parse('2026-12-18T06:00:00Z') });
  removeAllHazards();
  forgetSentAlerts();
});
afterEach(() => mock.timers.reset());

test('merges events close together, at the rearmost one', () => {
  const first = crash('a', 5000);
  const behind = crash('b', 4920);
  assert.equal(behind.hazardId, first.hazardId);
  assert.equal(behind.lat, at(4920).lat);

  const ahead = crash('c', 4990);
  assert.equal(ahead.hazardId, first.hazardId);
  assert.equal(ahead.lat, at(4920).lat);
  assert.equal(getActiveHazards().length, 1);
});

test('keeps events apart when far away, much later or in the other direction', () => {
  crash('a', 5000);
  crash('b', 4850);
  const here = at(5000);
  addHazard({ type: 'crash', severity: 'high', vehicleId: 'c', ...here, heading: (here.heading + 180) % 360 });
  mock.timers.tick(3 * MINUTE);
  crash('d', 5000);
  assert.equal(getActiveHazards().length, 4);
});

test('a crash upgrades a stopped vehicle, and is never downgraded', () => {
  brake('a', 5000);
  assert.equal(crash('a', 5010).type, 'crash');
  const merged = brake('b', 4950);
  assert.equal(merged.type, 'crash');
  assert.equal(merged.severity, 'high');
  assert.equal(merged.expiresAt, '2026-12-18T07:00:00.000Z');
});

const phoneCrash = (vehicleId, metres) =>
  addHazard({ type: 'crash', severity: 'high', vehicleId, awaitReply: true, ...at(metres) });

test('confirms a crash when the driver does not answer in time', () => {
  assert.equal(phoneCrash('a', 5000).confirmed, false);
  mock.timers.tick(11 * 1000);
  assert.deepEqual(confirmUnansweredCrashes(), []);
  mock.timers.tick(1000);
  assert.deepEqual(confirmUnansweredCrashes().map((hazard) => hazard.confirmed), [true]);
  assert.deepEqual(confirmUnansweredCrashes(), []);
  assert.equal(brake('b', 4990).confirmed, true, 'stays confirmed');
});

test('a second vehicle confirms a crash at once, but the same one does not', () => {
  phoneCrash('a', 5000);
  assert.equal(phoneCrash('a', 5000).confirmed, false);
  assert.equal(brake('b', 4950).confirmed, true);
  assert.equal(brake('c', 9000).confirmed, false);
  assert.equal(brake('d', 8990).confirmed, false, 'two hard brakes are not a crash');
});

test('a crash becomes a stopped vehicle when the driver is OK, and goes when they drive on', () => {
  const { hazardId } = phoneCrash('a', 5000);
  mock.timers.tick(5 * 1000);
  const [ok] = markDriverOk('a');
  assert.deepEqual([ok.hazardId, ok.type, ok.severity, ok.confirmed], [hazardId, 'stopped', 'medium', false]);
  assert.equal(ok.expiresAt, '2026-12-18T06:10:05.000Z');
  mock.timers.tick(20 * 1000);
  assert.deepEqual(confirmUnansweredCrashes(), []);

  assert.deepEqual(removeHazardsLeftBy({ vehicleId: 'a', ...at(5050) }), []);
  assert.deepEqual(removeHazardsLeftBy({ vehicleId: 'b', ...at(5500) }), []);
  assert.deepEqual(removeHazardsLeftBy({ vehicleId: 'a', ...at(5150) }), [hazardId]);
});

test('one driver being OK does not clear a crash others reported', () => {
  phoneCrash('a', 5000);
  phoneCrash('b', 4980);
  assert.deepEqual(markDriverOk('a'), []);
  assert.equal(getActiveHazards()[0].type, 'crash');
});

test('expires a stop after 10 minutes and a crash after 60, unless renewed', () => {
  const stopped = brake('a', 2000);
  const crashed = crash('b', 8000);
  mock.timers.tick(MINUTE);
  brake('c', 2000);
  mock.timers.tick(9 * MINUTE);
  assert.deepEqual(removeExpiredHazards(), []);
  mock.timers.tick(MINUTE);
  assert.deepEqual(removeExpiredHazards(), [stopped.hazardId]);
  mock.timers.tick(49 * MINUTE);
  assert.deepEqual(removeExpiredHazards(), [crashed.hazardId]);
});

test('clears a hazard once', () => {
  const { hazardId } = crash('a', 5000);
  assert.equal(removeHazard(hazardId), true);
  assert.equal(removeHazard(hazardId), false);
});

test('warns cars behind once per merged hazard, and never the cars in it', () => {
  const sent = [];
  const vehicles = [
    { vehicleId: 'a', ...at(4900) },
    { vehicleId: 'b', ...at(4930) },
    { vehicleId: 'behind', ...at(4500) },
  ];
  const dispatch = () => dispatchAlerts(vehicles, (vehicleId) => sent.push(vehicleId));
  crash('a', 5000);
  crash('b', 4950);
  dispatch();
  crash('a', 5000);
  dispatch();
  assert.deepEqual(sent, ['behind']);
});
