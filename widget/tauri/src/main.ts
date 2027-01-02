import { invoke, isTauri } from '@tauri-apps/api/core';
import { currentMonitor, getCurrentWindow, monitorFromPoint } from '@tauri-apps/api/window';
import { LogicalSize, PhysicalPosition } from '@tauri-apps/api/dpi';
import { emitTo, listen } from '@tauri-apps/api/event';
import catalog from '../../providers.json';
import signInCatalog from '../../provider-sign-in.json';
import { resolveTheme, setTokens, themes, type Theme } from './themes';
import './style.css';

type PaceStatus = '' | 'ahead' | 'behind' | 'on_pace';
type Quota = {
  Label: string; Kind: string; Used: number; Reset: string; ResetsAt?: string;
  WindowSeconds?: number; BurnMultiple?: number | null; ElapsedPercent?: number | null;
  RunsOutAt?: string; PaceStatus?: PaceStatus; Confidence?: string;
};
type Provider = {
  Name: string; Status: string; Windows: Quota[];
  Plan?: string; Source?: string; RefreshedAt?: string; Credits?: string;
};
type Preferences = { x?: number; y?: number; topmost?: boolean; style?: string; providers?: string[]; interface?: string };

const names = ['Codex / ChatGPT','Claude','Antigravity','GitHub Copilot'];
const native = isTauri() ? getCurrentWindow() : undefined;
const providerIds: Record<string,string> = catalog;
const signInActions: Record<string,{url: string; hint: string; command?: string[]}> = signInCatalog;
const logos = import.meta.glob<string>('../../logos/variants/*/*.png', { eager:true, import:'default' });
const byId = <T extends HTMLElement>(id: string) => document.getElementById(id) as T;
const note = byId('note');
const list = byId('providers');
const hero = byId('tightest');
const guide = byId('guide');
const status = byId('status');
const gallery = byId<HTMLDialogElement>('gallery');
const details = byId<HTMLDialogElement>('details');
const detailsRefresh = byId<HTMLButtonElement>('details-refresh');
const styles = byId<HTMLButtonElement>('styles');
const settings = byId<HTMLButtonElement>('settings');
const refresh = byId<HTMLButtonElement>('refresh');
const pin = byId<HTMLButtonElement>('pin');
const close = byId<HTMLButtonElement>('close');
const minimize = byId<HTMLButtonElement>('minimize');
const params = new URLSearchParams(location.search);
const standaloneStyles = params.get('view') === 'styles';
const detailsWindow = params.get('view') === 'details';
if (standaloneStyles) document.documentElement.dataset.view = 'styles';
if (detailsWindow) document.documentElement.dataset.view = 'details';
const stylePanel = standaloneStyles ? byId('styles-window') : gallery;
stylePanel.append(byId<HTMLTemplateElement>('style-panel').content.cloneNode(true));

const icons = {
  style:'<circle cx="12" cy="12" r="8.5"/><path d="M12 3.5v17a8.5 8.5 0 0 0 0-17" fill="currentColor" stroke="none"/>',
  settings:'<path d="M4 7h9m4 0h3M4 17h3m4 0h9"/><circle cx="15" cy="7" r="2"/><circle cx="9" cy="17" r="2"/>',
  refresh:'<path d="M20 6v5h-5m5 0A8 8 0 1 0 19 17"/>',
  pin:'<path d="m9 4 6 0-1 6 4 4H6l4-4zm3 10v6"/>',
  minimize:'<path d="M6 12h12"/>',
  close:'<path d="m6 6 12 12M18 6 6 18"/>',
  external:'<path d="M13 5h6v6m0-6-8 8m6 0v5h-11v-11h5"/>',
  chevron:'<path d="m9 6 6 6-6 6"/>',
  alert:'<path d="M12 4 2.5 20h19zM12 10v4.5m0 2.8v.2"/>'
};
function icon(name: keyof typeof icons) {
  return '<svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="1.7" stroke-linecap="round" stroke-linejoin="round" aria-hidden="true">' + icons[name] + '</svg>';
}
for (const [button, name] of [[styles,'style'],[settings,'settings'],[refresh,'refresh'],[detailsRefresh,'refresh'],[pin,'pin'],[minimize,'minimize'],[close,'close'],[byId('dismiss'),'close'],[byId('pin-details'),'pin'],[byId('minimize-details'),'minimize'],[byId('dismiss-details'),'close']] as const) {
  button.innerHTML = icon(name);
  button.title = button.getAttribute('aria-label') ?? '';
}

function element<K extends keyof HTMLElementTagNameMap>(tag: K, className = '', value = '') {
  const node = document.createElement(tag);
  node.className = className;
  node.textContent = value;
  return node;
}

const minute = 60_000;
const hour = 60 * minute;
const day = 24 * hour;
const weekday = new Intl.DateTimeFormat('en-GB',{weekday:'short'});
const dateLabel = new Intl.DateTimeFormat('en-GB',{day:'numeric',month:'short'});
const localClock = new Intl.DateTimeFormat('en-GB',{hour:'2-digit',minute:'2-digit',hourCycle:'h23'});
const fixtureMode = !native && params.get('fixture');
const fixtureTime = Math.floor(Date.now()/minute)*minute;
function fixtureQuota(Label: string, Used: number, Kind: string, offset?: number): Quota {
  const reset = offset === undefined ? undefined : new Date(fixtureTime + offset);
  return {Label,Kind,Used,Reset:reset ? 'Resets '+weekday.format(reset)+' '+dateLabel.format(reset)+', '+clock(reset) : 'Reset time unavailable',
    ResetsAt:reset?.toISOString() ?? ''};
}
const fixture: Provider[] = [
  {Name:names[0],Status:'Current',Plan:'Plus',Source:'Preview',Credits:'0 credits',
    RefreshedAt:new Date(fixtureTime-3*minute).toISOString(),Windows:[
    {...fixtureQuota('5-hour session',0,'session',5*hour),BurnMultiple:0,PaceStatus:'behind'},
    {...fixtureQuota('Weekly',13,'weekly',6*day+2*hour),WindowSeconds:7*day/1000,
      BurnMultiple:1.4,ElapsedPercent:9.3,RunsOutAt:new Date(fixtureTime+6*day+32*minute).toISOString(),
      PaceStatus:'ahead',Confidence:'early'},
  ]},
  {Name:names[1],Status:'Stale / sign in again',Windows:[
    fixtureQuota('5-hour session',18,'session',48*minute),
    fixtureQuota('Weekly',fixtureMode === 'auth' || fixtureMode === 'stale' ? 92 : 62,'weekly',
      fixtureMode === 'stale' ? undefined : 2*day+19*hour),
  ]},
  {Name:names[2],Status:'Current',Windows:[
    fixtureQuota('Gemini / 5-hour',0,'session',5*hour),
    fixtureQuota('Gemini / weekly',70,'weekly',3*day+hour),
    fixtureQuota('Claude and GPT / 5-hour',0,'session'),
    fixtureQuota('Claude and GPT / weekly',57,'weekly',5*day+23*hour),
  ]},
  {Name:names[3],Status:'Current',Windows:[
    fixtureQuota('Chat',0,'monthly',26*day+hour),
    fixtureQuota('Completions',0,'monthly',26*day+hour),
    {...fixtureQuota('Premium requests',43,'monthly',26*day+hour),WindowSeconds:30*day/1000},
  ]},
];
if (fixtureMode === 'stale') fixture.forEach(provider=>{ provider.Status = 'Stale reading'; });
if (fixtureMode === 'empty') fixture.forEach(provider=>{ provider.Windows = []; });
if (fixtureMode === 'unavailable') {
  fixture.forEach(provider=>{ provider.Status = 'Usage unavailable'; provider.Windows = []; });
}
if (fixtureMode === 'missing') {
  Object.assign(fixture[0],{Status:'Provider app not found',Windows:[],Credits:''});
  Object.assign(fixture[1],{Status:'Current',Windows:[],Credits:'8.03 USD'});
}
// A firm projection and an early one, both ending before their reset.
if (fixtureMode === 'runout' || fixtureMode === 'failing') {
  Object.assign(fixture[0].Windows[1],{Confidence:'established'});
  fixture[1].Status = 'Current';
  Object.assign(fixture[1].Windows[0],{Used:74,PaceStatus:'ahead',Confidence:'early',BurnMultiple:1.9,
    RunsOutAt:new Date(fixtureTime+20*minute).toISOString()});
}
if (fixtureMode === 'signin') fixture.forEach(provider=>{ Object.assign(provider,{Status:'Sign in to read usage',Windows:[],Credits:''}); });
// One signed out, the rest read and empty; several missing; missing beside a failed reading.
if (fixtureMode === 'one') fixture.forEach((provider,i)=>{ Object.assign(provider,{Status:i ? 'Current' : 'Sign in to read usage',Windows:[],Credits:''}); });
if (fixtureMode === 'several' || fixtureMode === 'mixed') {
  fixture.forEach(provider=>{ Object.assign(provider,{Status:'Provider app not found',Windows:[],Credits:''}); });
  if (fixtureMode === 'mixed') fixture[0].Status = 'Usage unavailable';
}
if (fixtureMode === 'node') fixture.forEach(provider=>{ Object.assign(provider,{Status:'Node.js missing',Windows:[],Credits:''}); });
if (fixtureMode === 'waiting' || fixtureMode === 'noncore') {
  fixture.forEach(provider=>{ Object.assign(provider,{Status:'Waiting for reading',Windows:[],Credits:''}); });
}
// Projections that must stay silent: on a used-up limit and on a stale reading.
if (fixtureMode === 'spent') {
  delete fixture[0].Windows[1].RunsOutAt;
  Object.assign(fixture[0].Windows[0],{Used:100,WindowSeconds:5*hour/1000,RunsOutAt:new Date(fixtureTime+hour).toISOString()});
  Object.assign(fixture[1].Windows[0],{PaceStatus:'ahead',RunsOutAt:new Date(fixtureTime+20*minute).toISOString()});
}
if (fixtureMode === 'long') fixture[0].Windows.push(fixtureQuota('GPT-5.3-Codex-Spark / 5-hour',4,'session',5*hour));
if (fixtureMode === 'catalog') {
  for (const Name of Object.keys(catalog)) {
    if (!names.includes(Name)) fixture.push({Name,Status:'Sign in to read usage',Windows:[]});
  }
}

let providers: Provider[] = native ? names.map(Name=>({Name,Status:'Waiting for reading',Windows:[]})) : fixture;
let theme = themes[0];
let committedTheme = themes[0];
let preferences: Preferences = fixtureMode === 'none' ? {providers:[]} : fixtureMode === 'noncore' ? {providers:['OpenRouter']} : {};
let lastRead: Date | undefined;
let readFailed = false;
let showUpdateAge = false;
let busy = false;
let freshPending = false;
let detailName: string | undefined;
const detailTimeUpdates: ((now: number) => void)[] = [];
const signIns = new Map<string,{busy: boolean; message: string; error?: boolean}>();
const usageNumber = new Intl.NumberFormat(undefined,{maximumFractionDigits:1});
const spendNumber = new Intl.NumberFormat(undefined,{maximumSignificantDigits:2});
const shortLabels = new Map([
  ['5-hour session','5-hour'],
  ['Gemini / 5-hour','Gemini 5h'],
  ['Gemini / weekly','Gemini week'],
  ['Claude and GPT / 5-hour','Claude+GPT 5h'],
  ['Claude and GPT / weekly','Claude+GPT week'],
  ['Premium requests','Premium'],
]);

