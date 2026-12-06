import test from 'node:test';
import assert from 'node:assert/strict';
import { fontSizePx, layoutMetrics, DEFAULT_SCALE } from '../js/layout.js';

test('width decides the size when there is room', () => {
  assert.equal(fontSizePx(1710, 1107, { top: 39, bottom: 83 }), 17.1);
});
test('a short safe area shrinks everything', () => {
  assert.ok(Math.abs(fontSizePx(1710, 900, { top: 39, bottom: 83 }) - 778 / 53.5) < 1e-9);
});

test('the default scale is 0.85', () => {
  assert.equal(DEFAULT_SCALE, 0.85);
});
test('scale shrinks the type and centres the layout vertically', () => {
  const m = layoutMetrics(1710, 1107, { top: 39, bottom: 83 }, 0.85);
  assert.ok(Math.abs(m.fontPx - 14.535) < 1e-9);
  // free height: 985 - 53.5 * 14.535 = 207.3775, half of it goes above the layout
  assert.ok(Math.abs(m.top - (39 + 207.3775 / 2)) < 1e-9);
});
test('at scale 1 on a short screen nothing is left to split', () => {
  const m = layoutMetrics(1710, 900, { top: 39, bottom: 83 }, 1);
  assert.ok(Math.abs(m.fontPx - 778 / 53.5) < 1e-9);
  assert.ok(Math.abs(m.top - 39) < 1e-9);
});
