// Runs the real server and simulator, with a pretend phone and dashboard.
import assert from 'node:assert/strict';
import { spawn } from 'node:child_process';
import { readFileSync } from 'node:fs';
import { after, before, beforeEach, test } from 'node:test';
import { fileURLToPath } from 'node:url';
import { along, bearing } from '@turf/turf';
import { io } from 'socket.io-client';

const PORT = 3999;
const SERVER_URL = `http://localhost:${PORT}`;
const PHONE_AT_M = 975; // cars 10 to 16 wait behind this point, cars 1 to 9 ahead of it
const road = JSON.parse(readFileSync(new URL('../../shared/roads/demo-road.geojson', import.meta.url), 'utf8'));

const processes = [];
let dashboard;
let phone;
let phoneTimer;
let vehicles = [];
let phoneAlerts = [];
let hazards = [];
let clearedIds = [];

function run(folder, env) {
  const cwd = fileURLToPath(new URL(`../../${folder}`, import.meta.url));
  processes.push(spawn(process.execPath, ['src/index.js'], { cwd, env: { ...process.env, ...env }, stdio: 'ignore' }));
}

async function waitFor(description, check, timeoutMs) {
  const deadline = Date.now() + timeoutMs;
  while (!check()) {
    if (Date.now() > deadline) assert.fail(`timed out waiting for ${description}`);
    await new Promise((resolve) => setTimeout(resolve, 20));
  }
}

function phoneReport() {
  const here = along(road, PHONE_AT_M, { units: 'meters' });
  const next = along(road, PHONE_AT_M + 10, { units: 'meters' });
  const [lng, lat] = here.geometry.coordinates;
  return { vehicleId: 'v_phone', lat, lng, heading: (bearing(here, next) + 360) % 360, timestamp: new Date().toISOString() };
}

const command = (action, carNumber) => dashboard.emit('sim:command', { action, carNumber });
const carNumbers = (filter) =>
  vehicles
    .filter((vehicle) => vehicle.vehicleId.startsWith('sim_') && filter(vehicle))
    .map((vehicle) => Number(vehicle.vehicleId.slice(4)))
    .sort((a, b) => a - b);
const range = (from, to) => Array.from({ length: to - from + 1 }, (_, index) => from + index);

before(async () => {
  run('server', { PORT: String(PORT), CRASH_CONFIRM_MS: '2000' });
  run('simulator', { SERVER_URL, CAR_COUNT: '20', OPPOSITE_CAR_COUNT: '4', CAR_SPACING_M: '150' });

  dashboard = io(SERVER_URL);
  dashboard.on('connect', () => dashboard.emit('dashboard:join'));
  dashboard.on('vehicles:snapshot', (snapshot) => { vehicles = snapshot.vehicles; });
  dashboard.on('hazard:new', (hazard) => hazards.push(hazard));
  dashboard.on('hazard:cleared', ({ hazardId }) => clearedIds.push(hazardId));

  phone = io(SERVER_URL, { forceNew: true });
  phone.on('alert:ahead', (alert) => phoneAlerts.push(alert));
  phoneTimer = setInterval(() => phone.emit('location:update', { ...phoneReport(), speedKmh: 80 }), 500);

  await waitFor('20 cars and the phone', () => vehicles.length === 21, 15000);
});

beforeEach(async () => {
  command('reset');
  await waitFor('a clean start', () => vehicles.every((v) => v.alertLevel === null), 5000);
  phoneAlerts = [];
  hazards = [];
  clearedIds = [];
});

after(() => {
  clearInterval(phoneTimer);
  phone?.close();
  dashboard?.close();
  for (const child of processes) child.kill();
});

test('a simulated crash warns the phone and every car behind, and nobody else', async () => {
  command('crash', 5);
  await waitFor('the phone alert', () => phoneAlerts.length > 0, 2000);
  assert.equal(phoneAlerts[0].level, 'urgent');
  assert.equal(phoneAlerts[0].type, 'crash');
  assert.ok(Math.abs(phoneAlerts[0].distanceM - 675) < 10, `distance was ${phoneAlerts[0].distanceM}`);

  await waitFor('warned cars', () => carNumbers((v) => v.alertLevel !== null).length > 0, 2000);
  assert.deepEqual(carNumbers((v) => v.alertLevel !== null), range(6, 16));
});

