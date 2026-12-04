import { invoke, isTauri } from '@tauri-apps/api/core';
import { currentMonitor, getCurrentWindow, monitorFromPoint } from '@tauri-apps/api/window';
import { LogicalSize, PhysicalPosition } from '@tauri-apps/api/dpi';
import openai from '../../logos/openai.png';
import claude from '../../logos/claude-color.png';
import antigravity from '../../logos/antigravity-color.png';
import copilot from '../../logos/githubcopilot.png';
import { emblem, scene, setTokens, themes, type Theme } from './themes';
import './style.css';

type Quota = { Label: string; Kind: string; Used: number; Reset: string };
type Provider = { Name: string; Status: string; Windows: Quota[] };
type Preferences = { x?: number; y?: number; topmost?: boolean; style?: string; providers?: string[]; interface?: string };

const names = ['Codex / ChatGPT','Claude','Antigravity','GitHub Copilot'];
const logos = [openai, claude, antigravity, copilot];
const native = isTauri() ? getCurrentWindow() : undefined;
const byId = <T extends HTMLElement>(id: string) => document.getElementById(id) as T;
const note = byId('note');
const list = byId('providers');
const gallery = byId<HTMLDialogElement>('gallery');
const styles = byId<HTMLButtonElement>('styles');
const refresh = byId<HTMLButtonElement>('refresh');
const pin = byId<HTMLButtonElement>('pin');
const close = byId<HTMLButtonElement>('close');