function applyStyle(next: Theme, commit = true) {
  theme = next;
  if (commit) {
    committedTheme = next;
    preferences.style = theme.name;
  }
  setTokens(document.documentElement, resolveTheme(theme));
  byId('style-name').textContent = theme.name;
  renderProviders();
}

function gauge(used: number) {
  const meter = element('span','meter');
  meter.setAttribute('aria-hidden','true');
  meter.style.setProperty('--read',used+'%');
  meter.style.setProperty('--meter',used>=80?'var(--warn)':'var(--provider)');
  meter.append(element('span','fill'));
  return meter;
}

function miniature(choice: Theme) {
  const active = resolveTheme(choice);
  const mini = element('span','mini');
  mini.setAttribute('aria-hidden','true');
  setTokens(mini,active);
  const [first,second] = active.providers.split(' ');
  mini.style.setProperty('--swatch-first','#'+first);
  mini.style.setProperty('--swatch-second','#'+second);
  mini.append(element('span','mini-ring'),element('span','mini-bar'),element('span','mini-bar second'));
  return mini;
}

function providerLogo(name: string, active: Theme) {
  const side = active.light || active.slug === 'brick' ? 'light' : 'dark';
  const brand = logos[`../../logos/variants/${side}/${providerIds[name]}.png`];
  if (!brand) return;
  const badge = element('span','logo-badge');
  const logo = new Image(15,15);
  logo.src = brand;
  logo.alt = '';
  badge.append(logo);
  return badge;
}

function resetTime(quota: Quota) {
  const time = Date.parse(quota.ResetsAt ?? '');
  return new Date(time).getUTCFullYear() > 1971 ? time : undefined;
}

// Which day of a multi-day window today is: its start is the reset time less the window length.
function windowDay(reset: number, length: number, now: number) {
  const start = reset-length;
  if (length < 2*day || now < start || now >= reset) return;
  const total = Math.ceil(length/day);
  return {day:Math.min(total,Math.floor((now-start)/day)+1),total,elapsed:(now-start)/length*100};
}

function countdown(time: number, now: number, shared: boolean) {
  const left = time - now;
  if (left <= 0) return 'due';
  if (left < hour) return Math.floor(left/minute)+'m';
  if (left < day) return Math.floor(left/hour)+'h '+Math.floor(left%hour/minute)+'m';
  const days = Math.floor(left/day)+'d';
  return shared ? days : days+' '+Math.floor(left%day/hour)+'h';
}

// When, at the current pace, a limit ends before its reset. A stale reading projects nothing.
function runOut(provider: Provider, quota: Quota, now = Date.now()) {
  const reset = resetTime(quota);
  const time = Date.parse(quota.RunsOutAt ?? '');
  if (readFailed || provider.Status !== 'Current' || quota.Used >= 100 || reset === undefined || !(time > now && time < reset)) return;
  return {time,reset,early:quota.Confidence === 'early'};
}

const soonLabel = (time: number) => time-Date.now() < 7*day ? weekday.format(time)+' '+clock(new Date(time)) : localDateTime(time);

// The warning on the main widget: an icon and words, so it does not rest on colour.
function runOutNote(provider: Provider, quota: Quota) {
  const projected = runOut(provider,quota);
  if (!projected) return;
  const note = element('p',projected.early ? 'run-out early' : 'run-out');
  note.dataset.runOut = String(projected.time);
  note.insertAdjacentHTML('afterbegin',icon('alert'));
  note.append(element('span','',projected.early
    ? 'May run out about '+soonLabel(projected.time)+' · early estimate'
    : 'Runs out about '+soonLabel(projected.time)+', before reset'));
  return note;
}

function renderTimes() {
  const now = Date.now();
  if (details.open) detailTimeUpdates.forEach(update=>update(now));
  for (const node of note.querySelectorAll<HTMLElement>('[data-window-reset]')) {
    const today = windowDay(Number(node.dataset.windowReset),Number(node.dataset.windowLength),now);
    for (const part of node.querySelectorAll<HTMLElement>('.elapsed-marker, .day-label')) part.hidden = !today;
    if (!today) continue;
    node.style.setProperty('--elapsed',today.elapsed+'%');
    const label = node.querySelector<HTMLElement>('.day-label')!;
    const text = 'Now: day '+today.day+' of '+today.total;
    if (label.textContent !== text) label.textContent = text;
  }
  for (const node of note.querySelectorAll<HTMLElement>('[data-run-out]')) node.hidden = Number(node.dataset.runOut) <= now;
  for (const node of note.querySelectorAll<HTMLElement>('[data-reset-time]')) {
    const time = Number(node.dataset.resetTime);
    const shared = node.classList.contains('shared-reset');
    let text = countdown(time,now,shared);
    if (shared) text = (node.dataset.monthly === 'true' ? 'monthly · ' : 'resets in ')+text;
    if (node.classList.contains('hero-reset')) {
      const localTime = new Date(time);
      text = ' · resets in '+text+', '+weekday.format(localTime)+' '+clock(localTime);
    }
    if (node.textContent !== text) node.textContent = text;
  }
  if (lastRead && showUpdateAge) {
    const age = Math.floor((now-lastRead.getTime())/minute);
    const text = age > 0 ? 'Updated '+age+' min ago' : 'Updated just now';
    if (status.textContent !== text) status.textContent = text;
  }
}

function renderTightest(visible: Provider[], colorFor: (provider: Provider, index: number) => string) {
  let best: {provider: Provider; quota: Quota; index: number} | undefined;
  for (const [index, provider] of visible.entries()) {
    const live = provider.Status === 'Current';
    for (const quota of provider.Windows) {
      const bestIsLive = best?.provider.Status === 'Current';
      if (!best || (live && !bestIsLive) || (live === bestIsLive && quota.Used > best.quota.Used)) {
        best = {provider,quota,index};
      }
    }
  }
  hero.hidden = !best;
  if (!best) {
    hero.replaceChildren();
    return;
  }
  const {provider, quota, index} = best;
  hero.style.setProperty('--provider',colorFor(provider,index));
  const ring = element('div','hero-ring'+(quota.Used>=80?' warn':quota.Used===0?' zero':''));
  ring.style.setProperty('--read',quota.Used+'%');
  const percent = element('strong','',usageNumber.format(quota.Used));
  percent.append(element('small','','%'),element('span','sr-only',' used'));
  ring.append(percent);
  const text = element('div','hero-copy');
  const heading = element('h2','',provider.Status === 'Current' ? 'Tightest limit' : 'Tightest limit · last known');
  heading.id = 'tightest-heading';
  const summary = element('p','hero-summary');
  summary.append(element('strong','',usageNumber.format(quota.Used)+'% used'));
  const time = resetTime(quota);
  if (time !== undefined) {
    const reset = element('span','hero-reset');
    reset.dataset.resetTime = String(time);
    reset.title = quota.Reset;
    summary.append(reset);
  }
  text.append(heading,element('p','hero-title',provider.Name+' · '+quota.Label),summary);
  const warning = runOutNote(provider,quota);
  if (warning) text.append(warning);
  hero.replaceChildren(ring,text);
}

// With nothing to read from any provider: one sentence on what to do next, and the button that does it.
function renderGuide(visible: Provider[]) {
  // Also when the saved choice holds only providers that no longer exist: a good reading then shows none.
  const emptySelection = preferences.providers?.length === 0 || (!visible.length && Boolean(lastRead) && !readFailed);
  // Nothing shown yet can also mean the chosen providers only arrive with the first reading.
  const waiting = !emptySelection && !readFailed &&
    (visible.some(provider=>provider.Status === 'Waiting for reading') || (!visible.length && !lastRead));
  guide.hidden = waiting || visible.some(provider=>provider.Windows.length > 0 || Boolean(balance(provider)));
  if (guide.hidden) {
    guide.replaceChildren();
    return;
  }
  const blocked = visible.filter(provider=>signInActions[providerIds[provider.Name]] &&
    (/sign in/i.test(provider.Status) || appMissing(provider)));
  // A reading that merely failed is worth another try before anyone is sent to sign in or set up.
  const failed = readFailed || visible.some(provider=>provider.Status !== 'Current' && !blocked.includes(provider));
  const node = visible.some(provider=>provider.Status === 'Node.js missing');
  const target = !failed && blocked.length === 1 ? blocked[0] : undefined;
  let button: HTMLButtonElement | undefined = element('button','sign-in');
  button.type = 'button';
  let sentence: string;
  if (emptySelection) {
    sentence = 'No subscription is shown: choose which ones to follow in Settings.';
    button.textContent = 'Open Settings';
    button.addEventListener('click',()=>settings.click());
  } else if (target) {
    sentence = 'No usage to show yet: '+(appMissing(target) ? 'set up ' : 'sign in to ')+target.Name+' to see your limits.';
    configureSignIn(button,target);
    button.addEventListener('click',()=>void signInToProvider(target.Name));
  } else if (!failed && blocked.length > 1) {
    sentence = 'No usage to show yet: use the buttons on the cards below to sign in or set up.';
    button = undefined;
  } else {
    sentence = node ? 'No usage could be read: Quota Desk needs Node.js, so install it, then refresh.'
      : 'No usage could be read: check your connection, then refresh.';
    button.textContent = 'Refresh now';
    button.addEventListener('click',()=>void refreshUsage(true));
  }
  guide.replaceChildren(element('p','',sentence),...(button ? [button] : []));
}

