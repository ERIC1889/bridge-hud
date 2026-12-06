// The units that can be folded, in the order they are stored and sent.
export const FOLD_IDS = ['briefing', 'today', 'carryon', 'captures', 'fixture', 'core', 'log', 'debrief'];

// Anything in, an array out: known names only, each once, in FOLD_IDS order.
export function cleanFolds(value) {
  if (!Array.isArray(value)) return [];
  return FOLD_IDS.filter((id) => value.includes(id));
}

// Widgets whose folded row shows live text or buttons (the core's status line, carry on's project name, Today's
// two buttons and its waiting count, the Log's project and count, Debrief's kind and time) keep drawing while
// folded; the rest show nothing that changes and draw again when unfolded.
export function rendersWhileFolded(key) {
  return key === 'core' || key === 'carryon' || key === 'today' || key === 'log' || key === 'debrief';
}

// A new array with `id` added or removed. An unknown name changes nothing.
export function toggleFold(folds, id) {
  const next = new Set(cleanFolds(folds));
  if (FOLD_IDS.includes(id)) {
    if (next.has(id)) next.delete(id);
    else next.add(id);
  }
  return cleanFolds([...next]);
}
