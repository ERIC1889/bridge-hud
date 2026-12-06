export const MAX_DOTS = 5;

// { dots: [x, …], more: n }: x positions (viewBox units) of the commits ahead, at most MAX_DOTS, and how many are not drawn.
export function schematic({ ahead, onBase }) {
  if (onBase) return { dots: [], more: 0 };
  const count = Math.max(0, Math.floor(ahead) || 0);
  const n = Math.min(count, MAX_DOTS);
  const dots = [];
  for (let i = 0; i < n; i++) dots.push(90 + (120 * (i + 1)) / (n + 1));
  return { dots, more: count - n };
}
