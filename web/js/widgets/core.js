import { esc, formatElapsed } from '../format.js';

export const PHASE_LABEL = {
  idle: '대기 중',
  working: '작업 중',
  attention: '확인이 필요합니다',
  finished: '작업이 끝났습니다',
  stalled: '작업이 멈췄습니다',
};

const RING_LENGTH = 2 * Math.PI * 92;

function ring(fraction) {
  const f = Math.min(1, Math.max(0, fraction ?? 0));
  const on = Number((f * RING_LENGTH).toFixed(2));
  const off = Number((RING_LENGTH - on).toFixed(2));
  return '<svg class="g" viewBox="0 0 200 200">'
    + '<g transform="rotate(-90 100 100)"><circle class="s1" cx="100" cy="100" r="92" stroke-width="3" opacity=".18"/>'
    + '<circle class="s2" cx="100" cy="100" r="92" stroke-width="3" stroke-linecap="round" stroke-dasharray="' + on + ' ' + off + '"/></g>'
    + '<circle class="s1" cx="100" cy="100" r="82" stroke-width="4" stroke-dasharray="1 5.44" opacity=".55"/>'
    + '<circle class="s1 spin fast" cx="100" cy="100" r="68" stroke-width="6" stroke-dasharray="78 22 34 22 12 22" opacity=".9"/>'
    + '<circle class="s1 spin rev" cx="100" cy="100" r="54" stroke-width="1.2" stroke-dasharray="30 8" opacity=".6"/>'
    + '<circle class="pulse" cx="100" cy="100" r="40" fill="url(#cg)"/>'
    + '<g class="bars" style="fill:#06102a"><rect x="82" y="94" width="4" height="12" rx="2"/><rect x="90" y="89" width="4" height="22" rx="2"/><rect x="98" y="85" width="4" height="30" rx="2"/><rect x="106" y="90" width="4" height="20" rx="2"/><rect x="114" y="94" width="4" height="12" rx="2"/></g>'
    + '</svg>';
}

// el contains [data-ring] and [data-label]. data: { phase, since, tokensLabel, ringFraction, ... }
export function render(el, data, now = Date.now()) {
  const ringEl = el.querySelector('[data-ring]');
  if (!ringEl.hasAttribute('data-hit')) ringEl.dataset.hit = ''; // the only clickable part of the HUD for now; set once so the observer stays quiet
  if (!el.closest('.folded')) { // a folded ring is not drawn; it catches up when unfolded
    const ringHtml = ring(data.ringFraction);
    if (ringEl._html !== ringHtml) {
      ringEl._html = ringHtml;
      ringEl.innerHTML = ringHtml;
    }
  }
  el.dataset.phase = data.phase;
  const elapsed = data.since == null ? '' : formatElapsed(now / 1000 - data.since);
  el.querySelector('[data-label]').innerHTML = '<div class="lab">Claude</div>'
    + '<div class="st">' + esc(PHASE_LABEL[data.phase] ?? '') + '</div>'
    + '<div class="el num">' + elapsed + '</div>'
    + '<div class="lab" style="margin-top:.3em">' + esc(data.tokensLabel) + '</div>';
}
