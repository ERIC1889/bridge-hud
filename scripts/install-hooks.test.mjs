import test from 'node:test'; import assert from 'node:assert/strict';
import { EVENTS, hookCommand, hookEntry, mergeHooks, removeHooks } from './install-hooks.mjs';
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
