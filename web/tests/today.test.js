import test from 'node:test';
import assert from 'node:assert/strict';
import { render, BUTTONS } from '../js/widgets/today.js';
import { arcDash, arcsMarkup } from '../js/widgets/dial.js';

const html = (data) => { const el = {}; render(el, data); return el.innerHTML; };

test('rows show the time and the escaped title; a far row is marked', () => {
  const h = html({ state: 'ok', events: [{ time: '14:00', title: '<워크숍>', far: false }, { time: '내일 10:00', title: '발표 준비', far: true }], note: '', allow: '' });
  assert.ok(h.includes('<div class="ev"><b class="num">14:00</b><span class="tt">&lt;워크숍&gt;</span></div>'));
  assert.ok(h.includes('<div class="ev far"><b class="num">내일 10:00</b>'));
  assert.ok(!h.includes('data-act="calendar"'));
  for (const b of BUTTONS) assert.ok(h.includes('>' + b + '</a>'));
});
test('the start button can be pressed only with a project; the memo button always', () => {
  const none = html({ state: 'ok', events: [], note: 'x', allow: '' });
  assert.ok(none.includes('<a class="cut off">작업 시작</a>'));
  assert.ok(!none.includes('data-act="start"'));
  assert.ok(none.includes('<a class="cut" data-act="memo" data-hit>빠른 메모</a>'));
  assert.ok(!none.includes('unsent'));
  const some = html({ state: 'ok', events: [], note: 'x', allow: '', canStart: true, unsent: 0 });
  assert.ok(some.includes('<a class="cut" data-act="start" data-hit>작업 시작</a>'));
});
test('memos that are still waiting are counted beside the button', () => {
  assert.ok(html({ events: [], unsent: 2 }).includes('<span class="unsent"><b class="num">2</b>건 대기</span>'));
  assert.ok(!html({ events: [], unsent: '<b>' }).includes('unsent'));
  assert.ok(html({ events: [], unsent: 12345.9 }).includes('<b class="num">999</b>'));
  assert.ok(!html({ events: [], unsent: -1 }).includes('unsent'));
});
test('an empty day shows the note', () => {
  const h = html({ state: 'ok', events: [], note: '오늘은 일정이 없습니다', allow: '' });
  assert.ok(h.includes('<div class="ev note">오늘은 일정이 없습니다</div>'));
});
test('without access the rows give way to one button that can be pressed', () => {
  const h = html({ state: 'ask', events: [{ time: '14:00', title: '워크숍' }], note: '오늘은 일정이 없습니다', allow: '캘린더 접근 허용' });
  assert.ok(h.includes('<a class="cut" data-act="calendar" data-hit>캘린더 접근 허용</a>'));
  assert.ok(!h.includes('워크숍'));
  assert.ok(!h.includes('ev note'));
});
test('the same value is not drawn twice', () => {
  const el = {};
  const data = { state: 'ok', events: [], note: 'x', allow: '' };
  render(el, data);
  el.innerHTML = 'kept';
  render(el, { ...data });
  assert.equal(el.innerHTML, 'kept');
});
test('an event becomes an arc of the 24-hour ring', () => {
  assert.deepEqual(arcDash(840, 900), { dash: '19.37 445.58', offset: '-271.22' });
  assert.deepEqual(arcDash(0, 1440), { dash: '464.96 0.00', offset: '0.00' });
  assert.equal(arcsMarkup([{ start: 840, end: 900 }, { start: 990, end: 1050 }]).match(/<circle/g).length, 2);
  assert.equal(arcsMarkup(undefined), '');
  assert.equal(arcsMarkup([]), '');
});
test('an arc that ends before it starts has no length', () => {
  assert.equal(arcDash(900, 840).dash, '0.00 464.96');
});
