// What a theme draws in place of the HUD's own instruments (the round clock, the core's ring, the branch
// schematic) and the small picture before each unit's title. Every function returns markup built from numbers
// and escaped text; main.js puts it beside the instrument it stands for and themes.css shows one of the two.
import { esc } from './format.js';

// --- the small pictures before a unit's title: four families of eight, in the order of the units ---
const ATLAS = {
  line: ['M3 5h18v14H3z M6 9h6m-6 4h11', 'M4 6h16v15H4z M8 3v6m8-6v6M4 11h16', 'M7 4v14m0-7q10 0 10-6 M5 18h4m6-14h4', 'M3 7h5l2-3h4l2 3h5v13H3z M15 13a3 3 0 1 1-6 0 3 3 0 0 1 6 0', 'M3 5h18v14H3z M12 5v14m3-7a3 3 0 1 1-6 0 3 3 0 0 1 6 0', 'M3 12h3l2-6 4 13 3-15 3 8h3', 'M5 4h14v17H5z M8 8h8m-8 4h8m-8 4h5', 'M4 4q4-1 8 2 4-3 8-2v15q-4-1-8 2-4-3-8-2z M12 6v15'],
  solid: ['M3 4h18v16H3z', 'M4 5h16v16H4z M7 2h2v5H7z M15 2h2v5h-2z', 'M3 7h7l2 2h9v11H3z', 'M2 8h5l2-4h6l2 4h5v12H2z', 'M12 2l9 4-1 8-3 5-5 3-5-3-3-5-1-8z', 'M12 2l9 5v10l-9 5-9-5V7z', 'M4 3h16v18H4z', 'M3 4l9 2 9-2v15l-9 3-9-3z'],
  technical: ['M2 9V3h7m6 0h7v6m0 6v6h-7m-6 0H2v-6 M6 8h12M6 12h5m2 4h5', 'M12 2v3m10 7h-3m-7 10v-3M2 12h3 M12 6v7l5 2', 'M3 19h18M4 16l5-9h11M15 3l5 4-5 4', 'M2 8V3h5m10 0h5v5m0 8v5h-5m-10 0H2v-5 M7 12h10m-5-5v10', 'M3 3h18v18H3z M3 9h4v6H3m18-6h-4v6h4m-9-12v18', 'M12 2l9 5v10l-9 5-9-5V7z M12 7l5 3v5l-5 3-5-3v-5z', 'M3 6l4 3-4 3m6 5h11M10 8h10', 'M3 4h13l5 5v11H3z M15 4v6h6M7 14h10m-10 3h6'],
  print: ['M3 5h15v13H3z M18 8h3v13H6v-3 M6 8h8m-8 4h3m2 0h4', 'M3 4h18v17H3z M3 9h18m-14 4h3m3 0h4m-10 4h3', 'M4 18l2-6L17 2l4 4L10 17z M4 21h16', 'M4 3h16v18H4z M7 15l4-5 5 5m-11 3h14', 'M6 3h12v5q0 6-6 7-6-1-6-7z M6 5H3q0 6 4 6m11-6h3q0 6-4 6m-5 4v5m-4 1h8', 'M3 19V7m4 12v-6m4 6V4m4 15v-9m4 9V6', 'M6 3h13v18H6z M3 7h5m-5 5h5m-5 5h5m3-9h5m-5 4h5', 'M4 3h12l4 4v14H4z M16 3v5h4 M8 12h8m-8 4h6'],
};
// what a filled picture has cut out of it
const CUTS = ['M6 8h12m-12 4h7m-7 4h10', 'M4 10h16m-12 4h3m3 0h2', 'M7 15h4l5-5', 'M15 13a3 3 0 1 1-6 0 3 3 0 0 1 6 0', 'M8 10l4 5 5-7', 'M6 12h3l2-4 3 8 2-4h2', 'M8 8h8m-8 4h8m-8 4h5', 'M12 7v12'];
const STROKE = { line: 1.7, solid: 1.9, technical: 1.45, print: 1.35 };

