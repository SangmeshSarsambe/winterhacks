import assert from 'node:assert/strict';
import { mock, test } from 'node:test';
import { sendSos } from '../src/sos.js';

test('tells the contacts who, when and where', async () => {
  const log = mock.method(console, 'log', () => {});
  await sendSos({ name: 'Ravi', lat: 28.2, lng: 77.56, emergencyContacts: ['a@example.com', 'b@example.com'], timestamp: '2026-12-18T06:02:21.000Z' });
  const printed = log.mock.calls[0].arguments[0];
  log.mock.restore();
  assert.match(printed, /to a@example\.com, b@example\.com: Ravi may have been in a crash/);
  assert.match(printed, /at 2026-12-18T06:02:21\.000Z/);
  assert.match(printed, /https:\/\/www\.openstreetmap\.org\/\?mlat=28\.2&mlon=77\.56/);
});
