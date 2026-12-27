// Reads usage only in ways the providers offer themselves: their own installed programs, or a
// documented address with a key the user made for this. It never opens another app's saved sign-in.
// Prints {"providers":[...]} and never prints keys, tokens or account names.
import { spawn } from 'node:child_process';
import { existsSync, realpathSync } from 'node:fs';
import { tmpdir } from 'node:os';
import { delimiter, join } from 'node:path';
import { fileURLToPath } from 'node:url';

const LIMIT_MS = 40_000;
const STORE_MARKER = fileURLToPath(new URL('store.marker', import.meta.url));
const HOUR = 3600;
const DAY = 24 * HOUR;

export class SignInNeeded extends Error {}
export class ProgramMissing extends Error {}

// ---- Programs -------------------------------------------------------------

export function findProgram(name, path = process.env.Path ?? process.env.PATH ?? '') {
  for (const extension of ['.exe', '.cmd']) {
    for (const folder of path.split(delimiter)) {
      if (!folder) continue;
      const file = join(folder.replace(/^"|"$/g, ''), name + extension);
      if (existsSync(file)) return file;
    }
  }
}

function start(name, args, extraEnv = {}) {
  const file = findProgram(name);
  if (!file) throw new ProgramMissing(name);
  const env = { ...process.env, ...extraEnv };
  if (existsSync(STORE_MARKER)) return startOutside(file, args, env);
  const folder = join(process.env.LOCALAPPDATA ?? '', 'OrchestraWidget');
  // A neutral folder, so a program never picks up the project it happens to be started in.
  const options = { env, cwd: existsSync(folder) ? folder : tmpdir(), windowsHide: true, stdio: ['pipe', 'pipe', 'ignore'] };
  // npm installs a .cmd file, which only cmd.exe can start. All arguments are fixed words from this file.
  const child = file.endsWith('.cmd')
    ? spawn(process.env.ComSpec ?? 'cmd.exe', ['/d', '/s', '/c', `""${file}" ${args.join(' ')}"`],
      { ...options, windowsVerbatimArguments: true })
    : spawn(file, args, options);
  child.stdin.on('error', () => {});
  return child;
}

// Windows gives the programs of a Store copy private storage. A provider's program started there would save a renewed
// sign-in where the user's own terminal cannot see it, so the Store launcher starts it outside.
function startOutside(file, args, env) {
  const words = `"${file}" ${args.join(' ')}`;
  const line = file.endsWith('.cmd') ? `"${process.env.ComSpec}" /d /s /c "${words}"` : words;
  const child = spawn(fileURLToPath(new URL('../Quota Desk.exe', import.meta.url)), ['--run-hidden', line],
    { env, cwd: tmpdir(), windowsHide: true, stdio: ['pipe', 'pipe', 'ignore'], windowsVerbatimArguments: true });
  child.stdin.on('error', () => {});
  return child;
}

function stop(child) {
  if (child.exitCode !== null || !child.pid) return;
  // A .cmd file and some programs start others, so the whole tree has to go.
  const killer = spawn('taskkill.exe', ['/PID', String(child.pid), '/T', '/F'], { windowsHide: true, stdio: 'ignore' });
  killer.on('error', () => child.kill());
}

function run(name, args, extraEnv) {
  return new Promise((resolve, reject) => {
    const child = start(name, args, extraEnv);
    const parts = [];
    const timer = setTimeout(() => { stop(child); reject(new Error('timeout')); }, LIMIT_MS);
    child.stdout.on('data', part => parts.push(part));
    child.on('error', error => { clearTimeout(timer); reject(error); });
    child.on('close', () => { clearTimeout(timer); resolve(Buffer.concat(parts).toString('utf8')); });
    child.stdin.end();
  });
}