// The picture of unit `index` in `family`, drawn in `color`; a filled one has its detail cut out in `cut`.
// An unknown family draws the line one.
export function glyph(family, index, color = 'currentColor', cut = '#10151c') {
  const name = Object.hasOwn(ATLAS, family) ? family : 'line';
  const filled = name === 'solid';
  const i = Math.min(ATLAS.line.length - 1, Math.max(0, Math.floor(Number(index) || 0)));
  return '<svg xmlns="http://www.w3.org/2000/svg" viewBox="-1 -1 26 26" aria-hidden="true" fill="none" stroke="' + esc(color) + '" stroke-width="' + STROKE[name]
    + '" stroke-linejoin="' + (name === 'line' || filled ? 'round' : 'miter') + '" stroke-linecap="round">'
    + '<path d="' + ATLAS[name][i] + '"' + (filled ? ' fill="' + esc(color) + '"' : '') + '/>'
    + (filled ? '<path d="' + CUTS[i] + '" stroke="' + esc(cut) + '" stroke-width="1.7"/>' : '') + '</svg>';
}

// The same picture as a CSS image.
export function glyphUrl(family, index, color, cut) {
  return 'url("data:image/svg+xml,' + encodeURIComponent(glyph(family, index, color, cut)) + '")';
}

const svg = (body, w, h) => '<svg aria-hidden="true" viewBox="0 0 ' + w + ' ' + h + '" fill="none" stroke="currentColor" stroke-linecap="round" stroke-linejoin="round">' + body + '</svg>';
const pad2 = (n) => String(n).padStart(2, '0');
const whole = (v, min, max) => Math.min(max, Math.max(min, Math.floor(Number(v) || 0)));
const DAY_MINUTES = 1440;

// The day as a bar: where the events are (the accent) and where now is (the signal).
function dayBand(dial, minutesNow) {
  const pct = (m) => Math.min(DAY_MINUTES, Math.max(0, Number(m) || 0)) / DAY_MINUTES * 100;
  const arcs = (Array.isArray(dial.arcs) ? dial.arcs : []).map((a) => {
    const start = pct(a.start), end = pct(a.end);
    return '<i style="left:' + start.toFixed(2) + '%;width:' + Math.max(0, end - start).toFixed(2) + '%"></i>';
  }).join('');
  return '<div class="dayband">' + arcs + '<u style="left:' + pct(minutesNow).toFixed(2) + '%"></u></div>';
}

// dial: { hours, minutes, day, weekday, arcs: [{ start, end }] }, the round clock's own value.
export function clockArt(kind, dial) {
  const hours = whole(dial.hours, 0, 23), minutes = whole(dial.minutes, 0, 59);
  const h = pad2(hours), m = pad2(minutes), day = esc(dial.day), weekday = esc(dial.weekday);
  if (kind === 'analog') {
    const ticks = Array.from({ length: 12 }, (_, i) => '<path transform="rotate(' + i * 30 + ' 50 50)" d="M50 ' + (i % 3 ? 9 : 8) + 'v' + (i % 3 ? 3 : 6) + '" stroke-width="' + (i % 3 ? 1 : 1.6) + '"/>').join('');
    // the face shows twelve hours: an event is drawn where the hour hand will be
    const arcs = (Array.isArray(dial.arcs) ? dial.arcs : []).map((a) => {
      const start = whole(a.start, 0, DAY_MINUTES), end = whole(a.end, 0, DAY_MINUTES);
      return '<circle class="acc" cx="50" cy="50" r="46" pathLength="720" stroke-width="2.6" stroke-dasharray="' + Math.min(720, Math.max(0, end - start)) + ' 720" stroke-dashoffset="' + (-(start % 720)) + '" transform="rotate(-90 50 50)"/>';
    }).join('');
    return svg('<circle class="face" cx="50" cy="50" r="46" stroke-width=".9" opacity=".9"/>' + ticks + arcs
      + '<path transform="rotate(' + ((hours % 12) * 30 + minutes * 0.5) + ' 50 50)" d="M50 52V27" stroke-width="2.6"/>'
      + '<path transform="rotate(' + minutes * 6 + ' 50 50)" d="M50 53V15" stroke-width="1.5"/><circle class="fsig" cx="50" cy="50" r="2.4"/>', 100, 100)
      + '<small>' + h + ':' + m + '　' + esc(String(dial.weekday ?? '').slice(0, 3)) + ' ' + day + '</small>';
  }
  if (kind === 'flip') return '<div class="flipset"><b>' + h + '</b><b>' + m + '</b></div><small>' + weekday + '　' + day + '</small>';
  if (kind === 'leaf') return '<div class="leaf"><small>' + weekday + '</small><strong>' + day + '</strong><span>' + h + ':' + m + '</span></div>';
  if (kind === 'horizon') {
    return svg('<path d="M0 44Q42 43 70 22T135 23T180 38" stroke-dasharray="2 4" opacity=".7"/><path d="M0 53l26-5 17-12 14 7 23-21 12 10 18-7 23 14 20-3 27 10" stroke-width="1.3"/><circle class="fsig" cx="94" cy="13" r="5"/>', 180, 58)
      + '<strong>' + h + '·' + m + '</strong><small>' + weekday + '　/　' + day + '</small>';
  }
  return '<strong>' + h + '<i>:</i>' + m + '</strong><small>' + weekday + '　' + day + '</small>' + dayBand(dial, hours * 60 + minutes);
}

