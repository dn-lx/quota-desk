// Run: node --test widget/usage-reader.test.mjs
import { test } from 'node:test';
import assert from 'node:assert/strict';
import { mkdtempSync, rmSync, writeFileSync } from 'node:fs';
import { tmpdir } from 'node:os';
import { join } from 'node:path';
import * as reader from './usage-reader.mjs';

const now = Date.parse('2026-12-26T12:00:00Z');
const ids = windows => windows.map(window => window.id);

test('Claude: reads the usage text and nothing else', () => {
  const reply = { local_command: 'usage', num_turns: 0, result: [
    'You are using your subscription', 'Current session: 12% used · resets 6:40pm (Europe/Berlin)',
    'Current week (all models): 40.5% used · resets Jan 1, 9am (Europe/Berlin)', 'Current week (Opus): 3% used'].join('\n') };
  const windows = reader.parseClaude(reply, now);
  assert.deepEqual(ids(windows), ['five_hour', 'seven_day', 'seven_day_opus']);
  assert.equal(windows[0].percentRemaining, 88);
  assert.equal(windows[0].resetsAt, '2026-12-26T17:40:00.000Z');
  assert.equal(windows[1].percentRemaining, 59.5);
  assert.equal(windows[1].resetsAt, '2027-01-01T08:00:00.000Z');
  assert.equal(windows[2].resetsAt, undefined);
  // A model's answer must never be taken for a reading.
  assert.deepEqual(reader.parseClaude({ ...reply, num_turns: 1 }, now), []);
  assert.deepEqual(reader.parseClaude({ ...reply, local_command: undefined }, now), []);
  assert.deepEqual(reader.parseClaude(null, now), []);
});

test('Claude: reset times across days, years and clock changes', () => {
  const at = (text, time = now) => reader.parseClaudeReset(text, time);
  assert.equal(at('11am (UTC)'), '2026-12-27T11:00:00.000Z');
  assert.equal(at('12am (UTC)'), '2026-12-27T00:00:00.000Z');
  assert.equal(at('Dec 26, 6:40pm (America/New_York)'), '2026-12-26T23:40:00.000Z');
  assert.equal(at('Mar 29, 8am (Europe/Berlin)', Date.parse('2026-03-28T12:00:00Z')), '2026-03-29T06:00:00.000Z');
  assert.equal(at('Dec 26, 6pm (Nowhere/Town)'), undefined);
  assert.equal(at('soon'), undefined);
  assert.equal(at(undefined), undefined);
});

test('Codex: windows, extra limits and credits', () => {
  const reading = reader.parseCodex({
    rateLimits: { limitId: 'codex', planType: 'plus', credits: { hasCredits: true, balance: '12.5' },
      primary: { usedPercent: 25, windowDurationMins: 300, resetsAt: 1_800_000_000 }, secondary: { usedPercent: 60, windowDurationMins: 10080 } },
    rateLimitsByLimitId: { codex: { primary: { usedPercent: 1, windowDurationMins: 300 } },
      spark: { limitName: 'Spark', primary: { usedPercent: 5, windowDurationMins: 43200 } } } });
  assert.deepEqual(ids(reading.windows), ['five_hour', 'weekly', 'spark_days_30']);
  assert.equal(reading.windows[0].percentRemaining, 75);
  assert.equal(reading.windows[0].resetsAt, '2027-01-15T08:00:00.000Z');
  assert.equal(reading.windows[2].label, 'Spark / 30-day limit');
  assert.equal(reading.plan, 'plus');
  assert.deepEqual(reading.credits, { remaining: 12.5, unit: 'credits' });
  assert.deepEqual(reader.parseCodex({}).windows, []);
});

test('Antigravity: known limits only', () => {
  const bucket = (id, remaining_fraction) => ({ id, remaining_fraction, reset_time: '2027-01-01T00:00:00Z' });
  const windows = reader.parseAntigravity({ command: { data: { groups: [
    { buckets: [bucket('gemini-5h', 1), bucket('gemini-weekly', 0)] }, { buckets: [bucket('3p-weekly', 0.429), bucket('other', 1)] }] } } });
  assert.deepEqual(ids(windows), ['gemini_5h', 'gemini_weekly', 'claude_gpt_weekly']);
  assert.deepEqual(windows.map(window => window.percentRemaining), [100, 0, 42]);
  assert.deepEqual(reader.parseAntigravity({ error: 'x' }), []);
});

test('GitHub Copilot: monthly allowances share the reset', () => {
  const windows = reader.parseCopilot({ quotaSnapshots: {
    chat: { isUnlimitedEntitlement: true, remainingPercentage: 0 },
    premium_interactions: { remainingPercentage: 57, resetDate: '2027-01-01T00:00:00.000Z' } } });
  assert.deepEqual(ids(windows), ['premium_interactions', 'chat']);
  assert.deepEqual(windows.map(window => window.percentRemaining), [57, 100]);
  assert.equal(windows[1].resetsAt, '2027-01-01T00:00:00.000Z');
  assert.equal(windows[0].windowSeconds, 31 * 86400);
});

