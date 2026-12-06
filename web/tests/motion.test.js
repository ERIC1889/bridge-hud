import test from 'node:test';
import assert from 'node:assert/strict';
import { spinDeg, pulse, barScale, ping } from '../js/motion.js';

const near = (a, b) => assert.ok(Math.abs(a - b) < 1e-9, a + ' != ' + b);

test('spin makes one turn per period, reversed when asked', () => {
  near(spinDeg(12, 48), 90);
  near(spinDeg(12, 48, true), -90);
  near(spinDeg(48, 48), 0);
});
test('pulse swings between 0.9 and 1.06', () => {
  near(pulse(0).scale, 0.9);
  near(pulse(1.2).scale, 1.06);
  near(pulse(1.2).opacity, 1);
});
test('bars swing between 0.45 and 1.15, each with its own phase', () => {
  near(barScale(0, 0), 0.45);
  near(barScale(0.55, 0), 1.15);
  assert.notEqual(barScale(0, 1), barScale(0, 0));
});
test('ping grows and fades out each cycle', () => {
  near(ping(0).scale, 1);
  near(ping(0).opacity, 0.9);
  assert.ok(ping(1.7).opacity < 0.1 && ping(1.7).scale > 3);
});
