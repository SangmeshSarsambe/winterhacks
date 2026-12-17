// The server hosts this page; add ?server=https://... when it is hosted elsewhere.
const serverUrl = new URLSearchParams(location.search).get('server') ?? location.origin;
const COLOURS = { normal: '#1e9e4a', headsup: '#f2b705', reminder: '#f2b705', urgent: '#d92020', stopped: '#111' };

const statusText = document.getElementById('status');
const counterText = document.getElementById('counter');
const visibilitySelect = document.getElementById('visibility');
const map = L.map('map').setView([28.2, 77.56], 12);
L.tileLayer('https://tile.openstreetmap.org/{z}/{x}/{y}.png', {
  maxZoom: 19,
  attribution: '&copy; <a href="https://www.openstreetmap.org/copyright">OpenStreetMap contributors</a>',
}).addTo(map);

const markers = new Map();
const hazards = new Map();
let hasFitted = false;
let hazardSeenAt = null; // set until the next snapshot shows who was warned

function createMarker(vehicle) {
  const marker = L.circleMarker([vehicle.lat, vehicle.lng], {
    radius: 7,
    color: '#fff',
    weight: 2,
    fillOpacity: 1,
  }).addTo(map);
  // An element rather than a string, so a vehicleId is never treated as HTML.
  marker.label = document.createElement('span');
  marker.bindTooltip(marker.label);
  return marker;
}

function showWarnedCount(vehicles) {
  if (hazardSeenAt === null) return;
  const warned = vehicles.filter((vehicle) => vehicle.alertLevel === 'urgent').length;
  const seconds = ((performance.now() - hazardSeenAt) / 1000).toFixed(1);
  counterText.textContent = `${warned} ${warned === 1 ? 'vehicle' : 'vehicles'} warned in ${seconds} s`;
  hazardSeenAt = null;
}

function showVehicles(vehicles) {
  const stoppedIds = new Set([...hazards.values()].map((hazard) => hazard.reportedBy));
  const activeIds = new Set(vehicles.map((vehicle) => vehicle.vehicleId));
  for (const [vehicleId, marker] of markers) {
    if (!activeIds.has(vehicleId)) {
      marker.remove();
      markers.delete(vehicleId);
    }
  }

  for (const vehicle of vehicles) {
    if (!markers.has(vehicle.vehicleId)) markers.set(vehicle.vehicleId, createMarker(vehicle));
    const marker = markers.get(vehicle.vehicleId);
    marker.setLatLng([vehicle.lat, vehicle.lng]);
    const state = stoppedIds.has(vehicle.vehicleId) ? 'stopped' : (vehicle.alertLevel ?? 'normal');
    marker.setStyle({ fillColor: COLOURS[state] });
    if (state === 'stopped') marker.bringToFront(); // never hidden under passing cars
    marker.label.textContent = `${vehicle.vehicleId}: ${Math.round(vehicle.speedKmh)} km/h`;
  }

  if (!hasFitted && vehicles.length > 0) {
    map.fitBounds(L.latLngBounds(vehicles.map(({ lat, lng }) => [lat, lng])), { padding: [40, 40], maxZoom: 15 });
    hasFitted = true;
  }
  statusText.textContent = `Live: ${vehicles.length} vehicles`;
  showWarnedCount(vehicles);
}

const socket = io(serverUrl);
// Fires on reconnects too, so the dashboard rejoins its room and drops old hazards.
socket.on('connect', async () => {
  socket.emit('dashboard:join');
  const response = await fetch(`${serverUrl}/api/hazards`);
  const active = (await response.json()).hazards;
  hazards.clear();
  for (const hazard of active) hazards.set(hazard.hazardId, hazard);
});
socket.on('disconnect', () => { statusText.textContent = 'Disconnected. Reconnecting…'; });
socket.on('connect_error', () => { statusText.textContent = `Cannot reach ${serverUrl}. Retrying…`; });
socket.on('vehicles:snapshot', ({ vehicles }) => showVehicles(vehicles));
socket.on('hazard:new', (hazard) => {
  hazards.set(hazard.hazardId, hazard);
  hazardSeenAt = performance.now();
});
socket.on('hazard:cleared', ({ hazardId }) => hazards.delete(hazardId));

socket.on('visibility:changed', ({ category, warnDistanceM }) => {
  visibilitySelect.value = category;
  document.getElementById('warn-distance').textContent = `Warns within ${warnDistanceM} m`;
});
visibilitySelect.addEventListener('change', () => socket.emit('visibility:set', { category: visibilitySelect.value }));

document.getElementById('controls').addEventListener('submit', (event) => {
  event.preventDefault();
  const action = event.submitter.value;
  if (action === 'reset') {
    socket.emit('sim:command', { action });
    counterText.textContent = '';
    hasFitted = false; // show the cars at their starting positions again
  } else {
    socket.emit('sim:command', { action, carNumber: document.getElementById('car-number').valueAsNumber });
  }
});
