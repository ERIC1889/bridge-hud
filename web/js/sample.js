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
  log: {
    project: 'Example / 백엔드',
    count: '기록 14건',
    empty: '',
    canWrite: true,
    canOpen: false,
    hotkey: '⌃⌥L',
    items: [
      { kind: 'problem', label: '문제', text: '스트림 중간에 끊기면 복구가 안 됨', when: '12:02', old: false },
      { kind: 'fix', label: '해결', text: '첫 글자까지 0.8초로 줄어듦', when: '11:20', old: false },
      { kind: 'decision', label: '결정', text: '응답을 스트리밍으로 바꾸기로', when: '어제 23:05', old: true },
      { kind: 'problem', label: '문제', text: '첫 응답까지 4초 넘게 걸림', when: '어제 22:40', old: true },
    ],
  },
  debrief: {
    meta: '포트폴리오용　오늘 12:05',
    blocks: [
      { kind: 'h', text: '첫 응답 시간을 0.8초로 줄인 과정' },
      { kind: 'p', text: '첫 응답까지 4초 넘게 걸리던 문제를 측정으로 좁혀, 응답을 스트리밍 방식으로 바꿨습니다. 그 결과 첫 글자가 보이기까지의 시간이 0.8초로 줄었습니다.' },
      { kind: 'p', text: '남은 과제는 연결이 끊겼을 때의 복구입니다.' },
    ],
    busy: '',
    empty: '',
    source: '기록 14건과 커밋 31개로 정리',
    note: '',
    fresh: false,
    canOpen: false,
    canRun: true,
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
