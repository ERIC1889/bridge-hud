import test from 'node:test';
import assert from 'node:assert/strict';
import { typedLength } from '../js/typing.js';

test('typing starts after the delay, one character per 42 ms', () => {
  const o = { delayMs: 500, length: 10 };
  assert.equal(typedLength(499, o), 0);
  assert.equal(typedLength(500, o), 1);
  assert.equal(typedLength(500 + 42 * 4, o), 5);
  assert.equal(typedLength(99999, o), 10);
});
