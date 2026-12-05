import { invoke, isTauri } from '@tauri-apps/api/core';
import { currentMonitor, getCurrentWindow, monitorFromPoint } from '@tauri-apps/api/window';
import { LogicalSize, PhysicalPosition } from '@tauri-apps/api/dpi';
import { listen } from '@tauri-apps/api/event';
import catalog from '../../providers.json';
import signInCatalog from '../../provider-sign-in.json';
import appIcon from '../src-tauri/icons/icon.ico?url';
import { emblem, resolveTheme, scene, setTokens, themes, type Theme } from './themes';
import './style.css';

type Quota = { Label: string; Kind: string; Used: number; Reset: string };
type Provider = { Name: string; Status: string; Windows: Quota[] };
type Preferences = { x?: number; y?: number; topmost?: boolean; style?: string; providers?: string[]; interface?: string };

const names = ['Codex / ChatGPT','Claude','Antigravity','GitHub Copilot'];
const native = isTauri() ? getCurrentWindow() : undefined;
const providerIds: Record<string,string> = catalog;
const signInActions: Record<string,{url: string; hint: string; command?: string[]}> = signInCatalog;
const logos = import.meta.glob<string>('../../logos/variants/*/*.png', { eager:true, import:'default' });
const byId = <T extends HTMLElement>(id: string) => document.getElementById(id) as T;
const note = byId('note');
const list = byId('providers');
const gallery = byId<HTMLDialogElement>('gallery');
const details = byId<HTMLDialogElement>('details');
const styles = byId<HTMLButtonElement>('styles');
const refresh = byId<HTMLButtonElement>('refresh');
const pin = byId<HTMLButtonElement>('pin');
const close = byId<HTMLButtonElement>('close');
const params = new URLSearchParams(location.search);
const standaloneStyles = params.get('view') === 'styles';
const stylePanel = standaloneStyles ? byId('styles-window') : gallery;
stylePanel.append(byId<HTMLTemplateElement>('style-panel').content.cloneNode(true));

const icons = {
  style:'<rect x="4" y="4" width="7" height="7" rx="2"/><rect x="13" y="4" width="7" height="7" rx="3.5"/><rect x="4" y="13" width="7" height="7" rx="3.5"/><rect x="13" y="13" width="7" height="7" rx="2"/>',
  settings:'<path d="M4 7h9m4 0h3M4 17h3m4 0h9"/><circle cx="15" cy="7" r="2"/><circle cx="9" cy="17" r="2"/>',
  refresh:'<path d="M20 6v5h-5m5 0A8 8 0 1 0 19 17"/>',
  pin:'<path d="m9 4 6 0-1 6 4 4H6l4-4zm3 10v6"/>',
  close:'<path d="m6 6 12 12M18 6 6 18"/>',
  external:'<path d="M13 5h6v6m0-6-8 8m6 0v5h-11v-11h5"/>',
  chevron:'<path d="m9 6 6 6-6 6"/>'
};
function icon(name: keyof typeof icons) {
  return '<svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="1.7" stroke-linecap="round" stroke-linejoin="round" aria-hidden="true">' + icons[name] + '</svg>';
}
for (const [button, name] of [[byId('settings'),'settings'],[refresh,'refresh'],[pin,'pin'],[close,'close'],[byId('dismiss'),'close'],[byId('dismiss-details'),'close']] as const) {
  button.innerHTML = icon(name);
  button.title = button.getAttribute('aria-label') ?? '';
}
styles.insertAdjacentHTML('afterbegin',icon('style'));

function element<K extends keyof HTMLElementTagNameMap>(tag: K, className = '', value = '') {
  const node = document.createElement(tag);
  node.className = className;
  node.textContent = value;
  return node;
}

