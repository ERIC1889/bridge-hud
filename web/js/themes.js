// A theme is plain data: colours, the plate behind each unit, the faces, and which drawing each instrument uses.
// DEFAULTS holds every key and THEMES the built-in themes, in the order they are listed. themes.css turns the
// values into looks. A themes file in the settings folder adds themes
// of the user's own or replaces a built-in one of the same name; whatever comes from outside goes through
// cleanTheme first, value by value.
import { FOLD_IDS } from './fold.js';

export const DEFAULT_THEME = 'Bridge Original';
export const WIDGET_LABELS = {
  briefing: '브리핑', today: '오늘 일정', carryon: '이어서 할 일', captures: '캡처',
  fixture: '다음 경기', core: 'AI 코어', log: '작업 기록', debrief: '회고',
};

const FONTS = {
  avenir: '"Avenir Next Condensed","Apple SD Gothic Neo",sans-serif',
  system: '-apple-system,BlinkMacSystemFont,"SF Pro Text","Apple SD Gothic Neo",sans-serif',
  rounded: 'ui-rounded,"SF Pro Rounded","Apple SD Gothic Neo",sans-serif',
  grotesk: '"Helvetica Neue",Arial,"Apple SD Gothic Neo",sans-serif',
  gill: '"Gill Sans","Apple SD Gothic Neo",sans-serif',
  din: '"DIN Condensed","Avenir Next Condensed","Apple SD Gothic Neo",sans-serif',
  serif: '"Iowan Old Style","Baskerville","AppleMyungjo",serif',
  georgia: 'Georgia,"AppleMyungjo",serif',
  mono: 'ui-monospace,"SF Mono",Menlo,"Apple SD Gothic Neo",monospace',
};

// What each choice may be. A value that is not in its list is not a value.
export const CHOICES = {
  look: ['bridge', 'amber', 'glass', 'minimal', 'daybook', 'clarity', 'softtile', 'rail', 'flip', 'editorial', 'stamford', 'arsenal', 'graphite', 'island'],
  plate: ['none', 'bracket', 'rule', 'glass', 'solid', 'outline', 'frame', 'paper', 'tile', 'basalt'],
  icons: ['none', 'line', 'solid', 'technical', 'print'],
  clock: ['original', 'analog', 'digits', 'flip', 'leaf', 'horizon'],
  core: ['original', 'ring', 'arc', 'bars', 'counter', 'dot', 'petals', 'aurora'],
  branch: ['original', 'line', 'circuit', 'words', 'run', 'tree', 'terrain', 'pitch'],
  captures: ['slides', 'tiles', 'list', 'prints', 'film', 'contact', 'highlights'],
  records: ['plain', 'cards', 'blocks', 'timeline', 'register', 'observations', 'feed', 'commentary'],
  labelCase: ['upper', 'none'],
};
const COLOURS = ['ink', 'line', 'accent', 'signal', 'plateColor', 'edgeColor', 'glowColor'];
const RANGES = {
  plateAlpha: [0, 1], edgeAlpha: [0, 1], corner: [0, 40], blur: [0, 40], pad: [0, 2], glow: [0, 1], shade: [0, 0.8],
  labelTrack: [0, 0.3], labelWeight: [300, 900], scale: [0.7, 1.2], gap: [0.6, 3],
};
// A widget is drawn at 60 % to 150 % of its size.
export const SIZE_RANGE = [0.6, 1.5];
// Names of themes, and how many of the user's own are read.
export const NAME_LIMIT = 40;
export const CUSTOM_LIMIT = 40;

// A plate's corner, in points (a CSS px in the HUD's window): macOS 27 rounds its windows by 20.
export const MAC_CORNER = 20;

