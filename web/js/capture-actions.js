// What the pointer does in a captures widget, turned into messages for the app. Used by the desktop HUD and by the
// menu bar list, so both behave the same.

const KEEP_ACTS = { keep: 'capture.keep', release: 'capture.release', trash: 'capture.trash' };
const DRAG_START_PX = 5;

// The message for a click (or the second click of a double click) on `target`, or null.
// A picture: one click copies it, a double click opens it. The words on it: keep, release, send to the Trash.
export function captureMessage(target, double = false) {
  const act = target?.closest?.('[data-widget="captures"] [data-act]');
  if (!act) return null;
  const kind = act.dataset.act;
  if (kind === 'shoot' || kind === 'folder') return double ? null : { type: 'capture.' + kind };
  const id = act.closest('[data-id]')?.dataset.id;
  if (!id) return null;
  if (kind === 'pick') return { type: double ? 'capture.open' : 'capture.copy', id };
  return !double && KEEP_ACTS[kind] ? { type: KEEP_ACTS[kind], id } : null;
}

// Wires a root element: clicks and double clicks post their message; a picture dragged more than a few pixels asks
// the app to start dragging its file (`capture.drag` with the picture's box), and the click that ends such a drag
// is not a copy.
export function watchCaptures(root, post) {
  let press = null;
  let dragged = false;
  root.addEventListener('mousedown', (e) => {
    const pic = e.button === 0 ? e.target.closest('[data-widget="captures"] [data-act="pick"]') : null;
    const id = pic?.closest('[data-id]')?.dataset.id;
    press = id ? { id, pic, x: e.clientX, y: e.clientY } : null;
    dragged = false;
  });
  root.addEventListener('mousemove', (e) => {
    if (!press || dragged || !(e.buttons & 1)) return;
    if (Math.hypot(e.clientX - press.x, e.clientY - press.y) < DRAG_START_PX) return;
    dragged = true;
    const r = press.pic.getBoundingClientRect();
    post({ type: 'capture.drag', id: press.id, x: r.left, y: r.top, w: r.width, h: r.height });
  });
  root.addEventListener('click', (e) => {
    const wasDrag = dragged;
    dragged = false;
    press = null;
    if (wasDrag) return;
    const msg = captureMessage(e.target, false);
    if (!msg) return;
    // The second click of a double click lands on whatever slid under the pointer after the first one: the words on
    // a picture, the button and the count act once per gesture. A picture still copies (the double click opens it).
    if (e.detail > 1 && msg.type !== 'capture.copy') return;
    post(msg);
  });
  root.addEventListener('dblclick', (e) => {
    const msg = captureMessage(e.target, true);
    if (msg) post(msg);
  });
}
