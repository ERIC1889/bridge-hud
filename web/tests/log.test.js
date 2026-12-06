import test from 'node:test';
import assert from 'node:assert/strict';
import { render } from '../js/widgets/log.js';
import { render as renderDebrief, renderReader } from '../js/widgets/debrief.js';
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
const TEXT = [{ kind: 'h', text: '첫 <글>' }, { kind: 'p', text: '문단' }, { kind: 'li', text: '항목' }];
test('Debrief shows how the last text starts, what it was made from, and its buttons', () => {
  const h = html(renderDebrief, { meta: '포트폴리오용　오늘 12:05', blocks: TEXT, busy: '', empty: '', source: '기록 14건과 커밋 31개로 정리', note: '', fresh: false, canOpen: true, canRun: true });
  assert.ok(h.includes('<span class="lab">Debrief</span><span class="lab">포트폴리오용　오늘 12:05</span>'));
  assert.ok(h.includes('<div class="dtext" data-act="read" data-hit><p class="b-h">첫 &lt;글&gt;</p><p class="b-p">문단</p><p class="b-li">항목</p></div>'));
  assert.ok(h.includes('<div class="lab src">기록 14건과 커밋 31개로 정리</div>'));
  assert.ok(h.includes('<a class="cut" data-act="portfolio" data-hit>포트폴리오용</a><a class="cut" data-act="retro" data-hit>회고용</a>'));
  assert.ok(h.includes('<span class="lab note link" data-act="read" data-hit>전체 보기</span>'));
});
test('a word about what just happened takes the place of "전체 보기"', () => {
  const h = html(renderDebrief, { meta: '', blocks: TEXT, busy: '', empty: '', source: '', note: '클립보드에 <복사>했습니다', fresh: true, canOpen: true, canRun: true });
  assert.ok(h.includes('<span class="lab note said">클립보드에 &lt;복사&gt;했습니다</span>'));
  assert.ok(!h.includes('전체 보기'));
});
test('only the start of a long text is in the widget', () => {
  const many = Array.from({ length: 40 }, (_, i) => ({ kind: 'p', text: 't' + i }));
  const h = html(renderDebrief, { meta: '', blocks: many, busy: '', empty: '', source: '', note: '', canOpen: true, canRun: true });
  assert.equal(h.match(/class="b-p"/g).length, 6);
});
test('while Codex works the line says so and nothing can be pressed', () => {
  const h = html(renderDebrief, { meta: '회고용　정리 중', blocks: [], busy: 'Codex가 기록 14건을 읽고 있습니다', empty: '', source: '', note: '', canOpen: false, canRun: false });
  assert.ok(h.includes('<div class="dtext busy layered"><i class="mover"><svg'));
  assert.ok(h.includes('<span>Codex가 기록 14건을 읽고 있습니다</span>'));
  assert.ok(!h.includes('data-act'));
  assert.equal(h.match(/class="cut off"/g).length, 2);
});
test('a Debrief with nothing saved yet says so', () => {
  const h = html(renderDebrief, { meta: '', blocks: [], busy: '', empty: '아직 정리한 글이 없습니다', source: '', note: '', canOpen: false, canRun: true });
  assert.ok(h.includes('<div class="dtext none">아직 정리한 글이 없습니다</div>'));
  assert.ok(h.includes('<span class="lab note"></span>'));
  assert.ok(html(renderDebrief, { blocks: 'x', canRun: false }).includes('<div class="dtext none"></div>'));
});
test('the reader shows the whole text while it is open', () => {
  const data = { meta: '포트폴리오용　오늘 12:05', blocks: Array.from({ length: 40 }, (_, i) => ({ kind: i ? 'p' : 'h', text: '<t' + i + '>' })), busy: '', source: '기록 3건으로 정리', canOpen: true };
  const el = {};
  renderReader(el, data, true);
  assert.equal(el.hidden, false);
  assert.equal(el.innerHTML.match(/class="b-p"/g).length, 39);
  assert.ok(el.innerHTML.includes('<div class="rtext glow-text" data-hit><p class="b-h">&lt;t0&gt;</p>'));
  assert.ok(el.innerHTML.includes('<span class="lab src">기록 3건으로 정리</span><span class="lab link" data-act="open" data-hit>파일 열기</span><span class="lab link" data-act="close" data-hit>닫기</span>'));
  renderReader(el, data, false);
  assert.equal(el.hidden, true);
  assert.equal(el.innerHTML, '');
  // nothing to read, or Codex is writing: the reader is away even when asked for
  renderReader(el, { ...data, blocks: [] }, true);
  assert.equal(el.hidden, true);
  renderReader(el, { ...data, busy: '읽고 있습니다' }, true);
  assert.equal(el.hidden, true);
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
test('a record that has a name can be pressed to rewrite or remove it', () => {
  const items = [
    { id: '1765076520-problem-ab12', kind: 'problem', label: '문제', text: '끊기면', when: '12:02', old: false },
    { id: '"><b>', kind: 'fix', label: '해결', text: '이름이 이상한 줄', when: '12:03', old: false },
    { kind: 'decision', label: '결정', text: '이름 없는 줄', when: '12:04', old: true },
  ];
  const h = html(render, { ...LOG, items });
  assert.ok(h.includes('<div class="ent" data-act="edit" data-id="1765076520-problem-ab12" data-hit><span class="kind">'));
  assert.ok(h.includes('<div class="ent"><span class="kind">' + kindIcon('fix') + '해결</span>'));
  assert.ok(h.includes('<div class="ent old"><span class="kind">' + kindIcon('decision') + '결정</span>'));
  assert.equal(h.match(/data-act="edit"/g).length, 1);
});
test('a memo that has a name can be pressed too, waiting or not', () => {
  const memos = [
    { id: '1765076520-ab12', text: '우유', when: '12:02', waiting: true, old: false },
    { id: 7, text: '둘째', when: '어제 23:05', waiting: false, old: true },
  ];
  const h = html(renderToday, { events: [], unsent: 1, canStart: true, memos });
  assert.ok(h.includes('<div class="ent wait" data-act="memo-edit" data-id="1765076520-ab12" data-hit><span class="kind">'));
  assert.ok(h.includes('<div class="ent old"><span class="kind">'));
  assert.equal(h.match(/data-act="memo-edit"/g).length, 1);
});
