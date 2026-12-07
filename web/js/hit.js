import { post } from './bridge.js';
import { isVisible, onVisible } from './visibility.js';

const DEBOUNCE_MS = 100;

function measure(selector) {
  return [...document.querySelectorAll(selector)].map((el) => {
    const r = el.getBoundingClientRect();
    return { x: r.left, y: r.top, w: r.width, h: r.height };
  }).filter((r) => r.w > 0 && r.h > 0);
}

let last = '';
function send() {
  const hit = measure('[data-hit]');
  const paint = measure('.unit, [data-reader], .rail');
  const key = JSON.stringify([hit, paint]);
  if (key === last) return;
  last = key;
  post({ type: 'hit', rects: hit });
  post({ type: 'paint', rects: paint });
}

// Text changes and attribute writes inside SVG (the core's token arc) never move a measured box.
function canMoveRect(record) {
  return record.type === 'childList' || !record.target.closest('svg');
}

let timer = null;
function schedule() {
  if (timer !== null || !isVisible()) return;
  timer = setTimeout(() => { timer = null; send(); }, DEBOUNCE_MS);
}

// Reports clickable ([data-hit]) and painted regions (the units with their plates, the reader, the rail) to the
// app, debounced to 100 ms. The app also tells the page where the pointer is while it is over a painted region.
export function watchRects() {
  window.addEventListener('resize', schedule);
  new MutationObserver((records) => { if (records.some(canMoveRect)) schedule(); }).observe(document.body, {
    subtree: true, childList: true, attributes: true,
  });
  window.addEventListener('load', schedule);
  document.addEventListener('animationend', schedule); // boot animation changes the box
  document.addEventListener('transitionend', schedule); // a fold slides the units below
  requestAnimationFrame(schedule);
  // Hidden: no timer runs. Anything that changed meanwhile is measured on return.
  onVisible((v) => {
    if (v) schedule();
    else { clearTimeout(timer); timer = null; }
  });
}
