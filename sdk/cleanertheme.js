// cleanertheme.js — Cleaner's looks, as data: one token object per theme, so a theme adds no logic. Noche follows
// the system's mode; Aurora and Cristal have one fixed look. Chosen in Cleaner → Settings (settings.cleaner.theme);
// the app and its panel by the clock use the same one.
const NOCHE = {
  stars: true, orbit: 'dark', sky: 'sky-dark', text: '#f2f5ff', sub: '#b6c0e6', side: 'rgba(5,8,28,0.5)', glass: 'rgba(120,150,255,0.09)', line: 'rgba(150,175,255,0.2)',
  accent: '#7fe3ff', good: '#7ff0c4', warn: '#ffd36b', glow: 'rgba(90,200,255,0.45)', btnA: '#39c5ff', btnB: '#5a5cff', btnText: '#06102e', ringLine: '#bfeeff', barA: '#39c5ff', barB: '#8a6bff',
  track: 'rgba(150,175,255,0.18)', panel: '#10143f', star: '#ffffff', danger: '#d92d4a', scrim: 'rgba(8,4,30,0.5)',
};
const NOCHE_LIGHT = {
  stars: true, orbit: 'light', sky: 'sky-light', text: '#141a4d', sub: '#444c80', side: 'rgba(255,255,255,0.55)', glass: 'rgba(255,255,255,0.66)', line: 'rgba(60,80,180,0.2)',
  accent: '#0a6fc2', good: '#0b7a4b', warn: '#9a5b00', glow: 'rgba(60,120,255,0.35)', btnA: '#2a8fe8', btnB: '#4a48e0', btnText: '#ffffff', ringLine: '#ffffff', barA: '#2a8fe8', barB: '#6a4be0',
  track: 'rgba(60,80,180,0.14)', panel: '#f8f9ff', star: '#4a55c8', danger: '#d92d4a', scrim: 'rgba(8,4,30,0.35)',
};
const AURORA = {
  bg: 'linear-gradient(135deg, #0d0a02 0%, #2a1c00 42%, #5c3d00 78%, #8f6300 100%)', text: '#ffffff', sub: 'rgba(255,255,255,0.8)', side: 'rgba(10,6,0,0.4)', glass: 'rgba(255,255,255,0.1)',
  line: 'rgba(255,255,255,0.18)', accent: '#ffd54a', good: '#b9f7a8', warn: '#ffe08a', glow: 'rgba(255,190,30,0.5)', btnA: '#a87200', btnB: '#6e4a00', btnText: '#ffffff', ringLine: '#ffffff',
  barA: '#ffd54a', barB: '#ff9f0a', track: 'rgba(255,255,255,0.16)', panel: '#2a1c00', star: '#ffffff', danger: '#d92d4a', scrim: 'rgba(8,4,30,0.5)',
};
const CRISTAL = {
  pane: true, bg: 'linear-gradient(140deg, #fffaf0 0%, #fff0c8 46%, #ffe39a 100%)', text: '#3a2800', sub: '#6e5410', side: 'rgba(255,255,255,0.45)', glass: 'rgba(255,255,255,0.62)',
  line: 'rgba(150,110,0,0.2)', accent: '#8a6200', good: '#0b7a4b', warn: '#9a5b00', glow: 'rgba(220,160,0,0.35)', btnA: '#9a6d00', btnB: '#7a5200', btnText: '#ffffff', ringLine: '#ffffff',
  barA: '#c98f00', barB: '#e0731e', track: 'rgba(150,110,0,0.16)', panel: '#fffaf0', star: '#8a6200', danger: '#d92d4a', scrim: 'rgba(8,4,30,0.35)',
};

// the window's tint per section, and each module's own colour (Noche keeps its sky under the tint)
const TINT_DARK = { cleanup: 'rgba(255,95,162,0.17)', large: 'rgba(247,168,27,0.13)', storage: 'rgba(47,130,255,0.2)', duplicates: 'rgba(30,200,190,0.17)', apps: 'rgba(124,92,255,0.17)' };
const TINT_LIGHT = { cleanup: 'rgba(255,95,162,0.13)', large: 'rgba(247,168,27,0.13)', storage: 'rgba(47,130,255,0.13)', duplicates: 'rgba(30,200,190,0.15)', apps: 'rgba(124,92,255,0.13)' };
const MODULE = { cleanup: '#c2316f', storage: '#1f6fd0', duplicates: '#0f8f86' };
for (const t of [NOCHE, AURORA]) t.tints = TINT_DARK;
for (const t of [NOCHE_LIGHT, CRISTAL]) t.tints = TINT_LIGHT;
for (const t of [NOCHE, NOCHE_LIGHT, AURORA, CRISTAL]) t.module = MODULE;

export const CLEANER_THEMES = ['aurora', 'noche', 'cristal'];
export function cleanerPalette(settings, mode) {
  const id = (settings && settings.cleaner && settings.cleaner.theme) || 'aurora';
  if (id === 'aurora') return AURORA;
  if (id === 'cristal') return CRISTAL;
  return mode === 'light' ? NOCHE_LIGHT : NOCHE;
}

// The panel by the clock in the theme's own colours (th: the shell's tokens), so it looks like the bar's other panels
// (Cloud, the network); the app keeps the look chosen in Cleaner → Settings.
export function shellPalette(th) {
  const dark = th?.mode !== 'light';
  const accent = th?.accent || '#7C5CFF';
  return {
    text: th?.text || (dark ? '#ffffff' : '#141a4d'), sub: th?.textDim || (dark ? '#b6c0e6' : '#444c80'),
    glass: th?.hover || (dark ? 'rgba(255,255,255,0.07)' : 'rgba(0,0,0,0.05)'), line: th?.separator || (dark ? 'rgba(255,255,255,0.12)' : 'rgba(0,0,0,0.1)'),
    panel: th?.popupBg || th?.windowBg || (dark ? '#252239' : '#ffffff'), accent, good: dark ? '#7ff0c4' : '#0b7a4b', warn: dark ? '#ffd36b' : '#9a5b00',
    btnA: accent, btnB: accent, btnText: th?.onAccent || '#ffffff', barA: accent, barB: accent, track: th?.hover || 'rgba(127,127,127,0.18)', danger: '#d92d4a',
    shadow: th?.shadowSoft || th?.shadow,
  };
}
