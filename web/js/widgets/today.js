import { esc } from '../format.js';

// data: { events: [{ time, title, far? }], buttons: [label] }
export function render(el, data) {
  const html = '<div class="lab">Today</div>'
    + data.events.map((e) => '<div class="ev' + (e.far ? ' far' : '') + '"><b class="num">' + esc(e.time) + '</b>' + esc(e.title) + '</div>').join('')
    + '<div class="btns" style="display:flex;gap:.8em;margin-top:1.1em">' + data.buttons.map((b) => '<a class="cut">' + esc(b) + '</a>').join('') + '</div>';
  if (el._html === html) return;
  el._html = html;
  el.innerHTML = html;
}
