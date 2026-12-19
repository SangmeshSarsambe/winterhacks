import { gunzipSync, gzipSync } from 'node:zlib';
import { DynamoDBClient } from '@aws-sdk/client-dynamodb';
import { DeleteCommand, DynamoDBDocumentClient, paginateScan, PutCommand } from '@aws-sdk/lib-dynamodb';
import { config } from '../config.js';

const client = DynamoDBDocumentClient.from(
  new DynamoDBClient({
    region: config.awsRegion,
    requestHandler: { connectionTimeout: 3000, requestTimeout: 5000 },
  }),
);

// DynamoDB deletes items by itself some time after expireAt, in seconds.
const inSeconds = (ms) => Math.ceil(ms / 1000);

async function scan(table) {
  const items = [];
  for await (const page of paginateScan({ client }, { TableName: table })) items.push(...page.Items);
  return items.filter((item) => item.expireAt > Date.now() / 1000);
}

export async function putHazard({ hazard, reporters, ...details }) {
  const Item = {
    ...hazard,
    details: { ...details, reporters: [...reporters] },
    expireAt: inSeconds(Date.parse(hazard.expiresAt)),
  };
  await client.send(new PutCommand({ TableName: config.hazardsTable, Item }));
}

export async function deleteHazard(hazardId) {
  await client.send(new DeleteCommand({ TableName: config.hazardsTable, Key: { hazardId } }));
}

export async function getHazards() {
  return (await scan(config.hazardsTable)).map(({ details, expireAt, ...hazard }) => ({
    ...details,
    hazard,
    reporters: new Set(details.reporters),
  }));
}

// Long routes are compressed to stay under DynamoDB's 400 KB limit.
export async function putTrip({ routeLine, ...trip }) {
  const Item = {
    ...trip,
    route: gzipSync(JSON.stringify(routeLine)),
    expireAt: inSeconds(Date.parse(trip.startedAt) + config.tripLifetimeMs),
  };
  await client.send(new PutCommand({ TableName: config.tripsTable, Item }));
}

export async function getTrips() {
  return (await scan(config.tripsTable)).map(({ route, expireAt, ...trip }) => ({
    ...trip,
    routeLine: JSON.parse(gunzipSync(route)),
  }));
}
