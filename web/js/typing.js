export const MS_PER_CHAR = 42;

// How many characters are visible `elapsedMs` after the screen appeared.
export function typedLength(elapsedMs, { delayMs, length }) {
  if (elapsedMs < delayMs) return 0;
  return Math.min(length, Math.floor((elapsedMs - delayMs) / MS_PER_CHAR) + 1);
}