// `blur` and `shade` are the studio's: a page cannot blur or darken the desktop behind its window. The HUD keeps
// them only so that a theme goes out as it came in.
export const DEFAULTS = {
  look: 'bridge', desc: '', ink: '#ffffff', line: '#d6ecff', accent: '#5aa2ff', signal: '#4dffd2',
  plate: 'none', plateColor: '#0a1428', plateAlpha: 0, edgeColor: '#ffffff', edgeAlpha: 0, corner: MAC_CORNER, blur: 0, pad: 0,
  glow: 0, glowColor: '#3282ff', shade: 0.3, font: 'avenir', display: '', labelCase: 'upper', labelTrack: 0.18, labelWeight: 500,
  icons: 'line', clock: 'original', core: 'original', branch: 'original', captures: 'slides', records: 'plain',
  scale: 1, gap: 1.5, sizes: {},
};

export const THEMES = {
  'Ísland Dusk': { look: 'island', desc: '현무암 능선과 극광. 브리핑이 오로라 아래 서고, 등고선과 기울인 세리프로 읽습니다.',
    ink: '#f1f3ea', line: '#d3ded6', accent: '#afd9cb', signal: '#e9c98a', plate: 'basalt', plateColor: '#172226', plateAlpha: 0.84, edgeColor: '#9cb7a9', edgeAlpha: 0.42, pad: 1.15, shade: 0.34,
    font: 'system', display: 'georgia', labelTrack: 0.14, icons: 'print', clock: 'horizon', core: 'aurora', branch: 'terrain', captures: 'contact', records: 'observations', gap: 1.15, scale: 0.96 },
  'Arsenal Matchday': { look: 'arsenal', desc: '매치데이 프로그램. 붉은 표지의 대진, 남색 판, 기울인 대문자.',
    ink: '#ffffff', line: '#e6e8f0', accent: '#ffc6c6', signal: '#ff3450', plate: 'solid', plateColor: '#1e2433', plateAlpha: 0.9, pad: 1.2, shade: 0.3,
    font: 'grotesk', labelTrack: 0.12, labelWeight: 800, icons: 'solid', clock: 'leaf', core: 'bars', branch: 'pitch', captures: 'prints', records: 'commentary' },
  'Glass': { look: 'glass', desc: '월페이퍼가 비치는 반투명 패널. 시스템 글꼴과 둥근 버튼.',
    ink: '#ffffff', line: '#e3ebf5', accent: '#afd9ff', signal: '#7ef0c8', plate: 'glass', plateColor: '#8ea3bd', plateAlpha: 0.22, edgeColor: '#ffffff', edgeAlpha: 0.2, blur: 24, pad: 1.2, shade: 0.16,
    font: 'system', labelCase: 'none', labelTrack: 0.01, labelWeight: 600, icons: 'line', clock: 'analog', core: 'ring', branch: 'line', captures: 'tiles', records: 'cards', gap: 1.2 },
  'Minimal': { look: 'minimal', desc: '판 없이 가는 선 하나와 여백. 가벼운 글씨, 버튼 대신 밑줄.',
    ink: '#ffffff', line: '#d9e0e7', accent: '#c2ccd3', signal: '#9be8c9', plate: 'rule', edgeColor: '#ffffff', edgeAlpha: 0.28, pad: 0.95, shade: 0.44,
    font: 'system', labelCase: 'none', labelTrack: 0.02, icons: 'line', clock: 'digits', core: 'dot', branch: 'words', captures: 'list', records: 'plain' },
  'Daybook': { look: 'daybook', desc: '줄 그어진 수첩 한 장. 날짜는 낱장 달력으로, 일정은 시간순 줄 위에.',
    ink: '#f6f2e6', line: '#d7ddca', accent: '#c4d9b2', signal: '#f0c46a', plate: 'paper', plateColor: '#1c2a23', plateAlpha: 0.82, pad: 1.2, shade: 0.3,
    font: 'system', display: 'serif', labelTrack: 0.14, icons: 'print', clock: 'leaf', core: 'ring', branch: 'words', captures: 'prints', records: 'timeline' },
  'Clarity': { look: 'clarity', desc: '검은 판과 또렷한 테두리, 크고 굵은 글씨. 멀리서도 읽힙니다.',
    ink: '#ffffff', line: '#e9ebee', accent: '#ffdf80', signal: '#7dffb0', plate: 'outline', plateColor: '#07090c', plateAlpha: 0.9, edgeColor: '#e2e4e6', edgeAlpha: 1, pad: 1.15, shade: 0.3,
    font: 'system', labelTrack: 0.08, labelWeight: 700, icons: 'solid', clock: 'digits', core: 'bars', branch: 'words', captures: 'tiles', records: 'blocks', scale: 0.94 },
  'Soft Tile': { look: 'softtile', desc: '위젯마다 다른 파스텔 타일. 짙은 글씨와 둥근 모서리.',
    ink: '#22302a', line: '#3a4a43', accent: '#2f6d55', signal: '#c2542d', plate: 'tile', plateColor: '#e9e2d2', plateAlpha: 1, pad: 1.2, shade: 0.25,
    font: 'rounded', labelCase: 'none', labelTrack: 0.01, labelWeight: 700, icons: 'solid', clock: 'digits', core: 'petals', branch: 'line', captures: 'tiles', records: 'cards', gap: 1.2 },
  'Edge Rail': { look: 'rail', desc: '화면 가장자리의 레일에서 위젯을 켜고 끕니다. 판 왼쪽에 강조색 띠.',
    ink: '#f2fbf8', line: '#cfe6de', accent: '#92d8be', signal: '#ffd36e', plate: 'glass', plateColor: '#12211f', plateAlpha: 0.74, edgeColor: '#92d8be', edgeAlpha: 0.22, blur: 14, pad: 1.2, shade: 0.28,
    font: 'system', labelTrack: 0.1, labelWeight: 600, icons: 'line', clock: 'digits', core: 'bars', branch: 'line', captures: 'list', records: 'timeline' },
  'Flip Clock': { look: 'flip', desc: '넘어가는 숫자판으로 시각과 토큰을, 필름으로 캡처를 봅니다.',
    ink: '#f5eedd', line: '#ddd3bd', accent: '#e6d9bf', signal: '#f2b35c', plate: 'solid', plateColor: '#24231f', plateAlpha: 0.86, edgeColor: '#6a665b', edgeAlpha: 1, pad: 1.15, shade: 0.3,
    font: 'grotesk', labelTrack: 0.16, icons: 'print', clock: 'flip', core: 'counter', branch: 'words', captures: 'film', records: 'register', gap: 1.2 },
  'Editorial': { look: 'editorial', desc: '인쇄된 지면처럼. 브리핑이 머리기사가 되고, 가는 선과 세리프로 읽습니다.',
    ink: '#fbf6ec', line: '#e9dfcb', accent: '#e5cfab', signal: '#f0b85c', plate: 'rule', edgeColor: '#e9dfcb', edgeAlpha: 0.45, pad: 0.95, shade: 0.5,
    font: 'gill', display: 'serif', labelTrack: 0.16, labelWeight: 400, icons: 'none', clock: 'leaf', core: 'bars', branch: 'words', captures: 'prints', records: 'observations' },
  'Stamford Night': { look: 'stamford', desc: '첼시 매치 센터. 다음 경기가 포스터가 되고, 로열 블루 판에 굵은 고딕.',
    ink: '#ffffff', line: '#dbe7ff', accent: '#8fb8ff', signal: '#ffd166', plate: 'solid', plateColor: '#0d2152', plateAlpha: 0.88, pad: 1.2, shade: 0.3,
    font: 'grotesk', labelTrack: 0.13, labelWeight: 800, icons: 'solid', clock: 'leaf', core: 'arc', branch: 'run', captures: 'highlights', records: 'feed', gap: 1.25 },
  'Graphite': { look: 'graphite', desc: '차분한 흑연색 판. 하던 작업에 띠를 두르고, 값은 고정폭으로.',
    ink: '#f4f5f7', line: '#d5d9df', accent: '#aeb4bd', signal: '#63d894', plate: 'solid', plateColor: '#1e2024', plateAlpha: 0.9, edgeColor: '#ffffff', edgeAlpha: 0.1, pad: 1.2, shade: 0.34,
    font: 'system', labelCase: 'none', labelTrack: 0.02, labelWeight: 600, icons: 'technical', clock: 'digits', core: 'bars', branch: 'tree', captures: 'list', records: 'register' },
  'Jarvis Amber': { look: 'amber', desc: '호박색으로 켠 계기판. 모서리를 깎은 틀 안에서 코어가 돕니다.',
    ink: '#fff6e3', line: '#ffd9a0', accent: '#ff9a2e', signal: '#6df0a2', plate: 'frame', plateColor: '#130a03', plateAlpha: 0.8, edgeColor: '#ff9a2e', edgeAlpha: 0.6, pad: 1.2, glow: 0.16, glowColor: '#ff800a', shade: 0.4,
    font: 'avenir', labelTrack: 0.22, icons: 'technical', clock: 'original', core: 'original', branch: 'circuit', captures: 'film', records: 'blocks', gap: 1.25 },
  'Bridge Original': { look: 'bridge', desc: '처음의 HUD. 월페이퍼 위에 푸른 빛의 선, 민트 신호, 원형 계기판.',
    ink: '#ffffff', line: '#d6ecff', accent: '#5aa2ff', signal: '#4dffd2', plate: 'bracket', corner: 0, glow: 0.45, glowColor: '#3282ff', shade: 0.22,
    font: 'avenir', icons: 'none', clock: 'original', core: 'original', branch: 'original', captures: 'slides', records: 'plain', gap: 2.1 },
};

