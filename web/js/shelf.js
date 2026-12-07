// The menu bar list's page: the capture list (five pictures) and the menu rows. The app sends `captures` (the same
// value the desktop HUD gets) and `note` (a line above the menu, or ''), and sizes its panel to what this reports.
// The row "테마와 위젯" opens the look in its place: the app sends `look` and `themes` (the user's own) as the HUD
// gets them, and hears `look.theme`, `look.widget`, `look.size` and `look.sizes`.
import { post, onUpdate } from './bridge.js';
import { render, MENU_COUNT } from './widgets/captures.js';
import { watchCaptures } from './capture-actions.js';
import { RECORD_KINDS, kindIcon } from './kinds.js';
import { esc } from './format.js';
import { FOLD_IDS } from './fold.js';
import { WIDGET_LABELS, SIZE_RANGE, cleanLook, cleanThemes, themeNames, themeNamed, sizeOf } from './themes.js';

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

// --- the look ------------------------------------------------------------
const lookView = shelf.querySelector('[data-look]');
const themeList = lookView.querySelector('[data-themes]');
const widgetList = lookView.querySelector('[data-widgets]');
let look = cleanLook(null);
let ownThemes = {};
const pct = (size) => Math.round(size * 100);

// The slider under the pointer, from the press to the release: the app's echo must not move it meanwhile.
let heldSlider = null;
// The rows are built once and then changed in place: a slider that is rebuilt drops the drag or the focus it has.
function drawLook() {
  const theme = themeNamed(look.theme, ownThemes);
  const chips = themeNames(ownThemes).map((name) => {
    const t = themeNamed(name, ownThemes);
    const swatch = 'background:' + (t.plateAlpha > 0 ? t.plateColor : '#0b1220') + ';box-shadow:inset 0 0 0 .14em ' + t.accent;
    return '<span class="lk' + (name === look.theme ? ' on' : '') + '" data-theme="' + esc(name) + '"><i style="' + swatch + '"><b style="background:'
      + t.signal + '"></b></i>' + esc(name) + '</span>';
  }).join('');
  if (themeList._html !== chips) {
    themeList._html = chips;
    themeList.innerHTML = chips;
  }
  if (!widgetList.children.length) {
    widgetList.innerHTML = FOLD_IDS.map((id) => '<div class="wrow" data-wid="' + id + '"><span class="tog" data-toggle></span><span class="wn">'
      + WIDGET_LABELS[id] + '</span><input type="range" min="' + pct(SIZE_RANGE[0]) + '" max="' + pct(SIZE_RANGE[1])
      + '" step="5"><span class="pc"></span></div>').join('');
  }
  for (const row of widgetList.children) {
    const id = row.dataset.wid;
    const on = !look.hidden.includes(id);
    row.classList.toggle('on', on);
    const slider = row.querySelector('input');
    slider.disabled = !on;
    if (slider === heldSlider) continue;
    const size = pct(sizeOf(id, look, theme));
    slider.value = String(size);
    row.querySelector('.pc').textContent = size + '%';
  }
  reportSize();
}
function showLook(open) {
  shelf.classList.toggle('looking', open);
  lookView.hidden = !open;
  if (open) drawLook();
  reportSize();
}
lookView.addEventListener('click', (e) => {
  if (e.target.closest('[data-close-look]')) return showLook(false);
  if (e.target.closest('[data-reset-sizes]')) {
    look = { ...look, sized: {} };
    drawLook();
    return post({ type: 'look.sizes' });
  }
  const chip = e.target.closest('[data-theme]');
  if (chip) {
    look = { ...look, theme: chip.dataset.theme };
    drawLook();
    return post({ type: 'look.theme', name: chip.dataset.theme });
  }
  const toggle = e.target.closest('[data-toggle]');
  if (toggle) {
    const id = toggle.closest('[data-wid]').dataset.wid;
    const on = look.hidden.includes(id);
    look = { ...look, hidden: FOLD_IDS.filter((v) => (v === id ? !on : look.hidden.includes(v))) };
    drawLook();
    post({ type: 'look.widget', id, on });
  }
});
// A size follows the slider on the desktop while it moves (at most every 120 ms), and is kept when it is let go.
let sizeTimer = null;
let sizeDue = null;
function sendSize() {
  sizeTimer = null;
  if (sizeDue) post({ type: 'look.size', ...sizeDue });
  sizeDue = null;
}
widgetList.addEventListener('pointerdown', (e) => {
  if (e.target.type === 'range') heldSlider = e.target;
});
window.addEventListener('pointerup', () => { heldSlider = null; });
window.addEventListener('pointercancel', () => { heldSlider = null; });
widgetList.addEventListener('input', (e) => {
  const row = e.target.closest('[data-wid]');
  if (!row || e.target.type !== 'range') return;
  const id = row.dataset.wid;
  const size = Number(e.target.value) / 100;
  row.querySelector('.pc').textContent = pct(size) + '%';
  // the widget's own size (the theme's) is not a size of the user's: the app is told null and forgets it
  const own = themeNamed(look.theme, ownThemes).sizes[id] ?? 1;
  const sized = { ...look.sized };
  if (size === own) delete sized[id];
  else sized[id] = size;
  look = { ...look, sized };
  sizeDue = { id, size: size === own ? null : size };
  if (!sizeTimer) sizeTimer = setTimeout(sendSize, 120);
});
widgetList.addEventListener('change', () => {
  clearTimeout(sizeTimer);
  sendSize();
  heldSlider = null;
});

onUpdate((patch) => {
  if (patch.themes) ownThemes = cleanThemes(patch.themes);
  if (patch.look) look = cleanLook(patch.look);
  if ((patch.look || patch.themes) && !lookView.hidden) drawLook();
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
  if (e.target.closest('[data-open-look]')) return showLook(true);
  const row = e.target.closest('[data-menu]');
  if (row) post({ type: 'menu.' + row.dataset.menu });
});
window.addEventListener('keydown', (e) => {
  if (e.key === 'Escape') post({ type: 'shelf.close' });
});
new ResizeObserver(reportSize).observe(shelf);

draw();
post({ type: 'ready' });
