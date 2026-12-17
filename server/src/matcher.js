import { bearing } from '@turf/turf';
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
