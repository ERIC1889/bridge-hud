// The menu bar list's page: the capture list (five pictures) and the menu rows. The app sends `captures` (the same
// value the desktop HUD gets) and `note` (a line above the menu, or ''), and sizes its panel to what this reports.
import { post, onUpdate } from './bridge.js';
import { render, MENU_COUNT } from './widgets/captures.js';
import { watchCaptures } from './capture-actions.js';

const shelf = document.querySelector('.shelf');
const list = shelf.querySelector('[data-widget="captures"]');
const note = shelf.querySelector('[data-note]');
let captures = { summary: '', empty: '', items: [] };

// The panel is as wide as the list plus its side margins, and as tall as the list plus room for its shadow below.
const SHADOW_ROOM_PX = 36;
function reportSize() {
  const r = shelf.getBoundingClientRect();
  post({ type: 'shelf.size', w: Math.ceil(r.right + r.left), h: Math.ceil(r.bottom + SHADOW_ROOM_PX) });
}

function draw() {
  render(list, captures, Date.now(), MENU_COUNT);
  reportSize();
}

onUpdate((patch) => {
  if (patch.captures) captures = patch.captures;
  if (typeof patch.note === 'string') {
    note.textContent = patch.note;
    note.hidden = patch.note === '';
  }
  draw();
});

watchCaptures(shelf, post);
shelf.addEventListener('click', (e) => {
  const row = e.target.closest('[data-menu]');
  if (row) post({ type: 'menu.' + row.dataset.menu });
});
window.addEventListener('keydown', (e) => {
  if (e.key === 'Escape') post({ type: 'shelf.close' });
});
new ResizeObserver(reportSize).observe(shelf);

draw();
post({ type: 'ready' });
