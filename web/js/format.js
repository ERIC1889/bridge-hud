const pad = (n) => (n < 10 ? '0' : '') + n;

// 252 -> "04:12", 3852 -> "1:04:12"
export function formatElapsed(seconds) {
  const s = Math.max(0, Math.floor(seconds));
  const h = Math.floor(s / 3600);
  const m = Math.floor((s % 3600) / 60);
  const body = pad(m) + ':' + pad(s % 60);
  return h > 0 ? h + ':' + body : body;
}

// 301200 -> "3d 14:20:00"
export function formatCountdown(seconds) {
  const s = Math.max(0, Math.floor(seconds));
  const d = Math.floor(s / 86400);
  return d + 'd ' + pad(Math.floor((s % 86400) / 3600)) + ':' + pad(Math.floor((s % 3600) / 60)) + ':' + pad(s % 60);
}

export function esc(text) {
  return String(text ?? '').replace(/[&<>"']/g, (c) => ({ '&': '&amp;', '<': '&lt;', '>': '&gt;', '"': '&quot;', "'": '&#39;' }[c]));
}

// The attributes that let a row be pressed to rewrite or remove its line: ` data-act="…" data-id="…" data-hit` when
// the app named the line (`id`: digits, small letters and dashes), nothing otherwise.
export function editAttrs(act, id) {
  return typeof id === 'string' && /^[0-9a-z-]{1,80}$/.test(id) ? ' data-act="' + act + '" data-id="' + id + '" data-hit' : '';
}
