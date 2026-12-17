// The server hosts this page; add ?server=https://... when it is hosted elsewhere.
const serverUrl = new URLSearchParams(location.search).get('server') ?? location.origin;
const NORMAL_COLOUR = '#1e9e4a';

const statusText = document.getElementById('status');
const map = L.map('map').setView([28.2, 77.56], 12);
L.tileLayer('https://tile.openstreetmap.org/{z}/{x}/{y}.png', {
  maxZoom: 19,
  attribution: '&copy; <a href="https://www.openstreetmap.org/copyright">OpenStreetMap contributors</a>',
}).addTo(map);

const markers = new Map();
let hasFitted = false;

function createMarker(vehicle) {
  const marker = L.circleMarker([vehicle.lat, vehicle.lng], {
    radius: 7,
    color: '#fff',
    weight: 2,
    fillColor: NORMAL_COLOUR,
    fillOpacity: 1,
  }).addTo(map);
  // An element rather than a string, so a vehicleId is never treated as HTML.
  marker.label = document.createElement('span');
  marker.bindTooltip(marker.label);
  return marker;
}

function showVehicles(vehicles) {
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
    marker.label.textContent = `${vehicle.vehicleId}: ${Math.round(vehicle.speedKmh)} km/h`;
  }

  if (!hasFitted && vehicles.length > 0) {
    map.fitBounds(L.latLngBounds(vehicles.map(({ lat, lng }) => [lat, lng])), { padding: [40, 40], maxZoom: 15 });
    hasFitted = true;
  }
  statusText.textContent = `Live: ${vehicles.length} vehicles`;
}

const socket = io(serverUrl);
// Fires on reconnects too, so the dashboard rejoins its room.
socket.on('connect', () => socket.emit('dashboard:join'));
socket.on('disconnect', () => { statusText.textContent = 'Disconnected. Reconnecting…'; });
socket.on('connect_error', () => { statusText.textContent = `Cannot reach ${serverUrl}. Retrying…`; });
socket.on('vehicles:snapshot', ({ vehicles }) => showVehicles(vehicles));
