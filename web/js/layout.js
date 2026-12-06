// The scene is laid out in em, where 100em is the screen width.
// 53.5em is the height of the tallest layout (down to the last element).
export const DESIGN_HEIGHT_EM = 53.5;

// safe: { top, bottom } in px. The scene shrinks if the safe area is too short.
export function fontSizePx(viewportW, viewportH, safe) {
  return Math.min(viewportW / 100, (viewportH - safe.top - safe.bottom) / DESIGN_HEIGHT_EM);
}

export const DEFAULT_SCALE = 0.85;

// Font size (px) with the user scale applied, and the top of the layout (px):
// the layout is centred vertically inside the safe area.
export function layoutMetrics(viewportW, viewportH, safe, scale) {
  const fontPx = fontSizePx(viewportW, viewportH, safe) * scale;
  const free = viewportH - safe.top - safe.bottom - DESIGN_HEIGHT_EM * fontPx;
  return { fontPx, top: safe.top + Math.max(0, free / 2) };
}
