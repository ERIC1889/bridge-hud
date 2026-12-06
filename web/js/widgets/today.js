import { esc, editAttrs } from '../format.js';
import { kindIcon } from '../kinds.js';

export const MEMO_ROWS = 3;
export const WAITING_LABEL = '대기';

export const BUTTONS = ['작업 시작', '빠른 메모'];

// data: { events: [{ time, title, far }], note, allow, unsent, canStart }
// `allow` (the calendar may not be read) replaces the rows with a button; `note` is the line for an empty day.
// Under the list: "작업 시작" can be pressed when there is a project to start (`canStart`), "빠른 메모" always;
// `unsent` is how many quick memos (and changes to them) are still waiting on this Mac. `memos`
// ([{ id, text, when, waiting, old }]) are the last memos written, newest first: a memo Notion does not have as it
// reads here shows "대기" where the others show their time. A memo the app named (`id`) can be pressed: the input
// window opens on it, to rewrite or remove it.
function memoRows(memos) {
  const rows = (Array.isArray(memos) ? memos : []).slice(0, MEMO_ROWS).map((m) => '<div class="ent' + (m.old ? ' old' : '') + (m.waiting ? ' wait' : '') + '"' + editAttrs('memo-edit', m.id) + '>'
    + '<span class="kind">' + kindIcon('memo') + '</span><span class="x">' + esc(m.text) + '</span>'
    + '<span class="w num">' + esc(m.waiting ? WAITING_LABEL : m.when) + '</span></div>').join('');
  return rows ? '<div class="memos">' + rows + '</div>' : '';
}

export function render(el, data) {
  let rows = (data.events ?? []).map((e) => '<div class="ev' + (e.far ? ' far' : '') + '"><b class="num">' + esc(e.time) + '</b><span class="tt">' + esc(e.title) + '</span></div>').join('');
  if (data.allow) rows = '<div class="ev ask"><a class="cut" data-act="calendar" data-hit>' + esc(data.allow) + '</a></div>';
  else if (!rows && data.note) rows = '<div class="ev note">' + esc(data.note) + '</div>';
  const unsent = Math.min(999, Math.floor(Number(data.unsent) || 0));
  const html = '<div class="lab">Today</div>' + rows
    + '<div class="btns" style="display:flex;align-items:center;gap:.8em;margin-top:1.1em">'
    + (data.canStart ? '<a class="cut" data-act="start" data-hit>' : '<a class="cut off">') + BUTTONS[0] + '</a>'
    + '<a class="cut" data-act="memo" data-hit>' + BUTTONS[1] + '</a>'
    + (unsent > 0 ? '<span class="unsent"><b class="num">' + unsent + '</b>건 대기</span>' : '') + '</div>'
    + memoRows(data.memos);
  if (el._html === html) return;
  el._html = html;
  el.innerHTML = html;
}
