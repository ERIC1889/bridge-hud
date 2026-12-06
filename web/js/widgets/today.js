import { esc } from '../format.js';

export const BUTTONS = ['작업 시작', '빠른 메모'];

// data: { events: [{ time, title, far }], note, allow, unsent, canStart }
// `allow` (the calendar may not be read) replaces the rows with a button; `note` is the line for an empty day.
// Under the list: "작업 시작" can be pressed when there is a project to start (`canStart`), "빠른 메모" always;
// `unsent` is how many quick memos are still waiting on this Mac.
export function render(el, data) {
  let rows = (data.events ?? []).map((e) => '<div class="ev' + (e.far ? ' far' : '') + '"><b class="num">' + esc(e.time) + '</b><span class="tt">' + esc(e.title) + '</span></div>').join('');
  if (data.allow) rows = '<div class="ev ask"><a class="cut" data-act="calendar" data-hit>' + esc(data.allow) + '</a></div>';
  else if (!rows && data.note) rows = '<div class="ev note">' + esc(data.note) + '</div>';
  const unsent = Math.min(999, Math.floor(Number(data.unsent) || 0));
  const html = '<div class="lab">Today</div>' + rows
    + '<div class="btns" style="display:flex;align-items:center;gap:.8em;margin-top:1.1em">'
    + (data.canStart ? '<a class="cut" data-act="start" data-hit>' : '<a class="cut off">') + BUTTONS[0] + '</a>'
    + '<a class="cut" data-act="memo" data-hit>' + BUTTONS[1] + '</a>'
    + (unsent > 0 ? '<span class="unsent"><b class="num">' + unsent + '</b>건 대기</span>' : '') + '</div>';
  if (el._html === html) return;
  el._html = html;
  el.innerHTML = html;
}