// Talks to a program's own server until `talk` has its answer, then closes the program.
function converse(name, args, talk) {
  return new Promise((resolve, reject) => {
    const child = start(name, args);
    let ended = false;
    const end = (settle, value) => {
      if (ended) return;
      ended = true;
      clearTimeout(timer);
      stop(child);
      settle(value);
    };
    const timer = setTimeout(() => end(reject, new Error('timeout')), LIMIT_MS);
    child.on('error', error => end(reject, error));
    child.on('close', () => end(reject, new Error('closed')));
    talk(child, value => end(resolve, value), error => end(reject, error));
  });
}

function rpcError(error) {
  const message = String(error?.message ?? '');
  return /authenticat|log ?in|sign ?in/i.test(message) ? new SignInNeeded() : new Error('refused');
}

// ---- Claude: Claude Code's own /usage command -----------------------------

// Claude Code answers /usage itself. A version that does not know the command would send it to a model as a
// prompt, so the model name is one that cannot exist: the worst case is an error, never used allowance.
const CLAUDE_ARGS = ['-p', '/usage', '--output-format', 'json', '--no-session-persistence',
  '--strict-mcp-config', '--safe-mode', '--model', 'quota-desk-reads-usage-only'];

async function readClaude() {
  const quiet = { DISABLE_AUTOUPDATER: '1' };
  let windows = [];
  try { windows = parseClaude(JSON.parse(await run('claude', CLAUDE_ARGS, quiet))); }
  catch (error) { if (!(error instanceof SyntaxError)) throw error; }
  if (windows.length) return { windows, source: 'Claude Code' };
  const account = JSON.parse(await run('claude', ['auth', 'status', '--json'], quiet));
  if (account.loggedIn === false) throw new SignInNeeded();
  return { windows, source: 'Claude Code' };
}

export function parseClaude(reply, now = Date.now()) {
  if (reply?.local_command !== 'usage' || reply.num_turns !== 0 || typeof reply.result !== 'string') return [];
  const windows = [];
  for (const line of reply.result.split(/\r?\n/)) {
    const match = /^Current (session|week)(?: \(([^)]+)\))?: (\d+(?:\.\d+)?)% used\b(.*)$/.exec(line.trim());
    if (!match) continue;
    const [, period, scope, used, rest] = match;
    const common = {
      percentRemaining: 100 - Number(used),
      resetsAt: parseClaudeReset(/\bresets (.+)$/.exec(rest)?.[1], now),
      windowSeconds: period === 'session' ? 5 * HOUR : 7 * DAY,
    };
    if (period === 'session') windows.push({ id: 'five_hour', kind: 'session', ...common });
    else if (!scope || scope === 'all models') windows.push({ id: 'seven_day', kind: 'weekly', ...common });
    else windows.push({ id: 'seven_day_' + scope.toLowerCase().replace(/[^a-z0-9]+/g, '_'), label: scope + ' week', kind: 'model', ...common });
  }
  return windows;
}

const MONTHS = ['jan', 'feb', 'mar', 'apr', 'may', 'jun', 'jul', 'aug', 'sep', 'oct', 'nov', 'dec'];

// "Dec 26, 6:40pm (Europe/Berlin)", without minutes on the full hour and without a date on the same day.
export function parseClaudeReset(text, now) {
  const match = /^(?:([A-Z][a-z]{2})[a-z]* (\d{1,2})(?:, (\d{4}))?(?:,| at) )?(\d{1,2})(?::(\d{2}))?\s?(am|pm) \(([^)]+)\)/i.exec(text ?? '');
  if (!match) return undefined;
  const [, monthName, day, year, hour12, minute = '0', half, zone] = match;
  const hour = Number(hour12) % 12 + (half.toLowerCase() === 'pm' ? 12 : 0);
  const month = monthName ? MONTHS.indexOf(monthName.toLowerCase()) : undefined;
  if (month === -1) return undefined;
  let today;
  try { today = zoneParts(now, zone); } catch { return undefined; }
  const at = (y, m, d) => fromZone(Date.UTC(y, m, d, hour, Number(minute)), zone);
  let time;
  if (month === undefined) {
    time = at(today.year, today.month, today.day);
    if (time < now) time = at(today.year, today.month, today.day + 1);
  } else {
    time = at(Number(year ?? today.year), month, Number(day));
    // A reset in January that is read in December belongs to the next year.
    if (!year && time < now - 30 * DAY * 1000) time = at(today.year + 1, month, Number(day));
  }
  return new Date(time).toISOString();
}