const isObject = (v) => Boolean(v) && typeof v === 'object' && !Array.isArray(v);
const clamp = (n, [min, max]) => Math.min(max, Math.max(min, n));
const round2 = (n) => Math.round(n * 100) / 100;

// { id: size } for known widgets only, each within SIZE_RANGE and rounded. A theme's size of 1 is left out (it is
// the widget's own); a size of 1 the user gave is kept (`keepOne`): the theme's own size may be another.
export function cleanSizes(value, keepOne = false) {
  const out = {};
  if (!isObject(value)) return out;
  for (const id of FOLD_IDS) {
    const n = Object.hasOwn(value, id) && typeof value[id] === 'number' ? value[id] : NaN;
    if (!Number.isFinite(n)) continue;
    const size = round2(clamp(n, SIZE_RANGE));
    if (keepOne || size !== 1) out[id] = size;
  }
  return out;
}

// Anything in, the theme values that can be trusted out: a colour is #rrggbb, a choice is one of its list, a
// number is finite and within its range. What is not known or not right is left out (DEFAULTS fills it in).
export function cleanTheme(raw) {
  const out = {};
  if (!isObject(raw)) return out;
  for (const [key, v] of Object.entries(raw)) {
    if (COLOURS.includes(key)) {
      if (typeof v === 'string' && /^#[0-9a-f]{6}$/i.test(v)) out[key] = v.toLowerCase();
    } else if (Object.hasOwn(CHOICES, key)) {
      if (CHOICES[key].includes(v)) out[key] = v;
    } else if (key === 'font' || key === 'display') {
      if (typeof v === 'string' && (Object.hasOwn(FONTS, v) || (key === 'display' && v === ''))) out[key] = v;
    } else if (Object.hasOwn(RANGES, key)) {
      if (typeof v === 'number' && Number.isFinite(v)) out[key] = clamp(v, RANGES[key]);
    } else if (key === 'desc') {
      if (typeof v === 'string') out[key] = v.slice(0, 200);
    } else if (key === 'sizes') {
      out[key] = cleanSizes(v);
    }
  }
  return out;
}

const cleanName = (name) => (typeof name === 'string' ? name.trim().slice(0, NAME_LIMIT) : '');

// The user's themes as they come from the themes file: { name: values }, or one theme as the studio copies it
// ({ name, look, ink, … }). At most CUSTOM_LIMIT, each cleaned. An array (not a null-prototype object) of pairs
// goes through Object.fromEntries, so a theme called "__proto__" is a plain entry.
export function cleanThemes(raw) {
  if (!isObject(raw)) return {};
  const pairs = typeof raw.name === 'string' && typeof raw.look === 'string' ? [[raw.name, raw]] : Object.entries(raw);
  const out = [];
  for (const [name, value] of pairs) {
    const n = cleanName(name);
    if (!n || !isObject(value) || out.some(([seen]) => seen === n)) continue;
    out.push([n, cleanTheme(value)]);
    if (out.length === CUSTOM_LIMIT) break;
  }
  return Object.fromEntries(out);
}

// The built-in names in their order, then the user's own that are not a built-in's name.
export function themeNames(custom = {}) {
  return [...Object.keys(THEMES), ...Object.keys(custom).filter((n) => !Object.hasOwn(THEMES, n))];
}

// Every value of the theme called `name`: the user's own of that name, else the built-in one, else the default
// theme. `custom` is what cleanThemes gave.
export function themeNamed(name, custom = {}) {
  const own = Object.hasOwn(custom, name) ? custom[name] : null;
  const builtIn = Object.hasOwn(THEMES, name) ? THEMES[name] : null;
  return { ...DEFAULTS, ...(own ? builtIn : null), ...(own ?? builtIn ?? THEMES[DEFAULT_THEME]) };
}

// What the app remembers about the HUD's look: the theme's name, the widgets that are off, and the sizes the user
// gave. Anything in, that shape out.
export function cleanLook(raw) {
  const value = isObject(raw) ? raw : {};
  return {
    theme: cleanName(value.theme) || DEFAULT_THEME,
    hidden: Array.isArray(value.hidden) ? FOLD_IDS.filter((id) => value.hidden.includes(id)) : [],
    sized: cleanSizes(value.sized, true),
  };
}

// How large a widget is drawn: the size the user gave it, else the theme's own, else 1.
export function sizeOf(id, look, theme) {
  return look.sized[id] ?? theme.sizes[id] ?? 1;
}

const rgba = (hex, a) => {
  const n = parseInt(hex.slice(1), 16);
  return 'rgba(' + (n >> 16 & 255) + ',' + (n >> 8 & 255) + ',' + (n & 255) + ',' + a + ')';
};
// Whether the theme writes light on dark (every built-in but Soft Tile does).
export function isLightInk(theme) {
  const n = parseInt(theme.ink.slice(1), 16);
  return ((n >> 16 & 255) * 0.299 + (n >> 8 & 255) * 0.587 + (n & 255) * 0.114) / 255 > 0.5;
}

// The theme as the page takes it: custom properties (without their "--") and data attributes for the scene.
export function themeView(t) {
  return {
    vars: {
      ink: t.ink, line: t.line, accent: t.accent, signal: t.signal,
      plate: rgba(t.plateColor, t.plateAlpha), edge: rgba(t.edgeColor, t.edgeAlpha),
      r: t.corner + 'px', 'pad-y': t.pad + 'em', 'pad-x': round2(t.pad * 1.2) + 'em',
      glow: t.glow + 'em', 'glow-c': rgba(t.glowColor, 0.85),
      font: FONTS[t.font], display: FONTS[t.display || t.font],
      'lab-case': t.labelCase === 'upper' ? 'uppercase' : 'none', 'lab-track': t.labelTrack + 'em', 'lab-w': String(t.labelWeight),
      gap: t.gap + 'em',
    },
    data: {
      look: t.look, plate: t.plate, icons: t.icons, glow: t.glow > 0 ? '1' : '0',
      clock: t.clock, coreStyle: t.core, branch: t.branch, captures: t.captures, records: t.records,
    },
  };
}
