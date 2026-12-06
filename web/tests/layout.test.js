import test from 'node:test';
import assert from 'node:assert/strict';
import { fontSizePx, layoutMetrics, iconsBottom, DEFAULT_SCALE, DESIGN_HEIGHT_EM, RIGHT_HEIGHT_EM, ICON_GAP_PX } from '../js/layout.js';

const screen = { top: 39, bottom: 83 };

test('width decides the size when there is room', () => {
  assert.equal(fontSizePx(1710, 1107, screen), 17.1);
});
test('a short safe area shrinks everything', () => {
  assert.ok(Math.abs(fontSizePx(1710, 900, screen) - 778 / DESIGN_HEIGHT_EM) < 1e-9);
});

test('the default scale is 0.75', () => {
  assert.equal(DEFAULT_SCALE, 0.75);
});
test('scale shrinks the type and centres the layout vertically', () => {
  const m = layoutMetrics(1710, 1107, screen, 0.85);
  assert.ok(Math.abs(m.fontPx - 14.535) < 1e-9);
  // half of the free height goes above the layout
  assert.ok(Math.abs(m.top - (39 + (985 - DESIGN_HEIGHT_EM * 14.535) / 2)) < 1e-9);
  // with no icons to stay clear of, the right column starts where the left one does
  assert.ok(Math.abs(m.rightTop - (m.top + 1.7 * 14.535)) < 1e-9);
});
test('at scale 1 on a short screen nothing is left to split', () => {
  const m = layoutMetrics(1710, 900, screen, 1);
  assert.ok(Math.abs(m.fontPx - 778 / DESIGN_HEIGHT_EM) < 1e-9);
  assert.ok(Math.abs(m.top - 39) < 1e-9);
});

test('where the desktop icons at the right edge end', () => {
  assert.equal(iconsBottom(0), 0);
  assert.equal(iconsBottom(1), 130);
  assert.equal(iconsBottom(3), 352);
});
test('the right column starts under the icons, with some air', () => {
  assert.equal(ICON_GAP_PX, 44);
  const m = layoutMetrics(1710, 1107, screen, 0.75, 2);
  assert.ok(Math.abs(m.fontPx - 12.825) < 1e-9);
  assert.equal(m.rightTop, 241 + ICON_GAP_PX);
  // one icon ends above the layout: the column starts with the left one
  const one = layoutMetrics(1710, 1107, screen, 0.75, 1);
  assert.ok(Math.abs(one.rightTop - (one.top + 1.7 * one.fontPx)) < 1e-9);
});
test('the HUD grows only as far as the right column fits between the icons and the Dock', () => {
  const m = layoutMetrics(1710, 1107, screen, 1, 3);
  assert.ok(Math.abs(m.fontPx - (1107 - 83 - 352 - ICON_GAP_PX) / RIGHT_HEIGHT_EM) < 1e-9);
  assert.ok(m.rightTop + RIGHT_HEIGHT_EM * m.fontPx <= 1107 - 83 + 1e-9);
  // but never under six tenths of the full size: a long row of icons must not make it unreadable
  const many = layoutMetrics(1710, 1107, screen, 1, 5);
  assert.ok(Math.abs(many.fontPx - 0.6 * 17.1) < 1e-9);
});