const fixtureMode = !native && params.get('fixture');
const fixture: Provider[] = names.map((Name,i) => ({
  Name, Status:'Current', Windows: [
    ['5-hour session','Weekly'], ['5-hour session','Weekly'], ['Gemini / 5-hour','Gemini / weekly','Claude + GPT / 5-hour','Claude + GPT / weekly'], ['Chat','Completions','Premium requests']
  ][i].map((Label,j) => ({Label,Kind:i===3?'monthly':j%2?'weekly':'session',Used:Math.min(96,24+13*i+13*j),Reset:'Resets Wed 2 Dec, 04:16'}))
}));
if (fixtureMode === 'auth') fixture[1].Status = 'Stale / sign in again';
if (fixtureMode === 'catalog') {
  for (const Name of Object.keys(catalog)) {
    if (!names.includes(Name)) fixture.push({Name,Status:'Sign in to read usage',Windows:[]});
  }
}

let providers: Provider[] = native ? names.map(Name=>({Name,Status:'Waiting for reading',Windows:[]})) : fixture;
let theme = themes[0];
let committedTheme = themes[0];
let preferences: Preferences = {};
let lastRead: Date | undefined;
let busy = false;
let freshPending = false;
let detailName: string | undefined;
const signIns = new Map<string,{busy: boolean; message: string; error?: boolean}>();
const usageNumber = new Intl.NumberFormat(undefined,{maximumFractionDigits:1});

