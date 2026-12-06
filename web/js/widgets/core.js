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

function ring(dash) {
  return '<svg class="g" viewBox="0 0 200 200">'
    + '<g transform="rotate(-90 100 100)"><circle class="s1" cx="100" cy="100" r="92" stroke-width="3" opacity=".18"/>'
    + '<circle class="s2" cx="100" cy="100" r="92" stroke-width="3" stroke-linecap="round" stroke-dasharray="' + dash + '"/></g>'
    + '<circle class="s1" cx="100" cy="100" r="82" stroke-width="4" stroke-dasharray="1 5.44" opacity=".55"/>'
    + '<circle class="s1 spin fast" cx="100" cy="100" r="68" stroke-width="6" stroke-dasharray="78 22 34 22 12 22" opacity=".9"/>'
    + '<circle class="s1 spin rev" cx="100" cy="100" r="54" stroke-width="1.2" stroke-dasharray="30 8" opacity=".6"/>'
    + '<circle class="pulse" cx="100" cy="100" r="40" fill="url(#cg)"/>'
    + '<g class="bars" style="fill:#06102a"><rect x="82" y="94" width="4" height="12" rx="2"/><rect x="90" y="89" width="4" height="22" rx="2"/><rect x="98" y="85" width="4" height="30" rx="2"/><rect x="106" y="90" width="4" height="20" rx="2"/><rect x="114" y="94" width="4" height="12" rx="2"/></g>'
    + '</svg>';
}

const LABEL = '<div class="lab">Claude</div><div class="st"></div><div class="el num"></div>'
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
  if (!el.closest('.folded')) { // a folded ring is not drawn; it catches up when unfolded
    const ringHtml = ring(v.ringDash);
    if (ringEl._html !== ringHtml) {
      // In a settled phase the ticker has stopped, so the new centre light takes over the old one's look.
      const old = ringEl.querySelector('.pulse');
      const look = old && { transform: old.style.transform, opacity: old.style.opacity };
      ringEl._html = ringHtml;
      ringEl.innerHTML = ringHtml;
      if (look) Object.assign(ringEl.querySelector('.pulse').style, look);
    }
  }
  if (el.dataset.phase !== data.phase) { // a new phase starts its motion from scratch
    el.dataset.phase = data.phase;
    el.dataset.phaseAt = performance.now() / 1000;
    delete el.dataset.settled;
    for (const part of ringEl.querySelectorAll('.spin,.pulse,.bars>*')) { part.style.transform = ''; part.style.opacity = ''; }
    const st = el.querySelector('.st'); if (st) st.style.opacity = '';
  }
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