const icons = {
  style:'<rect x="4" y="4" width="7" height="7" rx="2"/><rect x="13" y="4" width="7" height="7" rx="3.5"/><rect x="4" y="13" width="7" height="7" rx="3.5"/><rect x="13" y="13" width="7" height="7" rx="2"/>',
  settings:'<path d="M4 7h9m4 0h3M4 17h3m4 0h9"/><circle cx="15" cy="7" r="2"/><circle cx="9" cy="17" r="2"/>',
  refresh:'<path d="M20 6v5h-5m5 0A8 8 0 1 0 19 17"/>',
  pin:'<path d="m9 4 6 0-1 6 4 4H6l4-4zm3 10v6"/>',
  close:'<path d="m6 6 12 12M18 6 6 18"/>'
};
function icon(name: keyof typeof icons) {
  return '<svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="1.7" stroke-linecap="round" stroke-linejoin="round" aria-hidden="true">' + icons[name] + '</svg>';
}
for (const [button, name] of [[byId('settings'),'settings'],[refresh,'refresh'],[pin,'pin'],[close,'close'],[byId('dismiss'),'close']] as const) {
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

const fixture: Provider[] = names.map((Name,i) => ({
  Name, Status:'Current', Windows: [
    ['5-hour session','Weekly'], ['5-hour session','Weekly'], ['Gemini / 5-hour','Gemini / weekly','Claude + GPT / 5-hour','Claude + GPT / weekly'], ['Chat','Completions','Premium requests']
  ][i].map((Label,j) => ({Label,Kind:i===3?'monthly':j%2?'weekly':'session',Used:Math.min(96,24+13*i+13*j),Reset:'Resets Wed 2 Dec, 04:16'}))
}));

let providers: Provider[] = native ? names.map(Name=>({Name,Status:'Waiting for reading',Windows:[]})) : fixture;
let theme = themes[0];
let preferences: Preferences = {};
let lastRead: Date | undefined;
let busy = false;

function applyStyle(next: Theme) {
  theme = next;
  preferences.style = theme.name;
  setTokens(document.documentElement, theme);
  byId('style-name').textContent = theme.name;
  byId('emblem').innerHTML = emblem(theme.slug);
  byId('scene').innerHTML = scene(theme.slug);
  renderProviders();
}

function peakDial(windows: Quota[]) {
  const peak = Math.max(...windows.map(q => q.Used));
  const dial = element('span', peak >= 80 ? 'dial warn' : 'dial');
  const used = new Intl.NumberFormat(undefined, {maximumFractionDigits: 1}).format(peak) + '%';
  dial.title = 'Highest quota usage for this provider: ' + used;
  // Only the path length is dynamic. The text remains independently readable.
  dial.innerHTML = '<svg viewBox="0 0 24 24" fill="none" stroke-width="2.4" aria-hidden="true"><circle class="dial-track" cx="12" cy="12" r="8"/><circle class="dial-value" cx="12" cy="12" r="8" pathLength="100" stroke-dasharray="' + peak + ' 100" transform="rotate(-90 12 12)"/></svg>';
  dial.append(element('span', '', 'Peak ' + used));
  return dial;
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
  const mini = element('span','mini');
  mini.setAttribute('aria-hidden','true');
  setTokens(mini,choice);
  mini.style.setProperty('--provider','#'+choice.providers.split(' ')[0]);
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

function renderProviders() {
  const palette = theme.providers.split(' ');
  list.replaceChildren(...providers.map((provider, i) => {
    const card = element('section','provider card');
    card.style.setProperty('--provider','#'+palette[i % palette.length]);
    const heading = element('h2','',provider.Name);
    const logo = new Image(17,17);
    const brand = logos[names.indexOf(provider.Name)];
    if (brand) logo.src = brand;
    logo.alt = '';
    if (brand) heading.prepend(logo);
    const header = element('header');
    header.append(heading);
    if (provider.Status !== 'Current') header.append(element('span','state',provider.Status));
    else if (provider.Windows.length && ['neon','hologram','hud'].includes(theme.slug)) header.append(peakDial(provider.Windows));
    card.append(header);
    for (const q of provider.Windows) {
      const row = element('div','quota'+(q.Kind==='weekly'?' weekly':'')+(q.Used>=80?' warn':''));
      const label = element('span','quota-name',q.Label.replace('Claude and GPT','Claude + GPT'));
      const usage = element('div','usage');
      const meter = gauge(q.Used);
      const value = element('strong','',new Intl.NumberFormat(undefined,{maximumFractionDigits:1}).format(q.Used)+'%');
      value.setAttribute('aria-label',value.textContent+' used');
      usage.append(meter,value);
      const reset = element('span','reset',q.Reset.replace(/^Resets /,''));
      reset.title = q.Reset;
      row.append(label,usage,reset);
      card.append(row);
    }
    return card;
  }).filter((_, i) => !preferences.providers || preferences.providers.includes(providers[i].Name)));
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
async function refreshUsage() {
  if (busy) return;
  busy = true;
  refresh.disabled = true;
  refresh.setAttribute('aria-busy','true');
  tell('Refreshing usage...');
  try {
    const reading: unknown = native ? await invoke('read_usage') : fixture;
    if (!isReading(reading)) throw new Error('Invalid quota data');
    providers = reading;
    lastRead = new Date();
    renderProviders();
    tell('Last checked '+clock(lastRead));
  } catch {
    tell(lastRead ? 'Refresh failed. Showing reading from '+clock(lastRead) : 'Refresh failed. Check quota setup.',true);
  } finally {
    refresh.disabled = false;
    refresh.removeAttribute('aria-busy');
    busy = false;
  }
}

function showStyles() {
  byId('choices').replaceChildren(...themes.map(choice => {
    const tile = element('button','theme-choice');
    tile.type = 'button';
    tile.setAttribute('aria-pressed',String(theme===choice));
    tile.append(miniature(choice),element('span','theme-name',choice.name));
    if (theme===choice) tile.append(element('small','','On'));
    tile.addEventListener('click',() => {
      applyStyle(choice);
      gallery.close();
      save().catch(settingsError);
    });
    return tile;
  }));
  gallery.showModal();
  gallery.querySelector<HTMLButtonElement>('[aria-pressed=true]')?.focus();
}
styles.addEventListener('click',showStyles);
byId('dismiss').addEventListener('click',()=>gallery.close());
gallery.addEventListener('close',()=>styles.focus());
refresh.addEventListener('click',()=>void refreshUsage());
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
  const height = Math.min(maxHeight,Math.ceil(note.getBoundingClientRect().height));
  if (height === adjusted) return;
  adjusted = height;
  await native.setSize(new LogicalSize(430,height));
  if (monitor) {
    const {x,y} = await native.outerPosition();
    const area = monitor.workArea;
    const clamp = (n: number,min: number,max: number) => Math.max(min,Math.min(n,max));
    const safeX = clamp(x,area.position.x,area.position.x+area.size.width-Math.ceil(430*monitor.scaleFactor));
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
void start();

byId('settings').addEventListener('click',()=> { if (native) void invoke('open_settings').catch(settingsError); else showStyles(); });