function zoneParts(time, zone) {
  const parts = Object.fromEntries(new Intl.DateTimeFormat('en-US', { timeZone: zone, hourCycle: 'h23',
    year: 'numeric', month: 'numeric', day: 'numeric', hour: 'numeric', minute: 'numeric' })
    .formatToParts(time).map(part => [part.type, Number(part.value)]));
  return { ...parts, month: parts.month - 1 };
}

function fromZone(wall, zone) {
  let time = wall;
  for (let i = 0; i < 2; i++) {
    const seen = zoneParts(time, zone);
    time += wall - Date.UTC(seen.year, seen.month, seen.day, seen.hour, seen.minute);
  }
  return time;
}

// ---- Codex: the app server that is part of Codex --------------------------

async function readCodex() {
  const reply = await converse('codex', ['app-server'], (child, done, fail) => {
    const send = message => child.stdin.write(JSON.stringify(message) + '\n');
    let text = '';
    child.stdout.setEncoding('utf8');
    child.stdout.on('data', part => {
      text += part;
      const lines = text.split('\n');
      text = lines.pop();
      for (const line of lines) {
        let message;
        try { message = JSON.parse(line); } catch { continue; }
        if (message.id === 1 && message.error) fail(rpcError(message.error));
        else if (message.id === 1) {
          send({ method: 'initialized' });
          send({ id: 2, method: 'account/rateLimits/read' });
        } else if (message.id === 2) message.error ? fail(rpcError(message.error)) : done(message.result);
      }
    });
    send({ id: 1, method: 'initialize', params: { clientInfo: { name: 'quota_desk', title: 'Quota Desk', version: '1' } } });
  });
  return parseCodex(reply);
}

export function parseCodex(reply) {
  const main = reply?.rateLimits ?? {};
  const windows = codexWindows(main);
  for (const [id, extra] of Object.entries(reply?.rateLimitsByLimitId ?? {})) {
    if (!extra || id === (main.limitId ?? 'codex')) continue;
    windows.push(...codexWindows(extra, id, extra.limitName || id));
  }
  const credits = main.credits;
  const balance = Number(credits?.balance);
  return {
    windows, source: 'Codex', plan: main.planType ?? undefined,
    credits: credits?.unlimited ? { unlimited: true }
      : credits?.hasCredits && Number.isFinite(balance) ? { remaining: balance, unit: 'credits' } : undefined,
  };
}

function codexWindows(limits, prefix, name) {
  return [limits.primary, limits.secondary].filter(Boolean).map(window => {
    const seconds = window.windowDurationMins * 60;
    const [id, label, kind] = seconds === 5 * HOUR ? ['five_hour', '5-hour', 'session']
      : seconds === 7 * DAY ? ['weekly', 'weekly', 'weekly']
        : seconds >= DAY ? [`days_${Math.round(seconds / DAY)}`, `${Math.round(seconds / DAY)}-day limit`, seconds >= 28 * DAY ? 'monthly' : 'other']
          : [`hours_${Math.round(seconds / HOUR)}`, `${Math.round(seconds / HOUR)}-hour limit`, 'session'];
    return {
      id: prefix ? `${prefix}_${id}` : id,
      label: prefix ? `${name} / ${label}` : label,
      kind: prefix ? 'model' : kind,
      percentRemaining: 100 - window.usedPercent,
      resetsAt: fromSeconds(window.resetsAt),
      windowSeconds: seconds || undefined,
    };
  });
}

// ---- Antigravity: its own usage command -----------------------------------

