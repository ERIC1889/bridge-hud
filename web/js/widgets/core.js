import { formatElapsed } from '../format.js';

export const PHASE_LABEL = {
  idle: '대기',
  working: '작업 중',
  attention: '확인이 필요합니다',
  finished: '작업이 끝났습니다',
  stalled: '작업이 멈췄습니다',
};

const RING_LENGTH = 2 * Math.PI * 92;
const RING_TEXT = RING_LENGTH.toFixed(2); // "578.05"

// What the core shows for `core` (the app's data) at `nowSec` (epoch seconds).
export function coreView(core, nowSec) {
  const f = Math.min(1, Math.max(0, core.ringFraction ?? 0));
  const n = core.workingCount ?? 0;
  const working = core.phase === 'working';
  return {
    cls: 'core-' + core.phase,
    status: PHASE_LABEL[core.phase] ?? '',
    elapsed: working && core.since != null ? formatElapsed(nowSec - core.since) : '',
    project: core.project ?? '',
    count: (working ? n >= 2 : n >= 1) ? '작업 중 ' + n + '개' : '',
    tokens: '오늘 ' + (core.tokensLabel ?? '0') + ' tokens',
    ringDash: (f * RING_LENGTH).toFixed(1) + ' ' + RING_TEXT,
  };
}

// Clicking the ring acknowledges a finished or stalled core; in the other phases there is nothing to
// acknowledge, so the ring lets clicks through to the desktop.
export function ringTakesClicks(phase) {
  return phase === 'finished' || phase === 'stalled';
}

// The ring's still drawing (the token arc is its only changing part), then its moving parts, each a layer of
// its own cut tight around its shape: the two inner rings, the centre light and the five bars. hud.css moves
// them by phase. Built once, so a redraw never restarts a motion or loses the look a settled phase left.
const BARS = [[82, 94, 12], [90, 89, 22], [98, 85, 30], [106, 90, 20], [114, 94, 12]]; // x, y, height of 200
const RING = '<svg class="g" viewBox="0 0 200 200">'
  + '<g transform="rotate(-90 100 100)"><circle class="s1" cx="100" cy="100" r="92" stroke-width="3" opacity=".18"/>'
  + '<circle class="s2 arc" cx="100" cy="100" r="92" stroke-width="3" stroke-linecap="round"/></g>'
  + '<circle class="s1" cx="100" cy="100" r="82" stroke-width="4" stroke-dasharray="1 5.44" opacity=".55"/></svg>'
  + '<div class="mover spin fast" style="inset:14.5%"><svg viewBox="29 29 142 142">'
  + '<circle class="s1" cx="100" cy="100" r="68" stroke-width="6" stroke-dasharray="78 22 34 22 12 22" opacity=".9"/></svg></div>'
  + '<div class="mover spin rev" style="inset:22.5%"><svg viewBox="45 45 110 110">'
  + '<circle class="s1" cx="100" cy="100" r="54" stroke-width="1.2" stroke-dasharray="30 8" opacity=".6"/></svg></div>'
  + '<div class="mover pulse" style="inset:30%"><svg viewBox="60 60 80 80"><circle cx="100" cy="100" r="40" fill="url(#cg)"/></svg></div>'
  + BARS.map(([x, y, h]) => '<i class="mover bar" style="left:' + x / 2 + '%;top:' + y / 2 + '%;height:' + h / 2 + '%"></i>').join('');

const LABEL = '<div class="lab">Claude</div><div class="st mover glow-text"></div><div class="el num"></div>'
  + '<div class="pj"></div><div class="cnt"></div><div class="lab tk"></div>';

function setText(node, text) {
  if (node.textContent !== text) node.textContent = text;
}

// el contains [data-ring] and [data-label]. data: { phase, since, tokensLabel, ringFraction, ... }
export function render(el, data, now = Date.now()) {
  const v = coreView(data, now / 1000);
  const ringEl = el.querySelector('[data-ring]');
  // Changes only with the phase; the hit observer re-sends the clickable regions when it does.
  ringEl.toggleAttribute('data-hit', ringTakesClicks(data.phase));
  if (!ringEl.querySelector('.arc')) ringEl.innerHTML = RING;
  const arc = ringEl.querySelector('.arc');
  if (arc.getAttribute('stroke-dasharray') !== v.ringDash) arc.setAttribute('stroke-dasharray', v.ringDash);
  // hud.css gives each phase its own motion, so a new phase starts its motion from scratch.
  if (el.dataset.phase !== data.phase) el.dataset.phase = data.phase;
  if (el.className !== v.cls) el.className = v.cls; // an unchanged write would still wake the hit observer
  // The label is built once; afterwards only its texts change, so the title keeps its node (a click is never
  // lost to a rebuild) and the attention blink keeps running on the status line.
  const labelEl = el.querySelector('[data-label]');
  if (!labelEl.querySelector('.st')) labelEl.innerHTML = LABEL;
  setText(labelEl.querySelector('.st'), v.status);
  setText(labelEl.querySelector('.el'), v.elapsed);
  setText(labelEl.querySelector('.pj'), v.project);
  setText(labelEl.querySelector('.cnt'), v.count);
  setText(labelEl.querySelector('.tk'), v.tokens);
}
