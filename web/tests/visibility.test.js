import { test } from 'node:test';
import assert from 'node:assert/strict';

const toggles = [];
globalThis.document = { querySelector: () => ({ classList: { toggle: (c, on) => toggles.push([c, on]) } }) };
const { setVisible, onVisible, isVisible } = await import('../js/visibility.js');

test('setVisible pauses the scene and tells subscribers', () => {
  const seen = [];
  onVisible((v) => seen.push(v));
  assert.equal(isVisible(), true);
  setVisible(false);
  setVisible(true);
  assert.deepEqual(seen, [false, true]);
  assert.deepEqual(toggles, [['paused', true], ['paused', false]]);
  assert.equal(isVisible(), true);
});
