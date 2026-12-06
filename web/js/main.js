import { post, onUpdate, onBoot, onSetVisible } from './bridge.js';
import { layoutMetrics, DEFAULT_SCALE } from './layout.js';
import { typedLength, MS_PER_CHAR } from './typing.js';
import { SAMPLE } from './sample.js';
import * as briefing from './widgets/briefing.js';
import * as dial from './widgets/dial.js';
import * as today from './widgets/today.js';
import * as carryon from './widgets/carryon.js';
import * as fixture from './widgets/fixture.js';
import * as core from './widgets/core.js';
import * as captures from './widgets/captures.js';
import { watchRects } from './hit.js';
import { startMotion, stopMotion } from './motion.js';
import { setVisible, onVisible, isVisible } from './visibility.js';

const WIDGETS = { briefing, dial, today, carryon, fixture, core, captures };

const scene = document.querySelector('.scene');
const reduceMotion = window.matchMedia?.('(prefers-reduced-motion: reduce)').matches ?? false;

const state = structuredClone(SAMPLE);
const received = new Set();
let bootAt = performance.now();
let clockTimer = null;
let typingTimer = null;

// --- layout -----------------------------------------------------------
function applyLayout() {
  const { safeTop, safeBottom, safeLeft, safeRight } = state.env;
  const root = document.documentElement.style;
  root.setProperty('--safe-bottom', safeBottom + 'px');
  root.setProperty('--safe-left', safeLeft + 'px');
  root.setProperty('--safe-right', safeRight + 'px');
  const { fontPx, top } = layoutMetrics(window.innerWidth, window.innerHeight,
    { top: safeTop, bottom: safeBottom }, state.env.scale ?? DEFAULT_SCALE);
  root.setProperty('--top', top + 'px');
  scene.style.fontSize = fontPx + 'px';
}

// --- widgets ----------------------------------------------------------
function markSample(el, isSample) {
  el.toggleAttribute('data-sample', isSample);
  el.querySelector('.sample-tag')?.remove();
  if (!isSample) return;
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

function renderWidget(key) {
  const el = scene.querySelector('[data-widget="' + key + '"]');
  WIDGETS[key].render(el, state[key], Date.now());
  markSample(el, !received.has(key));
}

function renderAll() {
  for (const key of Object.keys(WIDGETS)) renderWidget(key);
  typingStep();
}

// --- typing -----------------------------------------------------------
function typingStep() {
  let pending = false;
  const elapsed = performance.now() - bootAt;
  for (const span of scene.querySelectorAll('[data-type]')) {
    const full = span.dataset.type;
    const n = reduceMotion ? full.length : typedLength(elapsed, { delayMs: Number(span.dataset.delay) || 0, length: full.length });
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
  renderWidget('fixture');
  renderWidget('core');
}
function startTimers() {
  if (clockTimer === null) clockTimer = setInterval(clockStep, 1000);
  if (!reduceMotion) startMotion(scene);
  typingStep();
}
function stopTimers() {
  clearInterval(clockTimer);
  clockTimer = null;
  stopMotion();
  stopTyping();
}

// --- events from the app ----------------------------------------------
onUpdate((patch) => {
  for (const [key, value] of Object.entries(patch)) {
    if (key === 'env') {
      Object.assign(state.env, value);
      applyLayout();
    } else if (key in WIDGETS) {
      state[key] = value;
      received.add(key);
      renderWidget(key);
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

// Clicking the AI core tells the app (the only [data-hit] element so far).
scene.addEventListener('click', (e) => {
  if (e.target.closest('[data-widget="core"] [data-hit]')) post({ type: 'core.ack' });
});

// --- start ------------------------------------------------------------
if (!window.webkit) document.body.classList.add('standalone'); // opened in a plain browser
applyLayout();
renderAll();
startTimers();
watchRects();
post({ type: 'ready' });