function renderProviders() {
  const active = resolveTheme(theme);
  const palette = active.providers.split(' ');
  const focused = list.contains(document.activeElement) ? document.activeElement as HTMLElement : undefined;
  const visible = providers.filter(provider => !preferences.providers || preferences.providers.includes(provider.Name));
  const colorFor = (provider: Provider, index: number) => {
    const coreIndex = names.indexOf(provider.Name);
    return '#'+palette[(coreIndex >= 0 ? coreIndex : index) % palette.length];
  };
  const guided = guide.contains(document.activeElement);
  renderTightest(visible,colorFor);
  renderGuide(visible);
  list.replaceChildren(...visible.map((provider, i) => {
    const stale = provider.Windows.length > 0 && provider.Status !== 'Current';
    const card = element('section',stale ? 'provider stale' : 'provider');
    card.dataset.provider = provider.Name;
    card.style.setProperty('--provider',colorFor(provider,i));
    const heading = element('h2');
    const show = element('button','provider-trigger');
    show.type = 'button';
    show.dataset.provider = provider.Name;
    show.setAttribute('aria-haspopup','dialog');
    show.setAttribute('aria-label',provider.Name + ' subscription details');
    const logo = providerLogo(provider.Name,active);
    if (logo) show.append(logo);
    show.append(element('span','provider-name',provider.Name));
    show.insertAdjacentHTML('beforeend',icon('chevron'));
    heading.append(show);
    const header = element('header');
    header.append(heading);
    if (stale) header.append(element('span','state','Out of date'));
    const incident = incidentFor(provider.Name);
    if (incident) {
      const chip = element('span','state incident','Incident');
      chip.title = incident.Description+(incident.Incidents[0] ? ': '+incident.Incidents[0].Name : '');
      header.append(chip);
    }
    const first = provider.Windows[0];
    const firstReset = first ? resetTime(first) : undefined;
    const sharedReset = firstReset !== undefined && provider.Windows.length >= 2 &&
      provider.Windows.every(quota=>resetTime(quota) === firstReset);
    if (sharedReset) {
      const reset = element('span','shared-reset');
      reset.dataset.resetTime = String(firstReset);
      reset.dataset.monthly = String(provider.Name === 'GitHub Copilot');
      reset.title = first.Reset;
      header.append(reset);
    }
    const action = signInActions[providerIds[provider.Name]];
    const signIn = action && (/sign in/i.test(provider.Status) || appMissing(provider)) ? element('button','sign-in') : undefined;
    if (signIn) {
      configureSignIn(signIn,provider);
      signIn.title = provider.Status;
      signIn.addEventListener('click',()=>void signInToProvider(provider.Name));
      if (stale) header.append(signIn);
    }
    card.append(header);
    card.addEventListener('click',event=>{
      if (event.target instanceof Element && event.target.closest('.sign-in')) return;
      openDetails(provider.Name);
    });
    if (!provider.Windows.length) {
      const state = element('div','provider-status');
      state.append(element('span','',balance(provider) ?? provider.Status));
      if (signIn) state.append(signIn);
      card.append(state);
      const used = localUsage(provider.Name);
      if (used) card.append(element('p','provider-local',used));
    }
    for (const [index,q] of provider.Windows.entries()) {
      if (provider.Name === 'Antigravity' && q.Label.startsWith('Claude and GPT / ') &&
          provider.Windows[index-1]?.Label.startsWith('Gemini / ')) {
        card.append(element('div','quota-divider'));
      }
      const row = element('div','quota'+(q.Used>=80?' warn':q.Used===0?' zero':''));
      const label = element('span','quota-name');
      const short = shortLabels.get(q.Label);
      if (short) {
        const display = element('span','',short);
        display.setAttribute('aria-hidden','true');
        label.append(display,element('span','sr-only',q.Label));
      } else {
        label.textContent = q.Label;
      }
      label.title = q.Label;
      const usage = element('div','usage');
      const meter = gauge(q.Used);
      const percent = usageNumber.format(q.Used);
      const value = element('strong','',percent);
      value.append(element('span','percent','%'),element('span','sr-only',' used'));
      const time = resetTime(q);
      const length = (q.WindowSeconds ?? 0)*1000;
      if (time !== undefined && windowDay(time,length,Date.now())) {
        const timeline = element('span','timeline');
        timeline.dataset.windowReset = String(time);
        timeline.dataset.windowLength = String(length);
        timeline.append(meter,element('span','elapsed-marker'),element('span','day-label'));
        usage.append(timeline,value);
      } else {
        usage.append(meter,value);
      }
      const reset = element('span','reset');
      if (!sharedReset) {
        if (time !== undefined) reset.dataset.resetTime = String(time);
        else reset.textContent = q.Used === 0 ? 'not started' : '-';
        reset.title = q.Reset;
      }
      row.append(label,usage,reset);
      card.append(row);
      const warning = runOutNote(provider,q);
      if (warning) card.append(warning);
    }
    return card;
  }));
  const focusedName = focused?.closest<HTMLElement>('.provider')?.dataset.provider;
  if (focusedName && !details.open) {
    const trigger = findTrigger(focusedName);
    const signIn = trigger?.closest('.provider')?.querySelector<HTMLButtonElement>('.sign-in:not(:disabled)');
    (focused?.classList.contains('sign-in') ? signIn ?? trigger : trigger)?.focus({preventScroll:true});
  }
  // The guide's button may be gone or disabled after the change: keep the keyboard on something usable.
  if (guided && !details.open) {
    (guide.querySelector<HTMLButtonElement>('button:not(:disabled)') ?? list.querySelector<HTMLButtonElement>('.provider-trigger'))
      ?.focus({preventScroll:true});
  }
  if (details.open) renderDetails();
  renderTimes();
  share();
}

// The details window shows the main widget's reading, so every change is passed on to it.
let shared: Promise<unknown> = Promise.resolve();
function share() {
  if (!native || detailsWindow || standaloneStyles) return;
  const state = {providers,signIns:[...signIns],style:committedTheme.name,shown:preferences.providers,busy,readFailed};
  // One at a time: sent together, a stale "busy" can arrive after the final state.
  shared = shared.then(()=>emitTo('details','quota-state',state)).catch(()=>{});
}

function unavailable(provider: Provider) {
  return provider.Windows.length === 0 && /^usage unavailable$/i.test(provider.Status.trim());
}

function appMissing(provider: Provider) {
  return /app not found/i.test(provider.Status);
}

// Some providers report only what is left to spend, without a limit.
function balance(provider: Provider) {
  if (provider.Windows.length || !provider.Credits?.trim() || provider.Status !== 'Current') return;
  return provider.Credits === 'Unlimited' ? 'No limit set' : provider.Credits + ' left';
}

function findTrigger(name: string) {
  return [...list.querySelectorAll<HTMLButtonElement>('.provider-trigger')].find(button=>button.dataset.provider===name);
}

function configureSignIn(button: HTMLButtonElement, provider: Provider) {
  const busy = signIns.get(provider.Name)?.busy ?? false;
  button.type = 'button';
  button.disabled = busy;
  const again = /again/i.test(provider.Status) || (provider.Windows.length > 0 && /sign in/i.test(provider.Status));
  button.textContent = busy ? 'Signing in…' : appMissing(provider) ? 'Set up' : again ? 'Sign in again' : 'Sign in';
  button.setAttribute('aria-label',(appMissing(provider) ? 'Set up ' : 'Sign in to ') + provider.Name);
}

function localDateTime(time: number) {
  const date = new Date(time);
  return weekday.format(date)+' '+dateLabel.format(date)+', '+clock(date);
}

function windowLength(milliseconds: number) {
  const units = [[day,'day'],[hour,'hour'],[minute,'minute'],[1000,'second']] as const;
  const parts: string[] = [];
  for (const [size, label] of units) {
    const count = Math.floor(milliseconds/size);
    if (count) parts.push(count+' '+label+(count === 1 ? '' : 's'));
    milliseconds %= size;
  }
  return parts.join(' ');
}

type StatusReport = Record<string,{
  Indicator: string; Description: string; Page: string;
  Incidents: {Name: string; Status: string; Impact: string; Updated: string}[]; Affected: string[];
}>;
type HistoryLine = { t: number; p: string; w: Record<string,number> };
let statusReport: StatusReport = {};
let statusAt = 0;
let history: HistoryLine[] = [];
let historyAt = 0;
const previewStatus: StatusReport = {
  codex: {Indicator:'minor',Description:'Minor Service Outage',Page:'',Affected:['Codex'],
    Incidents:[{Name:'Elevated errors in Codex',Status:'investigating',Impact:'minor',Updated:new Date().toISOString()}]},
  claude: {Indicator:'none',Description:'All Systems Operational',Page:'',Incidents:[],Affected:[]},
};
// A saw-tooth like a real one: the 5-hour and weekly figures climb, then fall back at each reset.
function previewHistory(): HistoryLine[] {
  const now = Math.floor(Date.now()/1000);
  const lines: HistoryLine[] = [];
  for (let step = 0; step < 14*24; step++) {
    const t = now-(14*24-step)*3600;
    const session = Math.round(((step*7)%60)*1.4);
    const weekly = Math.round(((step%168)/168)*92);
    for (const p of ['Codex / ChatGPT','Claude','GitHub Copilot']) lines.push({t,p,w:{'5-hour session':session,'Weekly':weekly,'Monthly':Math.min(100,weekly/2+10)}});
  }
  return lines;
}

// The provider's own status page: an incident is shown on its card and in its details.
const incidentFor = (name: string) => {
  const report = statusReport[providerIds[name]];
  return report && report.Indicator !== 'none' ? report : undefined;
};
async function loadStatus() {
  if (Date.now()-statusAt < 5*minute) return;
  statusAt = Date.now();
  await null; // Never finish inside the render that asked.
  try {
    const report = native ? await invoke<StatusReport>('read_status') : previewStatus;
    if (!report || typeof report !== 'object' || Array.isArray(report)) throw new Error('Invalid status data');
    statusReport = report;
  } catch {
    statusAt = Date.now()-4*minute; // Offline: try again in a minute.
    return;
  }
  if (detailsWindow || details.open) renderDetails();
  if (!detailsWindow) renderProviders();
}
async function loadHistory() {
  if (Date.now()-historyAt < minute) return;
  historyAt = Date.now();
  await null;
  try {
    const lines = native ? await invoke<HistoryLine[]>('read_history') : previewHistory();
    if (!Array.isArray(lines)) throw new Error('Invalid history data');
    history = lines;
  } catch {
    return;
  }
  if (detailsWindow || details.open) renderDetails();
}

const svgNode = (tag: string, attributes: Record<string,string>) => {
  const node = document.createElementNS('http://www.w3.org/2000/svg',tag);
  for (const [key,value] of Object.entries(attributes)) node.setAttribute(key,value);
  return node;
};

// How this limit has been used lately, and where earlier windows ended: the trend a single reading cannot give.
function trendFor(name: string, quota: Quota): HTMLElement | undefined {
  const length = (quota.WindowSeconds ?? 0)*1000;
  const span = length >= 6*day ? 28*day : length >= day ? 14*day : 3*day;
  const now = Date.now();
  const points = history
    .filter(line=>line.p === name && line.t*1000 >= now-span && typeof line.w[quota.Label] === 'number')
    .map(line=>({t:line.t*1000,used:line.w[quota.Label]}))
    .sort((a,b)=>a.t-b.t);
  const box = element('div','details-trend');
  if (points.length < 3) {
    box.append(element('p','trend-note','Recording how this limit is used. A chart appears after a few readings.'));
    return box;
  }
  points.push({t:now,used:quota.Used});
  const width = 300, height = 52;
  const x = (time: number) => ((time-(now-span))/span*width).toFixed(1);
  const y = (used: number) => (height-2-Math.min(100,Math.max(0,used))/100*(height-6)).toFixed(1);
  let line = 'M'+x(points[0].t)+' '+y(points[0].used);
  for (const point of points.slice(1)) line += ' H'+x(point.t)+' V'+y(point.used);
  const chart = svgNode('svg',{viewBox:`0 0 ${width} ${height}`,preserveAspectRatio:'none',role:'img',class:'trend-chart',
    'aria-label':'Use of '+quota.Label+' over the last '+Math.round(span/day)+' days'});
  chart.append(svgNode('line',{x1:'0',x2:String(width),y1:y(80),y2:y(80),class:'trend-guide'}),
    svgNode('path',{d:line+' V'+height+' H'+x(points[0].t)+' Z',class:'trend-area'}),
    svgNode('path',{d:line,class:'trend-line'}));
  // A fall of 5 points or more is a reset, so the readings between two falls are one window.
  const windows: number[][] = [[]];
  let before = points[0].used;
  for (const point of points) {
    if (point.used <= before-5 && windows[windows.length-1].length) windows.push([]);
    windows[windows.length-1].push(point.used);
    before = point.used;
  }
  // The first run may have begun part-way through a window, so it is left out once there are others.
  const done = windows.slice(0,-1);
  const peaks = (done.length > 2 ? done.slice(1) : done).map(values=>Math.max(...values)).slice(-6);
  box.append(element('p','trend-title','Last '+Math.round(span/day)+' days'),chart);
  if (peaks.length >= 2) {
    const sorted = [...peaks].sort((a,b)=>a-b);
    const typical = sorted[Math.floor(sorted.length/2)];
    const full = peaks.filter(peak=>peak >= 98).length;
    box.append(element('p','trend-note','Earlier windows ended at '+peaks.map(peak=>peak+'%').join(', ')+
      ' · typical '+typical+'%'+(full ? ' · ran out '+full+' of '+peaks.length+' times' : '')));
  }
  return box;
}

