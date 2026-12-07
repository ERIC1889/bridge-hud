// The scene is laid out in em, where 100em is the screen width at full size. Two columns of units flow down
// the sides of the screen; how tall they are depends on the theme and on what the widgets show, so the page
// measures them (main.js) and the type size is found here.

export const DEFAULT_SCALE = 0.75;
// How far under the top of the layout a column's first unit starts, and the air left between a column and the Dock.
export const COLUMN_START_EM = 1.7;
export const BOTTOM_AIR_EM = 1;
// The first HUD's layout, which every theme keeps its places from: 54em from its top down to the end of the left
// column, centred between the menu bar and the Dock; and its right column, 50em with four records in the Log.
// A column that is shorter leaves the type and the places as they are; one that is taller makes them change.
export const DESIGN_HEIGHT_EM = 54;
export const RIGHT_HEIGHT_EM = 50;

// The desktop's icons stand one under the other at the right edge of the screen. Where the name of the last of
// `rows` icons ends, in px from the top of the screen: 130 for the first, 111 more for each one after it
// (Finder's grid as it is on this Mac). 0 when there are none. The icons do not shrink with the HUD.
export function iconsBottom(rows) {
  return rows > 0 ? 130 + 111 * (rows - 1) : 0;
}
// The space between the last icon's name and the right column.
export const ICON_GAP_PX = 44;
// The HUD is never made smaller than this part of its full size to fit a column on its side of the screen: a
// column that is still too tall then goes on in a second one beside it (hud.css). Half lets a theme with a plate
// on every widget keep its right column whole under three rows of icons on a laptop's screen.
export const SMALLEST = 0.5;

// Where the columns stand at type size `fontPx`, in px: where each starts (the left one where the first HUD's did,
// or higher when it is taller than that one's and would not end above the Dock; the right one with it, or under
// the desktop's icons when there are any) and how much room each has down to the Dock. safe: { top, bottom } in
// px; leftEm: how tall the left column is, in em (0 when not measured yet); placePx: the first HUD's type size
// at the user's scale, which its places are worked out at, so that every theme's columns start at the same place.
export function columnPlaces(viewportH, safe, iconRows, fontPx, leftEm = 0, placePx = fontPx) {
  const under = iconRows > 0 ? iconsBottom(iconRows) + ICON_GAP_PX : 0;
  const bottom = viewportH - safe.bottom;
  const highest = safe.top + COLUMN_START_EM * fontPx;
  const centred = safe.top + COLUMN_START_EM * placePx + Math.max(0, (bottom - safe.top - DESIGN_HEIGHT_EM * placePx) / 2);
  const top = Math.max(highest, Math.min(centred, bottom - (leftEm + BOTTOM_AIR_EM) * fontPx));
  const rightTop = Math.max(top, under);
  return { top, rightTop, room: Math.max(0, bottom - top), rightRoom: Math.max(0, bottom - rightTop) };
}

// The type size in px. scale: the user's size times the theme's. heights: how tall each column is, in em (0 when
// not measured yet). The type is `scale` of the full size (a hundredth of the screen's width, or less on a screen
// too short for the first HUD's layout), made smaller when a column would not fit its side at that size, but no
// smaller than SMALLEST of the full size. The right column counts as no shorter than the first HUD's.
export function fitFontPx(viewportW, viewportH, safe, scale, iconRows = 0, heights = { left: 0, right: 0 }) {
  const under = iconRows > 0 ? iconsBottom(iconRows) + ICON_GAP_PX : 0;
  const bottom = viewportH - safe.bottom;
  const full = Math.min(viewportW / 100, (bottom - safe.top) / DESIGN_HEIGHT_EM);
  const want = full * scale;
  const right = Math.max(heights.right || 0, RIGHT_HEIGHT_EM);
  // a column h em tall that starts COLUMN_START_EM under the menu bar ends BOTTOM_AIR_EM above the Dock
  const fromMenuBar = (h) => (bottom - safe.top) / (COLUMN_START_EM + h + BOTTOM_AIR_EM);
  let fits = Math.min(fromMenuBar(heights.left || 0), fromMenuBar(right));
  if (under > 0) fits = Math.min(fits, (bottom - under) / (right + BOTTOM_AIR_EM));
  return Math.max(Math.min(want, fits), Math.min(want, full * SMALLEST));
}

// Both at once: the type size and where the columns stand at it. userScale: the user's own size, without the
// theme's (the first HUD's places are worked out at it).
export function layoutMetrics(viewportW, viewportH, safe, scale, iconRows = 0, heights = { left: 0, right: 0 }, userScale = scale) {
  const fontPx = fitFontPx(viewportW, viewportH, safe, scale, iconRows, heights);
  const placePx = fitFontPx(viewportW, viewportH, safe, userScale, iconRows);
  return { fontPx, ...columnPlaces(viewportH, safe, iconRows, fontPx, heights.left || 0, placePx) };
}

// A size that only grows a little is not taken: text that wraps differently at another size must not make the
// size go back and forth. `current` is 0 before the first layout.
export function settledFontPx(current, next) {
  return current > 0 && next > current && next < current * 1.02 ? current : next;
}
