// The HUD's continuous motion (rings, core pulse, bars, ping), driven by one 10 fps ticker.
// CSS keyframes on SVG parts made WebKit repaint the glowing panels on every display frame;
// one tick every 100 ms repaints them ten times a second and stops completely while hidden.
export const TICK_MS = 100;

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

function spinPeriod(el) {
  return el.classList.contains('fast') ? 7 : el.classList.contains('rev') ? 30 : 48;
}

// Parts inside a folded unit are not shown, so they are left alone.
const LIVE = '.unit:not(.folded) ';
export const MOVING = LIVE + ':is(.spin,.pulse,.bars,.ping)';

function frame(scene, t) {
  for (const el of scene.querySelectorAll(LIVE + '.spin')) {
    el.style.transform = 'rotate(' + spinDeg(t, spinPeriod(el), el.classList.contains('rev')).toFixed(2) + 'deg)';
  }
  for (const el of scene.querySelectorAll(LIVE + '.pulse')) {
    const p = pulse(t);
    el.style.transform = 'scale(' + p.scale.toFixed(3) + ')';
    el.style.opacity = p.opacity.toFixed(3);
  }
  for (const g of scene.querySelectorAll(LIVE + '.bars')) {
    [...g.children].forEach((el, i) => { el.style.transform = 'scaleY(' + barScale(t, i).toFixed(3) + ')'; });
  }
  for (const el of scene.querySelectorAll(LIVE + '.ping')) {
    const p = ping(t);
    el.style.transform = 'scale(' + p.scale.toFixed(3) + ')';
    el.style.opacity = p.opacity.toFixed(3);
  }
}

let timer = null;

export function startMotion(scene) {
  if (timer !== null) return;
  const tick = () => frame(scene, performance.now() / 1000);
  tick();
  timer = setInterval(tick, TICK_MS);
}
export function stopMotion() {
  clearInterval(timer);
  timer = null;
}
