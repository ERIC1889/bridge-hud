import test from 'node:test'; import assert from 'node:assert/strict';
import { EVENTS, hookCommand, hookEntry, mergeHooks, removeHooks, hooksShapeOk, parseArgs } from './install-hooks.mjs';
const cmd = hookCommand('/Users/x');
const existing = () => ({ model: 'opus', hooks: {
  Stop: [{ matcher: '', hooks: [{ type: 'command', command: 'node a.js' }] }, { hooks: [{ type: 'command', command: '/Users/x/.config/iterm2/cc-status' }] }],
  SubagentStop: [{ hooks: [{ type: 'command', command: 'node a.js' }] }] } });

test('command is quoted, silent and never fails', () => {
  assert.equal(cmd, '"/Users/x/Applications/BridgeHUD.app/Contents/MacOS/bridge-hud-hook" 2>/dev/null || true');
});
test('entries run in the background; only PreToolUse is narrowed', () => {
  assert.deepEqual(hookEntry('Stop', cmd), { hooks: [{ type: 'command', command: cmd, async: true, timeout: 5 }] });
  assert.equal(hookEntry('PreToolUse', cmd).matcher, 'AskUserQuestion');
});
test('merge appends ours and leaves everything else untouched', () => {
  const before = existing(), { settings, added } = mergeHooks(existing(), cmd);
  assert.deepEqual(added, EVENTS);
  assert.equal(settings.model, 'opus');
  assert.deepEqual(settings.hooks.Stop.slice(0, 2), before.hooks.Stop);
  assert.deepEqual(settings.hooks.Stop[2], hookEntry('Stop', cmd));
  assert.deepEqual(settings.hooks.SubagentStop, before.hooks.SubagentStop);
  assert.deepEqual(Object.keys(settings).slice(0, 2), ['model', 'hooks']);
});
test('merging twice adds nothing; settings without hooks work', () => {
  const once = mergeHooks(existing(), cmd).settings;
  assert.deepEqual(mergeHooks(structuredClone(once), cmd), { settings: once, added: [] });
  assert.deepEqual(Object.keys(mergeHooks({}, cmd).settings.hooks), EVENTS);
});
test('remove restores the original', () => {
  const { settings, removed } = removeHooks(mergeHooks(existing(), cmd).settings);
  assert.deepEqual(settings, existing());
  assert.deepEqual(removed, EVENTS);
});

test('shape check: only add to what is there, never reshape it', () => {
  assert.equal(hooksShapeOk({}), true);
  assert.equal(hooksShapeOk(existing()), true);
  assert.equal(hooksShapeOk({ hooks: [] }), false);
  assert.equal(hooksShapeOk({ hooks: null }), false);
  assert.equal(hooksShapeOk({ hooks: 'x' }), false);
  assert.equal(hooksShapeOk({ hooks: { Stop: {} } }), false);
  assert.equal(hooksShapeOk({ hooks: { Notification: 'x' } }), false);
  assert.equal(hooksShapeOk({ hooks: { SomethingElse: 'x' } }), true);
  assert.throws(() => mergeHooks({ hooks: { Stop: {} } }, cmd));
  assert.throws(() => removeHooks({ hooks: [] }));
});
test('argument parsing: --settings needs a path', () => {
  assert.deepEqual(parseArgs(['--apply', '--settings', '/p/s.json']), { mode: '--apply', file: '/p/s.json' });
  assert.equal(parseArgs(['--dry-run']).file, undefined);
  assert.ok(parseArgs(['--apply', '--settings']).error);
  assert.ok(parseArgs(['--settings', '--apply']).error);
  assert.ok(parseArgs(['--settings', '/p']).error);
});

test('remove takes out only our hooks; an entry keeps the other hooks it holds', () => {
  const ours = hookEntry('Stop', cmd).hooks[0];
  const other = { type: 'command', command: 'node a.js' };
  const { settings, removed } = removeHooks({ model: 'opus', hooks: {
    Stop: [{ matcher: '', hooks: [other, ours] }],
    Notification: [{ hooks: [ours] }, { hooks: [{ type: 'command', command: 'say hi' }] }],
    SessionEnd: [{ hooks: [ours] }],
  } });
  assert.deepEqual(settings, { model: 'opus', hooks: {
    Stop: [{ matcher: '', hooks: [other] }],
    Notification: [{ hooks: [{ type: 'command', command: 'say hi' }] }],
  } });
  assert.deepEqual(removed, ['SessionEnd', 'Notification', 'Stop']);
});

import fs from 'node:fs'; import os from 'node:os'; import path from 'node:path';
import { load, save } from './install-hooks.mjs';
function withTempFile(text, fn) {
  const dir = fs.mkdtempSync(path.join(os.tmpdir(), 'bridge-hud-hooks-test-'));
  try { const file = path.join(dir, 'settings.json'); fs.writeFileSync(file, text, { mode: 0o640 }); fn(file, dir); }
  finally { fs.rmSync(dir, { recursive: true, force: true }); }
}
test('save writes the new settings next to a backup and keeps the mode', () => {
  withTempFile('{\n  "model": "opus"\n}\n', (file, dir) => {
    const loaded = load(file);
    save(file, loaded, mergeHooks(loaded.settings, cmd).settings);
    assert.deepEqual(Object.keys(JSON.parse(fs.readFileSync(file, 'utf8')).hooks), EVENTS);
    assert.equal(fs.statSync(file).mode & 0o777, 0o640);
    const backups = fs.readdirSync(dir).filter((f) => f.includes('.bridge-hud-backup-'));
    assert.equal(backups.length, 1);
    assert.equal(fs.readFileSync(path.join(dir, backups[0]), 'utf8'), '{\n  "model": "opus"\n}\n');
  });
});
test('nothing is written when the file changed after it was read', () => {
  withTempFile('{"model":"opus"}\n', (file, dir) => {
    const loaded = load(file);
    fs.writeFileSync(file, '{"model":"sonnet"}\n'); // Claude Code saves its settings meanwhile
    assert.throws(() => save(file, loaded, mergeHooks(loaded.settings, cmd).settings), { code: 'CHANGED' });
    assert.equal(fs.readFileSync(file, 'utf8'), '{"model":"sonnet"}\n');
    assert.deepEqual(fs.readdirSync(dir), ['settings.json']); // no backup and no temporary file left
  });
});
