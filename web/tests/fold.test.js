import test from 'node:test';
import assert from 'node:assert/strict';
import { FOLD_IDS, cleanFolds, toggleFold, rendersWhileFolded } from '../js/fold.js';

test('the eight foldable units', () => {
  assert.deepEqual(FOLD_IDS, ['briefing', 'today', 'carryon', 'captures', 'fixture', 'core', 'log', 'debrief']);
});
test('cleanFolds keeps known names once, in the fixed order', () => {
  assert.deepEqual(cleanFolds(['core', 'today', 'nope', 'today', 7]), ['today', 'core']);
  assert.deepEqual(cleanFolds(null), []);
  assert.deepEqual(cleanFolds('today'), []);
});
test('toggleFold adds, removes and ignores unknown names', () => {
  assert.deepEqual(toggleFold([], 'captures'), ['captures']);
  assert.deepEqual(toggleFold(['captures'], 'today'), ['today', 'captures']);
  assert.deepEqual(toggleFold(['today', 'captures'], 'today'), ['captures']);
  assert.deepEqual(toggleFold(['today'], 'nope'), ['today']);
});
test('the units whose folded row shows live text or buttons keep drawing while folded', () => {
  assert.equal(rendersWhileFolded('core'), true);
  assert.equal(rendersWhileFolded('carryon'), true);
  assert.equal(rendersWhileFolded('today'), true);
  assert.equal(rendersWhileFolded('log'), true);
  assert.equal(rendersWhileFolded('debrief'), true);
  for (const key of ['briefing', 'dial', 'captures', 'fixture', 'nope']) assert.equal(rendersWhileFolded(key), false);
});
