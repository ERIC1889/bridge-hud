import test from 'node:test';
import assert from 'node:assert/strict';
import { formatElapsed } from '../js/format.js';

test('elapsed time', () => {
  assert.equal(formatElapsed(0), '00:00');
  assert.equal(formatElapsed(252), '04:12');
  assert.equal(formatElapsed(3852), '1:04:12');
});