async function readAntigravity() {
  const text = await run('agy', ['usage', '--json'], { AGY_CLI_DISABLE_AUTO_UPDATE: 'true' });
  let reply;
  try { reply = JSON.parse(text); } catch { reply = { error: text }; }
  const windows = parseAntigravity(reply);
  if (!windows.length && reply.status !== 'SUCCESS' && /authenticat|log ?in|sign ?in/i.test(String(reply.error))) throw new SignInNeeded();
  return { windows, source: 'Antigravity' };
}

const ANTIGRAVITY = {
  'gemini-5h': ['gemini_5h', 'session', 5 * HOUR],
  'gemini-weekly': ['gemini_weekly', 'weekly', 7 * DAY],
  '3p-5h': ['claude_gpt_5h', 'session', 5 * HOUR],
  '3p-weekly': ['claude_gpt_weekly', 'weekly', 7 * DAY],
};

export function parseAntigravity(reply) {
  return (reply?.command?.data?.groups ?? []).flatMap(group => group.buckets ?? []).flatMap(bucket => {
    const known = ANTIGRAVITY[bucket.id];
    if (!known || typeof bucket.remaining_fraction !== 'number') return [];
    const [id, kind, windowSeconds] = known;
    return [{ id, kind, windowSeconds, percentRemaining: Math.floor(bucket.remaining_fraction * 100), resetsAt: bucket.reset_time }];
  });
}

// ---- GitHub Copilot: the server that is part of the Copilot CLI -----------

async function readCopilot() {
  const reply = await converse('copilot', ['--headless', '--no-auto-update', '--stdio'], (child, done, fail) => {
    let bytes = Buffer.alloc(0);
    child.stdout.on('data', part => {
      bytes = Buffer.concat([bytes, part]);
      for (;;) {
        const split = bytes.indexOf('\r\n\r\n');
        if (split < 0) return;
        const length = Number(/Content-Length: (\d+)/i.exec(bytes.subarray(0, split).toString('latin1'))?.[1]);
        if (!length) return fail(new Error('protocol'));
        const end = split + 4 + length;
        if (bytes.length < end) return;
        let message;
        try { message = JSON.parse(bytes.subarray(split + 4, end).toString('utf8')); } catch { return fail(new Error('protocol')); }
        bytes = bytes.subarray(end);
        if (message.id === 1) message.error ? fail(rpcError(message.error)) : done(message.result);
      }
    });
    const body = JSON.stringify({ jsonrpc: '2.0', id: 1, method: 'account.getQuota', params: {} });
    child.stdin.write(`Content-Length: ${Buffer.byteLength(body)}\r\n\r\n${body}`);
  });
  return { windows: parseCopilot(reply), source: 'Copilot CLI' };
}

export function parseCopilot(reply) {
  const quotas = reply?.quotaSnapshots ?? {};
  // The allowances share one monthly reset, but only the limited ones name it.
  const shared = Object.values(quotas).find(quota => quota?.resetDate)?.resetDate;
  return ['premium_interactions', 'chat', 'completions'].flatMap(id => {
    const quota = quotas[id];
    if (!quota || typeof quota.remainingPercentage !== 'number') return [];
    const resetsAt = quota.resetDate ?? shared;
    let windowSeconds;
    if (resetsAt) {
      const from = new Date(resetsAt);
      from.setUTCMonth(from.getUTCMonth() - 1);
      windowSeconds = Math.round((Date.parse(resetsAt) - from.getTime()) / 1000) || undefined;
    }
    return [{ id, kind: 'monthly', resetsAt, windowSeconds,
      percentRemaining: quota.isUnlimitedEntitlement ? 100 : Math.min(100, Math.max(0, quota.remainingPercentage)) }];
  });
}

// ---- Documented addresses, with the user's own key ------------------------

