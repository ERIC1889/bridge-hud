// The scene is laid out in em, where 100em is the screen width.
// 58em is the height of the taller column (the right one with four records in the Log), down to its last element.
export const DESIGN_HEIGHT_EM = 58;

// safe: { top, bottom } in px. The scene shrinks if the safe area is too short.
export function fontSizePx(viewportW, viewportH, safe) {
  return Math.min(viewportW / 100, (viewportH - safe.top - safe.bottom) / DESIGN_HEIGHT_EM);
}

export const DEFAULT_SCALE = 0.75;

// Font size (px) with the user scale applied, and the top of the layout (px):
// the layout is centred vertically inside the safe area.
export function layoutMetrics(viewportW, viewportH, safe, scale) {
  const fontPx = fontSizePx(viewportW, viewportH, safe) * scale;
  const free = viewportH - safe.top - safe.bottom - DESIGN_HEIGHT_EM * fontPx;
  return { fontPx, top: safe.top + Math.max(0, free / 2) };
}
