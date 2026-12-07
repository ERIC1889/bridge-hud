import { post, onUpdate, onBoot, onSetVisible, onPointer } from './bridge.js';
import { fitFontPx, columnPlaces, settledFontPx, DEFAULT_SCALE } from './layout.js';
import { typedLength, lineStart, MS_PER_CHAR } from './typing.js';
import { SAMPLE } from './sample.js';
import * as briefing from './widgets/briefing.js';
import * as dial from './widgets/dial.js';
import * as today from './widgets/today.js';
import * as carryon from './widgets/carryon.js';
import * as fixture from './widgets/fixture.js';
import * as core from './widgets/core.js';
import * as captures from './widgets/captures.js';
import * as log from './widgets/log.js';
import * as debrief from './widgets/debrief.js';
import { watchCaptures } from './capture-actions.js';
import { watchRects } from './hit.js';
import { FOLD_IDS, cleanFolds, toggleFold, rendersWhileFolded } from './fold.js';
import { cleanMoved, movedBy, clampDelta, DRAG_START_PX } from './move.js';
import { setVisible, onVisible, isVisible } from './visibility.js';
import { WIDGET_LABELS, SIZE_RANGE, cleanLook, cleanThemes, themeNamed, themeView, sizeOf, isLightInk } from './themes.js';
import { clockArt, coreArt, branchArt, glyph, glyphUrl } from './art.js';

const WIDGETS = { briefing, dial, today, carryon, fixture, core, captures, log, debrief };

const scene = document.querySelector('.scene');
const reduceMotion = window.matchMedia?.('(prefers-reduced-motion: reduce)').matches ?? false;

const state = structuredClone(SAMPLE);
const received = new Set();
let bootAt = performance.now();
let clockTimer = null;
let typingTimer = null;
let folds = []; // names of the folded units
const units = Object.fromEntries(FOLD_IDS.map((id) => [id, scene.querySelector('[data-fold="' + id + '"]')]));
const columns = [...scene.querySelectorAll('.col')];
// What the HUD looks like: the theme's name, the widgets that are off and the sizes the user gave (the app
// remembers them), the user's own themes (the app reads them from the themes file), and the theme in use.
let look = cleanLook(null);
let customThemes = {};
let theme = themeNamed(look.theme, customThemes);

// --- layout -----------------------------------------------------------
// The columns are measured as they stand, in em of the type, and the type size follows (layout.js): the size the
// user and the theme ask for, or a smaller one that lets both columns end above the Dock. `exact` takes the
// size as it comes out (the screen, the settings or the theme changed); otherwise a size that would only grow a
// little is left alone.
let fontPx = 0;
function setFontPx(px) {
  if (px === fontPx) return;
  fontPx = px;
  scene.style.fontSize = px + 'px';
}
// How tall each column is, in em: its units with the space a theme keeps above or under each one.
function columnHeights() {
  const [left, right] = columns.map((col) => {
    const shown = [...col.children].filter((unit) => !unit.hidden);
    const gap = parseFloat(getComputedStyle(col).rowGap) || 0;
    const sum = shown.reduce((total, unit) => {
      const cs = getComputedStyle(unit);
      return total + unit.getBoundingClientRect().height + parseFloat(cs.marginTop) + parseFloat(cs.marginBottom);
    }, 0);
    return (sum + gap * Math.max(0, shown.length - 1)) / fontPx;
  });
  return { left, right };
}
function applyLayout(exact = false) {
  const { safeTop, safeBottom, safeLeft, safeRight } = state.env;
  const root = document.documentElement.style;
  root.setProperty('--safe-bottom', safeBottom + 'px');
  root.setProperty('--safe-left', safeLeft + 'px');
  root.setProperty('--safe-right', safeRight + 'px');
  const safe = { top: safeTop, bottom: safeBottom };
  const userScale = state.env.scale ?? DEFAULT_SCALE;
  const scale = userScale * theme.scale;
  const rows = state.env.iconRows ?? 0;
  const fit = (heights, s = scale) => fitFontPx(window.innerWidth, window.innerHeight, safe, s, rows, heights);
  if (!fontPx) setFontPx(fit()); // something to measure at
  const heights = columnHeights();
  const next = fit(heights);
  setFontPx(exact ? next : settledFontPx(fontPx, next));
  // every theme's columns start where the first HUD's do: at its type size, the user's scale without the theme's
  const at = columnPlaces(window.innerHeight, safe, rows, fontPx, heights.left, fit(undefined, userScale));
  root.setProperty('--top', at.top + 'px');
  root.setProperty('--right-top', at.rightTop + 'px');
  root.setProperty('--room', at.room + 'px');
  root.setProperty('--right-room', at.rightRoom + 'px');
}
// A unit changed its height (what a widget shows, a fold, the type size itself): the layout is looked at again
// before the next frame. Not while a unit is being sized by its corner: the size under the pointer must not move.
let layoutQueued = false;
function scheduleLayout() {
  if (layoutQueued) return;
  layoutQueued = true;
  requestAnimationFrame(() => {
    layoutQueued = false;
    if (!sizing) applyLayout();
  });
}
const sizeWatch = new ResizeObserver(scheduleLayout);