function applyStyle(next: Theme, commit = true) {
  theme = next;
  if (commit) {
    committedTheme = next;
    preferences.style = theme.name;
  }
  setTokens(document.documentElement, theme);
  byId('style-name').textContent = theme.name;
  byId('emblem').innerHTML = emblem(theme.slug);
  byId('scene').innerHTML = scene(theme.slug);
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

// A half-scale note that shares the live theme materials; the values are illustrative.
function miniature(choice: Theme) {
  const active = resolveTheme(choice);
  const mini = element('span','mini');
  mini.setAttribute('aria-hidden','true');
  setTokens(mini,active);
  mini.style.setProperty('--provider','#'+active.providers.split(' ')[0]);
  const head = element('span','mini-head');
  const mark = element('span','mark');
  mark.innerHTML = emblem(choice.slug);
  head.append(mark,element('span','mini-title','Quota Desk'));
  const tools = element('span','mini-tools');
  tools.append(...Array.from({length:4},()=>element('i')));
  const card = element('span','mini-card card');
  const title = element('span','mini-card-head');
  title.append(element('i'),element('b'));
  card.append(title,...([[64,''],[38,'dashed'],[88,'']] as const).map(([used,kind])=>{
    const row = element('span','mini-row');
    const meter = gauge(used);
    if (kind) meter.classList.add(kind);
    row.append(element('i'),meter,element('b'));
    return row;
  }));
  mini.append(head,tools,card);
  return mini;
}

function providerLogo(name: string, active: Theme) {
  const side = active.light || active.slug === 'brick' ? 'light' : 'dark';
  const brand = logos[`../../logos/variants/${side}/${providerIds[name]}.png`];
  if (!brand) return;
  const badge = element('span','logo-badge');
  const logo = new Image(18,18);
  logo.src = brand;
  logo.alt = '';
  badge.append(logo);
  return badge;
}

function renderProviders() {
  const active = resolveTheme(theme);
  const palette = active.providers.split(' ');
  const focused = list.contains(document.activeElement) ? (document.activeElement as HTMLElement).dataset.provider : undefined;
  const visible = providers.filter(provider => !preferences.providers || preferences.providers.includes(provider.Name));
  list.replaceChildren(...visible.map((provider, i) => {
    const card = element('section','provider card');
    card.dataset.provider = provider.Name;
    const coreIndex = names.indexOf(provider.Name);
    card.style.setProperty('--provider','#'+palette[(coreIndex >= 0 ? coreIndex : i) % palette.length]);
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
    if (signInActions[providerIds[provider.Name]] && /sign in/i.test(provider.Status)) {
      const signIn = element('button','state sign-in');
      configureSignIn(signIn,provider);
      signIn.title = provider.Status;
      signIn.addEventListener('click',()=>void signInToProvider(provider.Name));
      header.append(signIn);
    } else if (provider.Status !== 'Current') {
      header.append(element('span','state',provider.Status));
    }
    card.append(header);
    card.addEventListener('click',event=>{
      if (event.target instanceof Element && event.target.closest('.sign-in')) return;
      openDetails(provider.Name);
    });
    for (const q of provider.Windows) {
      const row = element('div','quota'+(q.Kind==='weekly'?' weekly':'')+(q.Used>=80?' warn':''));
      const label = element('span','quota-name',q.Label.replace('Claude and GPT','Claude + GPT'));
      const usage = element('div','usage');
      const meter = gauge(q.Used);
      const percent = usageNumber.format(q.Used);
      const value = element('strong','',percent);
      value.append(element('span','percent','%'));
      value.setAttribute('aria-label',percent+'% used');
      usage.append(meter,value);
      const reset = element('span','reset',q.Reset.replace(/^Resets /,''));
      reset.title = q.Reset;
      row.append(label,usage,reset);
      card.append(row);
    }
    return card;
  }));
  if (focused && !details.open) findTrigger(focused)?.focus({preventScroll:true});
  if (details.open) renderDetails();
}

function findTrigger(name: string) {
  return [...list.querySelectorAll<HTMLButtonElement>('.provider-trigger')].find(button=>button.dataset.provider===name);
}

function configureSignIn(button: HTMLButtonElement, provider: Provider) {
  const busy = signIns.get(provider.Name)?.busy ?? false;
  button.type = 'button';
  button.disabled = busy;
  button.textContent = busy ? 'Signing in…' : /again/i.test(provider.Status) ? 'Sign in again' : 'Sign in';
  button.setAttribute('aria-label','Sign in to ' + provider.Name);
  button.insertAdjacentHTML('beforeend',icon('external'));
}

function renderDetails() {
  const provider = providers.find(item=>item.Name === detailName);
  if (!provider) return;
  const card = [...list.children].find(node=>(node as HTMLElement).dataset.provider===provider.Name) as HTMLElement | undefined;
  details.style.setProperty('--provider',card?.style.getPropertyValue('--provider') || 'var(--accent)');
  const heading = byId('details-heading');
  heading.replaceChildren();
  const logo = providerLogo(provider.Name,resolveTheme(theme));
  if (logo) heading.append(logo);
  heading.append(element('span','',provider.Name));
  const state = provider.Status === 'Current' ? 'Usage is current' : provider.Status;
  byId('details-state').textContent = state + (lastRead ? ' · Last checked '+clock(lastRead) : '');
  const quotas = byId('details-quotas');
  quotas.replaceChildren(...provider.Windows.map(quota=>{
    const row = element('section','details-quota'+(quota.Kind==='weekly'?' weekly':''));
    const values = element('div','details-values');
    const used = element('strong','',usageNumber.format(quota.Used)+'% used');
    const left = element('span','',usageNumber.format(100-quota.Used)+'% remaining');
    values.append(used,left);
    row.append(element('h3','',quota.Label.replace('Claude and GPT','Claude + GPT')),values,gauge(quota.Used),element('p','details-reset',quota.Reset));
    return row;
  }));
  if (!provider.Windows.length) quotas.append(element('p','details-empty','No quota windows available.'));
  const action = signInActions[providerIds[provider.Name]];
  byId('details-actions').hidden = !action;
  if (action) {
    byId('sign-in-hint').textContent = action.hint;
    configureSignIn(byId<HTMLButtonElement>('details-sign-in'),provider);
  }
  const result = signIns.get(provider.Name);
  const message = byId('sign-in-result');
  message.textContent = result?.message ?? '';
  message.hidden = !result;
  message.classList.toggle('error',Boolean(result?.error));
}

function openDetails(name: string) {
  if (details.open) return;
  detailName = name;
  renderDetails();
  details.showModal();
  if (native) void fit().catch(settingsError);
}

byId('dismiss-details').addEventListener('click',()=>details.close());
byId('details-sign-in').addEventListener('click',()=>{ if (detailName) void signInToProvider(detailName); });
details.addEventListener('close',()=>{
  if (detailName) findTrigger(detailName)?.focus({preventScroll:true});
  detailName = undefined;
  if (native) void fit().catch(settingsError);
});

async function signInToProvider(name: string) {
  const provider = providerIds[name];
  const action = signInActions[provider];
  if (!action || signIns.get(name)?.busy) return;
  if (!native) {
    window.open(action.url,'_blank','noopener,noreferrer');
    return;
  }
  function report(message: string, busy = false, error = false) {
    signIns.set(name,{message,busy,error});
    renderProviders();
    if (!details.open) tell(message,error);
  }
  report(action.command ? 'Follow the sign-in prompt in the browser or terminal.' : 'Opening provider sign-in…',true);
  try {
    const result = await invoke<string>('sign_in_provider',{provider});
    if (result === 'signed-in') {
      report('Sign-in complete. Refreshing usage.');
      await refreshUsage(true);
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
  byId('status').textContent = text;
  byId('status').classList.toggle('error',error);
  byId('legend').hidden = error;
}
function clock(time: Date) {
  return time.toLocaleTimeString(undefined,{hour:'2-digit',minute:'2-digit',hour12:false});
}
function isReading(value: unknown): value is Provider[] {
  return Array.isArray(value) && value.length <= 15 && value.every((p,i) =>
    p && typeof p.Name === 'string' && typeof p.Status === 'string' && Array.isArray(p.Windows) &&
    p.Windows.every((q: Quota) => q && typeof q.Label === 'string' && typeof q.Reset === 'string' &&
      typeof q.Used === 'number' && Number.isFinite(q.Used) && q.Used >= 0 && q.Used <= 100));
}
async function refreshUsage(fresh = false) {
  if (busy) {
    if (fresh) freshPending = true;
    return;
  }
  busy = true;
  refresh.disabled = true;
  refresh.classList.add('busy');
  refresh.setAttribute('aria-busy','true');
  tell('Refreshing usage...');
  try {
    const reading: unknown = native ? await invoke('read_usage',{fresh}) : fixture;
    if (!isReading(reading)) throw new Error('Invalid quota data');
    providers = reading;
    lastRead = new Date();
    renderProviders();
    tell('Last checked '+clock(lastRead));
  } catch {
    tell(lastRead ? 'Refresh failed. Showing reading from '+clock(lastRead) : 'Refresh failed. Check quota setup.',true);
  } finally {
    refresh.disabled = false;
    refresh.classList.remove('busy');
    refresh.removeAttribute('aria-busy');
    busy = false;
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
    tile.append(miniature(choice),element('span','theme-name',choice.name));
    if (current===choice) tile.append(element('small','','Active'));
    tile.addEventListener('pointerenter',()=>preview(choice));
    tile.addEventListener('focus',()=>preview(choice));
    tile.addEventListener('click',()=>select(choice));
    return tile;
  }));
  choices.onpointerleave = ()=>preview();
}

function showStyles() {
  if (native) {
    void invoke('open_styles').catch(()=>tell('Could not open Styles.',true));
    return;
  }
  fillStyles(committedTheme,choice=>applyStyle(choice ?? committedTheme,false),choice=>{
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
  setTokens(target,current);
  byId<HTMLImageElement>('styles-app-icon').src = appIcon;
  const luminance = (hex: string) => {
    const [r,g,b] = [0,2,4].map(i=>parseInt(hex.slice(i,i+2),16)/255);
    return r*.299 + g*.587 + b*.114;
  };
  const shell = resolveTheme(current).colors.split(' ');
  target.dataset.light = String(luminance(shell[0]) > .59);
  target.style.setProperty('--accent-ink',luminance(shell[6]) > .59 ? '#10151c' : '#fff');
  const exit = () => { if (native) void native.close(); };
  const send = async (choice: Theme | undefined, commit: boolean) => {
    if (native) await invoke('change_style',{name:choice?.name ?? null,commit});
    else if (choice && commit) setTokens(target,choice);
  };
  fillStyles(current,choice=>void send(choice,false).catch(settingsError),choice=>{
    void send(choice,true).then(exit).catch(settingsError);
  });
  byId('dismiss').addEventListener('click',exit);
  byId('cancel-style').addEventListener('click',exit);
  window.addEventListener('keydown',event=>{ if (event.key === 'Escape') exit(); });
  stylePanel.hidden = false;
  stylePanel.querySelector<HTMLButtonElement>('[aria-pressed=true]')?.focus();
}

styles.addEventListener('click',showStyles);
if (!standaloneStyles) {
  byId('dismiss').addEventListener('click',()=>gallery.close());
  byId('cancel-style').addEventListener('click',()=>gallery.close());
}
gallery.addEventListener('close',()=>{
  if (theme !== committedTheme) applyStyle(committedTheme, false);
  styles.focus();
  window.setTimeout(()=>styles.focus(),0);
});
refresh.addEventListener('click',()=>void refreshUsage(true));
close.addEventListener('click',()=>{ if (native) void save().catch(settingsError).finally(()=>native.close()); });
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
  await invoke('save_preferences',{prefs:{...preferences,x:point.x,y:point.y}});
}

let adjusted = 0;
async function fit() {
  if (!native) return;
  const monitor = await currentMonitor();
  const maxHeight = monitor ? Math.floor(monitor.workArea.size.height/monitor.scaleFactor) : 900;
  // Density follows the screen, not the window: the window is itself sized from the note.
  note.classList.toggle('compact',maxHeight < 590);
  const height = Math.min(maxHeight,Math.max(details.open ? 530 : 0,Math.ceil(note.getBoundingClientRect().height)));
  if (height === adjusted) return;
  adjusted = height;
  await native.setSize(new LogicalSize(480,height));
  if (monitor) {
    const {x,y} = await native.outerPosition();
    const area = monitor.workArea;
    const clamp = (n: number,min: number,max: number) => Math.max(min,Math.min(n,max));
    const safeX = clamp(x,area.position.x,area.position.x+area.size.width-Math.ceil(480*monitor.scaleFactor));
    const safeY = clamp(y,area.position.y,area.position.y+area.size.height-Math.ceil(height*monitor.scaleFactor));
    if (safeX !== x || safeY !== y) await native.setPosition(new PhysicalPosition(safeX,safeY));
  }
}

async function start() {
  if (!native) {
    applyStyle(theme);
    tell('Last checked 08:42');
    return;
  }
  try {
    preferences = await invoke<Preferences>('load_preferences');
    applyStyle(themes.find(item=>item.name === preferences.style) ?? theme);
    await listen<{name?: string; commit: boolean}>('quota-style',({payload})=>{
      const choice = themes.find(item=>item.name === payload.name) ?? committedTheme;
      if (theme !== choice || payload.commit) applyStyle(choice,payload.commit);
      if (payload.commit) void save().catch(settingsError);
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
    new ResizeObserver(()=>void fit().catch(settingsError)).observe(note);
  } catch {
    applyStyle(theme);
  } finally {
    await native.show();
  }
  void refreshUsage();
  window.setInterval(()=>void refreshUsage(),5*60_000);
}
window.matchMedia?.('(prefers-color-scheme: light)').addEventListener('change',()=>{
  if (theme.adaptive) applyStyle(theme, false);
});
if (standaloneStyles) void showStandaloneStyles().catch(settingsError);
else void start();

byId('settings').addEventListener('click',()=> {
  if (native) void invoke('open_settings').catch(()=>tell('Could not open Settings.',true));
  else showStyles();
});
