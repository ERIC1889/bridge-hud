import { esc, formatCountdown } from '../format.js';

// data: { home, away, when, kickoff } where kickoff is epoch seconds.
// The markup is rebuilt only when the match changes; the countdown changes its own text, so the title
// keeps its node (a click whose press and release straddled a rebuild did nothing).
export function render(el, data, now = Date.now()) {
  const html = '<div class="lab">Next fixture</div>'
    + '<div class="vs">' + esc(data.home) + '<i>v</i>' + esc(data.away) + '</div>'
    + '<div style="font-size:1.15em">' + esc(data.when) + '</div>'
    + '<div class="cd num" style="margin-top:.3em"></div>';
  if (el._html !== html) {
    el._html = html;
    el.innerHTML = html;
  }
  const cd = el.querySelector('.cd');
  const text = 'T− ' + formatCountdown(data.kickoff - now / 1000);
  if (cd.textContent !== text) cd.textContent = text;
}
