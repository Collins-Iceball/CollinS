import { createElement as h, memo } from 'react';
import { View, Text, Image } from '@lordos/runtime';
import { useTheme } from './theme.js';

const ICON_SIZES = [16, 20, 22, 24, 32, 36, 48, 64, 96, 128, 192, 256, 512];

const LordOSLogoSame = memo(function LordOSLogo({ size: s = 64 }) {
  const px = ICON_SIZES.find((z) => z >= (s > 32 ? s * 2 : s)) || 1024;
  return h(View, {
    style: {
      width: s, height: s, borderRadius: s * 0.22,
      boxShadow: s > 24 ? `0 ${s * 0.04}px ${s * 0.12}px rgba(0,0,0,0.5)` : 'none',
    },
  }, h(Image, { src: `asset:icons/lordos-icon-${px}.png`, style: { width: s, height: s } }));
});
export function LordOSLogo(props) { return h(LordOSLogoSame, props); }

function isLight(color) {
  const m = /^#?([0-9a-f]{6})$/i.exec(String(color || '').trim());
  if (!m) return /white|rgba?\(\s*2[0-9]{2}/i.test(String(color));
  const n = parseInt(m[1], 16);
  return (0.299 * (n >> 16) + 0.587 * ((n >> 8) & 255) + 0.114 * (n & 255)) > 140;
}

export function LordOSGlyph({ size: s = 16, color = '#1d1d1f' }) {
  const tone = isLight(color) ? 'light' : 'dark';
  return h(Image, { src: `asset:icons/lordos-glyph-${tone}-${s <= 16 ? 16 : 32}.png`, style: { width: s, height: s } });
}

export function LordOSWordmark({ size: s = 28, color, crown = true }) {
  const t = useTheme();
  const ink = color || (t.mode === 'light' ? '#050508' : '#ffffff');
  const box = Math.round(s * 1.49);
  const text = (str, weight, col, ml) => h(Text, { style: { fontFamily: 'brand', fontWeight: weight, fontSize: s, color: col, whiteSpace: 'nowrap', marginLeft: ml } }, str);
  return h(View, { style: { flexDirection: 'row', alignItems: 'center', direction: 'ltr' } },
    crown ? h(Image, { src: `asset:icons/lordos-crown${box > 256 ? '-512' : ''}.png`,
      style: { width: box, height: box, marginLeft: -box * 0.07, marginRight: s * 0.27 - box * 0.07 } }) : null,
    text('Collin', 800, ink, 0), text('S', 800, '#FFD000', 0));
}