// One sentence on whether this limit will last.
function paceLine(provider: Provider, quota: Quota, now: number) {
  if (provider.Status !== 'Current') return '';
  if (quota.Used >= 100) return 'Used up until the reset';
  if (readFailed) return '';
  const multiple = quota.BurnMultiple;
  const burn = multiple == null ? '' : usageNumber.format(multiple)+'x';
  const pace = quota.PaceStatus || (multiple == null ? '' : multiple > 1 ? 'ahead' : multiple < 1 ? 'behind' : 'on_pace');
  const early = quota.Confidence === 'early' ? ' · early estimate' : '';
  const projected = runOut(provider,quota,now);
  if (projected) {
    const earlyBy = projected.reset-projected.time < minute ? 'less than 1m' : countdown(projected.reset,projected.time,false);
    return (early ? 'May run out' : 'Runs out')+' about '+soonLabel(projected.time)+', '+earlyBy+' before reset'+
      (early || (burn ? ' · '+burn+' pace' : ''));
  }
  if (pace === 'ahead') return (burn ? 'Using '+burn+' faster than the window passes' : 'Ahead of pace')+early;
  if (resetTime(quota) === undefined || !(pace || Number.isFinite(Date.parse(quota.RunsOutAt ?? '')))) return '';
  const rate = pace === 'behind' ? ' · under pace' : pace === 'on_pace' ? ' · on pace' : '';
  return 'Should last until the reset'+rate+(rate && burn ? ' ('+burn+')' : '')+early;
}

function renderDetailQuota(provider: Provider, quota: Quota, grouped: boolean) {
  const row = element('section','details-quota');
  const values = element('div','details-values'+(quota.Used>=80?' warn':''));
  const remaining = 100-quota.Used;
  for (const [value, label] of [[quota.Used,' used'],[remaining,' remaining']] as const) {
    const figure = element('p');
    figure.append(element('strong','',usageNumber.format(value)+'%'),label);
    values.append(figure);
  }
  const meter = gauge(quota.Used);
  const marker = element('span','elapsed-marker');
  meter.append(marker);
  const time = resetTime(quota);
  const length = (quota.WindowSeconds ?? 0)*1000;
  const hasLength = Number.isFinite(length) && length >= 1000;
  const start = time !== undefined && hasLength ? time-length : undefined;
  const resetLine = element('p','details-when');
  const resetCountdown = element('span');
  resetLine.hidden = time === undefined && (!quota.Reset || quota.Reset === 'Reset time unavailable');
  if (!resetLine.hidden) resetLine.append(element('span','details-reset',quota.Reset),resetCountdown);
  const paceText = element('p','details-pace');
  // The rest is background: kept, but quiet.
  const timing = element('div','details-times');
  const elapsedLine = element('p');
  const lengthLine = element('p');
  timing.append(elapsedLine,lengthLine);
  if (start !== undefined && Number.isFinite(new Date(start).getTime())) {
    timing.append(element('p','','Started '+localDateTime(start)));
  }
  const spendLine = element('p');
  timing.append(spendLine);
  detailTimeUpdates.push(now=>{
    const elapsed = quota.ElapsedPercent ?? (start !== undefined && now >= start
      ? Math.min(100,(now-start)/length*100) : undefined);
    marker.hidden = elapsed === undefined;
    elapsedLine.hidden = elapsed === undefined;
    if (elapsed !== undefined) {
      marker.style.setProperty('--elapsed',elapsed+'%');
      const today = time === undefined ? undefined : windowDay(time,length,now);
      elapsedLine.textContent = (today ? 'Now: day '+today.day+' of '+today.total+' · ' : '')+
        usageNumber.format(elapsed)+'% of window elapsed (bar marker)';
    }
    if (time !== undefined) resetCountdown.textContent = ' · '+countdown(time,now,false);
    const today = time === undefined ? undefined : windowDay(time,length,now);
    // "day 1 of 7" already tells the length.
    lengthLine.textContent = hasLength && !today ? 'Window length '+windowLength(length) : '';
    lengthLine.hidden = !lengthLine.textContent;
    const pace = paceLine(provider,quota,now);
    paceText.textContent = pace;
    paceText.hidden = !pace;
    paceText.classList.toggle('short',/^(Runs out|Used up)/.test(pace));
    const untilReset = (time ?? now)-now;
    spendLine.hidden = untilReset <= 0 || remaining <= 0;
    if (!spendLine.hidden) {
      const daily = untilReset >= day;
      const unit = daily ? day : hour;
      spendLine.textContent = 'Even-spend guide: about '+spendNumber.format(remaining*unit/untilReset)+
        '% per '+(daily ? 'day' : 'hour')+' until reset';
    }
  });
  row.append(element(grouped ? 'h4' : 'h3','',quota.Label),values,meter,resetLine,paceText,timing);
  const trend = detailName ? trendFor(detailName,quota) : undefined;
  if (trend) row.append(trend);
  return row;
}

function renderDetails() {
  const provider = providers.find(item=>item.Name === detailName);
  if (!provider) return;
  details.classList.toggle('stale',provider.Status !== 'Current');
  const card = [...list.children].find(node=>(node as HTMLElement).dataset.provider===provider.Name) as HTMLElement | undefined;
  details.style.setProperty('--provider',card?.style.getPropertyValue('--provider') || 'var(--accent)');
  const heading = byId('details-heading');
  heading.replaceChildren();
  const logo = providerLogo(provider.Name,resolveTheme(theme));
  if (logo) heading.append(logo);
  heading.append(element('span','',provider.Name),element('span','sr-only',' subscription details'));
  detailTimeUpdates.length = 0;
  const meta = byId('details-meta');
  meta.replaceChildren();
  // Only what changes how to read the limits stands above them.
  const notice = byId('details-notice');
  notice.replaceChildren();
  if (provider.Windows.length && provider.Status !== 'Current') notice.append(element('p','details-stale',provider.Status));
  if (provider.Plan?.trim()) {
    const plan = provider.Plan.trim();
    meta.append(element('p','details-plan',/\bplan$/i.test(plan) ? plan : plan+' plan'));
  }
  if (provider.Credits?.trim()) meta.append(element('p','','Credits: '+provider.Credits));
  if (provider.Source?.trim()) meta.append(element('p','','Source: '+provider.Source));
  const checkedAt = Date.parse(provider.RefreshedAt ?? '');
  if (Number.isFinite(checkedAt)) {
    const checked = element('p');
    meta.append(checked);
    detailTimeUpdates.push(now=>{
      const age = Math.max(0,Math.floor((now-checkedAt)/minute));
      checked.textContent = 'Checked '+clock(new Date(checkedAt))+' ('+(age ? age+' min ago' : 'just now')+')';
    });
  }
  const health = statusReport[providerIds[provider.Name]];
  if (health) {
    const ok = health.Indicator === 'none';
    const line = element('p','details-health'+(ok ? '' : ' incident'));
    line.append(element('i','dot'),(ok ? 'Provider status: all systems operational' : 'Provider status: '+health.Description));
    (ok ? meta : notice).append(line);
    if (!ok) {
      for (const item of health.Incidents) notice.append(element('p','details-incident',item.Name+' · '+item.Status));
      if (!health.Incidents.length && health.Affected.length) notice.append(element('p','details-incident','Affected: '+health.Affected.join(', ')));
    }
  }
  notice.hidden = !notice.childElementCount;
  const quotas = byId('details-quotas');
  quotas.replaceChildren();
  const groups = new Map<string,HTMLElement>();
  for (const quota of provider.Windows) {
    const group = provider.Name !== 'Antigravity' ? '' : quota.Label.startsWith('Gemini / ') ? 'Gemini'
      : quota.Label.startsWith('Claude and GPT / ') ? 'Claude+GPT' : '';
    let container = groups.get(group);
    if (!container) {
      container = group ? element('section','details-group') : quotas;
      if (group) {
        container.append(element('h3','',group));
        quotas.append(container);
      }
      groups.set(group,container);
    }
    container.append(renderDetailQuota(provider,quota,Boolean(group)));
  }
  const action = signInActions[providerIds[provider.Name]];
  if (!provider.Windows.length) {
    quotas.append(element('p','details-empty',balance(provider) ? 'This provider reports no limit, only what is left to spend.'
      : appMissing(provider) ? "Quota Desk asks the provider's own app for your usage, and did not find it on this computer."
        : /sign in/i.test(provider.Status) ? 'Sign in from the widget to see your usage.'
          : unavailable(provider) ? 'No usage could be read. Press refresh to try again.'
            : provider.Status === 'Current' ? 'No quota windows available.' : provider.Status));
  }
  const result = signIns.get(provider.Name);
  // Signing in starts on the widget's card; what to do next is shown here only while it is going on.
  const hint = byId('sign-in-hint');
  hint.hidden = !result || !action?.hint;
  hint.textContent = action?.hint ?? '';
  const message = byId('sign-in-result');
  message.textContent = result?.message ?? '';
  message.hidden = !result;
  message.classList.toggle('error',Boolean(result?.error));
  detailTimeUpdates.forEach(update=>update(Date.now()));
  showTokens(provider.Name);
}

