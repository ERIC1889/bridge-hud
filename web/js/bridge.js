// The only place that touches window.hud and webkit.messageHandlers.hud.
const updateHandlers = [];
const bootHandlers = [];
const visibleHandlers = [];
const pointerHandlers = [];

export function post(msg) {
  window.webkit?.messageHandlers?.hud?.postMessage(msg);
}
export function onUpdate(fn) { updateHandlers.push(fn); }
export function onBoot(fn) { bootHandlers.push(fn); }
export function onSetVisible(fn) { visibleHandlers.push(fn); }
// Where the pointer is ({x, y} in page pixels) while it is over something that takes presses; null when it leaves.
export function onPointer(fn) { pointerHandlers.push(fn); }

window.hud = {
  update(patch) { for (const fn of updateHandlers) fn(patch); },
  setVisible(visible) { for (const fn of visibleHandlers) fn(visible); },
  boot() { for (const fn of bootHandlers) fn(); },
  pointer(x, y) {
    const at = Number.isFinite(x) && Number.isFinite(y) ? { x, y } : null;
    for (const fn of pointerHandlers) fn(at);
  },
};
