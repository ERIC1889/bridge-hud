import { esc } from '../format.js';

// data: { summary, items: [{ kind, label, kept? }] }; kind is one of code, web, term, chart, chat.
function thumb({ kind, label, kept }) {
  return '<div class="th"><div class="im">' + (kept ? '<i class="kept"></i>' : '')
    + '<svg viewBox="0 0 160 100" preserveAspectRatio="xMidYMid slice"><use href="#sh-' + esc(kind) + '"/></svg>'
    + '<div class="acts"><span>' + (kept ? '보관 해제' : '보관') + '</span><span>지우기</span></div></div>'
    + '<div class="t' + (kept ? ' k' : '') + '">' + esc(label) + '</div></div>';
}

export function render(el, data) {
  const html = '<div class="hrow"><span class="lab">Captures</span><span class="lab">' + esc(data.summary) + '</span></div>'
    + '<div class="cap"><div class="capcol"><a class="shot"><i class="br tl"></i><i class="br tr"></i><i class="br bl"></i><i class="br brr"></i></a><div class="t k">캡처</div></div>'
    + data.items.map(thumb).join('') + '</div>';
  if (el._html === html) return;
  el._html = html;
  el.innerHTML = html;
}
