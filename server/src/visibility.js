import { config } from './config.js';

let category = config.defaultVisibility;

export function getVisibility() {
  return category;
}

export function setVisibility(newCategory) {
  category = newCategory;
}
