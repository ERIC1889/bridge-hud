import test from 'node:test';
import assert from 'node:assert/strict';
import { captureMessage, watchCaptures } from '../js/capture-actions.js';

// A stand-in for an element: `act` is its data-act, `id` the data-id of the picture it is in.
const target = (act, id) => ({
  closest(selector) {
    if (selector.includes('[data-act]')) return act ? { dataset: { act }, closest: (s) => (s === '[data-id]' && id ? { dataset: { id } } : null) } : null;
    return null;
  },
});

test('the button and the count ask for a capture and for the folder', () => {
  assert.deepEqual(captureMessage(target('shoot')), { type: 'capture.shoot' });
  assert.deepEqual(captureMessage(target('folder')), { type: 'capture.folder' });
  assert.equal(captureMessage(target('shoot'), true), null);
});
test('a picture copies on a click and opens on a double click', () => {
  assert.deepEqual(captureMessage(target('pick', 'a1')), { type: 'capture.copy', id: 'a1' });
  assert.deepEqual(captureMessage(target('pick', 'a1'), true), { type: 'capture.open', id: 'a1' });
});
test('the words on a picture keep, release and trash it, once', () => {
  assert.deepEqual(captureMessage(target('keep', 'a1')), { type: 'capture.keep', id: 'a1' });
  assert.deepEqual(captureMessage(target('release', 'a1')), { type: 'capture.release', id: 'a1' });
  assert.deepEqual(captureMessage(target('trash', 'a1')), { type: 'capture.trash', id: 'a1' });
  assert.equal(captureMessage(target('trash', 'a1'), true), null);
});
test('nothing is asked without a picture id, for an unknown act, or outside the widget', () => {
  assert.equal(captureMessage(target('pick')), null);
  assert.equal(captureMessage(target('trash')), null);
  assert.equal(captureMessage(target('explode', 'a1')), null);
  assert.equal(captureMessage(target(null)), null);
  assert.equal(captureMessage(null), null);
});

// A root that takes listeners, as the page's scene does.
function wired() {
  const handlers = {};
  const sent = [];
  watchCaptures({ addEventListener: (type, fn) => { handlers[type] = fn; } }, (m) => sent.push(m));
  return { sent, fire: (type, e) => handlers[type](e) };
}
test('the second click of a double click does not act on the picture that slid under the pointer', () => {
  const { sent, fire } = wired();
  fire('mousedown', { button: 0, target: target('trash', 'a1'), clientX: 5, clientY: 5 });
  fire('click', { target: target('trash', 'a1'), detail: 1 });
  // the list is drawn again without a1: the same spot now holds the words of b2
  fire('mousedown', { button: 0, target: target('trash', 'b2'), clientX: 5, clientY: 5 });
  fire('click', { target: target('trash', 'b2'), detail: 2 });
  fire('dblclick', { target: target('trash', 'b2'), detail: 2 });
  assert.deepEqual(sent, [{ type: 'capture.trash', id: 'a1' }]);
  // a picture still copies on each click and opens on the double click
  fire('click', { target: target('pick', 'a1'), detail: 1 });
  fire('click', { target: target('pick', 'a1'), detail: 2 });
  fire('dblclick', { target: target('pick', 'a1'), detail: 2 });
  assert.deepEqual(sent.slice(1).map((m) => m.type), ['capture.copy', 'capture.copy', 'capture.open']);
});
