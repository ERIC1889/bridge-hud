#!/usr/bin/env node
// Adds (or removes) the Bridge HUD hook entries in Claude Code's settings.json.
// Usage: node scripts/install-hooks.mjs --dry-run | --apply | --remove [--settings <path>]
import fs from 'node:fs';
import os from 'node:os';
import path from 'node:path';
import { pathToFileURL } from 'node:url';

export const EVENTS = ['SessionStart', 'SessionEnd', 'UserPromptSubmit', 'PermissionRequest', 'Notification',
  'PreToolUse', 'PostToolUse', 'PostToolUseFailure', 'Stop', 'StopFailure'];
const MARK = 'bridge-hud-hook';

export function hookCommand(home) {
  return `"${home}/Applications/BridgeHUD.app/Contents/MacOS/bridge-hud-hook" 2>/dev/null || true`;
}

export function hookEntry(event, command) {
  const entry = { hooks: [{ type: 'command', command, async: true, timeout: 5 }] };
  return event === 'PreToolUse' ? { matcher: 'AskUserQuestion', ...entry } : entry;
}

const isOurHook = (h) => typeof h?.command === 'string' && h.command.includes(MARK);
const isOurs = (entry) => Array.isArray(entry?.hooks) && entry.hooks.some(isOurHook);

// True when adding or removing our entries cannot reshape anything: `hooks` is absent or a plain
// object, and each of our event keys is absent or an array.
export function hooksShapeOk(settings) {
  const h = settings.hooks;
  if (h === undefined) return true;
  if (h === null || typeof h !== 'object' || Array.isArray(h)) return false;
  return EVENTS.every((e) => h[e] === undefined || Array.isArray(h[e]));
}

export function mergeHooks(settings, command) {
  if (!hooksShapeOk(settings)) throw new Error('unexpected hooks shape');
  const out = structuredClone(settings);
  const added = [];
  if (out.hooks === undefined) out.hooks = {};
  for (const event of EVENTS) {
    const list = out.hooks[event] ?? [];
    if (list.some(isOurs)) continue;
    out.hooks[event] = [...list, hookEntry(event, command)];
    added.push(event);
  }
  return { settings: out, added };
}

export function removeHooks(settings) {
  if (!hooksShapeOk(settings)) throw new Error('unexpected hooks shape');
  const out = structuredClone(settings);
  const removed = [];
  if (out.hooks && typeof out.hooks === 'object') {
    for (const event of Object.keys(out.hooks)) {
      const list = out.hooks[event];
      if (!Array.isArray(list) || !list.some(isOurs)) continue;
      // Only our hook objects go; an entry the user also put other hooks in keeps them.
      const rest = [];
      for (const entry of list) {
        if (!isOurs(entry)) { rest.push(entry); continue; }
        const hooks = entry.hooks.filter((h) => !isOurHook(h));
        if (hooks.length) rest.push({ ...entry, hooks });
      }
      removed.push(event);
      if (rest.length) out.hooks[event] = rest; else delete out.hooks[event];
    }
    // A hooks object that only we filled goes away with our entries.
    if (removed.length && !Object.keys(out.hooks).length) delete out.hooks;
  }
  // Keep EVENTS order for a stable report.
  removed.sort((a, b) => EVENTS.indexOf(a) - EVENTS.indexOf(b));
  return { settings: out, removed };
}

// ---- command line ----

const USAGE = 'usage: install-hooks.mjs --dry-run | --apply | --remove [--settings <path>]';
const BAD_SHAPE = 'settings 파일의 hooks 항목이 예상과 다른 모양이라서 아무것도 바꾸지 않았습니다.';
const WRITE_FAILED = '저장하지 못했습니다. 원래 파일은 그대로입니다.';
const NOT_JSON = 'settings 파일이 JSON 객체가 아니라서 아무것도 바꾸지 않았습니다.';
const CHANGED = 'settings 파일이 그 사이에 바뀌어서 아무것도 바꾸지 않았습니다. 다시 실행해 주세요.';

function detectIndent(text) {
  const m = /^([ \t]+)\S/m.exec(text);
  return m ? m[1] : 2;
}

function stamp(d = new Date()) {
  const p = (n) => String(n).padStart(2, '0');
  return `${d.getFullYear()}${p(d.getMonth() + 1)}${p(d.getDate())}-${p(d.getHours())}${p(d.getMinutes())}${p(d.getSeconds())}`;
}

// The file's bytes, or null when it does not exist.
function readBytes(file) {
  try { return fs.readFileSync(file); } catch (e) { if (e.code !== 'ENOENT') throw e; return null; }
}

