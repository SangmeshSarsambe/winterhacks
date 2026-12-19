import { config } from './config.js';

// Live warnings work from memory. This keeps a copy in the database, so hazards and planned routes
// survive a restart. Saving runs in the background: a slow or missing database never delays a warning.
const providers = {
  memory: () => import('./providers/memoryDb.js'),
  dynamodb: () => import('./providers/dynamoDb.js'),
};
if (!providers[config.dbProvider]) throw new Error(`Unknown DB "${config.dbProvider}"`);
const provider = await providers[config.dbProvider]();

// One change at a time, so an older one can never overwrite a newer one.
let queue = Promise.resolve();
function inBackground(what, change) {
  queue = queue.then(change).catch((problem) => console.error(`[store] could not ${what}: ${problem.message}`));
}

async function load(what, read) {
  try {
    return await read();
  } catch (problem) {
    console.error(`[store] could not load ${what}, starting without them: ${problem.message}`);
    return [];
  }
}

export function saveHazard(entry) {
  const copy = { ...entry, reporters: new Set(entry.reporters) }; // as it is now
  inBackground(`save ${entry.hazard.hazardId}`, () => provider.putHazard(copy));
}

export function deleteHazard(hazardId) {
  inBackground(`delete ${hazardId}`, () => provider.deleteHazard(hazardId));
}

export function saveTrip(trip) {
  const copy = { ...trip };
  inBackground(`save ${trip.tripId}`, () => provider.putTrip(copy));
}

export const loadHazards = () => load('hazards', provider.getHazards);
export const loadTrips = () => load('trips', provider.getTrips);
