import { along, bearing, nearestPointOnLine } from '@turf/turf';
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