type TokenModel = {
  Model: string; Input: number; Output: number; CacheRead: number; CacheWrite: number;
  Reasoning: number; Messages: number; Cost: number;
};
type UsageRow = {
  Name: string; Tokens: number; Cost: number; Messages: number;
  ActiveMs?: number; Split?: { Model: string; Cost: number }[];
};
type Activity = {
  ActiveMs: number; LongestMs: number; Concurrent: number; Sessions: number;
  ActiveDays: number; AveragePerDay: number; BusiestDayCost: number;
};
type TokenData = {
  Models: TokenModel[]; Daily: UsageRow[]; Hours: UsageRow[]; Projects: UsageRow[]; Months: UsageRow[];
  Activity: Activity | null;
  // Tokens for each weekday (Monday first) and hour of day: 168 numbers.
  Heat?: number[];
  // What the cache reads would have cost as fresh input, less what they cost.
  CacheSaved?: number;
};
type TokenReport = { at: number; data?: TokenData; failed?: boolean };
const tokenClients = ['codex','claude','agy','copilot','kimi'];
// A tab appears only when the last 30 days (or, for Months, any month) hold something to show in it.
const tabs = [
  ['quota','Quota',()=>true],
  ['overview','Overview',(d: TokenData)=>d.Models.length > 0],
  ['models','Models',(d: TokenData)=>d.Models.length > 0],
  ['daily','Daily',(d: TokenData)=>d.Daily.length > 0],
  ['hours','Hours',(d: TokenData)=>d.Hours.length > 0],
  ['projects','Projects',(d: TokenData)=>d.Projects.some(row=>row.Name !== 'Unknown folder')],
  ['activity','Activity',(d: TokenData)=>Boolean(d.Activity)],
  ['months','Months',(d: TokenData)=>d.Months.length > 0],
] as const;
const tokenReports = new Map<string,TokenReport>();
let tokenPeriod = 'month';
let activeTab: string = 'quota';
let tokenShown = '';
const compactNumber = new Intl.NumberFormat('en-GB',{notation:'compact',maximumFractionDigits:1});
const money = new Intl.NumberFormat('en-US',{style:'currency',currency:'USD'});
const modelTokens = (model: TokenModel) => model.Input+model.Output+model.CacheRead+model.CacheWrite+model.Reasoning;

// The cached report, with a new reading started when it is missing or old.
function tokenReport(id: string, period: string) {
  const key = id+':'+period;
  let report = tokenReports.get(key);
  if (!report || (report.at && Date.now()-report.at > 5*minute)) {
    report = {at:0,data:report?.data};
    tokenReports.set(key,report);
    void readTokens(id,period,key);
  }
  return report;
}

function totalsText(data: TokenData) {
  return compactNumber.format(data.Models.reduce((sum,m)=>sum+modelTokens(m),0))+' tokens · about '+
    money.format(data.Models.reduce((sum,m)=>sum+m.Cost,0));
}

// Without a quota reading (signed out, expired), the local logs still show what was used.
function localUsage(name: string) {
  const id = providerIds[name];
  if (!tokenClients.includes(id) || detailsWindow && !native) return;
  const data = tokenReport(id,'week').data;
  return data?.Models.length ? 'This computer, last 7 days: '+totalsText(data) : undefined;
}

function showTokens(name: string) {
  const id = providerIds[name];
  const section = byId('details-tokens');
  const strip = byId('details-tabs');
  const quotaPanel = byId('details-quota-panel');
  const local = byId('details-local');
  const available = tokenClients.includes(id) && Boolean(native) === detailsWindow;
  const provider = providers.find(item=>item.Name === name);
  const fallback = available && provider && !provider.Windows.length ? localUsage(name) : undefined;
  local.hidden = !fallback;
  local.textContent = fallback ?? '';
  if (!available) {
    strip.hidden = section.hidden = true;
    quotaPanel.hidden = false;
    linkPanels(false);
    return;
  }
  const overview = tokenReport(id,'month');
  let shown = tabs.filter(([,,has])=>has === tabs[0][2] || (overview.data && (has as (d: TokenData)=>boolean)(overview.data)));
  // With no quota to show, the Quota tab goes as soon as the logs offer something else.
  const hasQuota = Boolean(provider?.Windows.length);
  if (!hasQuota && shown.length > 1) shown = shown.slice(1);
  if (!shown.some(([tab])=>tab === activeTab)) activeTab = shown[0][0];
  const report = activeTab === 'quota' || activeTab === 'months' ? overview : tokenReport(id,tokenPeriod);
  const state = [id,hasQuota,activeTab,tokenPeriod,report.at,report.failed,Boolean(report.data),overview.at,Boolean(overview.data)].join(':');
  if (state === tokenShown) return;
  tokenShown = state;
  const focused = strip.contains(document.activeElement);
  strip.hidden = shown.length === 1 && Boolean(overview.at);
  strip.replaceChildren(...shown.map(([tab,label])=>{
    const button = element('button','',label);
    button.type = 'button';
    button.dataset.tab = tab;
    button.id = 'tab-'+tab;
    button.setAttribute('role','tab');
    button.setAttribute('aria-selected',String(tab === activeTab));
    button.setAttribute('aria-controls',tab === 'quota' ? 'details-quota-panel' : 'details-tokens');
    button.tabIndex = tab === activeTab ? 0 : -1;
    return button;
  }));
  if (!overview.data && !overview.at) strip.append(element('span','tabs-loading','Reading logs…'));
  if (focused) strip.querySelector<HTMLElement>('[aria-selected=true]')?.focus({preventScroll:true});
  linkPanels(!strip.hidden);
  quotaPanel.hidden = activeTab !== 'quota';
  section.hidden = activeTab === 'quota';
  if (section.hidden) return;
  byId('token-periods').hidden = activeTab === 'months';
  for (const button of byId('token-periods').querySelectorAll('button')) {
    button.setAttribute('aria-pressed',String(button.dataset.period === tokenPeriod));
  }
  const data = report.data;
  const empty = !data || (activeTab !== 'months' && !data.Models.length);
  byId('token-status').textContent = report.failed ? 'Could not read token usage.'
    : !data ? 'Reading session logs…'
    : empty ? 'No usage recorded in this period.'
    // The overview opens with the totals itself.
    : activeTab === 'overview' ? (report.at ? '' : 'Updating…')
    : activeTab === 'months' ? 'All recorded months'
    : totalsText(data)+(report.at ? '' : ' · updating…');
  const view = byId('token-view');
  view.className = ['models','overview'].includes(activeTab) ? activeTab : 'rows';
  view.replaceChildren(...(empty ? [] : activeTab === 'overview' ? overviewView(data,overview.data ?? data) : tokenView(activeTab,data)));
}

// Panels are tab panels only while there are tabs to name them.
function linkPanels(tabbed: boolean) {
  for (const panel of [byId('details-quota-panel'),byId('details-tokens')]) {
    if (tabbed) {
      panel.setAttribute('role','tabpanel');
      panel.setAttribute('aria-labelledby','tab-'+(panel.id === 'details-tokens' ? activeTab === 'quota' ? 'overview' : activeTab : 'quota'));
      panel.tabIndex = 0;
    } else {
      for (const name of ['role','aria-labelledby','tabindex']) panel.removeAttribute(name);
    }
  }
}

function tokenView(tab: string, data: TokenData): HTMLElement[] {
  const totalCost = data.Models.reduce((sum,m)=>sum+m.Cost,0);
  if (tab === 'models') return data.Models.map(model=>{
    const row = element('section','token-model');
    const heading = element('header');
    heading.append(element('h4','',model.Model),
      element('strong','',model.Cost > 0 ? money.format(model.Cost)+' · '+percent(model.Cost,totalCost) : 'no price'));
    row.append(heading,figures([['Total',modelTokens(model)],['Input',model.Input],['Output',model.Output],
      ['Cache read',model.CacheRead],['Cache write',model.CacheWrite],['Reasoning',model.Reasoning],
      ['Messages',model.Messages]].map(([label,value])=>[String(label),compactNumber.format(Number(value))])
      .concat([['Cache reuse',percent(model.CacheRead,model.Input+model.CacheRead+model.CacheWrite)]])));
    return row;
  });
  if (tab === 'activity') {
    const a = data.Activity;
    if (!a) return [];
    const box = element('section','token-model token-activity');
    box.append(figures([['Active time',duration(a.ActiveMs)],['Longest stretch',duration(a.LongestMs)],
      ['Sessions',String(a.Sessions)],['At once, most',String(a.Concurrent)],['Active days',String(a.ActiveDays)],
      ['Average per day',money.format(a.AveragePerDay)],['Busiest day',money.format(a.BusiestDayCost)]]));
    return [box];
  }
  const rows = tab === 'daily' ? data.Daily : tab === 'hours' ? data.Hours : tab === 'projects' ? data.Projects : data.Months;
  const most = Math.max(1,...rows.map(row=>row.Tokens));
  const heat = tab === 'hours' && data.Heat?.length === 168 && data.Heat.some(value=>value > 0) ? [heatmap(data.Heat)] : [];
  return heat.concat(rows.map(row=>{
    const line = element('div','token-row');
    const bar = element('div','token-bar');
    const fill = element('i');
    fill.style.width = (100*row.Tokens/most)+'%';
    bar.append(fill);
    line.title = compactNumber.format(row.Messages)+' messages'+(row.ActiveMs ? ' · '+duration(row.ActiveMs)+' active' : '');
    line.append(element('span','',rowName(tab,row.Name)),
      element('strong','',compactNumber.format(row.Tokens)+' · '+money.format(row.Cost)),bar);
    return line;
  }));
}

const percent = (part: number, whole: number) => whole > 0 ? (part > 0 && 200*part < whole ? '<1' : Math.round(100*part/whole))+'%' : '–';
const dayKey = (date: Date) => date.getFullYear()+'-'+String(date.getMonth()+1).padStart(2,'0')+'-'+String(date.getDate()).padStart(2,'0');
const daysAgo = (count: number) => { const date = new Date(); date.setDate(date.getDate()-count); return dayKey(date); };

const weekdayNames = ['Mondays','Tuesdays','Wednesdays','Thursdays','Fridays','Saturdays','Sundays'];
const periodCaption: Record<string,string> = {today:'today',week:'the last 7 days',month:'the last 30 days',all:'all time'};

// A bar cut into labelled parts. Every part keeps a sliver of width so a small one stays visible.
function segments(parts: {label: string; value: number; tone: number}[], format: (value: number)=>string) {
  const total = parts.reduce((sum,part)=>sum+part.value,0);
  const box = element('div','segments');
  const bar = element('div','segment-bar');
  bar.setAttribute('role','img');
  bar.setAttribute('aria-label',parts.map(part=>part.label+' '+percent(part.value,total)).join(', '));
  const legend = element('ul','segment-legend');
  for (const part of parts.filter(item=>item.value > 0)) {
    const piece = element('i','tone-'+part.tone);
    piece.style.flexGrow = String(part.value);
    piece.title = part.label+': '+format(part.value)+' · '+percent(part.value,total);
    bar.append(piece);
    const item = element('li');
    item.append(element('i','tone-'+part.tone),element('span','',part.label),element('strong','',percent(part.value,total)));
    legend.append(item);
  }
  box.append(bar,legend);
  return box;
}

