import { esc, editAttrs } from '../format.js';
import { kindIcon } from '../kinds.js';

export const WRITE_LABEL = '기록하기';
export const LOG_ROWS = 4;

// data: { project, count, empty, canWrite, canOpen, hotkey, items: [{ id, kind, label, text, when, old }] }
// The newest records of the project Carry on shows. The count opens the record file (`canOpen`), "기록하기" calls
// the input window (`canWrite`: there is a project to write for); `empty` is the line for a project without records.
// A record the app named (`id`) can be pressed: the input window opens on it, to rewrite or remove it.
export function render(el, data) {
  const rows = (data.items ?? []).slice(0, LOG_ROWS).map((r) => '<div class="ent' + (r.old ? ' old' : '') + '"' + editAttrs('edit', r.id) + '>'
    + '<span class="kind">' + kindIcon(r.kind) + esc(r.label) + '</span><span class="x">' + esc(r.text) + '</span>'
    + '<span class="w num">' + esc(r.when) + '</span></div>').join('');
  const sum = [data.project, data.count].filter(Boolean).map(esc).join('　');
  const html = '<div class="hrow"><span class="lab">Log</span><span class="lab sum"' + (data.canOpen ? ' data-act="open" data-hit' : '') + '>' + sum + '</span></div>'
    + (rows || '<div class="ent none">' + esc(data.empty || '') + '</div>')
    + '<div class="logfoot">' + (data.canWrite ? '<a class="cut" data-act="write" data-hit>' : '<a class="cut off">') + WRITE_LABEL + '</a>'
    + '<span class="lab">' + esc(data.hotkey || '') + '</span></div>';
  if (el._html === html) return;
  el._html = html;
  el.innerHTML = html;
}
