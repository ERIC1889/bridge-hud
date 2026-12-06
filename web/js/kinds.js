// The marks of what the input window saves. The kinds are told apart by shape, not by colour: a triangle for a
// problem, a diamond for a decision, a ticked circle for a fix, a square for a memo.
const LINE = 'fill="none" stroke="currentColor" stroke-width="1.3"';
const MARKS = {
  problem: '<path d="M6 1.2 L11 10.4 H1 Z" ' + LINE + ' stroke-linejoin="round"/>',
  decision: '<path d="M6 .8 L11.2 6 L6 11.2 L.8 6 Z" ' + LINE + ' stroke-linejoin="round"/>',
  fix: '<circle cx="6" cy="6" r="4.9" ' + LINE + '/><path d="M3.6 6.2 L5.3 7.9 L8.5 4.3" ' + LINE + ' stroke-linecap="round" stroke-linejoin="round"/>',
  memo: '<rect x="1.5" y="1.5" width="9" height="9" ' + LINE + '/>',
};

// The record kinds in the order they are offered, with their words.
export const RECORD_KINDS = [['problem', '문제'], ['decision', '결정'], ['fix', '해결']];

export function kindIcon(kind) {
  return '<svg viewBox="0 0 12 12">' + (Object.hasOwn(MARKS, kind) ? MARKS[kind] : MARKS.memo) + '</svg>';
}
