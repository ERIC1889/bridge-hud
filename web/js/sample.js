import { DEFAULT_SCALE } from './layout.js';

// Example values from the approved mockup. Shown until the app sends the real thing.
const now = Date.now();

export const SAMPLE = {
  env: { safeTop: 39, safeBottom: 83, safeLeft: 0, safeRight: 0, scale: DEFAULT_SCALE },
  briefing: { text: '좋은 오후입니다. 오늘 일정은 두 건, 이어서 할 일은 한 건입니다.', delayMs: 500 },
  dial: { hours: 12, minutes: 10, day: '02', weekday: 'WEDNESDAY', arcs: [{ start: 840, end: 900 }, { start: 990, end: 1050 }] },
  today: {
    events: [
      { time: '14:00', title: '워크숍' },
      { time: '16:30', title: '주간 회의' },
      { time: '내일 10:00', title: '발표 준비', far: true },
    ],
    canStart: true,
  },
  carryon: {
    state: 'ok',
    project: 'Example / 백엔드',
    canSwitch: false,
    title: '첫 응답까지 걸리는 시간 확인',
    editing: false,
    delayMs: 2600,
    branch: 'feature/streaming',
    base: 'main',
    ahead: 3,
    onBase: false,
    changed: '3 files',
    last: '어제 23:10',
    openLabel: 'Cursor에서 열기',
  },
  captures: {
    summary: '최근 7일 12장',
    items: [
      { kind: 'code', label: '2분 전' },
      { kind: 'web', label: '1시간 전' },
      { kind: 'term', label: '로그인 오류', kept: true },
      { kind: 'chart', label: '3일 전' },
    ],
  },
  fixture: {
    hidden: false,
    stale: false,
    home: 'CHE',
    away: 'ARS',
    when: 'Sun 01:30 KST',
    kickoff: now / 1000 + 3 * 86400 + 13 * 3600 + 20 * 60,
  },
  core: {
    phase: 'working',
    workingCount: 1,
    since: now / 1000 - (4 * 60 + 12),
    project: 'Example / 백엔드',
    tokensLabel: '412K',
    ringFraction: 335 / (2 * Math.PI * 92),
  },
};
