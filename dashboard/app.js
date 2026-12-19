// The server hosts this page; add ?server=https://... when it is hosted elsewhere.
const serverUrl = new URLSearchParams(location.search).get('server') ?? location.origin;
// Cars are drawn this far behind live, so there is always a newer position to glide towards.
// Covers one location update plus one snapshot, each about a second apart.
const PLAYBACK_DELAY_MS = 2000;
const MAX_SLIDE_M = 500; // longer moves, such as a reset, jump instead of sliding
const STOPPED_BELOW_KMH = 5; // a car that drives on after braking is no longer shown as stopped
const KEEP_LEFT_PX = 10; // keeps the two directions apart when zoomed out
const START_TIMEOUT_MS = 5000; // the simulator normally answers within a second
const labelOf = ({ type, confirmed }) =>
  type === 'stopped' ? 'Vehicle stopped' : confirmed ? 'Accident' : 'Possible accident';

const startButton = document.getElementById('start');
const simState = document.getElementById('sim-state');
const statusText = document.getElementById('status');
const warnedCount = document.getElementById('warned-count');
const warnedTime = document.getElementById('warned-time');
const carSelect = document.getElementById('car');
const map = L.map('map', { zoomControl: false }).setView([28.2, 77.56], 12);
L.control.zoom({ position: 'topright' }).addTo(map);
L.tileLayer('https://tile.openstreetmap.org/{z}/{x}/{y}.png', {
  maxZoom: 19,
  attribution: '&copy; <a href="https://www.openstreetmap.org/copyright">OpenStreetMap contributors</a>',
}).addTo(map);

const cars = new Map(); // vehicleId -> { marker, dot, track }, where track is [{ time, latLng }]
const hazards = new Map(); // hazardId -> { hazard, marker, reporters }
let hasFitted = false;
let zooming = false;
let clockOffsetMs = Infinity; // browser clock minus server clock
let startPressedAt = null; // set until the cars move
let hazardSeenAt = null; // set until the next snapshot shows who was warned

// Simulated cars are called sim_1, sim_2... and can be controlled here. Phones cannot.
const simCarNumber = (vehicleId) => /^sim_(\d+)$/.exec(vehicleId)?.[1] ?? null;

// Leaflet rounds markers to whole pixels, which makes slow cars move in visible steps.
const SmoothMarker = L.Marker.extend({
  update() {
    if (this._icon && this._map) this._setPos(this._map.project(this._latlng).subtract(this._map.getPixelOrigin()));
    return this;
  },
});

// Labels go on the outer side of the road, away from the other carriageway.
const isNorthbound = (heading) => heading < 90 || heading > 270;

// Draws an element slightly to the driver's left, like traffic in India.
function keepLeft(element, heading) {
  const left = ((heading - 90) * Math.PI) / 180;
  element.style.translate = `${Math.sin(left) * KEEP_LEFT_PX}px ${-Math.cos(left) * KEEP_LEFT_PX}px`;
}

function createCar(vehicle) {
  const carNumber = simCarNumber(vehicle.vehicleId);
  const dot = document.createElement('div');
  dot.textContent = carNumber ?? 'App';
  const speed = document.createElement('span');
  dot.append(speed);
  const marker = new SmoothMarker([vehicle.lat, vehicle.lng], {
    icon: L.divIcon({ html: dot, className: '', iconSize: [24, 24] }),
    title: carNumber ? `Select car ${carNumber}` : 'A phone running the app',
    zIndexOffset: carNumber ? 0 : 1000,
  }).addTo(map);
  if (carNumber) {
    marker.on('click', () => selectCar(carNumber));
    addCarOption(carNumber);
  }
  return { marker, dot, speed, track: [] };
}

function addCarOption(carNumber) {
  if ([...carSelect.options].some((option) => option.value === carNumber)) return;
  const next = [...carSelect.options].find((option) => Number(option.value) > Number(carNumber)) ?? null;
  carSelect.add(new Option(`Car ${carNumber}`, carNumber), next);
  if (carNumber === '5') selectCar('5'); // a good first choice: plenty of cars behind it
}

function selectCar(carNumber) {
  carSelect.value = carNumber;
  markSelectedCar();
}

function markSelectedCar() {
  for (const [vehicleId, { dot }] of cars) dot.classList.toggle('selected', simCarNumber(vehicleId) === carSelect.value);
}

