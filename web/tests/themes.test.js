import test from 'node:test';
import assert from 'node:assert/strict';
import {
  THEMES, DEFAULTS, DEFAULT_THEME, MAC_CORNER, SIZE_RANGE, CUSTOM_LIMIT, WIDGET_LABELS,
  cleanTheme, cleanThemes, themeNames, themeNamed, cleanLook, sizeOf, themeView,
} from '../js/themes.js';
import { FOLD_IDS } from '../js/fold.js';
import { clockArt, coreArt, branchArt, glyphUrl } from '../js/art.js';
import { SAMPLE } from '../js/sample.js';

test('fourteen themes, Bridge Original the default', () => {
  assert.equal(Object.keys(THEMES).length, 14);
  assert.equal(DEFAULT_THEME, 'Bridge Original');
  assert.ok(THEMES[DEFAULT_THEME]);
});
test('every theme is what cleanTheme keeps of it', () => {
  for (const [name, t] of Object.entries(THEMES)) assert.deepEqual(cleanTheme(t), t, name);
});
test('every theme but the first HUD has the macOS corner; the first HUD keeps square corners', () => {
  for (const name of Object.keys(THEMES)) {
    const t = themeNamed(name);
    assert.equal(t.corner, name === 'Bridge Original' ? 0 : MAC_CORNER, name);
  }
  assert.equal(themeView(themeNamed('Glass')).vars.r, '20px');
});
test('cleanTheme drops what is not a value', () => {
  const t = cleanTheme({ look: 'nope', accent: 'red', ink: '#ABCDEF', corner: 99, pad: 'x', radius: 1.5, sizes: { today: 9, nope: 1 } });
  assert.deepEqual(t, { ink: '#abcdef', corner: 40, sizes: { today: SIZE_RANGE[1] } });
  assert.deepEqual(cleanTheme(null), {});
});
test('own themes: both export shapes, names cleaned, at most the limit', () => {
  assert.deepEqual(Object.keys(cleanThemes({ '  내 테마 ': { look: 'glass' }, '': { look: 'flip' }, x: 3 })), ['내 테마']);
  assert.deepEqual(Object.keys(cleanThemes({ name: '하나', look: 'flip' })), ['하나']);
  const many = Object.fromEntries(Array.from({ length: 50 }, (_, i) => ['t' + i, { look: 'glass' }]));
  assert.equal(Object.keys(cleanThemes(many)).length, CUSTOM_LIMIT);
});
test('an own theme with a built-in name replaces it; an unknown name gives the default', () => {
  const own = cleanThemes({ Glass: { look: 'minimal' } });
  assert.equal(themeNamed('Glass', own).look, 'minimal');
  assert.equal(themeNames(own).filter((n) => n === 'Glass').length, 1);
  assert.equal(themeNamed('없는 이름').look, 'bridge');
  assert.equal(themeNamed('Glass').plate, 'glass');
});
test('a look keeps known widgets in order and sizes in range', () => {
  const look = cleanLook({ theme: ' Glass ', hidden: ['log', 'nope', 'briefing'], sized: { core: 3, nope: 1 } });
  assert.deepEqual(look, { theme: 'Glass', hidden: ['briefing', 'log'], sized: { core: SIZE_RANGE[1] } });
  assert.deepEqual(cleanLook(undefined), { theme: DEFAULT_THEME, hidden: [], sized: {} });
  // a size of 1 the user gave is kept: the theme's own size may be another
  assert.deepEqual(cleanLook({ sized: { today: 1 } }).sized, { today: 1 });
  assert.deepEqual(cleanTheme({ sizes: { today: 1, core: 1.2 } }).sizes, { core: 1.2 });
});
test('a size: the user\'s, else the theme\'s, else 1', () => {
  const theme = { ...DEFAULTS, sizes: { today: 1.2 } };
  assert.equal(sizeOf('today', cleanLook({ sized: { today: 0.8 } }), theme), 0.8);
  assert.equal(sizeOf('today', cleanLook(null), theme), 1.2);
  assert.equal(sizeOf('core', cleanLook(null), theme), 1);
});
test('the widget names cover every unit', () => {
  assert.deepEqual(Object.keys(WIDGET_LABELS), FOLD_IDS);
});
test('the drawings escape what they show and draw every kind', () => {
  const nasty = '<img src=x onerror=alert(1)>';
  const carryon = { ...SAMPLE.carryon, branch: nasty, base: nasty };
  for (const kind of ['words', 'run', 'tree', 'terrain', 'pitch', 'circuit', 'line']) {
    const html = branchArt(kind, carryon);
    assert.ok(typeof html === 'string' && html.length > 0, kind);
    assert.ok(!html.includes('<img'), kind);
  }
  for (const kind of ['analog', 'flip', 'leaf', 'horizon', 'digits']) assert.ok(clockArt(kind, SAMPLE.dial).length > 0, kind);
  for (const kind of ['ring', 'arc', 'bars', 'counter', 'dot', 'petals', 'aurora']) assert.ok(coreArt(kind, SAMPLE.core).length > 0, kind);
  assert.match(glyphUrl('line', 0, '#ffffff'), /^url\("data:image\/svg\+xml,/);
});