// --- widgets ----------------------------------------------------------
// The tag sits in the title: it is added only when missing (a render that rebuilt the markup took it away),
// so the once-a-second renders leave the title's nodes alone.
function markSample(el, isSample) {
  el.toggleAttribute('data-sample', isSample);
  const old = el.querySelector('.sample-tag');
  if (!isSample) { old?.remove(); return; }
  if (old) return;
  const tag = document.createElement('span');
  tag.className = 'sample-tag';
  tag.textContent = '예시';
  const lab = el.querySelector('.lab');
  if (lab) {
    lab.append(tag);
  } else {
    tag.classList.add('solo', 'lab');
    el.append(tag);
  }
}

// The first title of a unit takes the clicks that fold it. Set again after every render
// because a render may replace the markup.
function markTitle(unit) {
  const lab = unit.querySelector('.lab:not(.sample-tag)');
  if (!lab || lab.classList.contains('fold-title')) return;
  lab.classList.add('fold-title');
  lab.dataset.hit = '';
}

function renderWidget(key) {
  const el = scene.querySelector('[data-widget="' + key + '"]');
  const unit = el.closest('[data-fold]');
  // A folded unit draws only if its folded row shows live text; the parts it hides are not displayed, so they
  // measure empty and are not reported as places to click (hit.js). A widget that is off draws nothing.
  // Its 예시 mark still follows the data: the folded title shows it.
  if (unit.hidden || (unit.classList.contains('folded') && !rendersWhileFolded(key))) {
    markSample(el, !received.has(key));
    return;
  }
  WIDGETS[key].render(el, state[key], Date.now());
  markSample(el, !received.has(key));
  markTitle(unit);
  if (key === 'dial' || key === 'core' || key === 'carryon') paintArt(key);
  if (key === 'debrief') drawReader();
  if (key === 'briefing') briefLine = lineStart(briefLine, state.briefing.text, performance.now(), state.briefing.written === true);
}

// --- the reader -------------------------------------------------------
// The whole of the last Debrief text, in the middle of the screen. It opens when "전체 보기" or the text is pressed
// and by itself when Codex has just finished (`fresh`), and goes away on "닫기", on a second press, when Debrief
// is folded and when a new run starts.
const readerEl = scene.querySelector('[data-reader]');
let readerOpen = false;
let wasFresh = false;
function drawReader() {
  const data = state.debrief;
  const fresh = received.has('debrief') && Boolean(data.fresh);
  if (fresh && !wasFresh) readerOpen = true;
  wasFresh = fresh;
  if (data.busy || folds.includes('debrief') || look.hidden.includes('debrief')) readerOpen = false;
  debrief.renderReader(readerEl, data, readerOpen);
}

// --- the theme's own instruments ---------------------------------------
// A theme may draw the clock, the core's ring and the branch its own way (art.js). Its drawing stands beside the
// HUD's own and themes.css shows one of the two. It is put back after every draw of its widget: a redraw may have
// taken it away, and its value may have changed.
function setArt(host, kind, draw) {
  if (!host) return;
  let el = host.querySelector(':scope > .art');
  if (kind === 'original') {
    el?.remove();
    return;
  }
  const html = draw();
  if (!el) {
    el = document.createElement('div');
    el.className = 'art';
    host.append(el);
  }
  if (el.dataset.art !== kind) el.dataset.art = kind;
  if (el._html !== html) {
    el._html = html;
    el.innerHTML = html;
  }
}
// `key`: the widget that was just drawn; none for all three.
function paintArt(key) {
  if (!key || key === 'dial') setArt(scene.querySelector('[data-widget="dial"]'), theme.clock, () => clockArt(theme.clock, state.dial));
  if (!key || key === 'core') setArt(scene.querySelector('[data-ring]'), theme.core, () => coreArt(theme.core, state.core));
  // a carry on that has no branch to show (no project, no repository) shows its note, whatever the theme
  if (!key || key === 'carryon') setArt(scene.querySelector('[data-widget="carryon"] .schemw:not(.schemnote)'), theme.branch, () => branchArt(theme.branch, state.carryon));
}

