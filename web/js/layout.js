// The scene is laid out in em, where 100em is the screen width.
// 54em is the height of the left column, from the top of the layout down to its last element. The right column
// starts COLUMN_START_EM lower and is RIGHT_HEIGHT_EM tall with four records in the Log, so it is no taller.
export const DESIGN_HEIGHT_EM = 54;
// The right column, from its first title down to its last element, with four records in the Log.
export const RIGHT_HEIGHT_EM = 51; // 49.9 measured, and a little air above the Dock
// How far under the top of the layout a column's first title stands.
export const COLUMN_START_EM = 1.7;

// safe: { top, bottom } in px. The scene shrinks if the safe area is too short.
export function fontSizePx(viewportW, viewportH, safe) {
  return Math.min(viewportW / 100, (viewportH - safe.top - safe.bottom) / DESIGN_HEIGHT_EM);
}

export const DEFAULT_SCALE = 0.75;

// The desktop's icons stand one under the other at the right edge of the screen. Where the name of the last of
// `rows` icons ends, in px from the top of the screen: 130 for the first, 111 more for each one after it
// (Finder's grid as it is on this Mac). 0 when there are none. The icons do not shrink with the HUD.
export function iconsBottom(rows) {
  return rows > 0 ? 130 + 111 * (rows - 1) : 0;
}
// The space between the last icon's name and the right column.
export const ICON_GAP_PX = 44;
// The HUD is never made smaller than this part of its full size to fit under the icons.
const SMALLEST = 0.6;

// Font size (px) with the user scale applied, the top of the layout (px): the layout is centred vertically
// inside the safe area; and where the right column starts (px): with the left one, or under the desktop's icons
// when those reach lower. The type is no larger than what lets the right column end above the Dock.
export function layoutMetrics(viewportW, viewportH, safe, scale, iconRows = 0) {
  const full = fontSizePx(viewportW, viewportH, safe);
  const under = iconRows > 0 ? iconsBottom(iconRows) + ICON_GAP_PX : 0;
  let fontPx = full * scale;
  if (under > 0) fontPx = Math.min(fontPx, Math.max(full * SMALLEST, (viewportH - safe.bottom - under) / RIGHT_HEIGHT_EM));
  const free = viewportH - safe.top - safe.bottom - DESIGN_HEIGHT_EM * fontPx;
  const top = safe.top + Math.max(0, free / 2);
  return { fontPx, top, rightTop: Math.max(top + COLUMN_START_EM * fontPx, under) };
}
