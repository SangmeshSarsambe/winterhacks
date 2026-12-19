// Runs the real server against a pretend AWS: DynamoDB tables and SES in memory.
import assert from 'node:assert/strict';
import { spawn } from 'node:child_process';
import { createServer } from 'node:http';
import { after, afterEach, before, beforeEach, test } from 'node:test';
import { fileURLToPath } from 'node:url';

const PORT = 3997;
const SERVER_URL = `http://localhost:${PORT}`;
const KEYS = { 'test-hazards': 'hazardId', 'test-trips': 'tripId' };

let tables;
let emails;
let rejectedAddresses;
let aws;
let awsUrl;
let server;
let output;

async function pretendAws(req, res) {
  let text = '';
  for await (const chunk of req) text += chunk;
  const body = JSON.parse(text || '{}');
  const reply = (status, answer) => {
    res.writeHead(status, { 'Content-Type': 'application/x-amz-json-1.0' });
    res.end(JSON.stringify(answer));
  };
  if (req.url.startsWith('/v2/email/outbound-emails')) {
    const [address] = body.Destination.ToAddresses;
    if (rejectedAddresses.includes(address)) return reply(400, { __type: 'MessageRejected', message: 'Email address is not verified.' });
    emails.push(body);
    return reply(200, { MessageId: 'm_1' });
  }
  const table = tables[body.TableName];
  const key = KEYS[body.TableName];
  const action = req.headers['x-amz-target'].split('.')[1];
  if (action === 'PutItem') table.set(body.Item[key].S, body.Item);
  if (action === 'DeleteItem') table.delete(body.Key[key].S);
  reply(200, action === 'Scan' ? { Items: [...table.values()], Count: table.size } : {});
}

async function waitFor(description, check, timeoutMs = 8000) {
  const deadline = Date.now() + timeoutMs;
  while (!(await check())) {
    if (Date.now() > deadline) assert.fail(`timed out waiting for ${description}\n${output}`);
    await new Promise((resolve) => setTimeout(resolve, 20));
  }
}

async function startServer(env = {}) {
  output = '';
  server = spawn(process.execPath, ['src/index.js'], {
    cwd: fileURLToPath(new URL('..', import.meta.url)),
    env: {
      ...process.env,
      PORT: String(PORT),
      DB: 'dynamodb',
      HAZARDS_TABLE: 'test-hazards',
      TRIPS_TABLE: 'test-trips',
      NOTIFY_PROVIDER: 'ses',
      SES_FROM: 'sos@example.com',
      AWS_REGION: 'ap-southeast-2',
      AWS_ACCESS_KEY_ID: 'test',
      AWS_SECRET_ACCESS_KEY: 'test',
      AWS_ENDPOINT_URL_DYNAMODB: awsUrl,
      AWS_ENDPOINT_URL_SESV2: awsUrl,
      ...env,
    },
  });
  server.stdout.on('data', (data) => { output += data; });
  server.stderr.on('data', (data) => { output += data; });
  await waitFor('the server', () => output.includes('[server] listening'), 25000);
}

async function stopServer() {
  if (server.exitCode !== null || server.signalCode !== null) return;
  const stopped = new Promise((resolve) => server.once('exit', resolve));
  server.kill();
  await stopped;
}

const post = (path, body) =>
  fetch(SERVER_URL + path, { method: 'POST', headers: { 'Content-Type': 'application/json' }, body: JSON.stringify(body) });
const report = { vehicleId: 'v_1', type: 'crash', lat: 28.2, lng: 77.56, heading: 135 };
const trip = {
  vehicleId: 'v_1',
  from: [28.2, 77.5],
  to: [28.3, 77.6],
  routeLine: { type: 'LineString', coordinates: Array.from({ length: 20000 }, (_, i) => [77.5 + i / 200000, 28.2 + i / 200000]) },
};
const sos = (emergencyContacts) => ({
  vehicleId: 'v_1', name: 'Ravi', lat: 28.2, lng: 77.56, emergencyContacts, timestamp: '2026-12-20T06:00:00.000Z',
});

before(async () => {
  aws = createServer(pretendAws);
  await new Promise((resolve) => aws.listen(0, resolve));
  awsUrl = `http://localhost:${aws.address().port}`;
});
beforeEach(() => {
  tables = { 'test-hazards': new Map(), 'test-trips': new Map() };
  emails = [];
  rejectedAddresses = [];
});
afterEach(stopServer);
after(() => {
  aws.closeAllConnections();
  aws.close();
});

test('hazards and planned routes survive a restart, and cleared hazards stay gone', async () => {
  await startServer();
  const hazard = await (await post('/api/reports', report)).json();
  assert.equal((await post('/api/trips', trip)).status, 201);
  await waitFor('both to be saved', () => tables['test-hazards'].size === 1 && tables['test-trips'].size === 1);
  const [savedTrip] = tables['test-trips'].values();
  assert.ok(savedTrip.route.B.length < 400_000, 'a long route fits in one item');
  assert.ok(Number(savedTrip.expireAt.N) > Date.now() / 1000);

  await stopServer();
  await startServer();
  assert.match(output, /restored 1 hazards and 1 trips/);
  assert.deepEqual((await (await fetch(`${SERVER_URL}/api/hazards`)).json()).hazards, [hazard]);

  // A second car still counts as a second witness after the restart.
  const again = await (await post('/api/reports', { ...report, vehicleId: 'v_2' })).json();
  assert.equal(again.hazardId, hazard.hazardId);
  assert.equal(again.confirmed, true);

  assert.equal((await post(`/api/hazards/${hazard.hazardId}/clear`)).status, 200);
  await waitFor('the hazard to be deleted', () => tables['test-hazards'].size === 0);
});

test('warnings still work when the database cannot be reached', async () => {
  await startServer({ AWS_ENDPOINT_URL_DYNAMODB: 'http://localhost:1' });
  const startedAt = Date.now();
  assert.equal((await post('/api/reports', report)).status, 201);
  assert.ok(Date.now() - startedAt < 1000, 'the report did not wait for the database');
  await waitFor('the problem to be logged', () => output.includes('[store] could not save'));
  assert.equal((await (await fetch(`${SERVER_URL}/api/hazards`)).json()).hazards.length, 1);
});

test('the SOS is emailed to each contact, and fails only when nobody could be emailed', async () => {
  rejectedAddresses = ['new@example.com'];
  await startServer();
  assert.equal((await post('/api/sos', sos(['a@example.com', 'new@example.com']))).status, 202);
  assert.equal(emails.length, 1);
  assert.equal(emails[0].FromEmailAddress, 'sos@example.com');
  assert.deepEqual(emails[0].Destination.ToAddresses, ['a@example.com']);
  assert.match(emails[0].Content.Simple.Subject.Data, /Ravi may have been in a crash/);
  assert.match(emails[0].Content.Simple.Body.Text.Data, /mlat=28\.2&mlon=77\.56/);

  assert.equal((await post('/api/sos', sos(['new@example.com']))).status, 502);
});
