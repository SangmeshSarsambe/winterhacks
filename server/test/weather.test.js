import assert from 'node:assert/strict';
import { afterEach, mock, test } from 'node:test';
import { getRouteWeather } from '../src/weather.js';

afterEach(() => mock.restoreAll());

// About 11 km due north.
const line = (offset = 0) => ({ type: 'LineString', coordinates: [[77.5 + offset, 28.2], [77.5 + offset, 28.3]] });

function answer(codes, visibility = 9000) {
  return Response.json(
    codes.map((code, i) => ({ current: { temperature_2m: 14.6, weather_code: code, visibility: i === 2 ? visibility : 9000 } })),
  );
}

test('reads the weather at five points from the start to the end of the route', async () => {
  const fetch = mock.method(globalThis, 'fetch', async () => answer([0, 3, 45, 61, 95], 180));
  const weather = await getRouteWeather(line());

  const url = new URL(fetch.mock.calls[0].arguments[0]);
  assert.equal(url.searchParams.get('latitude'), '28.200,28.225,28.250,28.275,28.300');
  assert.equal(weather.source, 'openmeteo');
  assert.deepEqual(
    weather.points.map(({ alongM, condition, visibilityM, temperatureC }) => [alongM, condition, visibilityM, temperatureC]),
    [
      [0, 'clear', 9000, 15],
      [2780, 'cloudy', 9000, 15],
      [5560, 'fog', 180, 15],
      [8340, 'rain', 9000, 15],
      [11120, 'storm', 9000, 15],
    ],
  );
});

test('asks again only after the cache expires', async (t) => {
  t.mock.timers.enable({ apis: ['Date'], now: 1_000_000 });
  const fetch = mock.method(globalThis, 'fetch', async () => answer([0, 0, 0, 0, 0]));
  await getRouteWeather(line(1));
  await getRouteWeather(line(1));
  assert.equal(fetch.mock.callCount(), 1);
  t.mock.timers.tick(16 * 60 * 1000);
  await getRouteWeather(line(1));
  assert.equal(fetch.mock.callCount(), 2);
});

test('fails when the weather service is down', async () => {
  mock.method(globalThis, 'fetch', async () => new Response('busy', { status: 429 }));
  await assert.rejects(getRouteWeather(line(2)), /429/);
});