// --- folding ----------------------------------------------------------
// Draws every widget of a unit that was not drawn while it was folded or off.
function renderUnit(unit) {
  for (const el of unit.querySelectorAll('[data-widget]')) {
    try { // a value that cannot be drawn must not stop the fold itself
      renderWidget(el.dataset.widget);
    } catch (err) {
      console.error('draw', el.dataset.widget, err);
    }
  }
}

// Folds exactly `list`. A unit is as tall as what it shows, so the units below move up or down with it.
function applyFolds(list) {
  folds = cleanFolds(list);
  for (const id of FOLD_IDS) {
    const unit = units[id];
    const folded = folds.includes(id);
    if (unit.classList.contains('folded') === folded) continue;
    unit.classList.toggle('folded', folded);
    if (folded) unit.classList.add('was-folded');
    else renderUnit(unit);
  }
  drawReader(); // a folded Debrief puts the reader away
}

// --- the look: theme, widgets on and off, sizes -----------------------
const rail = scene.querySelector('[data-rail]');
// The Edge Rail theme's rail: a button for each widget, lit while the widget is on.
function drawRail() {
  const html = theme.look !== 'rail' ? '' : FOLD_IDS.map((id, i) => '<button type="button" data-hit data-rail-id="' + id + '" aria-label="' + WIDGET_LABELS[id]
    + '" aria-pressed="' + !look.hidden.includes(id) + '">' + glyph(theme.icons === 'none' ? 'line' : theme.icons, i) + '</button>').join('');
  if (rail._html === html) return;
  rail._html = html;
  rail.innerHTML = html;
}

// Puts `look` on the page: the theme's values on the scene (themes.css reads them), each unit's size and
// picture, the widgets that are off out of the columns.
function applyLook() {
  theme = themeNamed(look.theme, customThemes);
  const view = themeView(theme);
  for (const [name, value] of Object.entries(view.vars)) scene.style.setProperty('--' + name, value);
  Object.assign(scene.dataset, view.data);
  const cut = isLightInk(theme) ? '#10151c' : '#f4f0e6';
  FOLD_IDS.forEach((id, i) => {
    const unit = units[id];
    unit.style.setProperty('--s', String(sizeOf(id, look, theme)));
    unit.style.setProperty('--uniticon', theme.icons === 'none' ? 'none' : glyphUrl(theme.icons, i, theme.accent, cut));
    const off = look.hidden.includes(id);
    if (unit.hidden === off) return;
    unit.hidden = off;
    if (!off) renderUnit(unit); // it was not drawn while it was off
  });
  drawRail();
  paintArt();
  drawReader(); // a Debrief that is off puts the reader away
  applyLayout(true);
}

function renderAll() {
  for (const key of Object.keys(WIDGETS)) renderWidget(key);
  typingStep();
}

// --- moving -----------------------------------------------------------
// A unit dragged by its title stays where it is dropped: an offset from its own place, in em, so it keeps its
// proportion when the HUD's size changes. The other units stay where they are. The app remembers the offsets.
let moved = {};
function placeUnit(unit, at) {
  unit.style.transform = at ? 'translate(' + at.x + 'em,' + at.y + 'em)' : '';
}
function applyMoved(value) {
  moved = cleanMoved(value);
  for (const id of FOLD_IDS) placeUnit(units[id], moved[id]);
}

