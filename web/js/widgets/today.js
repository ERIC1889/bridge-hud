import { esc } from '../format.js';

// Stage 6 makes these work; until then they are drawn but take no clicks.
export const BUTTONS = ['작업 시작', '빠른 메모'];

// data: { events: [{ time, title, far }], note, allow, buttons? }
// `allow` (the calendar may not be read) replaces the rows with a button; `note` is the line for an empty day.
export function render(el, data) {
  let rows = (data.events ?? []).map((e) => '<div class="ev' + (e.far ? ' far' : '') + '"><b class="num">' + esc(e.time) + '</b><span class="tt">' + esc(e.title) + '</span></div>').join('');
  if (data.allow) rows = '<div class="ev ask"><a class="cut" data-act="calendar" data-hit>' + esc(data.allow) + '</a></div>';
  else if (!rows && data.note) rows = '<div class="ev note">' + esc(data.note) + '</div>';
  const html = '<div class="lab">Today</div>' + rows
    + '<div class="btns" style="display:flex;gap:.8em;margin-top:1.1em">' + (data.buttons ?? BUTTONS).map((b) => '<a class="cut">' + esc(b) + '</a>').join('') + '</div>';
  if (el._html === html) return;
  el._html = html;
  el.innerHTML = html;
}
