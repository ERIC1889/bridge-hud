import test from 'node:test';
import assert from 'node:assert/strict';
import { hourAngle } from '../js/widgets/dial.js';

test('the hand goes round once in 24 hours', () => {
  assert.equal(hourAngle(0, 0), 0);
  assert.equal(hourAngle(12, 10), 182.5);
});
