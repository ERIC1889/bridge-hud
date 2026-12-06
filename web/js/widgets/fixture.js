import { esc, formatCountdown } from '../format.js';

// data: { home, away, when, kickoff } where kickoff is epoch seconds.
export function render(el, data, now = Date.now()) {
  const html = '<div class="lab">Next fixture</div>'
    + '<div class="vs">' + esc(data.home) + '<i>v</i>' + esc(data.away) + '</div>'
    + '<div style="font-size:1.15em">' + esc(data.when) + '</div>'
    + '<div class="cd num" style="margin-top:.3em">T− ' + formatCountdown(data.kickoff - now / 1000) + '</div>';
  if (el._html === html) return;
  el._html = html;
  el.innerHTML = html;
}
