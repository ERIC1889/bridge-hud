import test from 'node:test';
import assert from 'node:assert/strict';
import { render, parts } from '../js/widgets/captures.js';

const SRC = 'data:image/jpeg;base64,/9j/4AAQSkZJRg==';
const live = (items, extra = {}) => ({ summary: '최근 7일 2장', empty: '', items, ...extra });
const html = (data, limit) => { const el = {}; render(el, data, 0, limit); return el.innerHTML; };

test('the sample is drawn as before and only the capture button can be pressed', () => {
  const h = html({ summary: '최근 7일 12장', items: [{ kind: 'code', label: '2분 전' }, { kind: 'term', label: '로그인 오류', kept: true }] });
  assert.ok(h.includes('<use href="#sh-code"/>'));
  assert.ok(h.includes('<i class="kept"></i>'));
  assert.ok(h.includes('<div class="t k">로그인 오류</div>'));
  assert.equal(h.match(/data-act="[a-z]+"/g).join(), 'data-act="shoot"');
  assert.ok(!h.includes('<img'));
});
test('a capture from the app shows its picture and can be picked, kept and sent to the Trash', () => {
  const h = html(live([{ id: 'a1', src: SRC, label: '2분 전', kept: false }]));
  assert.ok(h.includes('<div class="th" data-id="a1"><div class="im" data-act="pick" data-hit><img src="' + SRC + '" alt="" draggable="false">'));
  assert.ok(h.includes('<span data-act="keep" data-hit>보관</span><span data-act="trash" data-hit>지우기</span>'));
  assert.ok(h.includes('<span class="lab sum" data-act="folder" data-hit>최근 7일 2장</span>'));
  assert.ok(h.includes('<div class="t">2분 전</div>'));
});
test('a kept capture has the corner mark, its name, and can be released', () => {
  const h = html(live([{ id: 'k1', src: SRC, label: '<로그인 오류>', kept: true }]));
  assert.ok(h.includes('<i class="kept"></i>'));
  assert.ok(h.includes('<span data-act="release" data-hit>보관 해제</span>'));
  assert.ok(h.includes('<div class="t k">&lt;로그인 오류&gt;</div>'));
});
test('only a small picture carried in the value is shown, never an address', () => {
  for (const src of ['https://example.org/a.png', 'file:///etc/passwd', 'data:text/html;base64,PGI+', 'data:image/jpeg;base64,x" onerror="x', 'javascript:alert(1)', undefined]) {
    const h = html(live([{ id: 'a1', src, label: 'x' }]));
    assert.ok(!h.includes('<img'), String(src));
    assert.ok(!h.includes('onerror'));
  }
  assert.ok(html(live([{ id: 'a"b', src: SRC, label: 'x' }])).includes('data-id="a&quot;b"'));
});
test('the desktop shows four pictures and the menu bar list five', () => {
  const items = [1, 2, 3, 4, 5, 6].map((n) => ({ id: 'c' + n, src: SRC, label: n + '분 전' }));
  assert.equal(html(live(items)).match(/class="th"/g).length, 4);
  assert.equal(html(live(items), 5).match(/class="th"/g).length, 5);
});
test('an empty folder says so beside the button', () => {
  const h = html(live([], { summary: '최근 7일 0장', empty: '아직 캡처가 없습니다' }));
  assert.ok(h.includes('<div class="t none">아직 캡처가 없습니다</div>'));
  assert.ok(h.includes('data-act="shoot"'));
  assert.ok(!h.includes('class="th"'));
});
test('words that move on do not change the frame; a picture, an id or the kept mark does', () => {
  const a = parts(live([{ id: 'a1', src: SRC, label: '2분 전' }]));
  const later = parts(live([{ id: 'a1', src: SRC, label: '3분 전' }], { summary: '최근 7일 3장' }));
  assert.equal(a.frame, later.frame);
  assert.deepEqual(later.labels, ['3분 전']);
  assert.equal(later.summary, '최근 7일 3장');
  assert.notEqual(a.frame, parts(live([{ id: 'a2', src: SRC, label: '2분 전' }])).frame);
  assert.notEqual(a.frame, parts(live([{ id: 'a1', src: SRC, label: '2분 전', kept: true }])).frame);
  assert.notEqual(a.frame, parts(live([{ id: 'a1', src: SRC + 'AA', label: '2분 전' }])).frame);
  assert.notEqual(a.frame, parts({ summary: 'x', items: [{ id: 'a1', src: SRC, label: '2분 전' }] }).frame);
});
test('with the same pictures only the words are replaced', () => {
  const texts = [{ textContent: '2분 전' }];
  const sum = { textContent: '최근 7일 2장' };
  const el = { querySelector: () => sum, querySelectorAll: () => texts };
  render(el, live([{ id: 'a1', src: SRC, label: '2분 전' }]));
  el.innerHTML = 'kept';
  render(el, live([{ id: 'a1', src: SRC, label: '3분 전' }], { summary: '최근 7일 3장' }));
  assert.equal(el.innerHTML, 'kept');
  assert.equal(texts[0].textContent, '3분 전');
  assert.equal(sum.textContent, '최근 7일 3장');
});
