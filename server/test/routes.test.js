import assert from 'node:assert/strict';
import { readFileSync } from 'node:fs';
import { afterEach, mock, test } from 'node:test';
import { along, bearing, lineSlice, point } from '@turf/turf';
import { dispatchAlerts, forgetSentAlerts } from '../src/alerts.js';
import { addHazard, removeAllHazards } from '../src/hazards.js';
import { findVehiclesOnRoute } from '../src/matcher.js';
import { getRoute } from '../src/routes.js';
import { saveTrip, startTrip } from '../src/trips.js';

const road = JSON.parse(readFileSync(new URL('../../shared/roads/demo-road.geojson', import.meta.url), 'utf8'));

function at(metres, { reverse = false } = {}) {
  const here = along(road, metres, { units: 'meters' });
  const next = along(road, metres + 10, { units: 'meters' });
  const [lng, lat] = here.geometry.coordinates;
  return { lat, lng, heading: (bearing(here, next) + (reverse ? 180 : 0) + 360) % 360 };
}

const routeLine = road.geometry;
const lookUp = (routeId) => (routeId === 'r' ? routeLine : null);
const onRoute = (vehicleId, metres) => ({ vehicleId, routeId: 'r', ...at(metres) });
const matchesFor = (hazard, vehicles) =>
  findVehiclesOnRoute(hazard, vehicles, lookUp).map(({ vehicle, distanceM }) => [vehicle.vehicleId, distanceM]);

afterEach(() => mock.restoreAll());

test('finds vehicles heading for a hazard on their route, however far', () => {
  const hazard = { hazardId: 'h', ...at(12000) };
  const matches = matchesFor(hazard, [onRoute('far', 500), onRoute('passed', 12500), { vehicleId: 'no-route', ...at(500) }]);
  assert.equal(matches.length, 1);
  assert.equal(matches[0][0], 'far');
  assert.ok(Math.abs(matches[0][1] - 11500) < 5, `distance was ${matches[0][1]}`);
});

test('ignores a hazard on the other carriageway or off the route', () => {
  const across = { hazardId: 'h', ...at(12000, { reverse: true }) };
  const shortRoute = lineSlice(point(routeLine.coordinates[0]), point(along(road, 6000, { units: 'meters' }).geometry.coordinates), road).geometry;
  const offRoute = findVehiclesOnRoute({ hazardId: 'h', ...at(12000) }, [onRoute('car', 500)], () => shortRoute);
  assert.deepEqual(matchesFor(across, [onRoute('car', 500)]), []);
  assert.deepEqual(offRoute, []);
});

test('sends a heads-up for a crash far ahead on the route, then the usual alerts', () => {
  removeAllHazards();
  forgetSentAlerts();
  const trip = saveTrip({ vehicleId: 'v_route', from: [0, 0], to: [0, 0], routeLine });
  assert.equal(startTrip('v_route', trip.tripId), true);
  assert.equal(startTrip('v_other', trip.tripId), false);
  addHazard({ type: 'crash', severity: 'high', vehicleId: 'crashed', ...at(12000) });

  const sent = [];
  for (const metres of [500, 600, 10200, 10800]) {
    const vehicle = { vehicleId: 'v_route', routeId: trip.tripId, ...at(metres) };
    dispatchAlerts([vehicle], (vehicleId, alert) => sent.push(`${alert.level}: ${alert.message}`));
  }
  assert.deepEqual(sent, [
    'headsup: Possible accident reported 11.5 km ahead on your route.',
    'reminder: Possible accident 1.8 km ahead.',
    'urgent: Possible accident 1.2 km ahead. Slow down.',
  ]);
});

test('gets a route from OSRM once, then from the cache', async () => {
  const fetch = mock.method(globalThis, 'fetch', async () =>
    Response.json({ code: 'Ok', routes: [{ geometry: routeLine, distance: 27111.7, duration: 1570.9 }] }),
  );
  const first = await getRoute([28.3, 77.56], [28.1, 77.6]);
  const again = await getRoute([28.30001, 77.56], [28.1, 77.6]);
  assert.deepEqual(first, { routeLine, distanceM: 27112, durationS: 1571 });
  assert.equal(again, first);
  assert.equal(fetch.mock.callCount(), 1);
  assert.match(fetch.mock.calls[0].arguments[0], /\/route\/v1\/driving\/77\.56,28\.3;77\.6,28\.1\?/);
});

test('reports when OSRM has no route', async () => {
  mock.method(globalThis, 'fetch', async () => Response.json({ code: 'NoRoute', routes: [] }));
  await assert.rejects(getRoute([10, 10], [11, 11]), /NoRoute/);
});