// core: { ringFraction, tokensLabel }, the part of the core's value that says how much of the tokens is used.
export function coreArt(kind, core) {
  const f = Math.max(0, Math.min(1, Number(core.ringFraction) || 0));
  const pct = Math.round(f * 100), label = String(core.tokensLabel ?? '0'), tokens = esc(label);
  if (kind === 'ring') {
    return svg('<circle cx="50" cy="50" r="41" stroke-width="5" opacity=".22"/><circle class="acc" cx="50" cy="50" r="41" pathLength="100" stroke-width="5" stroke-dasharray="' + pct + ' 100" transform="rotate(-90 50 50)"/>'
      + '<text class="fink" x="50" y="56" text-anchor="middle" font-size="21">' + pct + '<tspan font-size="10" dx="1">%</tspan></text>'
      + '<text x="50" y="69" text-anchor="middle" font-size="6.5" stroke="none" fill="currentColor" opacity=".7" letter-spacing=".6">' + tokens + '</text>', 100, 100);
  }
  if (kind === 'arc') {
    return svg('<path d="M8 50a42 42 0 0 1 84 0" stroke-width="7" opacity=".25"/><path class="acc" d="M8 50a42 42 0 0 1 84 0" pathLength="100" stroke-width="7" stroke-dasharray="' + pct + ' 100"/>'
      + '<text class="fink" x="50" y="47" text-anchor="middle" font-size="20" font-weight="800">' + pct + '%</text>', 100, 54) + '<small>TOKEN USAGE　' + tokens + '</small>';
  }
  if (kind === 'bars') {
    const lit = Math.round(f * 12);
    return svg(Array.from({ length: 12 }, (_, i) => '<rect class="' + (i < lit ? 'facc' : 'fink dim') + '" x="' + (2 + i * 8.4) + '" y="' + (30 - i * 2.2) + '" width="5.6" height="' + (12 + i * 2.2) + '" rx="1.2"/>').join(''), 104, 44)
      + '<small>' + pct + '%　' + tokens + '</small>';
  }
  if (kind === 'counter') {
    // "412K" stands on two leaves, the number and its unit; anything else on one
    const parts = /^([0-9.,]+)\s*([A-Za-z]{0,3})$/.exec(label);
    const leaves = parts ? '<b>' + parts[1] + '</b>' + (parts[2] ? '<b>' + parts[2] + '</b>' : '') : '<b>' + tokens + '</b>';
    return '<div class="flipset">' + leaves + '</div><small>TOKENS　' + pct + '%</small>';
  }
  if (kind === 'dot') return '<i></i><small>' + pct + '%</small>';
  if (kind === 'petals') {
    const lit = Math.round(f * 6);
    return svg(Array.from({ length: 6 }, (_, i) => '<ellipse class="' + (i < lit ? 'facc' : 'fink dim') + '" cx="50" cy="27" rx="10" ry="17" transform="rotate(' + i * 60 + ' 50 50)"/>').join('')
      + '<circle class="fink" cx="50" cy="50" r="7"/>', 100, 100) + '<small>' + pct + '%</small>';
  }
  if (kind === 'aurora') {
    return svg(Array.from({ length: 14 }, (_, i) => '<path d="M0 ' + (46 + i * 0.7).toFixed(1) + ' Q25 ' + (45 - i) + ' 42 ' + (27 + i * 0.6).toFixed(1) + ' T78 ' + (12 + i * 0.8).toFixed(1) + ' T120 ' + (23 + i * 0.4).toFixed(1) + ' T180 ' + (9 + i * 0.7).toFixed(1)
      + '" stroke="hsl(' + (148 + i * 6) + ' 42% ' + (58 + i) + '%)" opacity=".7"/>').join(''), 180, 58) + '<small>' + pct + '%　/　TOKENS ' + tokens + '</small>';
  }
  return '';
}

