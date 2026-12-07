import test from 'node:test';
import assert from 'node:assert/strict';
import { layoutMetrics, settledFontPx, iconsBottom, DEFAULT_SCALE, COLUMN_START_EM, BOTTOM_AIR_EM, ICON_GAP_PX, SMALLEST,
  DESIGN_HEIGHT_EM, RIGHT_HEIGHT_EM } from '../js/layout.js';

const screen = { top: 39, bottom: 83 };
const near = (a, b) => Math.abs(a - b) < 1e-9;

test('the default scale is 0.75', () => {
  assert.equal(DEFAULT_SCALE, 0.75);
});
test('the type is the scale times a hundredth of the width when the columns fit', () => {
  const m = layoutMetrics(1710, 1107, screen, 0.85, 0, { left: 40, right: 40 });
  assert.ok(near(m.fontPx, 14.535));
  // both columns start where the first HUD's did: its 54em centred between the menu bar and the Dock, and
  // have the room down to the Dock
  assert.equal(DESIGN_HEIGHT_EM, 54);
  assert.ok(near(m.top, 39 + (1107 - 39 - 83 - 54 * 14.535) / 2 + COLUMN_START_EM * 14.535));
  assert.equal(m.rightTop, m.top);
  assert.ok(near(m.room, 1107 - 83 - m.top));
  assert.equal(m.rightRoom, m.room);
});
test('columns that were not measured yet do not shrink anything', () => {
  assert.ok(near(layoutMetrics(1710, 1107, screen, 1).fontPx, 17.1));
});
test('a column too tall for its side makes the type smaller until it ends above the Dock', () => {
  const m = layoutMetrics(1710, 1107, screen, 1, 0, { left: 70, right: 50 });
  assert.ok(near(m.fontPx, (1107 - 83 - 39) / (COLUMN_START_EM + 70 + BOTTOM_AIR_EM)));
  assert.ok(m.top + (70 + BOTTOM_AIR_EM) * m.fontPx <= 1107 - 83 + 1e-9);
});

test('where the desktop icons at the right edge end', () => {
  assert.equal(iconsBottom(0), 0);
  assert.equal(iconsBottom(1), 130);
  assert.equal(iconsBottom(3), 352);
});
test('the right column starts under the icons, with some air', () => {
  assert.equal(ICON_GAP_PX, 44);
  const m = layoutMetrics(1710, 1107, screen, 0.75, 2, { left: 40, right: 40 });
  assert.ok(near(m.fontPx, 12.825));
  assert.equal(m.rightTop, 241 + ICON_GAP_PX);
  assert.equal(m.rightRoom, 1107 - 83 - 241 - ICON_GAP_PX);
  // with no icons it starts where the left one does
  const none = layoutMetrics(1710, 1107, screen, 0.75, 0, { left: 40, right: 40 });
  assert.equal(none.rightTop, none.top);
});
test('the HUD is only as large as lets the right column fit between the icons and the Dock', () => {
  const m = layoutMetrics(1710, 1107, screen, 1, 3, { left: 40, right: 50 });
  assert.ok(near(m.fontPx, (1107 - 83 - 352 - ICON_GAP_PX) / (50 + BOTTOM_AIR_EM)));
  assert.ok(m.rightTop + (50 + BOTTOM_AIR_EM) * m.fontPx <= 1107 - 83 + 1e-9);
});
test('but never under half the full size, and never above the size that was asked for', () => {
  assert.equal(SMALLEST, 0.5);
  // a long row of icons must not make it unreadable: the column goes on beside itself instead
  const many = layoutMetrics(1710, 1107, screen, 1, 5, { left: 40, right: 50 });
  assert.ok(near(many.fontPx, 0.5 * 17.1));
  // a user who asked for half size gets half size
  const small = layoutMetrics(1710, 1107, screen, 0.5, 5, { left: 40, right: 50 });
  assert.ok(near(small.fontPx, 8.55));
});
test('a size that would grow by less than a fiftieth stays, any other change is taken', () => {
  assert.equal(settledFontPx(0, 12), 12);
  assert.equal(settledFontPx(12, 12.2), 12);
  assert.equal(settledFontPx(12, 12.3), 12.3);
  assert.equal(settledFontPx(12, 11.9), 11.9);
});

test('the first HUD keeps its type size and its places', () => {
  // as the HUD before themes worked them out (fixed heights: 54em on the left, 51em on the right)
  const safe = { top: 37, bottom: 70 };
  const full = Math.min(14.4, (932 - 37 - 70) / 54);
  const font = Math.min(full * 0.75, Math.max(full * 0.6, (932 - 70 - 396) / 51));
  const top = 37 + Math.max(0, (932 - 37 - 70 - 54 * font) / 2);
  const m = layoutMetrics(1440, 932, safe, 0.75, 3, { left: 52.3, right: 49.9 });
  assert.ok(near(m.fontPx, font));
  assert.ok(near(m.top, top + COLUMN_START_EM * font));
  assert.ok(near(m.rightTop, Math.max(top + COLUMN_START_EM * font, 396)));
});
test('a right column shorter than the first HUD\'s does not make the type larger', () => {
  assert.equal(RIGHT_HEIGHT_EM, 50);
  const short = layoutMetrics(1440, 932, { top: 37, bottom: 70 }, 0.75, 3, { left: 30, right: 20 });
  const first = layoutMetrics(1440, 932, { top: 37, bottom: 70 }, 0.75, 3, { left: 52.3, right: 49.9 });
  assert.ok(near(short.fontPx, first.fontPx));
  assert.ok(near(short.top, first.top));
});
test('on a short screen the full size is what lets the first HUD fit its height', () => {
  const m = layoutMetrics(1920, 700, { top: 25, bottom: 0 }, 1);
  assert.ok(near(m.fontPx, (700 - 25) / 54));
});
test('a left column taller than the first HUD\'s comes up so it still ends above the Dock', () => {
  const m = layoutMetrics(1710, 1107, screen, 0.6, 0, { left: 80, right: 40 });
  assert.ok(m.top + (80 + BOTTOM_AIR_EM) * m.fontPx <= 1107 - 83 + 1e-9);
  assert.ok(m.top >= 39 + COLUMN_START_EM * m.fontPx - 1e-9);
  assert.ok(m.top < 39 + (1107 - 39 - 83 - 54 * m.fontPx) / 2 + COLUMN_START_EM * m.fontPx);
});
test('a theme whose right column is taller than the first HUD\'s still fits it under the icons on a laptop', () => {
  // a plate on every widget makes the column about 60em: on a 1512x982 screen with the Dock and three rows of
  // icons it stays one column, at a smaller type
  const m = layoutMetrics(1512, 982, { top: 38, bottom: 75 }, 0.6, 3, { left: 48, right: 60 });
  assert.ok(m.rightTop + (60 + BOTTOM_AIR_EM) * m.fontPx <= 982 - 75 + 1e-9);
  assert.ok(m.fontPx > 0.5 * 15.12);
});
test('every theme\'s columns start where the first HUD\'s do, whatever the theme\'s own type size', () => {
  const safe = { top: 37, bottom: 70 };
  const first = layoutMetrics(1440, 932, safe, 0.75, 0, { left: 52.3, right: 49.9 });
  const small = layoutMetrics(1440, 932, safe, 0.75 * 0.8, 0, { left: 45, right: 48 }, 0.75);
  assert.ok(small.fontPx < first.fontPx);
  assert.ok(near(small.top, first.top));
  assert.equal(small.rightTop, small.top);
});
