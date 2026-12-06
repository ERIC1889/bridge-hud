import { esc, formatCountdown } from '../format.js';

// data: { hidden, home, away, when, kickoff, stale } where kickoff is epoch seconds.
// `hidden` (nothing was ever received, or no fixture is left) leaves an empty place of the widget's height, with no
// title to fold; `stale` (the last fetch failed) dims what was received before.
// The markup is rebuilt only when the match changes; the countdown changes its own text, so the title
// keeps its node (a click whose press and release straddled a rebuild did nothing).
export function render(el, data, now = Date.now()) {
  el.classList?.toggle('stale', !data.hidden && !!data.stale);
  const html = data.hidden ? '<div class="ghost"></div>'
    : '<div class="lab">Next fixture</div>'
    + '<div class="vs">' + esc(data.home) + '<i>v</i>' + esc(data.away) + '</div>'
    + '<div style="font-size:1.15em">' + esc(data.when) + '</div>'
    + '<div class="cd num" style="margin-top:.3em"></div>';
  if (el._html !== html) {
    el._html = html;
    el.innerHTML = html;
  }
  if (data.hidden) return;
  const cd = el.querySelector('.cd');
  const text = 'T− ' + formatCountdown(data.kickoff - now / 1000);
  if (cd.textContent !== text) cd.textContent = text;
}
