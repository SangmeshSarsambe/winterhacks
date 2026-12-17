import { config } from './config.js';

let category = config.defaultVisibility;

export function getVisibility() {
  return { category, warnDistanceM: config.warnDistanceM[category] };
}

export function setVisibility(newCategory) {
  category = newCategory;
}
