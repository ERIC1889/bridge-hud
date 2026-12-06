// The only place that touches window.hud and webkit.messageHandlers.hud.
const updateHandlers = [];
const bootHandlers = [];
const visibleHandlers = [];

export function post(msg) {
  window.webkit?.messageHandlers?.hud?.postMessage(msg);
}
export function onUpdate(fn) { updateHandlers.push(fn); }
export function onBoot(fn) { bootHandlers.push(fn); }
export function onSetVisible(fn) { visibleHandlers.push(fn); }

window.hud = {
  update(patch) { for (const fn of updateHandlers) fn(patch); },
  setVisible(visible) { for (const fn of visibleHandlers) fn(visible); },
  boot() { for (const fn of bootHandlers) fn(); },
};