let grab = null; // the title that is pressed: where the press and the unit were, and whether it is being dragged
let dropped = false; // the click that ends a drag must not fold the unit
function endGrab() {
  const g = grab;
  grab = null;
  if (!g?.moving) return;
  g.unit.classList.remove('moving');
  dropped = true;
  applyMoved({ ...moved, [g.id]: g.at });
  post({ type: 'move', id: g.id, x: moved[g.id]?.x ?? 0, y: moved[g.id]?.y ?? 0 });
}
scene.addEventListener('mousedown', (e) => {
  endGrab(); // a drag whose release never reached the page (the HUD was hidden meanwhile) is put down where it is
  endSizing();
  dropped = false;
  const grip = e.button === 0 ? e.target.closest('.grip') : null;
  if (grip) {
    beginSizing(grip, e.clientX);
    e.preventDefault();
    return;
  }
  const title = e.button === 0 ? e.target.closest('.fold-title') : null;
  if (!title) return;
  const unit = title.closest('[data-fold]');
  const id = unit.dataset.fold;
  const r = title.getBoundingClientRect();
  grab = { id, unit, start: moved[id] ?? { x: 0, y: 0 }, x: e.clientX, y: e.clientY, moving: false, at: null,
    box: { left: r.left, top: r.top, right: r.right, bottom: r.bottom } };
  e.preventDefault(); // no text selection and no drag of the page's own while a title is held
});
window.addEventListener('mousemove', (e) => {
  if (sizing) {
    if (e.buttons & 1) sizeTo(e.clientX);
    else endSizing(); // released where the page could not see it
    return;
  }
  if (!grab) return;
  if (!(e.buttons & 1)) { endGrab(); return; } // released where the page could not see it
  const dx = e.clientX - grab.x, dy = e.clientY - grab.y;
  if (!grab.moving) {
    if (Math.hypot(dx, dy) < DRAG_START_PX) return;
    grab.moving = true;
    grab.unit.classList.add('moving');
  }
  const { safeTop, safeBottom, safeLeft, safeRight } = state.env;
  const d = clampDelta(dx, dy, grab.box,
    { left: safeLeft, top: safeTop, right: window.innerWidth - safeRight, bottom: window.innerHeight - safeBottom });
  grab.at = movedBy(grab.start, d.x, d.y, parseFloat(scene.style.fontSize));
  placeUnit(grab.unit, grab.at);
});
window.addEventListener('mouseup', () => {
  endGrab();
  endSizing();
});

// --- sizing -----------------------------------------------------------
// A unit is sized by the corner that shows while the pointer is on it (the outer lower corner: a unit grows away
// from its side of the screen). The size follows how far the pointer is from the unit's fixed edge, compared with
// where the corner was pressed. The other units make room. The app remembers the size. A double click on the
// corner gives the unit its own size back (the theme's), which the app is told as null: it forgets the size.
let sizing = null; // the corner that is held: the unit, its size at the press, its fixed edge and where the press was
const round2 = (n) => Math.round(n * 100) / 100;
// Gives widget `id` the size `size`, or its own (the theme's) for null, and tells the app.
function setSize(id, size) {
  const sized = { ...look.sized };
  if (size === null || size === (theme.sizes[id] ?? 1)) delete sized[id];
  else sized[id] = size;
  look = { ...look, sized };
  units[id].style.setProperty('--s', String(sizeOf(id, look, theme)));
  post({ type: 'size', id, size: Object.hasOwn(sized, id) ? size : null });
}
function beginSizing(grip, x) {
  const unit = grip.closest('[data-fold]');
  const r = unit.getBoundingClientRect();
  const id = unit.dataset.fold;
  const edge = unit.closest('.col').classList.contains('right') ? r.right : r.left;
  sizing = { id, unit, grip, from: sizeOf(id, look, theme), size: sizeOf(id, look, theme), edge, reach: Math.max(1, Math.abs(x - edge)) };
  unit.classList.add('sizing');
  grip.dataset.pct = Math.round(sizing.size * 100) + '%';
}
function sizeTo(x) {
  const size = round2(Math.min(SIZE_RANGE[1], Math.max(SIZE_RANGE[0], sizing.from * Math.abs(x - sizing.edge) / sizing.reach)));
  if (size === sizing.size) return;
  sizing.size = size;
  sizing.unit.style.setProperty('--s', String(size));
  sizing.grip.dataset.pct = Math.round(size * 100) + '%';
}
function endSizing() {
  const held = sizing;
  sizing = null;
  if (!held) return;
  held.unit.classList.remove('sizing');
  delete held.grip.dataset.pct;
  if (held.size !== held.from) setSize(held.id, held.size);
  applyLayout(true);
  applyHot();
}
scene.addEventListener('dblclick', (e) => {
  const unit = e.target.closest('.grip')?.closest('[data-fold]');
  if (!unit) return;
  const id = unit.dataset.fold;
  if (!Object.hasOwn(look.sized, id)) return; // already at its own size
  setSize(id, null);
  applyLayout(true);
});