test('a phone crash reaches the dashboard, and cars behind slow down', async () => {
  command('start');
  phone.emit('event:crash', { ...phoneReport(), peakG: 6, speedBefore: 80 });
  await waitFor('the hazard', () => hazards.length > 0, 2000);
  assert.equal(hazards[0].reportedBy, 'v_phone');

  await waitFor('warned cars', () => carNumbers((v) => v.alertLevel !== null).length > 0, 2000);
  const warned = carNumbers((v) => v.alertLevel !== null);
  assert.deepEqual(warned, range(10, 16));
  assert.deepEqual(phoneAlerts, [], 'the crashed phone must not be warned about itself');

  await waitFor('cars ahead to pass 40 km/h', () => carNumbers((v) => v.speedKmh > 40).length >= 9, 10000);
  const slow = carNumbers((v) => v.speedKmh <= 30);
  assert.deepEqual(slow, warned);
});

test('a crash is possible at first, then confirmed when nobody answers', async () => {
  command('crash', 5);
  await waitFor('both alerts', () => phoneAlerts.length > 1, 5000);
  assert.deepEqual(phoneAlerts.map(({ level, confirmed }) => [level, confirmed]), [['urgent', false], ['urgent', true]]);
  assert.deepEqual(hazards.map((hazard) => hazard.confirmed), [false, true]);
});

test('"I am OK" turns a crash into a stopped vehicle for everyone', async () => {
  phone.emit('event:crash', { ...phoneReport(), peakG: 6, speedBefore: 80 });
  phone.emit('event:driverOk', { vehicleId: 'v_phone' });
  await waitFor('the change', () => hazards.length > 1, 2000);
  await new Promise((resolve) => setTimeout(resolve, 3000));
  assert.deepEqual(hazards.map((hazard) => hazard.type), ['crash', 'stopped']);
});

test('a driver report warns cars behind, and a bad one is refused', async () => {
  const send = (body) =>
    fetch(`${SERVER_URL}/api/reports`, { method: 'POST', headers: { 'Content-Type': 'application/json' }, body: JSON.stringify(body) });
  const { timestamp, ...place } = phoneReport();
  const response = await send({ ...place, type: 'stopped' });
  assert.equal(response.status, 201);
  assert.equal((await response.json()).type, 'stopped');
  await waitFor('warned cars', () => carNumbers((v) => v.alertLevel !== null).length > 0, 2000);
  assert.deepEqual(carNumbers((v) => v.alertLevel !== null), range(10, 16));
  assert.equal((await send({ ...place, type: 'fog' })).status, 400);
  assert.equal((await send({ type: 'crash' })).status, 400);
});

test('warns on a road the server does not know', async () => {
  // Due east near Jaipur, far from the demo road.
  const spot = (metres) => ({ lat: 26.9, lng: 75.8 + metres / 99270, heading: 90, timestamp: new Date().toISOString() });
  const [crashed, behind, opposite] = Array.from({ length: 3 }, () => io(SERVER_URL, { forceNew: true }));
  const alerts = { behind: [], opposite: [] };
  behind.on('alert:ahead', (alert) => alerts.behind.push(alert));
  opposite.on('alert:ahead', (alert) => alerts.opposite.push(alert));
  for (let metres = 0; metres <= 900; metres += 30) {
    crashed.emit('location:update', { vehicleId: 'v_crashed', ...spot(metres), speedKmh: 80 });
  }
  behind.emit('location:update', { vehicleId: 'v_behind', ...spot(300), speedKmh: 80 });
  opposite.emit('location:update', { vehicleId: 'v_opposite', ...spot(300), heading: 270, speedKmh: 80 });
  await new Promise((resolve) => setTimeout(resolve, 500));
  crashed.emit('event:crash', { vehicleId: 'v_crashed', ...spot(900), peakG: 6, speedBefore: 80 });
  await waitFor('the alert', () => alerts.behind.length > 0, 2000);
  assert.equal(alerts.behind[0].level, 'urgent');
  assert.ok(Math.abs(alerts.behind[0].distanceM - 600) < 10, `distance was ${alerts.behind[0].distanceM}`);
  assert.deepEqual(alerts.opposite, []);
  for (const socket of [crashed, behind, opposite]) socket.close();
});