// Cost per day, each bar split by model, over the last 30 days.
function stackedDays(month: TokenData, models: string[]) {
  const byDay = new Map(month.Daily.map(row=>[row.Name,row]));
  const last = Array.from({length:30},(_,index)=>{
    const name = daysAgo(29-index);
    return byDay.get(name) ?? {Name:name,Tokens:0,Cost:0,Messages:0};
  });
  const most = Math.max(0,...last.map(row=>row.Cost));
  const bars = element('div','token-columns stacked');
  bars.setAttribute('role','img');
  bars.setAttribute('aria-label','Estimated cost per day over the last 30 days, highest '+money.format(most));
  const toneOf = (model: string) => Math.min(models.indexOf(model) < 0 ? models.length : models.indexOf(model),models.length);
  bars.append(...last.map(row=>{
    const column = element('div','column');
    column.style.height = (most > 0 ? 100*row.Cost/most : 0)+'%';
    const split = row.Split?.length ? row.Split : [{Model:models[0] ?? '',Cost:row.Cost}];
    const rest = split.filter(part=>!models.includes(part.Model)).reduce((sum,part)=>sum+part.Cost,0);
    const parts = split.filter(part=>models.includes(part.Model));
    if (rest > 0) parts.push({Model:'Other',Cost:rest});
    for (const part of parts) {
      const piece = element('i','tone-'+toneOf(part.Model));
      piece.style.flexGrow = String(part.Cost);
      column.append(piece);
    }
    column.title = rowName('daily',row.Name)+': '+money.format(row.Cost)+' · '+compactNumber.format(row.Tokens)+' tokens'+
      (row.ActiveMs ? ' · '+duration(row.ActiveMs)+' active' : '');
    return column;
  }));
  const axis = element('p','token-axis');
  axis.append(element('span','',rowName('daily',last[0].Name)),element('span','','Today'));
  const legend = element('ul','segment-legend');
  const named = models.length < new Set(month.Daily.flatMap(row=>row.Split?.map(part=>part.Model) ?? [])).size ? [...models,'Other'] : models;
  for (const [index,model] of named.entries()) {
    const item = element('li');
    item.append(element('i','tone-'+index),element('span','',model));
    legend.append(item);
  }
  return {bars,axis,legend: models.length > 1 || named.length > 1 ? legend : undefined};
}

// Plain sentences first, numbers after: what the usage means, not only what it is.
function overviewView(data: TokenData, month: TokenData): HTMLElement[] {
  const total = (pick: (m: TokenModel)=>number) => data.Models.reduce((sum,m)=>sum+pick(m),0);
  const cost = total(m=>m.Cost), tokens = total(modelTokens), messages = total(m=>m.Messages);
  const read = total(m=>m.CacheRead);
  const days = data.Daily.filter(row=>row.Tokens > 0);
  const now = new Date();

  // The headline: what the period cost, and whether that is more or less than usual.
  const hero = element('section','token-model token-hero');
  hero.append(element('p','hero-label','Estimated cost, '+periodCaption[tokenPeriod]),
    element('strong','hero-number',money.format(cost)),
    element('p','hero-detail',compactNumber.format(tokens)+' tokens · '+compactNumber.format(messages)+' messages'));
  const chips = element('ul','chips');
  const byDay = new Map(month.Daily.map(row=>[row.Name,row]));
  const costOn = (name: string) => byDay.get(name)?.Cost ?? 0;
  const week = Array.from({length:7},(_,index)=>costOn(daysAgo(index))).reduce((sum,value)=>sum+value,0);
  const before = Array.from({length:7},(_,index)=>costOn(daysAgo(index+7))).reduce((sum,value)=>sum+value,0);
  if (before > 0) {
    const change = Math.round(100*(week-before)/before);
    chips.append(week === 0 ? element('li','down','Nothing in the last 7 days')
      : element('li',change > 0 ? 'up' : change < 0 ? 'down' : '',
        (change > 0 ? '▲ ' : change < 0 ? '▼ ' : '')+(change === 0 ? 'Same as' : Math.abs(change)+'% '+(change > 0 ? 'more than' : 'less than'))+' the 7 days before'));
  }
  const current = month.Months.find(row=>row.Name === dayKey(now).slice(0,7));
  if (current && current.Cost > 0) {
    const length = new Date(now.getFullYear(),now.getMonth()+1,0).getDate();
    chips.append(element('li','','About '+money.format(current.Cost*length/now.getDate())+' by the end of the month'));
  }
  if (chips.children.length) hero.append(chips);

  const sections: HTMLElement[] = [hero];
  const saved = data.CacheSaved ?? 0;
  if (saved > 0 && cost > 0) {
    const cache = element('section','token-model token-saving');
    cache.append(element('h4','','What the cache saved'),
      element('p','saving-line',`Reusing earlier context saved about ${money.format(saved)}. Without it this would have cost about ${money.format(cost+saved)}.`),
      segments([{label:'You pay',value:cost,tone:0},{label:'Saved by cache',value:saved,tone:3}],money.format.bind(money)));
    sections.push(cache);
  }

  const sent = total(m=>m.Input), written = total(m=>m.CacheWrite), output = total(m=>m.Output), reasoning = total(m=>m.Reasoning);
  const mix = element('section','token-model');
  mix.append(element('h4','','Where the tokens went'),
    segments([{label:'Cache read',value:read,tone:3},{label:'Cache write',value:written,tone:1},{label:'Input',value:sent,tone:2},
      {label:'Output',value:output,tone:0},{label:'Reasoning',value:reasoning,tone:4}],compactNumber.format.bind(compactNumber)));
  sections.push(mix);

  const modelCost = new Map<string,number>();
  for (const row of month.Daily) for (const part of row.Split ?? []) modelCost.set(part.Model,(modelCost.get(part.Model) ?? 0)+part.Cost);
  const top = [...modelCost.entries()].sort((a,b)=>b[1]-a[1]).slice(0,4).map(([model])=>model);
  const stack = stackedDays(month,top);
  const chart = element('section','token-model token-chart');
  chart.append(element('h4','','Cost per day, last 30 days'),stack.bars,stack.axis);
  if (stack.legend) chart.append(stack.legend);
  sections.push(chart);

  const insights: string[] = [];
  const best = [...data.Models].sort((a,b)=>b.Cost-a.Cost)[0];
  if (best?.Cost > 0) insights.push(best.Model+' is '+percent(best.Cost,cost)+' of the cost.');
  const project = data.Projects.filter(row=>row.Name !== 'Unknown folder').sort((a,b)=>b.Cost-a.Cost || b.Tokens-a.Tokens)[0];
  if (project) insights.push('The largest share was in '+project.Name+(cost > 0 ? ' ('+percent(project.Cost,cost)+' of the cost)' : '')+'.');
  const busiest = [...days].sort((a,b)=>b.Cost-a.Cost)[0];
  if (busiest && days.length > 1) insights.push('Your biggest day was '+rowName('daily',busiest.Name)+', at '+money.format(busiest.Cost)+'.');
  const heat = data.Heat;
  if (heat?.length === 168 && heat.some(value=>value > 0)) {
    const perDay = weekdayNames.map((_,index)=>heat.slice(index*24,index*24+24).reduce((sum,value)=>sum+value,0));
    const sum = perDay.reduce((a,b)=>a+b,0);
    const top = perDay.indexOf(Math.max(...perDay));
    const perHour = Array.from({length:24},(_,hourIndex)=>weekdayNames.reduce((sum2,_n,dayIndex)=>sum2+heat[dayIndex*24+hourIndex],0));
    const hourIndex = perHour.indexOf(Math.max(...perHour));
    if (days.length > 2) insights.push(weekdayNames[top]+' are your busiest day ('+percent(perDay[top],sum)+' of tokens).');
    insights.push('You are most active around '+String(hourIndex).padStart(2,'0')+':00 ('+percent(perHour[hourIndex],sum)+' of tokens).');
  }
  const active = data.Daily.reduce((sum,row)=>sum+(row.ActiveMs ?? 0),0);
  if (active >= 10*minute && cost > 0) insights.push('That is about '+money.format(cost/(active/hour))+' for each hour you were working with it ('+duration(active)+' in all).');
  let streak = 0;
  for (let index = month.Daily.some(row=>row.Name === daysAgo(0) && row.Tokens > 0) ? 0 : 1; index < 30 && (byDay.get(daysAgo(index))?.Tokens ?? 0) > 0; index++) streak++;
  if (streak > 1) insights.push('You have used it '+(streak >= 30 ? '30 or more' : streak)+' days in a row.');
  if (insights.length) {
    const list = element('ul','token-insights');
    for (const text of insights) list.append(element('li','',text));
    const box = element('section','token-model');
    box.append(element('h4','','What stands out'),list);
    sections.push(box);
  }

  const stats = element('section','token-model token-stats');
  stats.append(element('h4','','The numbers'),figures([['Cache reuse',percent(read,read+sent+written)],
    ['Cost per active day',days.length ? money.format(cost/days.length) : '–'],
    ['Cost per message',messages ? money.format(cost/messages) : '–'],
    ['Cost per 1M tokens',tokens ? money.format(cost*1e6/tokens) : '–'],
    ['Output share',percent(output+reasoning,tokens)],['Active days',String(days.length)]]));
  sections.push(stats);
  return sections;
}

// Tokens for each weekday and hour: where in the week the usage sits.
function heatmap(values: number[]) {
  const most = Math.max(...values);
  const box = element('section','token-model token-heat');
  const grid = element('div','heat-grid');
  grid.setAttribute('role','img');
  grid.setAttribute('aria-label','Tokens by weekday and hour of day');
  for (let dayIndex = 0; dayIndex < 7; dayIndex++) {
    grid.append(element('span','heat-day',weekdayNames[dayIndex].slice(0,3)));
    for (let hourIndex = 0; hourIndex < 24; hourIndex++) {
      const value = values[dayIndex*24+hourIndex];
      const cell = element('i');
      cell.style.setProperty('--v',String(most > 0 ? Math.sqrt(value/most) : 0));
      cell.title = weekdayNames[dayIndex].slice(0,-1)+' '+String(hourIndex).padStart(2,'0')+':00 · '+compactNumber.format(value)+' tokens';
      grid.append(cell);
    }
  }
  grid.append(element('span',''));
  for (const hourIndex of [0,6,12,18]) {
    const label = element('span','heat-hour',String(hourIndex).padStart(2,'0'));
    label.style.gridColumn = String(hourIndex+2)+' / span 6';
    grid.append(label);
  }
  box.append(element('h4','','Week by hour'),grid);
  return box;
}

function figures(items: string[][]) {
  const list = element('dl');
  for (const [label,value] of items) {
    const item = element('div');
    item.append(element('dt','',label),element('dd','',value));
    list.append(item);
  }
  return list;
}

function duration(ms: number) {
  const minutes = Math.round(ms/minute);
  return minutes < 60 ? minutes+'m' : Math.floor(minutes/60)+'h '+(minutes%60)+'m';
}

function rowName(tab: string, name: string) {
  const date = new Date(tab === 'months' ? name+'-01T00:00' : name+'T00:00');
  if (tab === 'daily' && !Number.isNaN(date.getTime())) return date.toLocaleDateString('en-GB',{weekday:'short',day:'numeric',month:'short'});
  if (tab === 'months' && !Number.isNaN(date.getTime())) return date.toLocaleDateString('en-GB',{month:'long',year:'numeric'});
  return name;
}