test('Providers with a key', () => {
  const go = reader.parseOpenCode({ usage: { rolling: { percent: 10, resetsAt: '2027-01-01T00:00:00Z' }, monthly: { percent: 120 } } });
  assert.deepEqual(go.windows.map(window => [window.id, window.percentRemaining]), [['five_hour', 90], ['monthly', 0]]);

  const model = { model_name: 'M', current_interval_used_percent: '20%', current_interval_status: 1, end_time: 1_800_000_000_000,
    current_weekly_used_percent: '0', current_weekly_status: 3 };
  assert.deepEqual(reader.parseMiniMax({ model_remains: [model] }).windows.map(window => [window.id, window.percentRemaining]), [['five_hour', 80]]);
  assert.throws(() => reader.parseMiniMax({ base_resp: { status_code: 1004 } }));

  const router = reader.parseOpenRouter({ data: { limit: 15, limit_remaining: 8.034 } });
  assert.deepEqual(router.credits, { remaining: 8.03, unit: 'USD' });
  assert.equal(Math.round(router.windows[0].percentRemaining), 54);
  assert.deepEqual(reader.parseOpenRouter({ data: { limit: null } }).credits, { unlimited: true });

  assert.deepEqual(reader.parseDeepSeek({ balance_infos: [{ currency: 'CNY', total_balance: '0.00' }, { currency: 'USD', total_balance: '4.20' }] }).credits,
    { remaining: 4.2, unit: 'USD' });
  assert.throws(() => reader.parseDeepSeek({}));
  assert.deepEqual(reader.parseKimi({ data: { available_balance: 49.58894 } }).credits, { remaining: 49.59, unit: 'USD' });

  const voice = reader.parseElevenLabs({ character_count: 2500, character_limit: 10000, tier: 'starter', next_character_count_reset_unix: 1_800_000_000 });
  assert.equal(voice.windows[0].percentRemaining, 75);
  assert.throws(() => reader.parseElevenLabs({ character_count: 0, character_limit: 0 }));
});

test('Pace compares use with the time that has passed', () => {
  const window = { percentRemaining: 50, windowSeconds: 10 * 3600, resetsAt: '2026-12-26T19:30:00Z' };
  const { pace } = reader.addPace(window, now);
  assert.equal(pace.status, 'ahead');
  assert.equal(pace.elapsedPercent, 25);
  assert.equal(pace.burnMultiple, 2);
  assert.equal(pace.projectedExhaustedAt, '2026-12-26T14:30:00.000Z');
  assert.equal(pace.projectionConfidence, 'established');
  assert.equal(reader.addPace({ ...window, resetsAt: '2026-12-26T11:00:00Z' }, now).pace, undefined);
  assert.equal(reader.addPace({ percentRemaining: 50 }, now).pace, undefined);
});

test('A failure says what the user can do', async () => {
  const status = async work => (await reader.readProvider('x', work)).state.status;
  assert.equal(await status(async () => { throw new reader.SignInNeeded(); }), 'auth_required');
  assert.equal(await status(async () => { throw new reader.ProgramMissing(); }), 'program_missing');
  assert.equal(await status(async () => { throw new Error('secret detail'); }), 'unavailable');
  assert.equal(await status(async () => ({ windows: [] })), 'unavailable');
  assert.equal(await status(async () => ({ windows: [], credits: { remaining: 0, unit: 'USD' } })), 'fresh');
  assert.ok(!JSON.stringify(await reader.readProvider('x', async () => { throw new Error('secret detail'); })).includes('secret'));
});

test('A key goes to its own provider only, and a refused key asks for a new one', async context => {
  const calls = [];
  let status = 200;
  context.mock.method(globalThis, 'fetch', async (address, options) => {
    calls.push([address, options]);
    return new Response('{"data":{"limit":10,"limit_remaining":5}}', { status });
  });
  const saved = process.env.OPENROUTER_API_KEY;
  try {
    process.env.OPENROUTER_API_KEY = 'made-up';
    const reading = await reader.readProvider('openrouter');
    assert.equal(reading.state.status, 'fresh');
    assert.ok(!JSON.stringify(reading).includes('made-up'));
    assert.equal(calls[0][0], 'https://openrouter.ai/api/v1/key');
    assert.equal(calls[0][1].headers['User-Agent'], 'QuotaDesk');
    assert.equal(calls[0][1].redirect, 'error');
    status = 401;
    assert.equal((await reader.readProvider('openrouter')).state.status, 'auth_required');
    delete process.env.OPENROUTER_API_KEY;
    assert.equal((await reader.readProvider('openrouter')).state.status, 'auth_required');
    assert.equal(calls.length, 2);
  } finally {
    if (saved === undefined) delete process.env.OPENROUTER_API_KEY; else process.env.OPENROUTER_API_KEY = saved;
  }
});

test('Programs: an .exe is preferred over an npm .cmd', () => {
  const folder = mkdtempSync(join(tmpdir(), 'quota-reader-'));
  try {
    assert.equal(reader.findProgram('tool', folder), undefined);
    writeFileSync(join(folder, 'tool.cmd'), '');
    assert.equal(reader.findProgram('tool', `;"${folder}"`), join(folder, 'tool.cmd'));
    writeFileSync(join(folder, 'tool.exe'), '');
    assert.equal(reader.findProgram('tool', folder), join(folder, 'tool.exe'));
  } finally { rmSync(folder, { recursive: true }); }
});