test('the API finds a hazard by map area, and clears it for everyone', async () => {
  command('crash', 5);
  await waitFor('the hazard', () => hazards.length > 0, 2000);
  const [{ hazardId, lat, lng }] = hazards;

  const idsIn = async (...bbox) => {
    const response = await fetch(`${SERVER_URL}/api/hazards?bbox=${bbox.join(',')}`);
    return (await response.json()).hazards.map((hazard) => hazard.hazardId);
  };
  assert.deepEqual(await idsIn(lng - 0.01, lat - 0.01, lng + 0.01, lat + 0.01), [hazardId]);
  assert.deepEqual(await idsIn(lng + 0.01, lat + 0.01, lng + 0.02, lat + 0.02), []);
  for (const bad of ['1,2,3', '1,2,3,x', '1,,3,4']) {
    assert.equal((await fetch(`${SERVER_URL}/api/hazards?bbox=${bad}`)).status, 400);
  }

  const clear = () => fetch(`${SERVER_URL}/api/hazards/${hazardId}/clear`, { method: 'POST' });
  const response = await clear();
  assert.equal(response.status, 200);
  assert.deepEqual(await response.json(), { hazardId, status: 'cleared' });
  await waitFor('hazard:cleared', () => clearedIds.includes(hazardId), 2000);
  assert.equal((await clear()).status, 404);
});

test('a crash far ahead on a planned route sends a heads-up, and the API checks its input', async () => {
  const post = (body) =>
    fetch(`${SERVER_URL}/api/trips`, { method: 'POST', headers: { 'Content-Type': 'application/json' }, body: JSON.stringify(body) });
  assert.equal((await post({ vehicleId: 'v_phone' })).status, 400);
  const preflight = await fetch(`${SERVER_URL}/api/trips`, { method: 'OPTIONS' });
  assert.equal(preflight.status, 204);
  assert.match(preflight.headers.get('access-control-allow-headers'), /Content-Type/);
  assert.equal((await fetch(`${SERVER_URL}/api/routes?from=28.3,77.56&to=north`)).status, 400);
  assert.equal((await fetch(`${SERVER_URL}/api/places?q=a`)).status, 400, 'too short to search');
  assert.equal((await fetch(`${SERVER_URL}/api/places?q=jewar&near=north`)).status, 400);

  const response = await post({ vehicleId: 'v_phone', from: [28.3, 77.56], to: [28.1, 77.6], routeLine: road.geometry });
  assert.equal(response.status, 201);
  const { tripId } = await response.json();
  phone.emit('trip:start', { vehicleId: 'v_phone', routeId: tripId });
  await new Promise((resolve) => setTimeout(resolve, 600));

  const here = along(road, 9000, { units: 'meters' });
  const [lng, lat] = here.geometry.coordinates;
  const heading = (bearing(here, along(road, 9010, { units: 'meters' })) + 360) % 360;
  const reporter = io(SERVER_URL, { forceNew: true });
  reporter.emit('event:crash', { vehicleId: 'v_far', lat, lng, heading, peakG: 6, speedBefore: 80, timestamp: new Date().toISOString() });
  await waitFor('the heads-up', () => phoneAlerts.length > 0, 2000);
  reporter.close();
  assert.equal(phoneAlerts[0].level, 'headsup');
  assert.match(phoneAlerts[0].message, /^Possible accident reported 8\.0 km ahead on your route\.$/);
  phone.emit('trip:end', { vehicleId: 'v_phone' });
});

test('SOS accepts a valid request only', async () => {
  const sos = (body) =>
    fetch(`${SERVER_URL}/api/sos`, { method: 'POST', headers: { 'Content-Type': 'application/json' }, body: JSON.stringify(body) });
  const valid = { vehicleId: 'v_phone', name: 'Ravi', lat: 28.2, lng: 77.56, emergencyContacts: ['family@example.com'], timestamp: new Date().toISOString() };
  const response = await sos(valid);
  assert.equal(response.status, 202);
  assert.deepEqual(await response.json(), { ok: true });
  for (const change of [{ emergencyContacts: [] }, { emergencyContacts: ['+911234567890'] }, { name: ' ' }, { lat: 'here' }]) {
    assert.equal((await sos({ ...valid, ...change })).status, 400, JSON.stringify(change));
  }
});
