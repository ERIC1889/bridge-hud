import { esc } from '../format.js';
import { schematic } from '../schematic.js';

const DASH = '—';
const HINT = '다음 할 일을 적어 두세요';
const DEFAULT_DELAY_MS = 2600;
const or = (value) => (value === '' || value == null ? DASH : value);

// The ping around "next" is a layer of its own over the schematic, placed on the circle at (276, 12) (hud.css).
function schem(data) {
  const { dots, more } = schematic({ ahead: data.ahead, onBase: data.onBase });
  const route = data.onBase
    ? '<path class="s2" d="M226 36 L250 12 H268" stroke-width="2" stroke-dasharray="4 4" opacity=".8"/>'
    : '<path class="s2" d="M36 36 L60 12 H226" stroke-width="2"/>'
      + '<path class="s2" d="M226 12 H268" stroke-width="2" stroke-dasharray="4 4" opacity=".8"/>';
  const dotsSvg = dots.length
    ? '<g style="fill:#081226;stroke:var(--h2)" stroke-width="1.6">' + dots.map((x) => '<circle cx="' + x + '" cy="12" r="3.4"/>').join('') + '</g>'
    : '';
  // Above the branch line (y 12, 2 wide), right of the last dot: the digits end at y 8 and start inside the picture.
  const moreSvg = more > 0
    ? '<text x="' + (dots[dots.length - 1] + 14) + '" y="8" font-size="9" class="f1" opacity=".75">+' + more + '</text>'
    : '';
  return '<div class="schemw layered"><svg class="schem" viewBox="0 0 340 46" preserveAspectRatio="xMinYMid meet">'
    + '<path class="s1" d="M0 36 H340" stroke-width="1.2" opacity=".4"/>'
    + route
    + '<circle cx="36" cy="36" r="3.6" style="fill:#081226;stroke:var(--h1)" stroke-width="1.5"/>'
    + dotsSvg
    + '<circle cx="276" cy="12" r="4.4" style="fill:none;stroke:var(--amb)" stroke-width="1.6"/>'
    + '<text x="340" y="30" text-anchor="end" font-size="9" class="f1" opacity=".55">' + esc(or(data.base)) + '</text>'
    + '<text x="290" y="15.5" font-size="9" class="f1" opacity=".75">next</text>'
    + moreSvg
    + '</svg>'
    + '<i class="mover ping"><svg viewBox="271.6 7.6 8.8 8.8"><circle cx="276" cy="12" r="4.4" style="fill:none;stroke:var(--amb)" stroke-width="1"/></svg></i>'
    + '</div>';
}

function note(text) {
  return '<div class="schemw schemnote"><span class="lab">' + esc(text) + '</span></div>';
}

// data: { state, project, canSwitch, title, editing, delayMs?, branch, base, ahead, onBase, changed, last, openLabel }
export function render(el, data) {
  const empty = data.state === 'empty';
  const noGit = data.state === 'norepo' || data.state === 'denied';

  const proj = '<span class="lab"' + (data.canSwitch ? ' data-hit data-act="next"' : '') + '>' + esc(data.project) + '</span>';
  let title;
  if (empty) {
    title = '<div class="title glow-text"><span class="hint">설정 파일에 프로젝트를 등록해 주세요</span></div>';
  } else {
    // While the edit panel is open the title takes no press: a click just outside the field would end the edit
    // and open it again.
    const open = data.editing ? '<div class="title glow-text editing">' : '<div class="title glow-text" data-hit data-act="edit">';
    title = open + (data.title
      ? '<span data-type="' + esc(data.title) + '" data-delay="' + (data.delayMs ?? DEFAULT_DELAY_MS) + '"></span>'
      : '<span class="hint">' + HINT + '</span>')
      + '<i class="caret mover"></i></div>';
  }

  let figure;
  if (empty) figure = note('~/.config/bridge-hud/config.json → projects');
  else if (data.state === 'norepo') figure = note('저장소를 찾을 수 없습니다');
  else if (data.state === 'denied') figure = note('폴더에 접근할 수 없습니다');
  else figure = schem(data);

  const tele = empty ? ''
    : '<div class="tele"><div><span class="lab">Branch</span><b class="trunc">' + esc(noGit ? DASH : or(data.branch)) + '</b></div>'
      + '<div><span class="lab">Changed</span><b>' + esc(noGit ? DASH : or(data.changed)) + '</b></div>'
      + '<div><span class="lab">Last</span><b class="num">' + esc(or(data.last)) + '</b></div>'
      + '<a class="cut" data-hit data-act="open">' + esc(data.openLabel) + '</a></div>';

  const html = '<i class="br tl"></i><i class="br tr"></i><i class="br bl"></i><i class="br brr"></i>'
    + '<div class="row"><span class="lab">Carry on</span>' + proj + '</div>'
    + title + figure + tele;
  if (el._html === html) return;
  el._html = html;
  el.innerHTML = html;
}
