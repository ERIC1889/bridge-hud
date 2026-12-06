import { esc } from '../format.js';

export const DESKTOP_COUNT = 4;
export const MENU_COUNT = 5;

// The only picture address the page will show: a small JPEG or PNG the app made, carried in the value itself.
const DATA_IMAGE = /^data:image\/(?:jpeg|png);base64,[A-Za-z0-9+/]+=*$/;

// data from the app: { summary, empty, items: [{ id, src, label, kept }] }.
// The sample has { kind, label, kept } and no ids: its pictures are drawings and cannot be pressed.
function picture(item) {
  if (item.id) return DATA_IMAGE.test(item.src ?? '') ? '<img src="' + item.src + '" alt="" draggable="false">' : '';
  return '<svg viewBox="0 0 160 100" preserveAspectRatio="xMidYMid slice"><use href="#sh-' + esc(item.kind) + '"/></svg>';
}

function thumb(item) {
  const live = Boolean(item.id);
  const act = (name) => (live ? ' data-act="' + name + '" data-hit' : '');
  return '<div class="th"' + (live ? ' data-id="' + esc(item.id) + '"' : '') + '><div class="im"' + act('pick') + '>'
    + (item.kept ? '<i class="kept"></i>' : '') + picture(item)
    + '<div class="acts"><span' + act(item.kept ? 'release' : 'keep') + '>' + (item.kept ? '보관 해제' : '보관') + '</span>'
    + '<span' + act('trash') + '>지우기</span></div></div>'
    + '<div class="t' + (item.kept ? ' k' : '') + '">' + esc(item.label) + '</div></div>';
}

// html: the whole widget. frame: everything in it except the words that move on by themselves (the count and the
// "2분 전" under each picture). labels and summary: those words.
export function parts(data, limit = DESKTOP_COUNT) {
  const items = (data.items ?? []).slice(0, limit);
  const live = 'empty' in data;
  const list = items.length ? items.map(thumb).join('') : (data.empty ? '<div class="t none">' + esc(data.empty) + '</div>' : '');
  const html = '<div class="hrow"><span class="lab">Captures</span><span class="lab sum"' + (live ? ' data-act="folder" data-hit' : '') + '>'
    + esc(data.summary) + '</span></div>'
    + '<div class="cap"><div class="capcol"><a class="shot" data-act="shoot" data-hit><i class="br tl"></i><i class="br tr"></i><i class="br bl"></i><i class="br brr"></i></a>'
    + '<div class="t k">캡처</div></div>' + list + '</div>';
  const frame = [live, data.empty ?? '', ...items.map((i) => [i.id ?? '', i.kind ?? '', i.kept ? 1 : 0, i.src ?? ''].join(','))].join(';');
  return { html, frame, labels: items.map((i) => String(i.label ?? '')), summary: String(data.summary ?? '') };
}

// When only the words changed, the pictures are left alone: replacing the markup would decode every image again
// once a minute.
export function render(el, data, _now, limit = DESKTOP_COUNT) {
  const p = parts(data, limit);
  if (el._frame === p.frame && el.querySelectorAll) {
    const sum = el.querySelector('.sum');
    if (sum && sum.textContent !== p.summary) sum.textContent = p.summary;
    el.querySelectorAll('.th > .t').forEach((t, i) => { if (t.textContent !== p.labels[i]) t.textContent = p.labels[i]; });
    el._html = p.html;
    return;
  }
  if (el._html === p.html) return;
  el._frame = p.frame;
  el._html = p.html;
  el.innerHTML = p.html;
}
