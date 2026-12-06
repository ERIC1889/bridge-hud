// The HUD's continuous motion (rings, core pulse, bars, ping), driven by one ticker.
// CSS keyframes on SVG parts made WebKit repaint the glowing panels on every display frame;
// the ticker repaints them at a fixed rate and stops completely while hidden. Each tick costs
// about the same whatever moves, so it runs at 10 fps only while a core moves fast (working,
// attention, the finished flash) and at 5 fps for the slow parts (dial rings, ping, idle breathing).
export const TICK_MS = 100;
export const SLOW_TICK_MS = 200;

// `cores`: the unfolded cores as { phase, age } (age in seconds since the phase began).
export function tickMsFor(cores) {
  const fast = cores.some(({ phase, age }) => phase === 'working' || phase === 'attention'
    || (phase === 'finished' && age < FLASH_S));
  return fast ? TICK_MS : SLOW_TICK_MS;
}

const ease = (u) => (1 - Math.cos(2 * Math.PI * u)) / 2; // 0 -> 1 -> 0 over one cycle
const cycle = (t, period) => ((t / period) % 1 + 1) % 1;

export function spinDeg(t, period, reverse = false) {
  return (reverse ? -360 : 360) * cycle(t, period);
}
export function pulse(t) {
  const u = ease(cycle(t, 2.4));
  return { scale: 0.9 + 0.16 * u, opacity: 0.85 + 0.15 * u };
}
const BAR_DELAY = [0, 0.2, 0.4, 0.7, 0.9];
export function barScale(t, index) {
  return 0.45 + 0.7 * ease(cycle(t + BAR_DELAY[index], 1.1));
}
export function ping(t) {
  const u = cycle(t, 1.8);
  return { scale: 1 + 2.2 * (1 - (1 - u) ** 2), opacity: 0.9 * (1 - u) };
}

// The core's centre light by phase. `age` is seconds since the phase began.
// settled: nothing moves any more, so the ticker may stop for it.
export const FLASH_S = 0.9;
export function corePulse(phase, t, age) {
  switch (phase) {
    case 'idle': {
      const u = ease(cycle(t, 4.8));
      return { scale: 0.9 + 0.16 * u, opacity: 0.85 + 0.15 * u };
    }
    case 'working':
      return pulse(t);
    case 'attention':
      return { scale: 1, opacity: cycle(t, 1.2) < 0.5 ? 1 : 0.25 };
    case 'finished':
      if (age < FLASH_S) {
        const u = age / FLASH_S;
        return { scale: 1.06 + 0.5 * (1 - u) ** 2, opacity: 1 };
      }
      return { scale: 1.06, opacity: 1, settled: true };
    default:
      return { scale: 1, opacity: 1, settled: true };
  }
}

function spinPeriod(el) {
  return el.classList.contains('fast') ? 7 : el.classList.contains('rev') ? 30 : 48;
}

// Parts inside a folded unit are not shown, so they are left alone.
const LIVE = '.unit:not(.folded) ';
// The core stops moving when its phase has settled (finished after the flash, stalled).
export const MOVING = LIVE + ':is(.spin,.pulse,.bars,.ping):not([data-core][data-settled] *):not([data-core][data-phase=stalled] *)';

function coreFrame(core, t) {
  const phase = core.dataset.phase;
  const working = phase === 'working';
  const p = corePulse(phase, t, t - Number(core.dataset.phaseAt || 0));
  for (const el of core.querySelectorAll('.pulse')) {
    el.style.transform = 'scale(' + p.scale.toFixed(3) + ')';
    el.style.opacity = p.opacity.toFixed(3);
  }
  if (working) {
    for (const el of core.querySelectorAll('.spin')) {
      el.style.transform = 'rotate(' + spinDeg(t, spinPeriod(el), el.classList.contains('rev')).toFixed(2) + 'deg)';
    }
    for (const g of core.querySelectorAll('.bars')) {
      [...g.children].forEach((el, i) => { el.style.transform = 'scaleY(' + barScale(t, i).toFixed(3) + ')'; });
    }
  }
  const st = core.querySelector('.st');
  if (st) st.style.opacity = phase === 'attention' ? p.opacity.toFixed(2) : '';
  if (p.settled) core.dataset.settled = '';
}

function frame(scene, t) {
  for (const core of scene.querySelectorAll('.unit:not(.folded) [data-core]:not([data-settled])')) coreFrame(core, t);
  for (const el of scene.querySelectorAll(LIVE + '.spin')) {
    if (el.closest('[data-core]')) continue;
    el.style.transform = 'rotate(' + spinDeg(t, spinPeriod(el), el.classList.contains('rev')).toFixed(2) + 'deg)';
  }
  for (const el of scene.querySelectorAll(LIVE + '.pulse')) {
    if (el.closest('[data-core]')) continue;
    const p = pulse(t);
    el.style.transform = 'scale(' + p.scale.toFixed(3) + ')';
    el.style.opacity = p.opacity.toFixed(3);
  }
  for (const g of scene.querySelectorAll(LIVE + '.bars')) {
    if (g.closest('[data-core]')) continue;
    [...g.children].forEach((el, i) => { el.style.transform = 'scaleY(' + barScale(t, i).toFixed(3) + ')'; });
  }
  for (const el of scene.querySelectorAll(LIVE + '.ping')) {
    const p = ping(t);
    el.style.transform = 'scale(' + p.scale.toFixed(3) + ')';
    el.style.opacity = p.opacity.toFixed(3);
  }
}

function wantedTickMs(scene, t) {
  const cores = [...scene.querySelectorAll(LIVE + '[data-core]')].map((core) =>
    ({ phase: core.dataset.phase, age: t - Number(core.dataset.phaseAt || 0) }));
  return tickMsFor(cores);
}

let timer = null;
let timerMs = 0;

function tick(scene) {
  const t = performance.now() / 1000;
  frame(scene, t);
  if (scene.querySelector(MOVING) === null) { stopMotion(); return; } // everything has settled
  const ms = wantedTickMs(scene, t);
  if (ms !== timerMs) run(scene, ms); // the finished flash is over
}

function run(scene, ms) {
  clearInterval(timer);
  timerMs = ms;
  timer = setInterval(() => tick(scene), ms);
}

// Starts the ticker, or changes its rate when a new phase asks for another one. One timer at a time.
export function startMotion(scene) {
  const t = performance.now() / 1000;
  const ms = wantedTickMs(scene, t);
  if (timer !== null && ms === timerMs) return;
  if (timer === null) frame(scene, t); // draw at once; a running ticker draws on its next tick
  run(scene, ms);
}
export function stopMotion() {
  clearInterval(timer);
  timer = null;
  timerMs = 0;
}
