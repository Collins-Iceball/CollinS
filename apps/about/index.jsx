// About LordOS: real system data (/proc) and display server stats.
import { useEffect, useMemo, useRef, useState } from 'react';
import { View, Text, Button, ScrollView, wm, LordOSLogo, LordOSWordmark, screen, useTheme, useSystemInfo, memUsedKB, formatBytes, formatDuration, formatNumber, typeScale, codeStatus, t as tr, SkinRegion, useSkinned } from '@lordos/sdk';

export function Icon({ size }) {
  return <LordOSLogo size={size} />;
}

// One line of the spec list, as in a classic "About" window: the label in a trailing-aligned column
// and the value at its side. The column is as wide as the longest label (labelWidth); a label longer than the limit
// wraps instead of being cut at its start ("Pausas de más de 50 ms" showed as "sas de más de 50 ms").
function InfoRow({ k, v, w }) {
  const t = useTheme();
  return (
    <View style={{ flexDirection: 'row', alignItems: 'center', minHeight: 20, gap: 10 }}>
      <Text style={{ width: w || LABEL_MIN, flexShrink: 0, fontSize: typeScale.callout, color: t.textDim, textAlign: 'end', lineHeight: 16 }}>{k}</Text>
      <View style={{ flex: 1, minWidth: 0, overflow: 'hidden' }}>
        <Text style={{ fontSize: typeScale.callout, fontWeight: 500, color: t.text, whiteSpace: 'nowrap' }}>{v}</Text>
      </View>
    </View>
  );
}

// The label column's width: the longest label measured in the window's font (any of the 35 languages), at least
// LABEL_MIN and at most 45 % of the list's width, so the values keep the rest; a longer label wraps.
const LABEL_MIN = 118;
export function labelWidth(labels, listWidth, measure) {
  let w = 0;
  for (const s of labels) { try { w = Math.max(w, measure(String(s || ''))); } catch (e) { w = Math.max(w, String(s || '').length * typeScale.callout * 0.6); } }
  const max = Math.max(LABEL_MIN, Math.floor((listWidth > 0 ? listWidth : 450) * 0.45));
  return Math.min(max, Math.max(LABEL_MIN, Math.ceil(w) + 2));
}

// A small pill: a colored dot and a label.
function Badge({ color, label }) {
  const t = useTheme();
  return (
    <View style={{ flexDirection: 'row', alignItems: 'center', gap: 5, paddingHorizontal: 8, paddingVertical: 2, borderRadius: 10,
      backgroundColor: t.mode === 'dark' ? 'rgba(255,255,255,0.08)' : 'rgba(0,0,0,0.05)' }}>
      <View style={{ width: 7, height: 7, borderRadius: 4, backgroundColor: color }} />
      <Text style={{ fontSize: typeScale.caption, color: t.text, whiteSpace: 'nowrap' }}>{label}</Text>
    </View>
  );
}

// The size of a box after layout, [width, height]: the content keeps at least the window's height (the credits at the
// bottom) and scrolls in a window shorter than it, such as a tile; the width limits the label column.
function useSize(ref) {
  const [h, setH] = useState([0, 0]);
  useEffect(() => {
    const read = () => { try { if (ref.current) { const l = lord.getLayout(ref.current.id); const x = [Math.round(l[2]), Math.round(l[3])]; setH((o) => (Math.abs(o[0] - x[0]) > 1 || Math.abs(o[1] - x[1]) > 1 ? x : o)); } } catch (e) { /* not laid out yet */ } };
    read();
    const id = setInterval(read, 400);
    return () => clearInterval(id);
  }, []);
  return h;
}

