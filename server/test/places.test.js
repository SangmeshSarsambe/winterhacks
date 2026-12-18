import assert from 'node:assert/strict';
import { afterEach, mock, test } from 'node:test';
import { searchPlaces } from '../src/places.js';

afterEach(() => mock.restoreAll());

const feature = (properties, [lng, lat] = [77.33, 28.57]) => ({ geometry: { coordinates: [lng, lat] }, properties });

test('finds places near the driver, without repeats', async () => {
  const station = { name: 'Noida Sector 18', street: 'Thapar Marg', city: 'Noida', state: 'Uttar Pradesh' };
  const fetch = mock.method(globalThis, 'fetch', async () =>
    Response.json({
      features: [
        feature(station),
        feature(station, [77.3301, 28.5701]), // the same stop, mapped twice
        feature({ housenumber: '12', street: 'Mall Road', city: 'Noida', state: 'Uttar Pradesh' }),
      ],
    }),
  );
  const places = await searchPlaces(' Noida Sector 18 ', [28.2, 77.56]);

  const url = new URL(fetch.mock.calls[0].arguments[0]);
  assert.equal(url.searchParams.get('q'), 'noida sector 18');
  assert.equal(url.searchParams.get('lat'), '28.200');
  assert.deepEqual(places, [
    { name: 'Noida Sector 18', address: 'Thapar Marg, Noida, Uttar Pradesh', lat: 28.57, lng: 77.33 },
    { name: '12 Mall Road', address: 'Noida, Uttar Pradesh', lat: 28.57, lng: 77.33 },
  ]);

  await searchPlaces('noida sector 18', [28.21, 77.56]);
  assert.equal(fetch.mock.callCount(), 1, 'the same search nearby is cached');
});

test('fails when the search service is down', async () => {
  mock.method(globalThis, 'fetch', async () => new Response('busy', { status: 503 }));
  await assert.rejects(searchPlaces('jewar', null), /503/);
});
