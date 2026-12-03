export interface Theme { name: string; slug: string; font: string; colors: string; providers: string; light?: boolean }
export const themes: Theme[] = [
  {name:'Modern', slug:'modern', font:'Segoe UI Variable Display', colors:'111925 1A2636 F1F6FC B0BED0 395168 43566C 86DAF6 FFD187', providers:'77DEC4 FFA981 A8BEFF D6ADF7'},
  {name:'Neon Noir', slug:'neon', font:'Bahnschrift', colors:'140E18 24192A FFF1E2 D1B7CB 593C57 64435F FF9A63 FFC472', providers:'FFD166 FF9CA8 81E1EF F3A3EF'},
  {name:'Brick', slug:'brick', font:'Segoe UI Black', colors:'173C75 FFF1C7 24262E 514B53 D2B879 D2BC85 FFE263 9C2D20', providers:'15583B 9A2D20 2C4896 6D387F'},
  {name:'Cartoon', slug:'cartoon', font:'Comic Sans MS', colors:'D9EBFF FFF8E9 2B2146 574568 C4AEDC DECCE8 69459F A42F4A', providers:'17665B 984632 3B529C 763F92', light:true},
  {name:'Terminal', slug:'terminal', font:'Consolas', colors:'09150F 14251D E0FBE4 A8C9B2 315641 365543 9DECB6 FFDA7C', providers:'9EFFB7 DEEBA1 8BE4DD CBEAB1'},
  {name:'Paper', slug:'paper', font:'Georgia', colors:'EEE6D4 FFFDF3 2F271D 655745 D7C8AB DCCEB7 755730 913A24', providers:'275E4C 93422F 3B5481 744665', light:true},
  {name:'High Contrast', slug:'contrast', font:'Segoe UI', colors:'000000 161616 FFFFFF EAEAEA A2A2A2 777777 FFFFFF FFE368', providers:'FFFFFF FFFFFF FFFFFF FFFFFF'},
  {name:'Starship', slug:'starship', font:'Bahnschrift', colors:'0A1120 172437 F8F5E9 BACDDE 344C66 405774 F7CC60 FFAD82', providers:'F7CC60 FF9A89 9BDEFF A7E6C0'},
  {name:'Old Age', slug:'antique', font:'Georgia', colors:'E4D1A8 FAEDD1 372719 624D37 BCA074 D2B785 754E2B 852F27', providers:'315F52 873B2D 415878 69425E', light:true},
  {name:'Aurora', slug:'aurora', font:'Segoe UI Variable Display', colors:'102126 193138 E9FCF5 AACCC9 386069 3A595F 83EACE FFCC94', providers:'86F2CA FFB69F A5D1FF D7BCFF'},
  {name:'Cyberpunk', slug:'cyberpunk', font:'Bahnschrift', colors:'160D21 251633 F8EEFF DBC1E7 774268 624061 FF86DD FFD36E', providers:'FF95E2 91EDFF FFE278 C2A9FF'},
  {name:'Liquid Glass', slug:'glass', font:'Segoe UI Variable Display', colors:'12182F 242B47 F5F5FF C4CEE8 546392 525F85 9BDFF6 FFCEA6', providers:'B3ECFF FFC1AE C6BDFF B0F1DD'},
  {name:'Holographic', slug:'hologram', font:'Consolas', colors:'170F0D 211612 FFEBD1 DFC2A8 74513E 5B3D2B FFBC8A FFCE66', providers:'FFC08C FFA28F EBD6A4 FFBD6C'},
  {name:'Black & Gold', slug:'gilt', font:'Georgia', colors:'14120D 201D15 F6EDDA CFC0A3 655133 55462D EAC67F FFD99C', providers:'F6D28C EBB59F DBCB9D EBD7A8'},
  {name:'Minimal', slug:'minimal', font:'Segoe UI Variable Display', colors:'EFF2F6 FFFFFF 242931 475569 B4C0CC D6DFE8 245E91 983319', providers:'165E5E 8F3F25 354B91 704482', light:true},
  {name:'Futuristic HUD', slug:'hud', font:'Bahnschrift', colors:'081519 10232B E7F9F9 A8C9CD 31626C 305661 7CE8ED FFCD8C', providers:'7CE8ED FFB197 B1CDFF 8EF2B8'},
];
export function setTokens(target: HTMLElement, theme: Theme) {
  const values = theme.colors.split(' ');
  ['surface','card','ink','muted','edge','track','accent','warn'].forEach((key,i) => target.style.setProperty('--'+key, '#'+values[i]));
  target.style.setProperty('--header-ink', theme.slug === 'brick' ? '#fff6d6' : '#'+values[2]);
  target.style.setProperty('--header-muted', theme.slug === 'brick' ? '#deebff' : '#'+values[3]);
  target.style.setProperty('--display', '"' + theme.font + '", "Segoe UI", sans-serif');
  target.dataset.theme = theme.slug;
  target.dataset.light = String(Boolean(theme.light));
}
const artwork: Record<string,string> = {
  modern:'<path d="M7 22h3v-6H7zm6 0h3V9h-3zm6 0h3V5h-3z" fill="currentColor" stroke="none"/>',
  neon:'<path d="M4 13h20M6 17h16m-13 4h10M7 13a7 7 0 0 1 14 0M3 25l6-3 5 3 6-3 5 3"/>',
  brick:'<path d="M4 11h20v12H4zM7 11V8h5v3m4 0V8h5v3M4 19h20"/>',
  cartoon:'<circle cx="14" cy="14" r="10"/><path d="M9 16c1 5 9 5 10 0M10 10v1m8-1v1"/>',
  terminal:'<rect x="3" y="6" width="22" height="16" rx="3"/><path d="m8 10 4 4-4 4m7 0h5"/>',
  paper:'<path d="M7 4h11l4 4v16H7zM18 4v5h4M10 12h8m-8 4h8m-8 4h5"/>',
  contrast:'<path d="M4 4h20v20H4zM8 20v-6m6 6V9m6 11V6"/>',
  starship:'<circle cx="14" cy="14" r="10"/><path d="m9 19 5-11 5 10-5-3zm-7 0L26 9"/><circle cx="24" cy="5" r="1.5" fill="currentColor"/>',
  antique:'<path d="M3 23h22M7 20 21 5c1 5-1 10-7 11m6-11c-8 1-10 6-10 11M5 8h5M7.5 5.5v5"/>',
  aurora:'<path d="M3 18c5 0 6-9 10-7s6-7 12-5M4 23c5 0 6-9 10-7s6-7 11-5"/><circle cx="22" cy="21" r="1.5" fill="currentColor"/>',
  cyberpunk:'<path d="M3 9h6l6-5h10v13l-6 7H3zM6 17h4l3-6h5l-3 6h7M4 23l4-4M23 5l-3 3"/>',
  glass:'<rect x="4" y="6" width="14" height="14" rx="4"/><rect x="10" y="9" width="14" height="14" rx="4"/><path d="M17 3v5m-2.5-2.5h5"/>',
  hologram:'<path d="m14 4 10 5v10l-10 5-10-5V9zm0 10 10-5m-10 5L4 9m10 5v10M8 11l10-5m-9 10 10-5"/>',
  gilt:'<path d="M14 4 24 11l-10 13L4 11zm-10 7h20M14 4l-5 7 5 13 5-13zm-3-2h6"/>',
  minimal:'<path d="M5 8h18M5 14h12M5 20h15"/><circle cx="23" cy="14" r="1.5" fill="currentColor"/>',
  hud:'<circle cx="14" cy="14" r="9"/><circle cx="14" cy="14" r="3"/><path d="M14 2v5m0 14v5M2 14h5m14 0h5m-12 0 7-6"/>',
};
export function emblem(slug: string): string {
  return '<svg viewBox="0 0 28 28" fill="none" stroke="currentColor" stroke-width="1.65" stroke-linecap="round" stroke-linejoin="round" aria-hidden="true">' + artwork[slug] + '</svg>';
}
