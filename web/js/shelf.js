// The menu bar list's page: the capture list (five pictures) and the menu rows. The app sends `captures` (the same
// value the desktop HUD gets) and `note` (a line above the menu, or ''), and sizes its panel to what this reports.
import { post, onUpdate } from './bridge.js';
import { render, MENU_COUNT } from './widgets/captures.js';
import { watchCaptures } from './capture-actions.js';
import { RECORD_KINDS, kindIcon } from './kinds.js';
import { esc } from './format.js';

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

// The record field: a kind and one line, saved for the project Carry on shows. Hidden when there is no project.
const SAVED_LABEL = '기록했습니다';
const NOT_SAVED_LABEL = '기록하지 못했습니다';
const slog = shelf.querySelector('[data-slog]');
const chips = slog.querySelector('[data-chips]');
const field = slog.querySelector('[data-slog-input]');
const slogNote = slog.querySelector('[data-slog-note]');
let kind = RECORD_KINDS[0][0];
let noteTimer = null;
function drawChips() {
  chips.innerHTML = RECORD_KINDS.map(([id, label]) => '<span class="chip' + (id === kind ? ' on' : '') + '" data-kind="' + id + '">' + kindIcon(id) + esc(label) + '</span>').join('');
}
function showLogNote(text) {
  clearTimeout(noteTimer);
  slogNote.textContent = text;
  noteTimer = setTimeout(() => { slogNote.textContent = ''; }, 1500);
}
chips.addEventListener('click', (e) => {
  const chip = e.target.closest('[data-kind]');
  if (!chip) return;
  kind = chip.dataset.kind;
  drawChips();
  field.focus();
});
field.addEventListener('keydown', (e) => {
  // The Enter that ends a Korean syllable being composed is not the Enter that saves.
  if (e.key !== 'Enter' || e.isComposing || e.keyCode === 229) return;
  e.preventDefault();
  const text = field.value.trim();
  if (text) post({ type: 'log.add', kind, text });
});
drawChips();

onUpdate((patch) => {
  if (patch.captures) captures = patch.captures;
  if (patch.log) {
    slog.hidden = !patch.log.canWrite;
    slog.querySelector('[data-slog-project]').textContent = patch.log.project || '';
  }
  if (typeof patch.logSaved === 'boolean') {
    if (patch.logSaved) field.value = '';
    showLogNote(patch.logSaved ? SAVED_LABEL : NOT_SAVED_LABEL);
  }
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
