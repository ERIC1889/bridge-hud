import { FOLD_IDS } from './fold.js';

// A unit is dragged by its title. A press that moves less than this is still the click that folds it.
export const DRAG_START_PX = 5;
// No offset is larger than this many em: a screen is 100 em wide. The app's store has the same limit.
export const REACH_EM = 200;

const round = (n) => Math.round(n * 100) / 100;
const reach = (n) => Math.min(Math.max(n, -REACH_EM), REACH_EM);

// Anything in, { id: { x, y } } out: known units only, two finite numbers each (em), rounded and within reach.
// A unit at its own place is left out.
export function cleanMoved(value) {
  const out = {};
  if (!value || typeof value !== 'object' || Array.isArray(value)) return out;
  for (const id of FOLD_IDS) {
    const o = Object.hasOwn(value, id) ? value[id] : null;
    if (!o || typeof o.x !== 'number' || typeof o.y !== 'number' || !Number.isFinite(o.x) || !Number.isFinite(o.y)) continue;
    const x = round(reach(o.x)), y = round(reach(o.y));
    if (x !== 0 || y !== 0) out[id] = { x, y };
  }
  return out;
}

// Where a unit that was at `start` (em) is after the pointer carried it (dx, dy) pixels.
export function movedBy(start, dx, dy, fontPx) {
  return { x: round(start.x + dx / fontPx), y: round(start.y + dy / fontPx) };
}

// How far the pointer may carry the title whose box was `box` at the press: the title stays inside `bounds`,
// so a unit can always be taken hold of again.
export function clampDelta(dx, dy, box, bounds) {
  return {
    x: Math.min(Math.max(dx, bounds.left - box.left), bounds.right - box.right),
    y: Math.min(Math.max(dy, bounds.top - box.top), bounds.bottom - box.bottom),
  };
}
