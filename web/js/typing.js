export const MS_PER_CHAR = 42;

// How many characters are visible `elapsedMs` after the screen appeared.
export function typedLength(elapsedMs, { delayMs, length }) {
  if (elapsedMs < delayMs) return 0;
  return Math.min(length, Math.floor((elapsedMs - delayMs) / MS_PER_CHAR) + 1);
}

// When a widget's latest line began to be typed: `prev` is what this returned last time (null the first time).
// The first line is typed from the boot (at 0); a line that replaces another is typed from its first letter, now.
// `typed` false: the new line is not typed anew, it stands in for the one before (the app's own sentence changing).
export function lineStart(prev, text, now, typed = true) {
  if (prev && prev.text === text) return prev;
  return { text, at: prev ? (typed ? now : prev.at) : 0 };
}