const previewTokens: TokenData = {
  Models:[{Model:'preview-model',Input:1200000,Output:84000,CacheRead:5600000,CacheWrite:0,Reasoning:12000,Messages:96,Cost:12.5}],
  Daily:[{Name:'2026-12-02',Tokens:4800000,Cost:8.1,Messages:60,ActiveMs:5400000,Split:[{Model:'preview-model',Cost:6.3},{Model:'preview-small',Cost:1.8}]},
    {Name:'2026-12-01',Tokens:2096000,Cost:4.4,Messages:36,ActiveMs:3000000,Split:[{Model:'preview-model',Cost:4.4}]}],
  Heat:Array.from({length:168},(_,index)=>index%24 >= 9 && index%24 <= 17 && index < 120 ? 50000*((index*7)%11+1) : 0),
  CacheSaved:31.4,
  Hours:[{Name:'09:00',Tokens:2896000,Cost:5,Messages:40},{Name:'14:00',Tokens:4000000,Cost:7.5,Messages:56}],
  Projects:[{Name:'preview-project',Tokens:6896000,Cost:12.5,Messages:96}],
  Months:[{Name:'2026-12',Tokens:6896000,Cost:12.5,Messages:96}],
  Activity:{ActiveMs:9000000,LongestMs:3600000,Concurrent:2,Sessions:5,ActiveDays:2,AveragePerDay:6.25,BusiestDayCost:8.1},
};

async function readTokens(provider: string, period: string, key: string) {
  await null; // Never finish inside the render that asked for the reading.
  let report: TokenReport;
  try {
    const data = native ? await invoke<TokenData>('read_tokens',{provider,period}) : previewTokens;
    if (![data.Models,data.Daily,data.Hours,data.Projects,data.Months].every(Array.isArray)) throw new Error('Invalid token data');
    report = {at:Date.now(),data};
  } catch {
    report = {at:Date.now(),failed:true};
  }
  tokenReports.set(key,report);
  const open = providers.find(item=>item.Name === detailName);
  if (details.open && open) showTokens(open.Name);
  else if (!detailsWindow && providers.some(item=>!item.Windows.length && providerIds[item.Name] === provider)) renderProviders();
}

byId('token-periods').addEventListener('click',event=>{
  const period = event.target instanceof HTMLElement ? event.target.dataset.period : undefined;
  if (!period || !detailName) return;
  tokenPeriod = period;
  showTokens(detailName);
});
byId('details-tabs').addEventListener('click',event=>{
  const tab = event.target instanceof HTMLElement ? event.target.dataset.tab : undefined;
  if (!tab || !detailName) return;
  activeTab = tab;
  showTokens(detailName);
  byId('details-scroll').scrollTop = 0;
});
byId('details-tabs').addEventListener('keydown',event=>{
  const strip = byId('details-tabs');
  const all = [...strip.querySelectorAll<HTMLButtonElement>('[role=tab]')];
  const at = all.indexOf(event.target as HTMLButtonElement);
  const to = event.key === 'ArrowRight' ? (at+1)%all.length : event.key === 'ArrowLeft' ? (at+all.length-1)%all.length
    : event.key === 'Home' ? 0 : event.key === 'End' ? all.length-1 : -1;
  if (at < 0 || to < 0 || !detailName) return;
  event.preventDefault();
  activeTab = all[to].dataset.tab!;
  showTokens(detailName);
  strip.querySelector<HTMLElement>('[aria-selected=true]')?.focus();
  byId('details-scroll').scrollTop = 0;
});
function openDetails(name: string) {
  if (native && !detailsWindow) {
    void invoke('open_details',{provider:providerIds[name]}).then(share)
      .catch(()=>tell('Could not open the details.',true));
    return;
  }
  if (details.open) return;
  detailName = name;
  activeTab = 'quota';
  tokenShown = '';
  renderDetails();
  void loadStatus();
  void loadHistory();
  byId('details-refresh-status').hidden = !busy;
  details.showModal();
  byId('details-scroll').scrollTop = 0;
  if (native && !detailsWindow) void fit().catch(settingsError);
}

async function showDetailsWindow() {
  note.hidden = true;
  const nameOf = (id: string | null) => Object.keys(providerIds).find(name=>providerIds[name] === id);
  detailName = nameOf(params.get('provider'));
  if (!native || !detailName) return;
  const exit = () => void native.close();
  byId('minimize-details').hidden = false;
  // The details window has no taskbar button, so minimizing hides it until its card is clicked again.
  byId('minimize-details').addEventListener('click',()=>void native.hide());
  const pinDetails = byId<HTMLButtonElement>('pin-details');
  pinDetails.hidden = false;
  const keepOnTop = async (on: boolean) => {
    await native.setAlwaysOnTop(on);
    pinDetails.setAttribute('aria-pressed',String(on));
  };
  pinDetails.addEventListener('click',()=>{
    const on = pinDetails.getAttribute('aria-pressed') !== 'true';
    localStorage.setItem('quota-details-pin',String(on));
    void keepOnTop(on);
  });
  details.addEventListener('close',exit);
  const grip = byId('resize-details');
  grip.hidden = false;
  grip.addEventListener('pointerdown',event=>{ if (event.button === 0) void native.startResizeDragging('SouthEast'); });
  // The size chosen by the user comes back the next time the window is made.
  const [width,height] = (localStorage.getItem('quota-details-size') ?? '').split('x').map(Number);
  if (width >= 360 && height >= 340) {
    await native.setSize(new LogicalSize(Math.min(width,screen.availWidth),Math.min(height,screen.availHeight)));
    await native.center();
  }
  window.addEventListener('resize',()=>{
    if (innerWidth >= 360 && innerHeight >= 340) localStorage.setItem('quota-details-size',innerWidth+'x'+innerHeight);
  });
  preferences = await invoke<Preferences>('load_preferences');
  applyStyle(themes.find(item=>item.name === preferences.style) ?? theme);
  const stored = localStorage.getItem('quota-details-pin');
  await keepOnTop(stored === null ? Boolean(preferences.topmost) : stored === 'true');
  await listen<{providers: Provider[]; signIns: [string,{busy: boolean; message: string; error?: boolean}][];
    style: string; shown?: string[]; busy: boolean; readFailed: boolean}>('quota-state',({payload})=>{
    providers = payload.providers;
    readFailed = payload.readFailed;
    preferences.providers = payload.shown;
    signIns.clear();
    for (const [name,state] of payload.signIns) signIns.set(name,state);
    const status = byId('details-refresh-status');
    status.textContent = payload.busy ? 'Refreshing usage…' :
      status.textContent && (readFailed ? 'Refresh failed. Showing the last reading.' : 'Usage refreshed.');
    status.hidden = !payload.busy && !status.textContent;
    detailsRefresh.disabled = payload.busy;
    detailsRefresh.classList.toggle('busy',payload.busy);
    busy = payload.busy;
    applyStyle(themes.find(item=>item.name === payload.style) ?? theme);
    void loadHistory();
  });
  await listen<string>('quota-show',({payload})=>{
    detailName = nameOf(payload) ?? detailName;
    activeTab = 'quota';
    tokenShown = '';
    renderDetails();
    byId('details-scroll').scrollTop = 0;
  });
  details.showModal();
  renderDetails();
  void loadStatus();
  void loadHistory();
  window.setInterval(renderTimes,30_000);
  await native.show();
  await emitTo('main','quota-details-ready',null);
}

byId('dismiss-details').addEventListener('click',()=>details.close());
detailsRefresh.addEventListener('click',()=>{ if (!busy) void refreshUsage(true); });
details.addEventListener('close',()=>{
  if (details.open || detailsWindow) return;
  if (detailName) findTrigger(detailName)?.focus({preventScroll:true});
  detailName = undefined;
  detailTimeUpdates.length = 0;
  if (native) void fit().catch(settingsError);
});

async function signInToProvider(name: string) {
  const provider = providerIds[name];
  const action = signInActions[provider];
  if (!action || signIns.get(name)?.busy) return;
  if (detailsWindow) {
    await emitTo('main','quota-action',{name});
    return;
  }
  if (!native) {
    window.open(action.url,'_blank','noopener,noreferrer');
    return;
  }
  function report(message: string, busy = false, error = false) {
    signIns.set(name,{message,busy,error});
    renderProviders();
    if (!details.open) tell(message,error);
  }
  // Without a sign-in command the page alone is not enough, so show what to do next to it.
  if (!action.command) openDetails(name);
  report(action.command ? 'Follow the sign-in prompt in the browser or terminal.' : 'Opening provider sign-in…',true);
  try {
    const result = await invoke<string>('sign_in_provider',{provider});
    if (result === 'signed-in') {
      report('Sign-in complete. Refreshing usage.');
      const queued = busy;
      await refreshUsage(true);
      const now = providers.find(item=>item.Name === name);
      if (queued || !now) return;
      if (unavailable(now) || appMissing(now) || /sign in/i.test(now.Status)) {
        report(('Signed in, but no usage came back yet. '+(action.hint ?? '')).trim(),false,true);
      } else {
        report('Signed in. Usage is up to date.');
      }
    } else if (result === 'client') {
      report('Antigravity opened. Choose your sign-in method there.');
    } else {
      report(action.command ? 'The browser opened with setup instructions for the local client.' : 'The provider page opened in your browser.');
    }
  } catch {
    report('Sign-in did not finish. You can try again.',false,true);
  }
}

function tell(text: string, error = false) {
  showUpdateAge = false;
  status.textContent = text;
  status.classList.toggle('error',error);
}
function clock(time: Date) {
  return localClock.format(time);
}
function isReading(value: unknown): value is Provider[] {
  const optionalString = (value: unknown) => value === undefined || typeof value === 'string';
  const nonnegative = (value: unknown) => typeof value === 'number' && Number.isFinite(value) && value >= 0;
  return Array.isArray(value) && value.length <= 15 && value.every(p =>
    p && typeof p.Name === 'string' && typeof p.Status === 'string' && Array.isArray(p.Windows) &&
    [p.Plan,p.Source,p.RefreshedAt,p.Credits].every(optionalString) &&
    p.Windows.every((q: Quota) => q && typeof q.Label === 'string' && typeof q.Reset === 'string' &&
      [q.ResetsAt,q.RunsOutAt,q.Confidence].every(optionalString) &&
      (q.WindowSeconds === undefined || nonnegative(q.WindowSeconds)) &&
      (q.BurnMultiple == null || nonnegative(q.BurnMultiple)) &&
      (q.ElapsedPercent == null || (nonnegative(q.ElapsedPercent) && q.ElapsedPercent <= 100)) &&
      (q.PaceStatus === undefined || ['','ahead','behind','on_pace'].includes(q.PaceStatus)) &&
      nonnegative(q.Used) && q.Used <= 100));
}
async function refreshUsage(fresh = false) {
  if (detailsWindow) {
    await emitTo('main','quota-action',{});
    return;
  }
  if (busy) {
    if (fresh) freshPending = true;
    return;
  }
  busy = true;
  const detailStatus = byId('details-refresh-status');
  detailsRefresh.disabled = true;
  detailsRefresh.classList.add('busy');
  detailStatus.textContent = 'Refreshing usage…';
  detailStatus.hidden = !details.open;
  detailStatus.classList.remove('error');
  refresh.disabled = true;
  refresh.classList.add('busy');
  refresh.setAttribute('aria-busy','true');
  tell('Refreshing usage...');
  share();
  try {
    const failing = fixtureMode === 'failing' || fixtureMode === 'waiting' || fixtureMode === 'noncore';
    const reading: unknown = native ? await invoke('read_usage',{fresh}) : failing ? undefined : fixture;
    if (!isReading(reading)) throw new Error('Invalid quota data');
    providers = reading;
    lastRead = new Date();
    readFailed = false;
    showUpdateAge = true;
    status.classList.remove('error');
    renderProviders();
    void loadStatus();
    detailStatus.textContent = 'Usage refreshed.';
    if (!native && fresh) tell('Last checked '+clock(lastRead));
  } catch {
    const message = lastRead ? 'Refresh failed. Showing reading from '+clock(lastRead) : 'Refresh failed. Check quota setup.';
    tell(message,true);
    readFailed = true;
    renderProviders();
    detailStatus.textContent = message;
    detailStatus.classList.add('error');
  } finally {
    refresh.disabled = false;
    refresh.classList.remove('busy');
    refresh.removeAttribute('aria-busy');
    detailsRefresh.disabled = false;
    detailsRefresh.classList.remove('busy');
    busy = false;
    share();
    if (freshPending) {
      freshPending = false;
      void refreshUsage(true);
    }
  }
}

