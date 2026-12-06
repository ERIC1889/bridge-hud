import { esc } from '../format.js';

// The ping around "next" is a layer of its own over the schematic, placed on the circle at (276, 12) (hud.css).
const SCHEM = '<div class="schemw layered"><svg class="schem" viewBox="0 0 340 46" preserveAspectRatio="xMinYMid meet">'
  + '<path class="s1" d="M0 36 H340" stroke-width="1.2" opacity=".4"/>'
  + '<path class="s2" d="M36 36 L60 12 H226" stroke-width="2"/>'
  + '<path class="s2" d="M226 12 H268" stroke-width="2" stroke-dasharray="4 4" opacity=".8"/>'
  + '<circle cx="36" cy="36" r="3.6" style="fill:#081226;stroke:var(--h1)" stroke-width="1.5"/>'
  + '<g style="fill:#081226;stroke:var(--h2)" stroke-width="1.6"><circle cx="110" cy="12" r="3.4"/><circle cx="150" cy="12" r="3.4"/><circle cx="190" cy="12" r="3.4"/></g>'
  + '<circle cx="276" cy="12" r="4.4" style="fill:none;stroke:var(--amb)" stroke-width="1.6"/>'
  + '<text x="340" y="30" text-anchor="end" font-size="9" class="f1" opacity=".55">main</text>'
  + '<text x="290" y="15.5" font-size="9" class="f1" opacity=".75">next</text>'
  + '</svg>'
  + '<i class="mover ping"><svg viewBox="271.6 7.6 8.8 8.8"><circle cx="276" cy="12" r="4.4" style="fill:none;stroke:var(--amb)" stroke-width="1"/></svg></i>'
  + '</div>';

// data: { project, title, delayMs, branch, changed, last, openLabel }
export function render(el, data) {
  const html = '<i class="br tl"></i><i class="br tr"></i><i class="br bl"></i><i class="br brr"></i>'
    + '<div class="row"><span class="lab">Carry on</span><span class="lab">' + esc(data.project) + '</span></div>'
    + '<div class="title glow-text"><span data-type="' + esc(data.title) + '" data-delay="' + (data.delayMs ?? 0) + '"></span><i class="caret mover"></i></div>'
    + SCHEM
    + '<div class="tele"><div><span class="lab">Branch</span><b>' + esc(data.branch) + '</b></div>'
    + '<div><span class="lab">Changed</span><b>' + esc(data.changed) + '</b></div>'
    + '<div><span class="lab">Last</span><b class="num">' + esc(data.last) + '</b></div>'
    + '<a class="cut">' + esc(data.openLabel) + '</a></div>';
  if (el._html === html) return;
  el._html = html;
  el.innerHTML = html;
}