export default function About() {
  const t = useTheme();
  const box = useRef(null);
  const [boxW, boxH] = useSize(box);
  const info = useSystemInfo(5000);
  const cpu = info.cpu.replace(/\(R\)|\(TM\)|CPU|Processor/g, '').replace(/ Rev [\d.]+$/, '').replace(/\s+/g, ' ').trim();
  const code = useMemo(() => codeStatus(), []);
  const caseId = useMemo(() => { try { return lord.fan.caseConfig(); } catch (e) { return null; } }, []);
  // only a warning worth showing: code that was changed and refused
  const bad = code.refused?.length || code.state === 'invalid';
  // every label of the list, measured together so the column fits the longest one (the list is the content less its 20 px sides)
  const labels = ['os', 'kernel', 'host', 'cpu', 'memory', 'case', 'uptime', 'bootTime', 'display']
    .map((k) => tr(`about.${k}`));
  const lw = useMemo(() => labelWidth(labels, boxW - 40, (s) => lord.measureText(s, typeScale.callout, 400)), [labels.join('\n'), boxW]);
  // (0.8.9.6.2) app skins (docs/THEMES-GUIDE.md, "App skins → About"): the banner (the version and the verified-code state)
  // and the facts as label and value rows; the numbers are read by About, the skin only shows them
  const skinned = useSkinned('about');
  const vm = skinned ? {
    app: 'about',
    version: '', build: '', code: bad ? tr('about.codeInvalid') : '', codeNote: '', tagline: tr('about.tagline'),
    rows: [
      [tr('about.os'), info.os], [tr('about.kernel'), `${info.kernel} (${info.arch})`], [tr('about.host'), tr('about.hostValue', { host: info.hostname, user: info.user })],
      [tr('about.cpu'), tr('about.cpuValue', { cpu: cpu.slice(0, 36) || tr('about.cpuUnknown'), count: info.cores })],
      [tr('about.memory'), tr('shell.cc.memDetail', { used: formatBytes(memUsedKB(info) * 1024), total: formatBytes(info.memTotalKB * 1024) })],
      [tr('about.uptime'), formatDuration(info.uptime)],
    ].map(([label, value]) => ({ label, value: String(value || '') })),
    actions: { systemReport: () => wm.open('sysinfo') },
  } : null;
  return (
    <View ref={box} style={{ flex: 1 }}>
    <ScrollView style={{ flex: 1 }}>
    <View style={{ minHeight: boxH, alignItems: 'center', paddingHorizontal: 20, paddingTop: 20, paddingBottom: 16 }}>
      <SkinRegion app="about" region="banner" model={vm}>
      <Icon size={64} />
      <View style={{ marginTop: 12 }}><LordOSWordmark size={typeScale.largeTitle} crown={false} /></View>
      {bad ? <View style={{ marginTop: 8 }}><Badge color="#ff453a" label={tr('about.codeInvalid')} /></View> : null}
      <Text style={{ fontSize: typeScale.callout, color: t.textDim, marginTop: 10, maxWidth: 320, textAlign: 'center', lineHeight: 17 }}>{tr('about.tagline')}</Text>
      </SkinRegion>
      <View style={{ alignSelf: 'stretch', marginTop: 16, gap: 2 }}>
        <InfoRow w={lw} k={tr('about.os')} v={info.os} />
        <InfoRow w={lw} k={tr('about.kernel')} v={`${info.kernel} (${info.arch})`} />
        <InfoRow w={lw} k={tr('about.host')} v={tr('about.hostValue', { host: info.hostname, user: info.user })} />
        <InfoRow w={lw} k={tr('about.cpu')} v={tr('about.cpuValue', { cpu: cpu.slice(0, 36) || tr('about.cpuUnknown'), count: info.cores })} />
        <InfoRow w={lw} k={tr('about.memory')} v={tr('shell.cc.memDetail', { used: formatBytes(memUsedKB(info) * 1024), total: formatBytes(info.memTotalKB * 1024) })} />
        {caseId === 'argon-one-v5' ? <InfoRow w={lw} k={tr('about.case')} v={tr('about.caseArgonV5')} /> : null}
        <InfoRow w={lw} k={tr('about.uptime')} v={formatDuration(info.uptime)} />
        {info.bootSeconds > 0 ? (
          <InfoRow w={lw} k={tr('about.bootTime')} v={tr(info.bootShown === 'session' ? 'about.bootToDesktop' : 'about.bootToLogin', { s: formatNumber(info.bootSeconds, 3) })} />
        ) : null}
        <View style={{ height: 1, backgroundColor: t.separator, marginVertical: 8, marginHorizontal: 24 }} />
        <InfoRow w={lw} k={tr('about.display')} v={`${screen.width} × ${screen.height}`} />
      </View>
      <View style={{ marginTop: 12 }}>
        <Button small label={tr('about.systemReport')} onClick={() => wm.open('sysinfo')} />
      </View>
      <View style={{ flex: 1, minHeight: 12 }} />
      {/* required by the data's CC BY 4.0 licence */}
      <Text style={{ fontSize: typeScale.caption, color: t.textDim, textAlign: 'center' }}>Data: © db-ip.com, © geonames.org (CC BY 4.0) · Natural Earth</Text>
    </View>
    </ScrollView>
    </View>
  );
}
