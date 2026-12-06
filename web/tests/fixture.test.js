import test from 'node:test';
import assert from 'node:assert/strict';
import { render } from '../js/widgets/fixture.js';

// A stand-in element: the countdown line is the one thing render() looks up.
function stub() {
  const cd = { textContent: '' };
  return { cd, classList: { set: new Set(), toggle(name, on) { if (on) this.set.add(name); else this.set.delete(name); } }, querySelector: () => cd };
}
const base = { hidden: false, home: 'MCI', away: 'CHE', when: 'Sun 02:30 KST', kickoff: 1797096600, stale: false };

test('the fixture shows both codes, the time and the countdown', () => {
  const el = stub();
  render(el, base, (1797096600 - 90061) * 1000);
  assert.ok(el.innerHTML.includes('<div class="lab">Next fixture</div>'));
  assert.ok(el.innerHTML.includes('MCI<i>v</i>CHE'));
  assert.ok(el.innerHTML.includes('Sun 02:30 KST'));
  assert.equal(el.cd.textContent, 'T− 1d 01:01:01');
  assert.ok(!el.classList.set.has('stale'));
});
test('a copy from before a failed fetch is marked stale', () => {
  const el = stub();
  render(el, { ...base, stale: true }, 0);
  assert.ok(el.classList.set.has('stale'));
  render(el, base, 0);
  assert.ok(!el.classList.set.has('stale'));
});
test('with nothing to show the widget is an empty place without a title', () => {
  const el = stub();
  render(el, { hidden: true, home: '', away: '', when: '', kickoff: 0, stale: false }, 0);
  assert.ok(!el.innerHTML.includes('class="lab"'));
  assert.ok(!el.innerHTML.includes('data-hit'));
  assert.ok(el.innerHTML.includes('class="ghost"'));
  assert.ok(!el.classList.set.has('stale'));
});
test('names are escaped', () => {
  const el = stub();
  render(el, { ...base, home: '<b>' }, 0);
  assert.ok(el.innerHTML.includes('&lt;b&gt;'));
});
