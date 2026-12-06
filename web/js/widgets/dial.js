import { esc } from '../format.js';

// The hand goes round once in 24 hours; 0:00 points up.
export function hourAngle(hours, minutes) {
  return ((hours * 60 + minutes) / 1440) * 360;
}

const ARC_R = 74;
const ARC_LENGTH = 2 * Math.PI * ARC_R;

// One event on the ring: `start` and `end` are minutes of the day, 0 at the top.
export function arcDash(start, end) {
  const len = (Math.max(0, end - start) / 1440) * ARC_LENGTH;
  return { dash: len.toFixed(2) + ' ' + (ARC_LENGTH - len).toFixed(2), offset: (-(start / 1440) * ARC_LENGTH).toFixed(2) };
}

export function arcsMarkup(arcs) {
  return (Array.isArray(arcs) ? arcs : []).map((a) => {
    const { dash, offset } = arcDash(Number(a.start) || 0, Number(a.end) || 0);
    return '<circle class="s2" cx="100" cy="100" r="' + ARC_R + '" stroke-width="7" stroke-dasharray="' + dash + '" stroke-dashoffset="' + offset + '"/>';
  }).join('');
}

// The two inner rings turn (hud.css). Each is a layer of its own, cut tight around its circle, built once:
// a redraw of the dial below them never restarts their turning.
const RINGS = '<div class="mover spin" style="inset:18.5%"><svg viewBox="37 37 126 126">'
  + '<circle class="s1" cx="100" cy="100" r="62" stroke-width="1.5" stroke-dasharray="46 12 6 12" opacity=".7"/></svg></div>'
  + '<div class="mover spin rev" style="inset:22.5%"><svg viewBox="45 45 110 110">'
  + '<circle class="s1" cx="100" cy="100" r="54" stroke-width="1" stroke-dasharray="2 6" opacity=".45"/></svg></div>';

// data: { hours, minutes, day, weekday, arcs: [{ start, end }] }
export function render(el, data) {
  const html = '<svg class="g" viewBox="0 0 200 200">'
    + '<circle class="s1" cx="100" cy="100" r="92" stroke-width="1" opacity=".6"/>'
    + '<g transform="rotate(-90 100 100)">'
    + '<circle class="s1" cx="100" cy="100" r="86" stroke-width="6" stroke-dasharray="1.2 21.315" opacity=".75"/>'
    + '<circle class="s1" cx="100" cy="100" r="84" stroke-width="10" stroke-dasharray="1.8 130.15" opacity=".9"/>'
    + '<circle class="s1" cx="100" cy="100" r="74" stroke-width="1" opacity=".25"/>'
    + arcsMarkup(data.arcs)
    + '</g>'
    + '<g transform="rotate(' + hourAngle(data.hours, data.minutes) + ' 100 100)"><line class="sa" x1="100" y1="62" x2="100" y2="8" stroke-width="1.5"/><circle cx="100" cy="8" r="3.2" style="fill:var(--amb)"/></g>'
    + '<text x="100" y="109" text-anchor="middle" class="f1" font-size="46" font-weight="200">' + esc(data.day) + '</text>'
    + '<text x="100" y="127" text-anchor="middle" class="f1" font-size="10" letter-spacing="2.6" opacity=".7">' + esc(data.weekday) + '</text>'
    + '</svg>';
  if (el._html === html) return;
  el._html = html;
  const still = el.querySelector('svg.g');
  if (still) still.outerHTML = html;
  else el.innerHTML = html + RINGS;
}
