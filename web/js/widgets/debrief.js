import { esc } from '../format.js';

export const DEBRIEF_BUTTONS = [['portfolio', '포트폴리오용'], ['retro', '회고용']];
export const READ_LABEL = '전체 보기';
export const FILE_LABEL = '파일 열기';
export const CLOSE_LABEL = '닫기';
// The widget shows the start of the text; the reader shows all of it.
const TEASER_BLOCKS = 6;

const blocksOf = (data) => (Array.isArray(data?.blocks) ? data.blocks.filter((b) => b && typeof b.text === 'string') : []);
// A heading, a list item or a paragraph, each a line of its own.
function blockHtml(blocks) {
  return blocks.map((b) => '<p class="' + (b.kind === 'h' ? 'b-h' : b.kind === 'li' ? 'b-li' : 'b-p') + '">' + esc(b.text) + '</p>').join('');
}
const corners = '<i class="br tl"></i><i class="br tr"></i><i class="br bl"></i><i class="br brr"></i>';

// data: { meta, blocks: [{ kind: 'h' | 'p' | 'li', text }], busy, empty, source, note, fresh, canOpen, canRun }
// The last text Codex wrote from the project's records: how it starts, what it was made from (`source`), and its
// kind and time (`meta`). While Codex works `busy` is the line shown. The two buttons start a run (`canRun`:
// there are records and nothing is running). The text and "전체 보기" open the reader (`canOpen`); `note` is a
// short word about what just happened and takes the place of "전체 보기" for a few seconds.
export function render(el, data) {
  const blocks = blocksOf(data);
  const canRead = Boolean(data.canOpen) && blocks.length > 0;
  // The turning mark is its own layer, outside the glow, so only it is redrawn as it turns.
  const body = data.busy
    ? '<div class="dtext busy layered"><i class="mover"><svg viewBox="0 0 24 24"><circle class="s1" cx="12" cy="12" r="9" stroke-width="2" stroke-dasharray="18 8 6 8"/></svg></i>'
      + '<span>' + esc(data.busy) + '</span></div>'
    : blocks.length
      ? '<div class="dtext"' + (canRead ? ' data-act="read" data-hit' : '') + '>' + blockHtml(blocks.slice(0, TEASER_BLOCKS)) + '</div>'
      : '<div class="dtext none">' + esc(data.empty || '') + '</div>';
  const buttons = DEBRIEF_BUTTONS.map(([act, label]) => (data.canRun ? '<a class="cut" data-act="' + act + '" data-hit>' : '<a class="cut off">') + label + '</a>').join('');
  const side = data.note
    ? '<span class="lab note said">' + esc(data.note) + '</span>'
    : canRead ? '<span class="lab note link" data-act="read" data-hit>' + READ_LABEL + '</span>' : '<span class="lab note"></span>';
  const html = corners
    + '<div class="row"><span class="lab">Debrief</span><span class="lab">' + esc(data.meta || '') + '</span></div>'
    + body
    + '<div class="lab src">' + esc(data.source || '') + '</div>'
    + '<div class="dbtn">' + buttons + side + '</div>';
  if (el._html === html) return;
  el._html = html;
  el.innerHTML = html;
}

// The reader: the whole text in the middle of the screen, with room to read it. Shown while `open` and there is
// a text; "파일 열기" opens the saved file, "닫기" puts the reader away.
export function renderReader(el, data, open) {
  const blocks = blocksOf(data);
  const shown = Boolean(open) && blocks.length > 0 && !data.busy;
  const html = !shown ? '' : corners
    + '<div class="row"><span class="lab">Debrief</span><span class="lab">' + esc(data.meta || '') + '</span></div>'
    + '<div class="rtext glow-text" data-hit>' + blockHtml(blocks) + '</div>'
    + '<div class="rfoot"><span class="lab src">' + esc(data.source || '') + '</span>'
    + (data.canOpen ? '<span class="lab link" data-act="open" data-hit>' + FILE_LABEL + '</span>' : '')
    + '<span class="lab link" data-act="close" data-hit>' + CLOSE_LABEL + '</span></div>';
  el.hidden = !shown;
  if (el._html === html) return;
  el._html = html;
  el.innerHTML = html;
}
