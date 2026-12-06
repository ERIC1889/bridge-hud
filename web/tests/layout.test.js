import test from 'node:test';
import assert from 'node:assert/strict';
import { fontSizePx } from '../js/layout.js';

test('width decides the size when there is room', () => {
  assert.equal(fontSizePx(1710, 1107, { top: 39, bottom: 83 }), 17.1);
});
test('a short safe area shrinks everything', () => {
  assert.ok(Math.abs(fontSizePx(1710, 900, { top: 39, bottom: 83 }) - 778 / 53.5) < 1e-9);
});
