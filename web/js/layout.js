// The scene is laid out in em, where 100em is the screen width.
// 53.5em is the height of the tallest layout (down to the last element).
export const DESIGN_HEIGHT_EM = 53.5;

// safe: { top, bottom } in px. The scene shrinks if the safe area is too short.
export function fontSizePx(viewportW, viewportH, safe) {
  return Math.min(viewportW / 100, (viewportH - safe.top - safe.bottom) / DESIGN_HEIGHT_EM);
}
