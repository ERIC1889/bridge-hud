import { esc } from '../format.js';

export const DEBRIEF_BUTTONS = [['portfolio', '포트폴리오용'], ['retro', '회고용']];

// data: { meta, text, busy, empty, source, note, canOpen, canRun }
// The last text Codex wrote from the project's records: its first lines, what it was made from (`source`), and
// its kind and time (`meta`). While Codex works `busy` is the line shown. The two buttons start a run (`canRun`:
// there are records and nothing is running); `note` is "전체 보기", which opens the saved text (`canOpen`), or a
// short word about what just happened.
export function render(el, data) {
  // The turning mark is its own layer, outside the glow, so only it is redrawn as it turns.
  const body = data.busy
    ? '<div class="dtext busy layered"><i class="mover"><svg viewBox="0 0 24 24"><circle class="s1" cx="12" cy="12" r="9" stroke-width="2" stroke-dasharray="18 8 6 8"/></svg></i>'
      + '<span>' + esc(data.busy) + '</span></div>'
    : '<div class="dtext' + (data.text ? '' : ' none') + '">' + esc(data.text || data.empty || '') + '</div>';
  const buttons = DEBRIEF_BUTTONS.map(([act, label]) => (data.canRun ? '<a class="cut" data-act="' + act + '" data-hit>' : '<a class="cut off">') + label + '</a>').join('');
  const html = '<i class="br tl"></i><i class="br tr"></i><i class="br bl"></i><i class="br brr"></i>'
    + '<div class="row"><span class="lab">Debrief</span><span class="lab">' + esc(data.meta || '') + '</span></div>'
    + body
    + '<div class="lab src">' + esc(data.source || '') + '</div>'
    + '<div class="dbtn">' + buttons + '<span class="lab note"' + (data.canOpen ? ' data-act="open" data-hit' : '') + '>' + esc(data.note || '') + '</span></div>';
  if (el._html === html) return;
  el._html = html;
  el.innerHTML = html;
}
