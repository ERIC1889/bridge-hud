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

import { tickMsFor, TICK_MS, SLOW_TICK_MS } from '../js/motion.js';
test('the ticker runs at 100 ms only while a core moves fast, 200 ms otherwise', () => {
  assert.equal(TICK_MS, 100);
  assert.equal(SLOW_TICK_MS, 200);
  assert.equal(tickMsFor([]), SLOW_TICK_MS);
  assert.equal(tickMsFor([{ phase: 'idle', age: 1 }]), SLOW_TICK_MS);
  assert.equal(tickMsFor([{ phase: 'stalled', age: 0 }]), SLOW_TICK_MS);
  assert.equal(tickMsFor([{ phase: 'finished', age: 2 }]), SLOW_TICK_MS); // the flash is over
  assert.equal(tickMsFor([{ phase: 'finished', age: 0.1 }]), TICK_MS);
  assert.equal(tickMsFor([{ phase: 'working', age: 50 }]), TICK_MS);
  assert.equal(tickMsFor([{ phase: 'attention', age: 50 }]), TICK_MS);
  assert.equal(tickMsFor([{ phase: 'idle', age: 1 }, { phase: 'attention', age: 3 }]), TICK_MS);
});

import { corePulse } from '../js/motion.js';
test('the core breathes when idle, blinks when it needs attention, flashes once when finished', () => {
  near(corePulse('idle', 0, 5).scale, 0.9);
  near(corePulse('idle', 2.4, 5).scale, 1.06);
  assert.equal(corePulse('attention', 0.1, 5).opacity, 1);
  assert.ok(corePulse('attention', 0.7, 5).opacity < 0.5);
  assert.ok(corePulse('finished', 0, 0.1).scale > 1.2);
  assert.deepEqual(corePulse('finished', 0, 2), { scale: 1.06, opacity: 1, settled: true });
  assert.deepEqual(corePulse('stalled', 0, 2), { scale: 1, opacity: 1, settled: true });
});