// --- typing -----------------------------------------------------------
// The briefing's line changes while the HUD is on: a line Codex wrote is typed from its first letter, not shown
// whole because the boot was long ago. The app's own sentence changing (a count, the greeting) appears whole.
let briefLine = null;
function typingStep() {
  let pending = false;
  const now = performance.now();
  for (const span of scene.querySelectorAll('[data-type]')) {
    const full = span.dataset.type;
    const from = span.closest('[data-widget="briefing"]') ? Math.max(bootAt, briefLine?.at ?? 0) : bootAt;
    const n = reduceMotion ? full.length : typedLength(now - from, { delayMs: Number(span.dataset.delay) || 0, length: full.length });
    if (span._n !== n) {
      span._n = n;
      span.textContent = full.slice(0, n);
    }
    if (n < full.length) pending = true;
  }
  if (!pending) stopTyping();
  else if (isVisible() && typingTimer === null) typingTimer = setInterval(typingStep, MS_PER_CHAR);
}
function stopTyping() {
  clearInterval(typingTimer);
  typingTimer = null;
}

// --- clock ------------------------------------------------------------
function clockStep() {
  renderWidget('fixture'); // a folded fixture is skipped there
  // Only the working core has a clock, and it stands still while the core is folded (it catches up on unfolding).
  if (state.core.phase === 'working' && !folds.includes('core')) renderWidget('core');
}
function startTimers() {
  if (clockTimer === null) clockTimer = setInterval(clockStep, 1000);
  typingStep();
}
function stopTimers() {
  clearInterval(clockTimer);
  clockTimer = null;
  stopTyping();
}

// --- events from the app ----------------------------------------------
onUpdate((patch) => {
  for (const [key, value] of Object.entries(patch)) {
    try { // one widget failing must not stop the rest of the patch
      if (key === 'env') {
        Object.assign(state.env, value);
        applyLayout(true);
      } else if (key === 'folds') {
        applyFolds(value);
      } else if (key === 'look' || key === 'themes') {
        // The app's word wins over a corner still in the hand.
        if (sizing) sizing.unit.classList.remove('sizing');
        sizing = null;
        if (key === 'look') look = cleanLook(value);
        else customThemes = cleanThemes(value);
        applyLook();
      } else if (key === 'moved') {
        // The app's word wins over a unit still in the hand: it sends places only at a page start and on a reset.
        if (grab?.moving) grab.unit.classList.remove('moving');
        grab = null;
        applyMoved(value);
      } else if (key in WIDGETS) {
        state[key] = value;
        received.add(key);
        renderWidget(key);
      }
    } catch (err) {
      console.error('update', key, err);
    }
  }
  typingStep();
});

onSetVisible(setVisible);
onVisible((v) => {
  if (v) {
    clockStep();
    startTimers();
  } else {
    stopTimers();
  }
});

// Replays the appearance animation and the typing from the start.
onBoot(() => {
  scene.classList.remove('live');
  void scene.offsetWidth;
  scene.classList.add('live');
  bootAt = performance.now();
  for (const span of scene.querySelectorAll('[data-type]')) span._n = undefined;
  typingStep();
});

window.addEventListener('resize', () => applyLayout(true));

