// Visibility of the HUD as told by the app. While hidden the scene is `.paused`
// (CSS stops every animation) and subscribers stop their own timers.
const listeners = [];
let visible = true;

export function isVisible() { return visible; }

// Calls fn(v) on every setVisible, including repeated values; fn must be idempotent.
export function onVisible(fn) { listeners.push(fn); }

export function setVisible(v) {
  visible = !!v;
  document.querySelector('.scene')?.classList.toggle('paused', !visible);
  for (const fn of listeners) fn(visible);
}
