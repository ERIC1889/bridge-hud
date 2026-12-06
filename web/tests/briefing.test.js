import test from 'node:test';
import assert from 'node:assert/strict';
import { render } from '../js/widgets/briefing.js';
import { lineStart } from '../js/typing.js';

const html = (data) => { const el = {}; render(el, data); return el.innerHTML; };

test('the sample line cannot be pressed and has no word after the title', () => {
  const out = html({ text: '좋은 오후입니다.', delayMs: 500 });
  assert.ok(out.includes('data-type="좋은 오후입니다."'));
  assert.ok(!out.includes('data-act'));
  assert.ok(!out.includes('data-hit'));
  assert.ok(!out.includes('class="lab by"'));
});

test('a line that can be written again takes a press, and the word after the title says who wrote it', () => {
  const out = html({ text: '<b>14시</b>에 워크숍', delayMs: 500, by: 'Codex <09:12>', canAsk: true });
  assert.ok(out.includes('data-act="write"'));
  assert.ok(out.includes('data-hit'));
  assert.ok(out.includes('<span class="lab by">Codex &lt;09:12&gt;</span>'));
  assert.ok(out.includes('data-type="&lt;b&gt;14시&lt;/b&gt;에 워크숍"'));
  // the title comes first: it is what folds the unit
  assert.ok(out.indexOf('<div class="lab">Briefing</div>') < out.indexOf('class="lab by"'));
});

test('while Codex writes the line takes no press', () => {
  const out = html({ text: '좋은 오후입니다.', delayMs: 500, by: 'Codex가 쓰는 중', canAsk: false });
  assert.ok(!out.includes('data-act'));
  assert.ok(out.includes('Codex가 쓰는 중'));
});

test('a line that replaces another is typed from its first letter', () => {
  const first = lineStart(null, '예시', 1000);
  assert.deepEqual(first, { text: '예시', at: 0 }); // the first line is typed from the boot
  assert.equal(lineStart(first, '예시', 2000), first);
  assert.deepEqual(lineStart(first, '좋은 오후입니다.', 2000), { text: '좋은 오후입니다.', at: 2000 });
  // the app's own sentence changing (a count, the greeting) appears whole, as it did before Codex wrote lines
  assert.deepEqual(lineStart(first, '좋은 오후입니다.', 2000, false), { text: '좋은 오후입니다.', at: 0 });
  assert.deepEqual(lineStart({ text: 'Codex의 글', at: 2000 }, '앱의 글', 9000, false), { text: '앱의 글', at: 2000 });
});