async function ask(variable, address, header = key => ({ Authorization: 'Bearer ' + key })) {
  const key = process.env[variable]?.trim();
  if (!key) throw new SignInNeeded();
  // A redirect could carry the key to another address, so none is followed.
  const reply = await fetch(address, { headers: { Accept: 'application/json', 'User-Agent': 'QuotaDesk', ...header(key) },
    redirect: 'error', signal: AbortSignal.timeout(20_000) });
  if (reply.status === 401 || reply.status === 403) throw new SignInNeeded();
  if (!reply.ok) throw new Error('HTTP ' + reply.status);
  return reply.json();
}

// https://opencode.ai/docs/go
export function parseOpenCode(reply) {
  const windows = [['rolling', 'five_hour', undefined, 'session', 5 * HOUR], ['weekly', 'weekly', undefined, 'weekly', 7 * DAY],
    ['monthly', 'monthly', 'Monthly', 'monthly', undefined]];
  return { source: 'OpenCode', windows: windows.flatMap(([name, id, label, kind, windowSeconds]) => {
    const usage = reply?.usage?.[name];
    return typeof usage?.percent === 'number'
      ? [{ id, label, kind, windowSeconds, percentRemaining: Math.max(0, 100 - usage.percent), resetsAt: usage.resetsAt }] : [];
  }) };
}

// https://platform.minimax.io/docs/m-plan/usage-rules.md
export function parseMiniMax(reply) {
  if (reply?.base_resp?.status_code) throw new Error('refused');
  const models = reply?.model_remains ?? [];
  const windows = models.flatMap(model => {
    const several = models.length > 1 && model.model_name;
    const make = (used, status, end, id, label, kind, windowSeconds) => {
      const percent = status === 2 ? 100 : parseFloat(used);
      if (status === 3 || !Number.isFinite(percent)) return [];
      return [{ id: several ? `${model.model_name}_${id}` : id, label: several ? `${model.model_name} / ${label}` : undefined,
        kind, windowSeconds, percentRemaining: Math.max(0, 100 - percent), resetsAt: fromSeconds(end / 1000) }];
    };
    return [
      ...make(model.current_interval_used_percent, model.current_interval_status, model.end_time, 'five_hour', '5-hour', 'session', 5 * HOUR),
      ...make(model.current_weekly_used_percent, model.current_weekly_status, model.weekly_end_time, 'weekly', 'weekly', 'weekly', 7 * DAY),
    ];
  });
  return { source: 'MiniMax', windows };
}

// https://openrouter.ai/docs/api/api-reference/api-keys/get-current-key.md
export function parseOpenRouter(reply) {
  const { limit, limit_remaining: left } = reply?.data ?? {};
  if (typeof limit !== 'number' || typeof left !== 'number' || limit <= 0) return { source: 'OpenRouter', windows: [], credits: { unlimited: true } };
  return { source: 'OpenRouter', credits: { remaining: round(left, 2), unit: 'USD' },
    windows: [{ id: 'key_limit', label: 'Key limit', kind: 'other', percentRemaining: Math.min(100, Math.max(0, left / limit * 100)) }] };
}

// https://api-docs.deepseek.com/api/get-user-balance
export function parseDeepSeek(reply) {
  const balance = reply?.balance_infos?.find(info => Number(info.total_balance) > 0) ?? reply?.balance_infos?.[0];
  return balanceOnly('DeepSeek', Number(balance?.total_balance), balance?.currency);
}

// https://platform.kimi.ai/docs/api/balance
export function parseKimi(reply) {
  return balanceOnly('Kimi platform', Number(reply?.data?.available_balance), 'USD');
}

function balanceOnly(source, amount, unit) {
  if (!Number.isFinite(amount)) throw new Error('no balance');
  return { source, windows: [], credits: { remaining: round(amount, 2), unit } };
}

