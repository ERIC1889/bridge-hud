import { esc } from '../format.js';

// data: { text, delayMs, by, canAsk, written } (`written`: the text is Codex's line, typed anew when it comes). The text is typed in by main.js through [data-type]. A press on it asks the
// app to have Codex write the line again (`canAsk`: not while Codex is writing, and not on the sample).
// `by` is the small word after the title: that Codex is writing, how the last try ended, or when Codex wrote it.
export function render(el, data) {
  const html = '<div class="lab">Briefing</div>'
    + (data.by ? '<span class="lab by">' + esc(data.by) + '</span>' : '')
    + '<p class="glow-text"' + (data.canAsk ? ' data-hit data-act="write"' : '') + '>'
    + '<span data-type="' + esc(data.text) + '" data-delay="' + (data.delayMs ?? 0) + '"></span><i class="caret mover"></i></p>';
  if (el._html === html) return;
  el._html = html;
  el.innerHTML = html;
}