function showHazard(hazard) {
  // A merged hazard names only its latest reporter, so remember the earlier ones.
  const reporters = new Set(hazards.get(hazard.hazardId)?.reporters).add(hazard.reportedBy);
  removeHazard(hazard.hazardId);
  const ring = document.createElement('div');
  ring.className = hazard.confirmed ? 'hazard' : 'hazard possible';
  keepLeft(ring, hazard.heading);
  const marker = L.marker([hazard.lat, hazard.lng], {
    icon: L.divIcon({ html: ring, className: '', iconSize: [80, 80] }),
    interactive: false,
    zIndexOffset: -1000,
  })
    .bindTooltip(labelOf(hazard), {
      permanent: true,
      // The other side of the road from the speeds.
      direction: isNorthbound(hazard.heading) ? 'right' : 'left',
      offset: [isNorthbound(hazard.heading) ? 24 : -24, 0],
    })
    .addTo(map);
  hazards.set(hazard.hazardId, { hazard, marker, reporters });
}

function removeHazard(hazardId) {
  hazards.get(hazardId)?.marker.remove();
  hazards.delete(hazardId);
}

function showWarnedCount(vehicles) {
  if (hazardSeenAt === null) return;
  const warned = vehicles.filter((vehicle) => vehicle.alertLevel === 'urgent').length;
  const seconds = ((performance.now() - hazardSeenAt) / 1000).toFixed(1);
  warnedCount.textContent = warned;
  warnedTime.textContent = `in ${seconds} s`;
  hazardSeenAt = null;
}

// Shows what the simulated cars are really doing, so Start has a visible result.
function showSimState(vehicles) {
  const speeds = vehicles.filter(({ vehicleId }) => simCarNumber(vehicleId)).map(({ speedKmh }) => speedKmh);
  const driving = speeds.filter((speed) => speed >= STOPPED_BELOW_KMH);
  if (driving.length > 0) startPressedAt = null;
  const starting = startPressedAt !== null && performance.now() - startPressedAt < START_TIMEOUT_MS;

  startButton.disabled = speeds.length === 0 || driving.length > 0 || starting;
  startButton.textContent = driving.length > 0 ? 'Running' : starting ? 'Starting…' : 'Start';
  if (speeds.length === 0) {
    simState.textContent = 'No simulated cars. Run npm start in the simulator folder.';
  } else if (driving.length > 0) {
    const average = Math.round(driving.reduce((sum, speed) => sum + speed, 0) / driving.length);
    simState.textContent = `${driving.length} of ${speeds.length} driving, average ${average} km/h`;
  } else if (starting) {
    simState.textContent = 'Starting the cars…';
  } else if (startPressedAt !== null) {
    simState.textContent = 'The cars did not start. Check the simulator, then try again.';
  } else {
    simState.textContent = `${speeds.length} cars ready. Press Start.`;
  }
}

function addToTrack(track, vehicle) {
  const time = Date.parse(vehicle.updatedAt);
  const latLng = L.latLng(vehicle.lat, vehicle.lng);
  const last = track.at(-1);
  if (last && time <= last.time) return;
  if (last && map.distance(last.latLng, latLng) > MAX_SLIDE_M) track.length = 0;
  track.push({ time, latLng });
}

// How much of the map the floating controls cover. On small screens they sit below it.
function controlsWidth() {
  return matchMedia('(max-width: 720px)').matches ? 40 : 330;
}

