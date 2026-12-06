import test from 'node:test'; import assert from 'node:assert/strict';
import { coreView } from '../js/widgets/core.js';
const base = { workingCount: 1, since: 1000, project: 'example-backend', tokensLabel: '412K', ringFraction: 0.5 };
test('working shows elapsed time and the project', () => {
  assert.deepEqual(coreView({ ...base, phase: 'working' }, 1252), {
    cls: 'core-working', status: '작업 중', elapsed: '04:12', project: 'example-backend', count: '',
    tokens: '오늘 412K tokens', ringDash: '289.0 578.05' });
});
test('two working sessions are counted', () => {
  assert.equal(coreView({ ...base, phase: 'working', workingCount: 2 }, 1252).count, '작업 중 2개');
});
test('the other phases use the sentences from the design', () => {
  const v = (phase, extra) => coreView({ ...base, since: null, phase, ...extra }, 1252);
  assert.equal(v('idle', { workingCount: 0, project: null }).status, '대기');
  assert.equal(v('attention').status, '확인이 필요합니다');
  assert.equal(v('finished').status, '작업이 끝났습니다');
  assert.equal(v('stalled').status, '작업이 멈췄습니다');
  assert.equal(v('finished').elapsed, '');
  assert.equal(v('finished').count, '작업 중 1개');
  assert.equal(v('idle', { workingCount: 0 }).count, '');
});
test('a missing project and a ring fraction out of range are tolerated', () => {
  const v = coreView({ ...base, phase: 'idle', workingCount: 0, project: undefined, ringFraction: 7 }, 1);
  assert.equal(v.project, '');
  assert.equal(v.ringDash, '578.1 578.05');
});

import { ringTakesClicks } from '../js/widgets/core.js';
test('the ring takes clicks only when there is something to acknowledge', () => {
  assert.equal(ringTakesClicks('finished'), true);
  assert.equal(ringTakesClicks('stalled'), true);
  for (const phase of ['idle', 'working', 'attention', undefined]) assert.equal(ringTakesClicks(phase), false);
});
