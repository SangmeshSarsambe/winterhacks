import { along, bearing, distance, length, lineString, nearestPointOnLine } from '@turf/turf';
import { config } from './config.js';
import { snapToRoad } from './roads.js';

// Smallest angle between two headings, so 350 and 10 are 20 apart.
export function angleBetween(a, b) {
  const difference = Math.abs(a - b) % 360;
  return Math.min(difference, 360 - difference);
}

// Vehicles approaching the hazard within maxDistanceM, with their distance to it along the road.
export function findVehiclesBehind(hazard, vehicles, maxDistanceM) {
  const hazardSnap = snapToRoad(hazard);
  if (!hazardSnap) return [];

  const matches = [];
  for (const vehicle of vehicles) {
    if (vehicle.vehicleId === hazard.reportedBy) continue;
    if (angleBetween(vehicle.heading, hazard.heading) >= config.maxHeadingDifferenceDeg) continue;

    const bearingToHazard = bearing([vehicle.lng, vehicle.lat], [hazard.lng, hazard.lat]);
    if (angleBetween(vehicle.heading, bearingToHazard) > config.maxBearingOffsetDeg) continue;

    const vehicleSnap = snapToRoad(vehicle);
    if (vehicleSnap?.roadId !== hazardSnap.roadId) continue;

    const distanceM = Math.abs(hazardSnap.alongM - vehicleSnap.alongM);
    if (distanceM <= maxDistanceM) matches.push({ vehicle, distanceM: Math.round(distanceM) });
  }
  return matches;
}

// Vehicles coming up the path that led to the hazard, with their distance along it. Works on any road.
// path is the [lng, lat] points the reporting vehicle drove, oldest first.
export function findVehiclesOnPath(hazard, vehicles, path, maxDistanceM) {
  const end = [hazard.lng, hazard.lat];
  const points = path.filter((point) => distance(point, end, { units: 'meters' }) > 1);
  if (points.length === 0) return [];
  const line = lineString([...points, end]);
  const lengthM = length(line, { units: 'meters' });

  const matches = [];
  for (const vehicle of vehicles) {
    const alongM = snapToLine(line, vehicle);
    if (alongM === null || lengthM - alongM > maxDistanceM) continue;
    const roadHeading = bearing(
      along(line, Math.max(0, alongM - 10), { units: 'meters' }),
      along(line, alongM + 10, { units: 'meters' }),
    );
    if (angleBetween(vehicle.heading, roadHeading) >= config.maxHeadingDifferenceDeg) continue;
    // Just past the hazard also snaps to the end of the path.
    const bearingToHazard = bearing([vehicle.lng, vehicle.lat], end);
    if (lengthM - alongM < config.maxSnapDistanceM && angleBetween(roadHeading, bearingToHazard) > 90) continue;
    matches.push({ vehicle, distanceM: Math.round(lengthM - alongM) });
  }
  return matches;
}

// Vehicles heading straight for the hazard. For when the path to it is unknown or short.
export function findVehiclesStraightBehind(hazard, vehicles, maxDistanceM) {
  const matches = [];
  for (const vehicle of vehicles) {
    if (angleBetween(vehicle.heading, hazard.heading) >= config.maxHeadingDifferenceDeg) continue;
    const from = [vehicle.lng, vehicle.lat];
    const to = [hazard.lng, hazard.lat];
    const distanceM = distance(from, to, { units: 'meters' });
    const offset = angleBetween(vehicle.heading, bearing(from, to));
    if (distanceM > maxDistanceM || offset > config.maxBearingOffsetDeg) continue;
    const sidewaysM = distanceM * Math.sin((offset * Math.PI) / 180);
    if (sidewaysM <= config.maxSnapDistanceM) matches.push({ vehicle, distanceM: Math.round(distanceM) });
  }
  return matches;
}

// Where a point is along a route line, or null when it is off the route.
function snapToLine(line, { lat, lng }) {
  const { lineDistance, pointDistance } = nearestPointOnLine(line, [lng, lat], { units: 'meters' }).properties;
  return pointDistance > config.maxSnapDistanceM ? null : lineDistance;
}

// Vehicles with a planned route that passes the hazard further on, however far, going its way.
// getRouteLine(routeId) returns the route's GeoJSON LineString.
export function findVehiclesOnRoute(hazard, vehicles, getRouteLine) {
  const matches = [];
  for (const vehicle of vehicles) {
    const line = vehicle.routeId && getRouteLine(vehicle.routeId);
    if (!line) continue;
    const hazardAlongM = snapToLine(line, hazard);
    const vehicleAlongM = snapToLine(line, vehicle);
    if (hazardAlongM === null || vehicleAlongM === null || hazardAlongM <= vehicleAlongM) continue;

    const routeHeading = bearing(
      along(line, hazardAlongM, { units: 'meters' }),
      along(line, hazardAlongM + 10, { units: 'meters' }),
    );
    if (angleBetween(routeHeading, hazard.heading) >= config.maxHeadingDifferenceDeg) continue;
    matches.push({ vehicle, distanceM: Math.round(hazardAlongM - vehicleAlongM) });
  }
  return matches;
}