function fillStyles(current: Theme, preview: (choice?: Theme) => void, select: (choice: Theme) => void) {
  const choices = byId('choices');
  choices.replaceChildren(...themes.map(choice => {
    const tile = element('button','theme-choice');
    tile.type = 'button';
    tile.setAttribute('aria-pressed',String(current===choice));
    tile.setAttribute('aria-label',choice.name);
    const caption = element('span','theme-caption');
    const check = element('span','theme-check','✓');
    check.setAttribute('aria-hidden','true');
    caption.append(element('span','theme-name',choice.name),check);
    tile.append(miniature(choice),caption);
    tile.addEventListener('pointerenter',()=>preview(choice));
    tile.addEventListener('focus',()=>preview(choice));
    tile.addEventListener('click',()=>select(choice));
    return tile;
  }));
  choices.onpointerleave = ()=>preview();
}

let styleOpener = styles;
function showStyles(opener: HTMLButtonElement) {
  if (native) {
    void invoke('open_styles').catch(()=>tell('Could not open Styles.',true));
    return;
  }
  styleOpener = opener;
  fillStyles(committedTheme,choice=>{
    const next = choice ?? committedTheme;
    if (gallery.open && theme !== next) applyStyle(next,false);
  },choice=>{
    applyStyle(choice);
    gallery.close();
  });
  gallery.showModal();
  gallery.querySelector<HTMLButtonElement>('[aria-pressed=true]')?.focus();
}

async function showStandaloneStyles() {
  note.hidden = true;
  const prefs = native ? await invoke<Preferences>('load_preferences') : {style:params.get('style')};
  const current = themes.find(item=>item.name === prefs.style) ?? theme;
  const target = document.documentElement;
  setTokens(target,resolveTheme(current));
  // The same header as the widget: mark, title and close, and it drags the window.
  const heading = element('h1','','Styles');
  heading.id = 'style-heading';
  const bar = element('header','masthead');
  const drag = element('div','window-title');
  drag.dataset.tauriDragRegion = 'deep';
  drag.append(document.querySelector('.mark')!.cloneNode(true),heading);
  const tools = element('div','tools');
  tools.append(byId('dismiss'));
  bar.append(drag,tools);
  const hint = stylePanel.querySelector('.gallery-hint')!;
  stylePanel.querySelector('.gallery-header')!.replaceWith(bar,hint);
  let selected = current;
  const exit = () => { if (native) void native.close(); };
  const send = async (choice: Theme | undefined, commit: boolean) => {
    if (native) await invoke('change_style',{name:choice?.name ?? null,commit});
    else {
      if (choice && commit) {
        selected = choice;
        for (const tile of stylePanel.querySelectorAll('.theme-choice')) {
          tile.setAttribute('aria-pressed',String(tile.getAttribute('aria-label') === selected.name));
        }
      }
      setTokens(target,resolveTheme(choice ?? selected));
    }
  };
  fillStyles(current,choice=>void send(choice,false).catch(settingsError),choice=>{
    void send(choice,true).then(exit).catch(settingsError);
  });
  byId('dismiss').addEventListener('click',exit);
  byId('cancel-style').addEventListener('click',exit);
  window.addEventListener('keydown',event=>{
    if (event.key === 'Escape') {
      if (native) exit();
      else void send(undefined,false);
    }
  });
  stylePanel.hidden = false;
  stylePanel.querySelector<HTMLButtonElement>('[aria-pressed=true]')?.focus();
}

styles.addEventListener('click',()=>showStyles(styles));
if (!standaloneStyles) {
  byId('dismiss').addEventListener('click',()=>gallery.close());
  byId('cancel-style').addEventListener('click',()=>gallery.close());
}
gallery.addEventListener('close',()=>{
  if (theme !== committedTheme) applyStyle(committedTheme, false);
  styleOpener.focus();
});
refresh.addEventListener('click',()=>void refreshUsage(true));
close.addEventListener('click',()=>{ if (native) void save().catch(settingsError).finally(()=>native.close()); });
minimize.addEventListener('click',()=>{ if (native) void native.minimize().catch(()=>tell('Could not minimize the widget.',true)); });
pin.addEventListener('click',async ()=>{
  try {
    const topmost = !preferences.topmost;
    if (native) await native.setAlwaysOnTop(topmost);
    preferences.topmost = topmost;
    pin.setAttribute('aria-pressed',String(topmost));
    await save();
  } catch { settingsError(); }
});
function settingsError() { tell('Could not save widget settings.'); }
async function save() {
  if (!native) return;
  const point = await native.outerPosition();
  // Windows parks a minimized window far off screen; keep the last real position.
  if (point.x <= -30000) return;
  await invoke('save_preferences',{prefs:{...preferences,x:point.x,y:point.y}});
}

let adjusted = '';
async function fit() {
  if (!native) return;
  const monitor = await currentMonitor();
  const maxHeight = monitor ? Math.floor(monitor.workArea.size.height/monitor.scaleFactor) : 900;
  const width = monitor ? Math.min(440,Math.floor(monitor.workArea.size.width/monitor.scaleFactor)) : 440;
  // Density follows the screen, not the window: the window is itself sized from the note.
  note.classList.toggle('compact',maxHeight < 590);
  note.style.setProperty('--note-max-height',maxHeight+'px');
  const detailHeight = details.open ? (details.firstElementChild as HTMLElement).offsetHeight +
    byId('details-content').offsetHeight + byId('details-actions').offsetHeight + 2 : 0;
  const height = Math.min(maxHeight,Math.max(detailHeight,Math.ceil(note.getBoundingClientRect().height)));
  const size = width+'x'+height;
  if (size === adjusted) return;
  adjusted = size;
  try {
    await native.setSize(new LogicalSize(width,height));
  } catch (error) {
    if (adjusted === size) adjusted = '';
    throw error;
  }
  if (monitor) {
    const {x,y} = await native.outerPosition();
    if (x <= -30000) return;
    if (adjusted !== size) return;
    const area = monitor.workArea;
    const clamp = (n: number,min: number,max: number) => Math.max(min,Math.min(n,max));
    const safeX = clamp(x,area.position.x,area.position.x+area.size.width-Math.ceil(width*monitor.scaleFactor));
    const safeY = clamp(y,area.position.y,area.position.y+area.size.height-Math.ceil(height*monitor.scaleFactor));
    if (safeX !== x || safeY !== y) await native.setPosition(new PhysicalPosition(safeX,safeY));
  }
}

// An installed copy updates itself from GitHub releases; the script respects the Settings switch.
async function checkForUpdate() {
  try {
    const {Updating} = await invoke<{Updating: string}>('check_update');
    if (Updating) tell('Updating to '+Updating+'. Quota Desk will restart.');
  } catch { /* Offline or rate limited: the next check tries again. */ }
}

async function start() {
  window.setInterval(renderTimes,30_000);
  if (!native) {
    if (fixtureMode !== 'waiting' && fixtureMode !== 'noncore') {
      lastRead = new Date();
      showUpdateAge = true;
    }
    // The preview's way to a reading that recovers: the next refresh returns figures again.
    if (fixtureMode === 'recover') providers = fixture.map(provider=>({...provider,Status:'Usage unavailable',Windows:[],Credits:''}));
    applyStyle(theme);
    return;
  }
  try {
    preferences = await invoke<Preferences>('load_preferences');
    applyStyle(themes.find(item=>item.name === preferences.style) ?? theme);
    await listen<{name?: string; commit: boolean; restoreFocus?: boolean}>('quota-style',({payload})=>{
      const choice = themes.find(item=>item.name === payload.name) ?? committedTheme;
      if (theme !== choice || payload.commit) applyStyle(choice,payload.commit);
      if (payload.commit) void save().catch(settingsError);
      if (payload.restoreFocus) styles.focus({preventScroll:true});
    });
    await listen('quota-details-ready',share);
    await listen<{name?: string}>('quota-action',({payload})=>{
      if (payload.name) void signInToProvider(payload.name);
      else if (!busy) void refreshUsage(true);
    });
    await native.setAlwaysOnTop(Boolean(preferences.topmost));
    pin.setAttribute('aria-pressed',String(Boolean(preferences.topmost)));
    if (typeof preferences.x === 'number' && typeof preferences.y === 'number' &&
      await monitorFromPoint(preferences.x+20,preferences.y+20)) {
      await native.setPosition(new PhysicalPosition(preferences.x,preferences.y));
    }
    await fit();
    let pending = 0;
    await native.onMoved(()=>{
      window.clearTimeout(pending);
      pending = window.setTimeout(()=>void save().catch(settingsError),350);
    });
    const observer = new ResizeObserver(()=>void fit().catch(settingsError));
    for (const target of [note,byId('details-content'),byId('details-actions')]) observer.observe(target);
  } catch {
    applyStyle(theme);
  } finally {
    await native.show();
  }
  void refreshUsage();
  window.setInterval(()=>void refreshUsage(),5*minute);
  if (native) {
    window.setTimeout(()=>void checkForUpdate(),minute/3);
    window.setInterval(()=>void checkForUpdate(),hour);
  }
}
window.matchMedia?.('(prefers-color-scheme: light)').addEventListener('change',()=>{
  if (theme.adaptive) applyStyle(theme, false);
});
if (standaloneStyles) void showStandaloneStyles().catch(settingsError);
else if (detailsWindow) void showDetailsWindow().catch(settingsError);
else void start();

settings.addEventListener('click',()=> {
  if (native) void invoke('open_settings').catch(()=>tell('Could not open Settings.',true));
  else showStyles(settings);
});
