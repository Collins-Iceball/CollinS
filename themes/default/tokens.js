import { lordosWallpapers } from '@lordos/sdk';

export const accents = {
  dorado: '#FFD000',
  brillo: '#FFE01A',
  ambar: '#E59800',
  azul: '#0a84ff',
  verde: '#30d158',
  rojo: '#ff453a',
  fucsia: '#ff4fa3',
  marron: '#a9744f',
  morado: '#a259ff',
  turquesa: '#2ec4b6',
  celeste: '#4fb8f0',
  vino: '#b33a55',
  gris: '#8e8e93',
};

export const wallpapers = [...lordosWallpapers];

export function makeTheme({ mode, accent, effects }) {
  const dark = mode === 'dark';
  return {
    mode,
    accent: accents[accent] || '#FFD000',
    accentHover: '#FFE01A',
    accentPressed: '#E59800',
    accentGradient: 'linear-gradient(135deg, #FFE01A 0%, #FFD000 50%, #E59800 100%)',
    accentName: accents[accent] ? accent : 'dorado',
    accents,
    wallpapers,
    effects,
    text: dark ? '#FFFFFF' : '#000000',
    textDim: dark ? 'rgba(255,255,255,0.60)' : 'rgba(0,0,0,0.60)',
    windowBg: dark ? '#0A0A0D' : '#ffffff',
    sidebarBg: dark ? '#000000' : '#f3f3f6',
    separator: dark ? '#26262C' : 'rgba(0,0,0,0.08)',
    hover: dark ? 'rgba(255,208,0,0.12)' : 'rgba(0,0,0,0.05)',
    control: dark ? '#141418' : '#e3e3e8',
    inputBg: dark ? '#141418' : '#ffffff',
    popupBg: dark ? '#141418' : '#ffffff',
    menuBg: dark ? (effects ? 'rgba(0,0,0,0.82)' : '#000000') : (effects ? 'rgba(250,250,252,0.55)' : '#f6f6f8'),
    menuText: dark ? '#FFFFFF' : '#000000',
    menuTextDim: dark ? 'rgba(255,255,255,0.55)' : 'rgba(0,0,0,0.50)',
    menuHover: dark ? 'rgba(255,208,0,0.18)' : 'rgba(0,0,0,0.08)',
    panelBg: dark ? (effects ? 'rgba(10,10,13,0.88)' : '#0A0A0D') : (effects ? 'rgba(246,246,248,0.78)' : '#f2f2f5'),
    windowBorder: dark ? '#26262C' : 'rgba(0,0,0,0.14)',
    titleBg: dark ? '#000000' : '#ececef',
    dockBg: dark ? (effects ? 'rgba(10,10,13,0.78)' : '#0A0A0D') : (effects ? 'rgba(255,255,255,0.38)' : '#f2f2f5'),
    dockBorder: dark ? '#26262C' : (effects ? 'rgba(255,255,255,0.55)' : 'rgba(0,0,0,0.10)'),
    lightOff: dark ? '#26262C' : '#c8c8cc',
    scrollThumb: dark ? 'rgba(255,208,0,0.35)' : 'rgba(0,0,0,0.3)',
    scrollThumbHover: dark ? 'rgba(255,224,26,0.65)' : 'rgba(0,0,0,0.45)',
    blur: effects ? 24 : 0,
  };
}