function showVehicles(vehicles) {
  for (const vehicle of vehicles) {
    clockOffsetMs = Math.min(clockOffsetMs, Date.now() - Date.parse(vehicle.updatedAt));
  }
  const stoppedIds = new Set([...hazards.values()].flatMap(({ reporters }) => [...reporters]));
  const activeIds = new Set(vehicles.map((vehicle) => vehicle.vehicleId));
  for (const [vehicleId, { marker }] of cars) {
    if (!activeIds.has(vehicleId)) {
      marker.remove();
      cars.delete(vehicleId);
    }
  }

  for (const vehicle of vehicles) {
    if (!cars.has(vehicle.vehicleId)) cars.set(vehicle.vehicleId, createCar(vehicle));
    const car = cars.get(vehicle.vehicleId);
    const stopped = stoppedIds.has(vehicle.vehicleId) && vehicle.speedKmh < STOPPED_BELOW_KMH;
    const state = stopped ? 'stopped' : (vehicle.alertLevel ?? 'normal');
    car.dot.className = `car ${state}`;
    car.dot.classList.toggle('app', simCarNumber(vehicle.vehicleId) === null);
    if (stopped) car.marker.setZIndexOffset(2000); // never hidden under passing cars
    else car.marker.setZIndexOffset(simCarNumber(vehicle.vehicleId) ? 0 : 1000);

    car.speed.textContent = `${Math.round(vehicle.speedKmh)} km/h`;
    car.speed.className = isNorthbound(vehicle.heading) ? 'speed west' : 'speed';
    keepLeft(car.dot, vehicle.heading);
    addToTrack(car.track, vehicle);
  }
  markSelectedCar();

  if (!hasFitted && vehicles.length > 0) {
    map.fitBounds(L.latLngBounds(vehicles.map(({ lat, lng }) => [lat, lng])), {
      paddingTopLeft: [controlsWidth(), 40],
      paddingBottomRight: [60, 80],
      maxZoom: 15,
    });
    hasFitted = true;
  }
  statusText.textContent = `Live: ${vehicles.length} ${vehicles.length === 1 ? 'vehicle' : 'vehicles'}`;
  showSimState(vehicles);
  showWarnedCount(vehicles);
}

// Where a car was at the given server time, gliding between known positions.
function positionAt(track, time) {
  while (track.length > 1 && track[1].time <= time) track.shift();
  const [from, to] = track;
  if (!to || time <= from.time) return from.latLng;
  const progress = (time - from.time) / (to.time - from.time);
  return [
    from.latLng.lat + (to.latLng.lat - from.latLng.lat) * progress,
    from.latLng.lng + (to.latLng.lng - from.latLng.lng) * progress,
  ];
}

function animate() {
  if (!zooming) {
    const time = Date.now() - clockOffsetMs - PLAYBACK_DELAY_MS;
    for (const { marker, track } of cars.values()) marker.setLatLng(positionAt(track, time));
  }
  requestAnimationFrame(animate);
}
// Leaflet moves the markers itself while zooming.
map.on('zoomstart', () => { zooming = true; });
map.on('zoomend', () => { zooming = false; });
requestAnimationFrame(animate);

const socket = io(serverUrl);
// Fires on reconnects too, so the dashboard rejoins its room and drops old hazards.
socket.on('connect', async () => {
  socket.emit('dashboard:join');
  const response = await fetch(`${serverUrl}/api/hazards`);
  const active = (await response.json()).hazards;
  for (const hazardId of [...hazards.keys()]) removeHazard(hazardId);
  for (const hazard of active) showHazard(hazard);
});
socket.on('disconnect', () => {
  statusText.textContent = 'Disconnected. Reconnecting…';
  simState.textContent = 'Waiting for the server…';
  startButton.disabled = true;
});
socket.on('connect_error', () => { statusText.textContent = `Cannot reach ${serverUrl}. Retrying…`; });
socket.on('vehicles:snapshot', ({ vehicles }) => showVehicles(vehicles));
socket.on('hazard:new', (hazard) => {
  const known = hazards.has(hazard.hazardId);
  showHazard(hazard);
  if (!known) hazardSeenAt = performance.now();
});
socket.on('hazard:cleared', ({ hazardId }) => removeHazard(hazardId));

carSelect.addEventListener('change', markSelectedCar);

document.getElementById('controls').addEventListener('submit', (event) => {
  event.preventDefault();
  const action = event.submitter.value;
  if (action === 'start') {
    socket.emit('sim:command', { action });
    startPressedAt = performance.now();
    startButton.disabled = true;
    startButton.textContent = 'Starting…';
    simState.textContent = 'Starting the cars…';
  } else if (action === 'reset') {
    socket.emit('sim:command', { action });
    startPressedAt = null;
    warnedCount.textContent = '0';
    warnedTime.textContent = 'No incident yet';
    hasFitted = false; // show the cars at their starting positions again
  } else {
    socket.emit('sim:command', { action, carNumber: Number(carSelect.value) });
  }
});

// A little snow in the header.
const snow = document.getElementById('snow');
for (let i = 0; i < 40; i += 1) {
  const flake = document.createElement('i');
  const size = 2 + Math.random() * 4;
  flake.style.cssText = `left: ${Math.random() * 100}%; width: ${size}px; height: ${size}px; animation-duration: ${6 + Math.random() * 8}s; animation-delay: ${-Math.random() * 14}s`;
  snow.append(flake);
}
