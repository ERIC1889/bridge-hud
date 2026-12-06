import test from 'node:test';
import assert from 'node:assert/strict';
import { readFileSync } from 'node:fs';

// The HUD's motion lives in hud.css: CSS animations of the moving layers (.mover), run by the compositor.
const css = readFileSync(new URL('../hud.css', import.meta.url), 'utf8');

const keyframes = Object.fromEntries([...css.matchAll(/@keyframes ([\w-]+)\{((?:[^{}]*\{[^{}]*\})*)\}/g)]
  .map(([, name, body]) => [name, body]));
const motion = (() => { // the rules inside @media (prefers-reduced-motion:no-preference){…}
  const start = css.indexOf('@media (prefers-reduced-motion:no-preference){');
  assert.notEqual(start, -1, 'motion block missing');
  const body = css.slice(css.indexOf('{', start) + 1);
  return Object.fromEntries([...body.slice(0, body.search(/\n\}/)).matchAll(/([^{}\n]+)\{([^{}]*)\}/g)]
    .flatMap(([, sel, decl]) => sel.split(',').map((s) => [s.trim(), decl])));
})();

test('animations change only transform and opacity, without steps(), so the compositor runs them all', () => {
  assert.ok(Object.keys(keyframes).length >= 10);
  for (const [name, body] of Object.entries(keyframes)) {
    const props = new Set([...body.matchAll(/([\w-]+):/g)].map((m) => m[1]));
    for (const p of props) assert.ok(p === 'transform' || p === 'opacity', name + ' animates ' + p);
  }
  // one animation the compositor cannot run makes WebKit update the page on every frame
  assert.doesNotMatch(css, /steps\(/);
  assert.match(css, /\.live \.caret\{animation:hud-blink 1s linear infinite\}/);
  assert.equal(keyframes['hud-blink'], '0%,50.9%{opacity:1}51%,100%{opacity:0}');
});

test('each part keeps its period and direction from Task 10, and moves only without reduced motion', () => {
  const runs = {
    '[data-widget=dial] .spin': 'hud-turn 48s linear infinite',
    '[data-widget=dial] .spin.rev': 'hud-turn-back 30s linear infinite',
    '.ping': 'hud-ping-grow 1.8s',
    '[data-core][data-phase=idle] .pulse': 'hud-breathe 4.8s',
    '[data-core][data-phase=working] .pulse': 'hud-pulse 2.4s',
    '[data-core][data-phase=working] .spin.fast': 'hud-turn 7s linear infinite',
    '[data-core][data-phase=working] .spin.rev': 'hud-turn-back 30s linear infinite',
    '[data-core][data-phase=working] .bar': 'hud-bar 1.1s',
    '[data-core][data-phase=attention] .pulse': 'hud-attention 1.2s linear infinite',
    '[data-core][data-phase=attention] .st': 'hud-attention 1.2s linear infinite',
    '[data-core][data-phase=finished] .pulse': 'hud-flash .9s',
  };
  for (const [sel, anim] of Object.entries(runs)) assert.ok(motion[sel]?.includes('animation:' + anim), sel);
  assert.ok(!motion['[data-core][data-phase=finished] .pulse'].includes('infinite'), 'the flash runs once');
  assert.ok(motion['.ping'].includes('hud-ping-fade 1.8s linear infinite'));
  assert.deepEqual([2, 3, 4, 5].map((n) => motion['[data-core][data-phase=working] .bar:nth-of-type(' + n + ')']),
    ['animation-delay:-.2s', 'animation-delay:-.4s', 'animation-delay:-.7s', 'animation-delay:-.9s']);
  assert.equal(motion['.folded [data-core][data-phase] .st'], 'animation:none');
  // outside the block only the typing caret blinks and the boot plays (both off with reduced motion too)
  const outside = css.replace(/@media \(prefers-reduced-motion:no-preference\)\{[\s\S]*?\n\}/, '');
  assert.deepEqual([...new Set([...outside.matchAll(/animation:([\w-]+)/g)].map((m) => m[1]))].sort(), ['hud-blink', 'hud-in', 'none']);
});

test('the looks: turn, breathe, bars, ping, blink and flash keep their ranges', () => {
  assert.match(keyframes['hud-turn'], /to\{transform:rotate\(360deg\)\}/);
  assert.match(keyframes['hud-turn-back'], /to\{transform:rotate\(-360deg\)\}/);
  for (const k of ['hud-breathe', 'hud-pulse']) {
    assert.equal(keyframes[k], '0%,100%{transform:scale(.9);opacity:.85}50%{transform:scale(1.06);opacity:1}');
  }
  assert.equal(keyframes['hud-bar'], '0%,100%{transform:scaleY(.45)}50%{transform:scaleY(1.15)}');
  assert.equal(keyframes['hud-ping-grow'] + keyframes['hud-ping-fade'],
    'from{transform:scale(1)}to{transform:scale(3.2)}from{opacity:.9}to{opacity:0}');
  assert.equal(keyframes['hud-attention'], '0%,49.9%,100%{opacity:1}50%,99.9%{opacity:.25}');
  assert.equal(keyframes['hud-flash'], 'from{transform:scale(1.56)}to{transform:scale(1.06)}');
  assert.match(motion['[data-core][data-phase=finished] .pulse'], /^transform:scale\(1\.06\);/); // after the flash
});