// How many commits a picture shows one by one; more than that are only counted in the label.
const SHOWN_COMMITS = 7;

// carryon: { branch, base, ahead, onBase }, the part of carry on's value the schematic draws.
export function branchArt(kind, carryon) {
  const ahead = whole(carryon.ahead, 0, 9999), n = Math.min(SHOWN_COMMITS, ahead);
  const branch = esc(carryon.branch || '—'), base = esc(carryon.base || '—'), plus = '+' + ahead;
  if (kind === 'words') {
    return '<div class="words">' + (carryon.onBase ? '<b>' + base + '</b>' : '<span>' + base + '</span><i>→</i><b>' + branch + '</b>') + '<em>' + plus + '</em></div>';
  }
  if (kind === 'run') {
    return '<div class="run"><span>' + base + '</span><div class="track">' + Array.from({ length: n }, (_, i) => '<i>' + pad2(i + 1) + '</i>').join('') + '</div><b>' + plus + '</b></div>';
  }
  if (kind === 'tree') {
    return '<div class="tree"><span' + (carryon.onBase ? ' class="on"' : '') + '>' + base + (carryon.onBase ? '<em>' + plus + '</em>' : '') + '</span>'
      + (carryon.onBase ? '' : '<span class="on">' + branch + '<em>' + plus + '</em></span>') + '<span>origin/' + base + '</span></div>';
  }
  // the commits as marks along a line; the last one is where the work stands
  const dots = (points, square) => points.slice(0, n).map(([x, y], i) => (i === n - 1
    ? '<circle class="sig" cx="' + x + '" cy="' + y + '" r="5" stroke-width="1.6"/><circle class="fsig" cx="' + x + '" cy="' + y + '" r="2.2"/>'
    : square ? '<rect class="facc" x="' + (x - 2.6) + '" y="' + (y - 2.6) + '" width="5.2" height="5.2"/>' : '<circle class="facc" cx="' + x + '" cy="' + y + '" r="3"/>')).join('');
  const note = '<small>' + base + '　/　' + plus + '</small>';
  if (kind === 'terrain') {
    const points = [[42, 36], [70, 18], [98, 28], [136, 7], [162, 19], [192, 11], [220, 17]];
    return svg('<path d="M0 46l38-5 26-13 40 4 33-18 22 9 27-9 34 7h80" opacity=".22"/><path d="M0 40l42-4 28-18 28 10 38-21 26 12 30-8 28 6h80" stroke-width="1.5"/>' + dots(points), 300, 50) + note;
  }
  if (kind === 'pitch') {
    const points = [[14, 44], [62, 30], [98, 40], [136, 18], [176, 28], [212, 16], [246, 10]];
    return svg('<rect x="1" y="2" width="298" height="50" opacity=".28"/><path d="M150 2v50" opacity=".28"/><circle cx="150" cy="27" r="12" opacity=".28"/><path d="M1 14h22v26H1m298-26h-22v26h22" opacity=".28"/>'
      + '<path d="M14 44L62 30l36 10 38-22 40 10 36-12 34-6" stroke-width="1.6"/>' + dots(points), 300, 54) + note;
  }
  const points = Array.from({ length: SHOWN_COMMITS }, (_, i) => [112 + i * 24, 12]);
  if (kind === 'circuit') {
    return svg('<path d="M0 32h56l20-20h224" stroke-width="1.5"/><path d="M0 32h300" opacity=".3" stroke-dasharray="2 5"/><rect x="52" y="28" width="8" height="8" fill="currentColor" stroke="none"/>' + dots(points, true), 300, 40) + note;
  }
  return svg('<path d="M0 32h52q14 0 20-10t20-10h208" stroke-width="1.5"/><path d="M52 32h248" opacity=".3"/><circle cx="52" cy="32" r="3" fill="currentColor" stroke="none"/>' + dots(points), 300, 40) + note;
}