export function load(file) {
  const bytes = readBytes(file);
  if (bytes === null) return { settings: {}, text: null, bytes: null, indent: 2 };
  const text = bytes.toString('utf8');
  let settings;
  try { settings = JSON.parse(text); } catch { return null; }
  if (settings === null || typeof settings !== 'object' || Array.isArray(settings)) return null;
  return { settings, text, bytes, indent: detectIndent(text) };
}

// Throws an error with code 'CHANGED' (and writes nothing) when the file no longer holds what `loaded` read.
export function save(file, loaded, next) {
  const real = fs.existsSync(file) ? fs.realpathSync(file) : file; // write next to the real target
  const mode = loaded.text === null ? 0o600 : fs.statSync(real).mode & 0o7777;
  const body = JSON.stringify(next, null, loaded.indent) + (loaded.text === null || loaded.text.endsWith('\n') ? '\n' : '');
  const tmp = `${real}.bridge-hud-tmp-${process.pid}`;
  let backup = null;
  try {
    fs.writeFileSync(tmp, body, { mode });
    fs.chmodSync(tmp, mode); // the umask may have narrowed it
    if (fs.readFileSync(tmp, 'utf8') !== body) throw new Error('read-back mismatch');
    JSON.parse(body);
    if (loaded.text !== null) {
      // Same-second backups get a -2, -3 ... suffix instead of overwriting each other.
      for (let n = 1; ; n++) {
        const name = `${file}.bridge-hud-backup-${stamp()}${n > 1 ? `-${n}` : ''}`;
        try {
          fs.copyFileSync(file, name, fs.constants.COPYFILE_EXCL);
          backup = name;
          break;
        } catch (e) { if (e.code !== 'EEXIST') throw e; }
      }
    }
    // Claude Code may have saved the file since we read it: then our version would undo its change.
    const now = readBytes(file);
    if (loaded.bytes === null ? now !== null : now === null || !now.equals(loaded.bytes)) {
      throw Object.assign(new Error('settings file changed'), { code: 'CHANGED' });
    }
    fs.renameSync(tmp, real);
  } catch (e) {
    try { fs.rmSync(tmp, { force: true }); } catch { /* nothing more to do */ }
    // Nothing was changed, so the backup made a moment ago is not needed.
    if (e.code === 'CHANGED' && backup) { try { fs.rmSync(backup, { force: true }); } catch { /* left over */ } }
    throw e;
  }
}

export function parseArgs(argv) {
  const mode = ['--dry-run', '--apply', '--remove'].find((m) => argv.includes(m));
  const si = argv.indexOf('--settings');
  if (si >= 0 && (argv[si + 1] === undefined || argv[si + 1].startsWith('--'))) return { error: USAGE };
  if (!mode) return { error: USAGE };
  return si >= 0 ? { mode, file: argv[si + 1] } : { mode, file: undefined };
}

function trySave(file, loaded, next) {
  try { save(file, loaded, next); return true; } catch (e) { console.error(e?.code === 'CHANGED' ? CHANGED : WRITE_FAILED); return false; }
}

function main(argv) {
  const args = parseArgs(argv);
  if (args.error) { console.error(args.error); return 2; }
  const { mode } = args;
  const file = args.file ? path.resolve(args.file) : path.join(os.homedir(), '.claude', 'settings.json');

  const loaded = load(file);
  if (!loaded) { console.error(NOT_JSON); return 1; }
  if (!hooksShapeOk(loaded.settings)) { console.error(BAD_SHAPE); return 1; }
  const command = hookCommand(os.homedir());

  if (mode === '--remove') {
    const { settings, removed } = removeHooks(loaded.settings);
    if (!removed.length) { console.log('지울 Bridge HUD 훅이 없습니다.'); return 0; }
    if (!trySave(file, loaded, settings)) return 1;
    console.log(`지운 이벤트 ${removed.length}개: ${removed.join(', ')}`);
    return 0;
  }

  const { settings, added } = mergeHooks(loaded.settings, command);
  const others = Object.values(loaded.settings.hooks ?? {}).flat().filter((e) => !isOurs(e)).length;
  if (mode === '--dry-run') {
    console.log(added.length ? `추가될 이벤트 ${added.length}개: ${added.join(', ')}` : '추가할 항목이 없습니다. 이미 모두 있습니다.');
    console.log(`명령: ${command}`);
    console.log(`이미 있는 다른 훅 항목 ${others}개는 그대로 둡니다.`);
    return 0;
  }
  if (!added.length) { console.log('추가할 항목이 없습니다. 이미 모두 있습니다.'); return 0; }
  if (!trySave(file, loaded, settings)) return 1;
  console.log(`추가한 이벤트 ${added.length}개: ${added.join(', ')}`);
  return 0;
}

if (process.argv[1] && import.meta.url === pathToFileURL(process.argv[1]).href) {
  process.exitCode = main(process.argv.slice(2));
}
