import { esc } from '../format.js';

// data: { text, delayMs }. The text is typed in by main.js through [data-type].
export function render(el, data) {
  const html = '<div class="lab">Briefing</div>'
    + '<p><span data-type="' + esc(data.text) + '" data-delay="' + (data.delayMs ?? 0) + '"></span><i class="caret"></i></p>';
  if (el._html === html) return;
  el._html = html;
  el.innerHTML = html;
}
