import { post, onUpdate, onBoot, onSetVisible, onPointer } from './bridge.js';
import { layoutMetrics, DEFAULT_SCALE } from './layout.js';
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

const WIDGETS = { briefing, dial, today, carryon, fixture, core, captures, log, debrief };

const scene = document.querySelector('.scene');
const reduceMotion = window.matchMedia?.('(prefers-reduced-motion: reduce)').matches ?? false;

const state = structuredClone(SAMPLE);
const received = new Set();
let bootAt = performance.now();
let clockTimer = null;
let typingTimer = null;
let folds = []; // names of the folded units

// --- layout -----------------------------------------------------------
function applyLayout() {
  const { safeTop, safeBottom, safeLeft, safeRight } = state.env;
  const root = document.documentElement.style;
  root.setProperty('--safe-bottom', safeBottom + 'px');
  root.setProperty('--safe-left', safeLeft + 'px');
  root.setProperty('--safe-right', safeRight + 'px');
  const { fontPx, top, rightTop } = layoutMetrics(window.innerWidth, window.innerHeight,
    { top: safeTop, bottom: safeBottom }, state.env.scale ?? DEFAULT_SCALE, state.env.iconRows ?? 0);
  root.setProperty('--top', top + 'px');
  root.setProperty('--right-top', rightTop + 'px');
  scene.style.fontSize = fontPx + 'px';
}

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
  // measure empty and are not reported as places to click (hit.js).
  // Its 예시 mark still follows the data: the folded title shows it.
  if (unit.classList.contains('folded') && !rendersWhileFolded(key)) {
    markSample(el, !received.has(key));
    return;
  }
  WIDGETS[key].render(el, state[key], Date.now());
  markSample(el, !received.has(key));
  markTitle(unit);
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
  if (data.busy || folds.includes('debrief')) readerOpen = false;
  debrief.renderReader(readerEl, data, readerOpen);
}

// --- folding ----------------------------------------------------------
// A unit is as tall as the lowest visible thing in it, so growing content pushes the units below down.
function fitUnits() {
  for (const unit of scene.querySelectorAll('[data-fold]')) {
    let bottom = 0;
    for (const el of unit.querySelectorAll('.hud')) {
      const cs = getComputedStyle(el);
      if (cs.display === 'none') continue;
      bottom = Math.max(bottom, parseFloat(cs.top) + parseFloat(cs.height));
    }
    unit.style.height = bottom + 'px';
  }
}
const sizeWatch = new ResizeObserver(fitUnits);

// Folds exactly `list`; `instant` skips the sliding (state coming from the app).
function applyFolds(list, instant) {
  folds = cleanFolds(list);
  if (instant) scene.classList.add('no-anim');
  for (const id of FOLD_IDS) {
    const unit = scene.querySelector('[data-fold="' + id + '"]');
    const folded = folds.includes(id);
    if (unit.classList.contains('folded') === folded) continue;
    unit.classList.toggle('folded', folded);
    if (folded) unit.classList.add('was-folded');
    else {
      for (const el of unit.querySelectorAll('[data-widget]')) {
        try { // a value that cannot be drawn must not stop the fold itself
          renderWidget(el.dataset.widget);
        } catch (err) {
          console.error('unfold', el.dataset.widget, err);
        }
      }
    }
  }
  fitUnits();
  drawReader(); // a folded Debrief puts the reader away
  if (instant) {
    void scene.offsetWidth;
    scene.classList.remove('no-anim');
  }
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
  for (const id of FOLD_IDS) placeUnit(scene.querySelector('[data-fold="' + id + '"]'), moved[id]);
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
  dropped = false;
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
window.addEventListener('mouseup', endGrab);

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
        applyLayout();
      } else if (key === 'folds') {
        applyFolds(value, true);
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

window.addEventListener('resize', applyLayout);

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
    applyFolds(next, false);
    typingStep(); // an unfolded briefing drew its latest sentence: show it now, not at the next update
    post({ type: 'fold', id, folded: next.includes(id) });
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
let hot = null;
let pointerAt = null;
// Also after a redraw: the pointer may rest on a picture that was not there before, and no new position comes
// until it moves.
function applyHot() {
  const next = pointerAt ? document.elementFromPoint(pointerAt.x, pointerAt.y)?.closest('.th, .shot, .fold-title, .brief [data-act], .ent[data-act]') ?? null : null;
  if (next === hot) return;
  hot?.classList.remove('hot');
  hot = next;
  hot?.classList.add('hot');
}
onPointer((at) => {
  pointerAt = at;
  applyHot();
});
onUpdate(applyHot); // registered after the handler that draws, so it runs on what was just drawn

// --- start ------------------------------------------------------------
if (!window.webkit) document.body.classList.add('standalone'); // opened in a plain browser
applyLayout();
renderAll();
fitUnits();
for (const el of scene.querySelectorAll('.hud')) sizeWatch.observe(el);
startTimers();
watchRects();
post({ type: 'ready' });
