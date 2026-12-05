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
  {name:'Aurora', slug:'aurora', font:'Segoe UI Variable Display', colors:'0B1316 121C20 ECF6F4 91AAA8 293839 233131 7EE8C2 FFC27D', providers:'7EE8C2 FFAB92 9CC7FF CFB2FF'},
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
export function setTokens(target: HTMLElement, active: Theme) {
  const values = active.colors.split(' ');
  ['surface','card','ink','muted','edge','track','accent','warn'].forEach((key,i) => target.style.setProperty('--'+key, '#'+values[i]));
  target.style.setProperty('--header-ink', active.slug === 'brick' ? '#fff6d6' : '#'+values[2]);
  target.style.setProperty('--header-muted', active.slug === 'brick' ? '#deebff' : '#'+values[3]);
  target.style.setProperty('--display', '"' + active.font + '", "Segoe UI", sans-serif');
  target.style.setProperty('--radius', active.slug === 'windows' ? '10px' :
    ['terminal','contrast','hologram','cyberpunk','hud','brick','gilt'].includes(active.slug) ? '6px' : '14px');
  target.dataset.theme = active.slug;
  target.dataset.light = String(Boolean(active.light));
}