// https://elevenlabs.io/docs/api-reference/user/get-subscription
export function parseElevenLabs(reply) {
  const { character_count: used, character_limit: limit, next_character_count_reset_unix: reset, tier } = reply ?? {};
  if (typeof used !== 'number' || !(limit > 0)) throw new Error('no usage');
  return { source: 'ElevenLabs', plan: tier, windows: [{ id: 'characters', label: 'Characters', kind: 'monthly',
    percentRemaining: Math.min(100, Math.max(0, (1 - used / limit) * 100)), resetsAt: fromSeconds(reset) }] };
}

const READERS = {
  codex: readCodex,
  claude: readClaude,
  agy: readAntigravity,
  copilot: readCopilot,
  'opencode-go': async () => parseOpenCode(await ask('OPENCODE_API_KEY', 'https://opencode.ai/inference/go/v1/usage')),
  minimax: async () => parseMiniMax(await ask('MINIMAX_API_KEY', 'https://api.minimax.io/backend/account/token_plan/remains_percent')),
  openrouter: async () => parseOpenRouter(await ask('OPENROUTER_API_KEY', 'https://openrouter.ai/api/v1/key')),
  deepseek: async () => parseDeepSeek(await ask('DEEPSEEK_API_KEY', 'https://api.deepseek.com/user/balance')),
  kimi: async () => parseKimi(await ask('MOONSHOT_API_KEY', 'https://api.moonshot.ai/v1/users/me/balance')),
  elevenlabs: async () => parseElevenLabs(await ask('ELEVENLABS_API_KEY', 'https://api.elevenlabs.io/v1/user/subscription', key => ({ 'xi-api-key': key }))),
};

// ---- Shared ---------------------------------------------------------------

const round = (value, digits) => Number(value.toFixed(digits));
const fromSeconds = seconds => (Number.isFinite(seconds) && seconds > 0 ? new Date(seconds * 1000).toISOString() : undefined);

// How fast a limit is used compared with the time that has passed, and when it would run out at that rate.
export function addPace(window, now = Date.now()) {
  const reset = Date.parse(window.resetsAt);
  const length = window.windowSeconds * 1000;
  const elapsed = now - (reset - length);
  if (!Number.isFinite(elapsed) || reset <= now || elapsed < 0) return window;
  const used = 100 - window.percentRemaining;
  const elapsedPercent = elapsed / length * 100;
  const difference = used - elapsedPercent;
  const pace = { status: Math.abs(difference) <= 1 ? 'on_pace' : difference > 0 ? 'ahead' : 'behind', elapsedPercent: round(elapsedPercent, 4) };
  if (elapsed > 0) pace.burnMultiple = round(used / elapsedPercent, 4);
  if (used > 0 && elapsed > 0) {
    const end = new Date(now + window.percentRemaining / (used / elapsed));
    if (!Number.isNaN(end.getTime()) && end.getUTCFullYear() < 9999) {
      pace.projectedExhaustedAt = end.toISOString();
      pace.projectionConfidence = elapsedPercent < 10 ? 'early' : 'established';
    }
  }
  return { ...window, pace };
}

export async function readProvider(id, reader = READERS[id]) {
  try {
    const reading = await reader();
    const windows = reading.windows.map(window => addPace({ ...window, percentRemaining: round(window.percentRemaining, 2) }));
    const fresh = windows.length > 0 || reading.credits;
    return { provider: id, ...reading, windows,
      state: { status: fresh ? 'fresh' : 'unavailable', refreshedAt: new Date().toISOString() } };
  } catch (error) {
    const status = error instanceof SignInNeeded ? 'auth_required' : error instanceof ProgramMissing ? 'program_missing' : 'unavailable';
    return { provider: id, windows: [], state: { status } };
  }
}

if (process.argv[1] && realpathSync.native(fileURLToPath(import.meta.url)) === realpathSync.native(process.argv[1])) {
  const ids = (process.argv[2] ?? '').split(',').filter(id => Object.hasOwn(READERS, id));
  const providers = await Promise.all(ids.map(id => readProvider(id)));
  process.stdout.write(JSON.stringify({ providers }), () => process.exit(0));
}
