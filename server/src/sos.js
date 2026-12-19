import { config } from './config.js';

const providers = {
  console: () => import('./providers/consoleNotifier.js'),
  ses: () => import('./providers/sesNotifier.js'),
};
if (!providers[config.notifyProvider]) throw new Error(`Unknown NOTIFY_PROVIDER "${config.notifyProvider}"`);
const provider = await providers[config.notifyProvider]();

// Tells the emergency contacts where the crash happened.
export async function sendSos({ name, lat, lng, emergencyContacts, timestamp }) {
  const map = `https://www.openstreetmap.org/?mlat=${lat}&mlon=${lng}#map=17/${lat}/${lng}`;
  await provider.notify({
    to: emergencyContacts,
    subject: `${name} may have been in a crash`,
    text:
      `Dhundh Kavach detected a crash on ${name}'s phone at ${timestamp}, and nobody answered "Are you OK?" within 10 seconds.\n` +
      `Location: ${map}\n` +
      'Try calling them. If you cannot reach them, call 112.',
  });
}