// Clicking a title folds its unit; the carry-on actions, the Today buttons and the AI core ring tell the app.
scene.addEventListener('click', (e) => {
  const title = e.target.closest('.fold-title');
  if (title && dropped) { // the end of a drag, not a click
    dropped = false;
    return;
  }
  if (title) {
    const id = title.closest('[data-fold]').dataset.fold;
    const next = toggleFold(folds, id);
    applyFolds(next);
    typingStep(); // an unfolded briefing drew its latest sentence: show it now, not at the next update
    post({ type: 'fold', id, folded: next.includes(id) });
    return;
  }
  const railButton = e.target.closest('[data-rail-id]');
  if (railButton) { // the Edge Rail theme's rail: the widget goes off or comes back, and the app remembers
    const id = railButton.dataset.railId;
    const on = look.hidden.includes(id);
    look = { ...look, hidden: FOLD_IDS.filter((v) => (v === id ? !on : look.hidden.includes(v))) };
    applyLook();
    post({ type: 'widget', id, on });
    return;
  }
  const act = e.target.closest('[data-widget="carryon"] [data-act]');
  if (act) {
    const kind = act.dataset.act;
    if (kind === 'edit') {
      const r = act.getBoundingClientRect();
      post({ type: 'carryon.edit', x: r.left, y: r.top, w: r.width, h: r.height, fontPx: parseFloat(getComputedStyle(act).fontSize) });
    } else if (kind === 'next') {
      post({ type: 'carryon.next' });
    } else if (kind === 'open') {
      post({ type: 'carryon.open' });
    }
    return;
  }
  if (e.target.closest('[data-widget="briefing"] [data-act="write"]')) {
    post({ type: 'briefing.write' });
    return;
  }
  const today = e.target.closest('[data-widget="today"] [data-act]');
  if (today) {
    const type = { calendar: 'calendar.allow', start: 'work.start', memo: 'memo.quick' }[today.dataset.act];
    if (type) post({ type });
    else if (today.dataset.act === 'memo-edit') post({ type: 'memo.edit', id: today.dataset.id });
    return;
  }
  const logAct = e.target.closest('[data-widget="log"] [data-act]');
  if (logAct) {
    const type = { write: 'log.write', open: 'log.open' }[logAct.dataset.act];
    if (type) post({ type });
    else if (logAct.dataset.act === 'edit') post({ type: 'log.edit', id: logAct.dataset.id });
    return;
  }
  const debriefAct = e.target.closest('[data-widget="debrief"] [data-act]');
  if (debriefAct) {
    const act = debriefAct.dataset.act;
    if (act === 'read') {
      readerOpen = !readerOpen;
      drawReader();
    } else if (act === 'portfolio' || act === 'retro') {
      post({ type: 'debrief.run', kind: act });
    }
    return;
  }
  const readerAct = e.target.closest('[data-reader] [data-act]');
  if (readerAct) {
    if (readerAct.dataset.act === 'open') post({ type: 'debrief.open' });
    readerOpen = false;
    drawReader();
    return;
  }
  if (e.target.closest('[data-widget="core"] [data-hit]')) post({ type: 'core.ack' });
});

// Captures: a click copies, a double click opens, the words on a picture keep or trash it, a drag takes the file.
watchCaptures(scene, post);

// The HUD's window never has the keyboard, and WebKit then takes pointer moves for scroll bars only: ":hover"
// never applies on this page. The app says where the pointer is, and what is under it gets the class "hot",
// which the styles treat as ":hover".
// The app also says where the pointer is while it is anywhere on a unit: that unit is "near" and shows the corner
// it is sized by.
let hot = null;
let near = null;
let pointerAt = null;
// Also after a redraw: the pointer may rest on a picture that was not there before, and no new position comes
// until it moves.
function applyHot() {
  const under = pointerAt ? document.elementFromPoint(pointerAt.x, pointerAt.y) : null;
  const next = under?.closest('.th, .shot, .fold-title, .brief [data-act], .ent[data-act], .grip, .rail button') ?? null;
  if (next !== hot) {
    hot?.classList.remove('hot');
    hot = next;
    hot?.classList.add('hot');
  }
  const unit = sizing?.unit ?? under?.closest('.unit') ?? null;
  if (unit !== near) {
    near?.classList.remove('near');
    near = unit;
    near?.classList.add('near');
  }
}
onPointer((at) => {
  pointerAt = at;
  applyHot();
});
onUpdate(applyHot); // registered after the handler that draws, so it runs on what was just drawn

// --- start ------------------------------------------------------------
if (!window.webkit) { // opened in a plain browser: no app says where the pointer is
  document.body.classList.add('standalone');
  window.addEventListener('mousemove', (e) => {
    pointerAt = { x: e.clientX, y: e.clientY };
    applyHot();
  });
}
for (const unit of Object.values(units)) {
  const grip = document.createElement('i');
  grip.className = 'grip';
  grip.dataset.hit = '';
  unit.append(grip);
  sizeWatch.observe(unit);
}
applyLook();
renderAll();
applyLayout(true);
startTimers();
watchRects();
post({ type: 'ready' });
