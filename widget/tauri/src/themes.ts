export interface Theme {
  name: string; slug: string; font: string; colors: string; providers: string;
  light?: boolean; adaptive?: boolean; lightColors?: string; lightProviders?: string;
}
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
  {name:'Aurora', slug:'aurora', font:'Segoe UI Variable Display', colors:'0C1C22 142B31 EAFCF6 ADCFCB 2F565D 35575C 86F2CA FFCC94', providers:'86F2CA FFB69F A5D1FF D7BCFF'},
  {name:'Cyberpunk', slug:'cyberpunk', font:'Bahnschrift', colors:'160D21 251633 F8EEFF DBC1E7 774268 624061 FF86DD FFD36E', providers:'FF95E2 91EDFF FFE278 C2A9FF'},
  {name:'Liquid Glass', slug:'glass', font:'Segoe UI Variable Display', colors:'12182F 242B47 F5F5FF C4CEE8 546392 525F85 9BDFF6 FFCEA6', providers:'B3ECFF FFC1AE C6BDFF B0F1DD'},
  {name:'Holographic', slug:'hologram', font:'Consolas', colors:'170F0D 211612 FFEBD1 DFC2A8 74513E 5B3D2B FFBC8A FFCE66', providers:'FFC08C FFA28F EBD6A4 FFBD6C'},
  {name:'Black & Gold', slug:'gilt', font:'Georgia', colors:'14120D 201D15 F6EDDA CFC0A3 655133 55462D EAC67F FFD99C', providers:'F6D28C EBB59F DBCB9D EBD7A8'},
  {name:'Minimal', slug:'minimal', font:'Segoe UI Variable Display', colors:'EFF2F6 FFFFFF 242931 475569 B4C0CC D6DFE8 245E91 983319', providers:'165E5E 8F3F25 354B91 704482', light:true},
  {name:'Futuristic HUD', slug:'hud', font:'Bahnschrift', colors:'081519 10232B E7F9F9 A8C9CD 31626C 305661 7CE8ED FFCD8C', providers:'7CE8ED FFB197 B1CDFF 8EF2B8'},
  {
    name:'Windows', slug:'windows', font:'Segoe UI Variable Display',
    colors:'202020 2B2B2B F5F5F5 C2C2C2 424242 484848 60CDFF FCE100',
    providers:'60CDFF F99B7D B4A0FF 6CCB5F',
    adaptive:true,
    lightColors:'F3F3F3 FFFFFF 1A1A1A 5C5C5C D1D1D1 E2E2E2 005FB8 9D5D00',
    lightProviders:'005FB8 B33A14 5C2D91 107C10'
  },
];
export function prefersLightMode(): boolean {
  return typeof window !== 'undefined' && window.matchMedia?.('(prefers-color-scheme: light)').matches;
}
export function resolveTheme(theme: Theme, isLight = prefersLightMode()): Theme {
  if (!theme.adaptive || !isLight || !theme.lightColors || !theme.lightProviders) return theme;
  return { ...theme, colors: theme.lightColors, providers: theme.lightProviders, light: true };
}
export function setTokens(target: HTMLElement, theme: Theme) {
  const active = resolveTheme(theme);
  const values = active.colors.split(' ');
  ['surface','card','ink','muted','edge','track','accent','warn'].forEach((key,i) => target.style.setProperty('--'+key, '#'+values[i]));
  target.style.setProperty('--header-ink', active.slug === 'brick' ? '#fff6d6' : '#'+values[2]);
  target.style.setProperty('--header-muted', active.slug === 'brick' ? '#deebff' : '#'+values[3]);
  target.style.setProperty('--display', '"' + active.font + '", "Segoe UI", sans-serif');
  target.dataset.theme = active.slug;
  target.dataset.light = String(Boolean(active.light));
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
  windows:'<rect x="4" y="4" width="9" height="9" rx="1.5"/><rect x="15" y="4" width="9" height="9" rx="1.5"/><rect x="4" y="15" width="9" height="9" rx="1.5"/><rect x="15" y="15" width="9" height="9" rx="1.5"/>',
};
export function emblem(slug: string): string {
  return '<svg viewBox="0 0 28 28" fill="none" stroke="currentColor" stroke-width="1.65" stroke-linecap="round" stroke-linejoin="round" aria-hidden="true">' + artwork[slug] + '</svg>';
}
// Wide masthead art, drawn toward the right edge so it can crop safely beside the headline.
const scenes: Record<string,string> = {
  modern:'<path d="M70 40V29m14 11V21m14 19V25m14 15V13m14 27V19m14 21V7M62 45h94"/>',
  neon:'<path d="M90 32a24 24 0 0 1 48 0M62 32h94M74 38h76M90 44h48M95 21h38M100 15h28"/>',
  brick:'<path d="M72 24h28v20H72zm28 0h28v20h-28zm28 0h28v20h-28zM86 8h28v16H86zm28 0h28v16h-28zM92 8V4h6v4m6 0V4h6v4m12 0V4h6v4m6 0V4h6v4"/>',
  cartoon:'<path d="M74 40c-9 0-9-13 2-13 1-11 18-13 21-3 9-4 18 3 13 10 8 0 8 6 0 6zM137 5l4 9 10 1-8 7 3 10-9-5-9 5 3-10-8-7 10-1z"/>',
  terminal:'<path d="m72 8 8 7-8 7m18 2h14M72 33h48m8 0h10M72 42h28m8 0h18"/>',
  paper:'<path d="M66 13h68M66 22h90M66 31h74M66 40h90M140 2v13h15zM140 2l15 13"/>',
  contrast:'<path d="M78 40V8h16v32zm26 0V18h16v22zm26 0V28h16v12zM68 45h88"/>',
  starship:'<path d="M60 42C84 10 122 2 156 8M96 36c8-16 44-24 42-12s-34 22-42 12m38-26v6m-3-3h6M80 8v4m-2-2h4"/><circle cx="117" cy="27" r="8"/>',
  antique:'<path d="M66 28c18-22 30 14 48 0s20-22 32-10c9 9-6 18-9 8M68 39h88M82 44h60"/>',
  aurora:'<path d="M18 48C46 42 48 12 78 13s34 18 56 5 20-14 26-16v15c-8 3-14 14-31 19S95 23 79 26 55 47 38 48z" fill="#86f2ca" opacity=".24" stroke="none"/><path d="M48 48c20-9 24-24 44-20s30 11 45 2 15-10 23-11v10c-8 2-13 13-30 15s-30-9-43-7-15 10-24 11z" fill="#d7bcff" opacity=".24" stroke="none"/><path d="M18 48C46 42 48 12 78 13s34 18 56 5 20-14 26-16" stroke="#86f2ca"/><path d="M62 46c13-8 18-17 32-15s28 11 43 4 15-11 23-12" stroke="#a5d1ff"/><path d="M118 4v8m-4-4h8M148 40v5m-2.500-2.500h5M60 11v3m-1.500-1.500h3" stroke="#eafcf6" stroke-width="1"/>',
  cyberpunk:'<path d="M60 40h22l12-12h28l12-14h22M74 46h38l9-9h35M96 28V15h-9M104 6h17l8 8M156 14V5"/>',
  glass:'<rect x="74" y="15" width="50" height="29" rx="10"/><rect x="108" y="4" width="48" height="28" rx="10"/><path d="M82 23h18m18-11h14"/>',
  hologram:'<path d="m70 34 22-11 22 11-22 12zm0 0V16L92 5l22 11v18M92 23V5m0 41V23m22 11 22-11 20 10m-20-10V9"/>',
  gilt:'<path d="M112 44V6m0 38L93 11m19 33 19-33m-19 33L79 25m33 19 33-19M76 44a36 36 0 0 1 72 0M62 44h94"/>',
  minimal:'<path d="M94 22h62M118 33h38"/><circle cx="82" cy="22" r="3" fill="currentColor"/>',
  hud:'<path d="M66 40h46M68 40v-9m9 9v-5m9 5v-5m9 5v-9m9 9v-5M132 2v9m0 26v9m-22-22h9m26 0h10"/><circle cx="132" cy="24" r="17"/><circle cx="132" cy="24" r="7"/>',
  windows:'<rect x="78" y="8" width="32" height="16" rx="4"/><rect x="114" y="8" width="32" height="16" rx="4"/><rect x="78" y="28" width="32" height="14" rx="4"/><rect x="114" y="28" width="32" height="14" rx="4"/>',
};
export function scene(slug: string): string {
  return '<svg viewBox="0 0 160 48" preserveAspectRatio="xMaxYMid slice" fill="none" stroke="currentColor" stroke-width="1.4" stroke-linecap="round" stroke-linejoin="round" aria-hidden="true">' + scenes[slug] + '</svg>';
}
