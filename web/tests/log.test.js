import test from 'node:test';
import assert from 'node:assert/strict';
import { render } from '../js/widgets/log.js';
import { render as renderDebrief } from '../js/widgets/debrief.js';
import { render as renderToday } from '../js/widgets/today.js';
import { kindIcon, RECORD_KINDS } from '../js/kinds.js';

const html = (fn, data) => { const el = {}; fn(el, data); return el.innerHTML; };
const LOG = {
  project: 'Example / 백엔드', count: '기록 2건', empty: '', canWrite: true, canOpen: true, hotkey: '⌃⌥L',
  items: [
    { kind: 'problem', label: '문제', text: '끊기면 <복구>가 안 됨', when: '12:02', old: false },
    { kind: 'decision', label: '결정', text: '스트리밍으로', when: '어제 23:05', old: true },
  ],
};

test('the kinds have a mark each and an unknown kind is drawn as a memo', () => {
  assert.deepEqual(RECORD_KINDS.map(([id]) => id), ['problem', 'decision', 'fix']);
  const marks = ['problem', 'decision', 'fix', 'memo'].map(kindIcon);
  assert.equal(new Set(marks).size, 4);
  assert.equal(kindIcon('constructor'), kindIcon('memo'));
});
test('the Log shows its records, and its count and button can be pressed', () => {
  const h = html(render, LOG);
  assert.ok(h.includes('<span class="lab sum" data-act="open" data-hit>Example / 백엔드　기록 2건</span>'));
  assert.ok(h.includes('<div class="ent"><span class="kind">' + kindIcon('problem') + '문제</span><span class="x">끊기면 &lt;복구&gt;가 안 됨</span><span class="w num">12:02</span></div>'));
  assert.ok(h.includes('<div class="ent old"><span class="kind">' + kindIcon('decision') + '결정</span>'));
  assert.ok(h.includes('<a class="cut" data-act="write" data-hit>기록하기</a><span class="lab">⌃⌥L</span>'));
});
test('a Log without records says so, and without a project nothing can be pressed', () => {
  const h = html(render, { project: '', count: '기록 0건', empty: '아직 기록이 없습니다', canWrite: false, canOpen: false, hotkey: '', items: [] });
  assert.ok(h.includes('<div class="ent none">아직 기록이 없습니다</div>'));
  assert.ok(h.includes('<a class="cut off">기록하기</a>'));
  assert.ok(!h.includes('data-act'));
  assert.ok(h.includes('<span class="lab sum">기록 0건</span>'));
});
test('at most four records are drawn', () => {
  const many = { ...LOG, items: Array.from({ length: 9 }, (_, i) => ({ kind: 'fix', label: '해결', text: 't' + i, when: '', old: false })) };
  assert.equal(html(render, many).match(/class="ent"/g).length, 4);
});
test('Debrief shows the last text, what it was made from, and its buttons', () => {
  const h = html(renderDebrief, { meta: '포트폴리오용　오늘 12:05', text: '첫 <글>', busy: '', empty: '', source: '기록 14건과 커밋 31개로 정리', note: '전체 보기', canOpen: true, canRun: true });
  assert.ok(h.includes('<span class="lab">Debrief</span><span class="lab">포트폴리오용　오늘 12:05</span>'));
  assert.ok(h.includes('<div class="dtext">첫 &lt;글&gt;</div>'));
  assert.ok(h.includes('<div class="lab src">기록 14건과 커밋 31개로 정리</div>'));
  assert.ok(h.includes('<a class="cut" data-act="portfolio" data-hit>포트폴리오용</a><a class="cut" data-act="retro" data-hit>회고용</a>'));
  assert.ok(h.includes('<span class="lab note" data-act="open" data-hit>전체 보기</span>'));
});
test('while Codex works the line says so and nothing can be pressed', () => {
  const h = html(renderDebrief, { meta: '회고용　정리 중', text: '', busy: 'Codex가 기록 14건을 읽고 있습니다', empty: '', source: '', note: '', canOpen: false, canRun: false });
  assert.ok(h.includes('<div class="dtext busy layered"><i class="mover"><svg'));
  assert.ok(h.includes('<span>Codex가 기록 14건을 읽고 있습니다</span>'));
  assert.ok(!h.includes('data-act'));
  assert.equal(h.match(/class="cut off"/g).length, 2);
});
test('a Debrief with nothing saved yet says so', () => {
  const h = html(renderDebrief, { meta: '', text: '', busy: '', empty: '아직 정리한 글이 없습니다', source: '', note: '', canOpen: false, canRun: true });
  assert.ok(h.includes('<div class="dtext none">아직 정리한 글이 없습니다</div>'));
  assert.ok(h.includes('<span class="lab note"></span>'));
});
test('the last memos are listed under the buttons of Today, a waiting one marked', () => {
  const memos = [
    { text: '우유 <사기>', when: '12:02', waiting: true, old: false },
    { text: '둘째', when: '어제 23:05', waiting: false, old: true },
    { text: '셋째', when: '12월 5일', waiting: false, old: true },
    { text: '넷째', when: '12월 4일', waiting: false, old: true },
  ];
  const h = html(renderToday, { events: [], note: '', allow: '', unsent: 1, canStart: true, memos });
  assert.ok(h.includes('<div class="memos"><div class="ent wait"><span class="kind">' + kindIcon('memo') + '</span><span class="x">우유 &lt;사기&gt;</span><span class="w num">대기</span></div>'));
  assert.ok(h.includes('<div class="ent old"><span class="kind">' + kindIcon('memo') + '</span><span class="x">둘째</span><span class="w num">어제 23:05</span></div>'));
  assert.ok(!h.includes('넷째'));
  assert.ok(!html(renderToday, { events: [], unsent: 0, canStart: true }).includes('class="memos"'));
  assert.ok(!html(renderToday, { events: [], unsent: 0, canStart: true, memos: 'x' }).includes('class="memos"'));
});
