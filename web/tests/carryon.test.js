import test from 'node:test';
import assert from 'node:assert/strict';
import { schematic, MAX_DOTS } from '../js/schematic.js';
import { render } from '../js/widgets/carryon.js';

const base = { state: 'ok', project: 'Example / 백엔드', canSwitch: false, title: '첫 응답까지 걸리는 시간 확인', editing: false,
  branch: 'feature/streaming', base: 'main', ahead: 3, onBase: false, changed: '3 files', last: '어제 23:10', openLabel: 'Cursor에서 열기' };
const html = (patch) => { const el = {}; render(el, { ...base, ...patch }); return el.innerHTML; };

test('dots are spread between 90 and 210', () => {
  assert.equal(MAX_DOTS, 5);
  assert.deepEqual(schematic({ ahead: 3, onBase: false }), { dots: [120, 150, 180], more: 0 });
  assert.deepEqual(schematic({ ahead: 1, onBase: false }), { dots: [150], more: 0 });
  assert.deepEqual(schematic({ ahead: 0, onBase: false }), { dots: [], more: 0 });
});
test('more than five commits show five dots and the rest as a number', () => {
  assert.deepEqual(schematic({ ahead: 12, onBase: false }), { dots: [110, 130, 150, 170, 190], more: 7 });
});
test('on the default branch nothing is ahead', () => {
  assert.deepEqual(schematic({ ahead: 4, onBase: true }), { dots: [], more: 0 });
});
test('the real values are drawn and escaped', () => {
  const h = html({ title: '<b>굵게</b>', branch: 'fix/<x>' });
  assert.ok(h.includes('&lt;b&gt;굵게&lt;/b&gt;'));
  assert.ok(h.includes('fix/&lt;x&gt;'));
  assert.ok(!h.includes('<b>굵게'));
  assert.ok(h.includes('data-act="edit"'));
  assert.ok(h.includes('data-act="open"'));
  assert.ok(h.includes('>main<'));
});
test('the project name is a button only with two or more projects', () => {
  assert.ok(!html({}).includes('data-act="next"'));
  assert.ok(html({ canSwitch: true }).includes('data-act="next"'));
});
test('an empty line shows the hint', () => {
  assert.ok(html({ title: '' }).includes('다음 할 일을 적어 두세요'));
});
test('a missing repository or a refused folder says so', () => {
  const norepo = html({ state: 'norepo', branch: '', base: '', changed: '' });
  assert.ok(norepo.includes('저장소를 찾을 수 없습니다'));
  assert.ok(norepo.includes('data-act="edit"'));
  assert.ok(html({ state: 'denied', branch: '', base: '', changed: '' }).includes('폴더에 접근할 수 없습니다'));
});
test('with no project nothing but the fold title can be pressed', () => {
  const h = html({ state: 'empty', project: '', title: '', branch: '', base: '', changed: '', last: '' });
  assert.ok(h.includes('설정 파일에 프로젝트를 등록해 주세요'));
  assert.ok(h.includes('~/.config/bridge-hud/config.json'));
  assert.ok(!h.includes('data-act='));
});
test('while the edit panel is open the title is marked', () => {
  assert.ok(html({ editing: true }).includes('editing'));
  assert.ok(!html({}).includes('editing'));
});
test('while the edit panel is open the title cannot be pressed', () => {
  const titleTag = (h) => h.match(/<div class="title[^>]*>/)[0];
  assert.ok(titleTag(html({})).includes('data-hit'));
  assert.ok(titleTag(html({})).includes('data-act="edit"'));
  assert.ok(!titleTag(html({ editing: true })).includes('data-hit'));
  assert.ok(!titleTag(html({ editing: true })).includes('data-act'));
});
test('the +N count sits above the branch line, clear of the last dot and inside the picture', () => {
  const m = html({ ahead: 12 }).match(/<text x="([\d.]+)" y="([\d.]+)" font-size="([\d.]+)"[^>]*>\+7<\/text>/);
  assert.ok(m, 'a +7 label');
  const [x, y, size] = m.slice(1).map(Number);
  const lineTop = 12 - 2 / 2;          // the branch line: y 12, 2 wide
  const lastDotRight = 190 + 3.4 + 0.8; // the fifth dot: x 190, r 3.4, stroke 1.6
  assert.ok(y <= lineTop - 1, 'the digits (no descenders) end above the line');
  assert.ok(y - size * 0.75 >= 0, 'the digits start inside the picture');
  assert.ok(x >= lastDotRight + 2, 'the label starts right of the last dot');
});
