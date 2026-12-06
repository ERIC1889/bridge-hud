import test from 'node:test';
import assert from 'node:assert/strict';
import { cleanMoved, clampDelta, movedBy, DRAG_START_PX } from '../js/move.js';

test('only known units with two finite numbers are kept, rounded and within reach', () => {
  const got = cleanMoved({
    today: { x: 1.239, y: -4 }, nope: { x: 1, y: 1 }, core: { x: '1', y: 2 }, log: { x: 0, y: 0 },
    debrief: { x: 999, y: -999 }, briefing: null, captures: { x: NaN, y: 1 }, dial: { x: 1, y: 1 },
  });
  assert.deepEqual(got, { today: { x: 1.24, y: -4 }, debrief: { x: 200, y: -200 } });
  assert.deepEqual(cleanMoved(null), {});
  assert.deepEqual(cleanMoved([{ x: 1, y: 1 }]), {});
  assert.deepEqual(cleanMoved('today'), {});
});

test('a drag turns pixels into em, from where the unit was', () => {
  assert.deepEqual(movedBy({ x: 1, y: 2 }, 24.62, -12.31, 12.31), { x: 3, y: 1 });
  assert.deepEqual(movedBy({ x: 0, y: 0 }, 5, 0, 12.31), { x: 0.41, y: 0 });
});

test('the title that is held stays on the screen', () => {
  const box = { left: 100, top: 200, right: 160, bottom: 212 };
  const bounds = { left: 0, top: 39, right: 1710, bottom: 1024 };
  assert.deepEqual(clampDelta(10, -20, box, bounds), { x: 10, y: -20 });
  assert.deepEqual(clampDelta(-500, -500, box, bounds), { x: -100, y: -161 });
  assert.deepEqual(clampDelta(5000, 5000, box, bounds), { x: 1550, y: 812 });
});

test('a press becomes a drag after a few pixels', () => {
  assert.equal(DRAG_START_PX, 5);
});
