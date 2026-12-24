// Every sound is made here in code: war drums, choir, lyre, surf and battle effects.
let ac, master, music, sfx, noise, verb; const last = {};
export const A = { vol: .8, mus: .7, intensity: 0, mode: 'menu' };
const r = (a, b) => a + Math.random() * (b - a);
export function initAudio() {
  if (ac) { if (ac.state !== 'running') ac.resume().catch(() => {}); return; }
  try { ac = new (window.AudioContext || window.webkitAudioContext)(); } catch { return; }
  const comp = ac.createDynamicsCompressor(); comp.threshold.value = -16; comp.ratio.value = 5; comp.connect(ac.destination);
  master = ac.createGain(); master.gain.value = A.vol; master.connect(comp); sfx = ac.createGain(); sfx.connect(master); music = ac.createGain(); music.gain.value = A.mus; music.connect(master);
  noise = ac.createBuffer(1, ac.sampleRate * 2, ac.sampleRate); const d = noise.getChannelData(0); for (let i = 0; i < d.length; i++) d[i] = Math.random() * 2 - 1;
  const ir = ac.createBuffer(2, ac.sampleRate * 2.2, ac.sampleRate); for (let c = 0; c < 2; c++) { const q = ir.getChannelData(c); for (let i = 0; i < q.length; i++) q[i] = (Math.random() * 2 - 1) * (1 - i / q.length) ** 3; }
  verb = ac.createConvolver(); verb.buffer = ir; const vg = ac.createGain(); vg.gain.value = .3; verb.connect(vg); vg.connect(master);
  surf(); choirStart(); next = ac.currentTime + .1; setInterval(tick, 60);
}
export function setVol() { if (!ac) return; master.gain.setTargetAtTime(A.vol, ac.currentTime, .05); music.gain.setTargetAtTime(A.mus, ac.currentTime, .05); }
export const suspend = (on) => { if (ac) (on ? ac.suspend() : ac.resume()).catch(() => {}); };
const env = (g, t, a, p, d) => { g.gain.setValueAtTime(0, t); g.gain.linearRampToValueAtTime(p, t + a); g.gain.exponentialRampToValueAtTime(.0004, t + a + d); };
function nz(t, dur, type, f0, f1, q, vol, out = sfx, a = .004) { const s = ac.createBufferSource(); s.buffer = noise; s.loop = true; const f = ac.createBiquadFilter(); f.type = type; f.Q.value = q; f.frequency.setValueAtTime(f0, t); f.frequency.exponentialRampToValueAtTime(f1, t + dur); const g = ac.createGain(); env(g, t, a, vol, dur); s.connect(f); f.connect(g); g.connect(out); s.start(t, Math.random()); s.stop(t + dur + a + .05); return g; }
function osc(t, type, f0, f1, dur, vol, out = sfx, a = .003) { const o = ac.createOscillator(); o.type = type; o.frequency.setValueAtTime(f0, t); o.frequency.exponentialRampToValueAtTime(f1, t + dur); const g = ac.createGain(); env(g, t, a, vol, dur); o.connect(g); g.connect(out); o.start(t); o.stop(t + dur + a + .05); return g; }
function voice(t, f, dur, vol, up = 1.15) { const o = ac.createOscillator(); o.type = 'sawtooth'; o.frequency.setValueAtTime(f, t); o.frequency.linearRampToValueAtTime(f * up, t + dur * .3); o.frequency.linearRampToValueAtTime(f * .8, t + dur); const g = ac.createGain(); env(g, t, .03, vol, dur); for (const [q, k] of [[650, 1], [1080, .6], [2400, .2]]) { const b = ac.createBiquadFilter(); b.type = 'bandpass'; b.frequency.value = q * r(.92, 1.08); b.Q.value = 7; const h = ac.createGain(); h.gain.value = k * 3; o.connect(b); b.connect(h); h.connect(g); } g.connect(sfx); g.connect(verb); o.start(t); o.stop(t + dur + .1); }
const S = {
  whoosh: (t, v) => nz(t, .2, 'bandpass', 500, 1900 * r(.8, 1.2), 1.2, .32 * v, sfx, .05),
  heavy: (t, v) => nz(t, .36, 'bandpass', 260, 1300, 1, .5 * v, sfx, .09),
  hit: (t, v) => { nz(t, .11, 'lowpass', 2600, 300, .7, .55 * v); osc(t, 'sine', 150, 55, .13, .5 * v); nz(t + .02, .14, 'bandpass', 900, 350, 3, .25 * v); },
  clang: (t, v) => { const f = r(480, 640); for (const [m, k, d] of [[1, .13, .5], [2.31, .11, .38], [3.87, .08, .25], [5.6, .05, .16]]) osc(t, 'triangle', f * m, f * m * .995, d, k * v).connect(verb); nz(t, .05, 'highpass', 3500, 3000, .7, .28 * v); },
  parry: (t, v) => { for (const [m, k, d] of [[1, .16, 1.3], [1.5, .1, 1.1], [2.76, .1, .8], [5.4, .05, .4]]) osc(t, 'sine', 1180 * m, 1180 * m, d, k * v).connect(verb); nz(t, .07, 'highpass', 4500, 4000, .7, .4 * v); osc(t, 'sine', 120, 50, .25, .5 * v); },
  thud: (t, v) => { osc(t, 'sine', 110, 34, .35, .9 * v); nz(t, .25, 'lowpass', 700, 90, .7, .5 * v); },
  arrows: (t, v) => { for (let i = 0; i < 6; i++) nz(t + i * .045, .3, 'bandpass', 2600, 900, 5, .1 * v); },
  stick: (t, v) => nz(t, .05, 'bandpass', 1500, 500, 2, .22 * v),
  shout: (t, v) => { for (let i = 0; i < 5; i++) voice(t + r(0, .07), r(105, 175), r(.35, .55), .1 * v); },
  grunt: (t, v) => voice(t, r(110, 150), .2, .11 * v, 1.05),
  cry: (t, v) => voice(t, r(170, 260), r(.25, .5), .06 * v, .9),
  thunder: (t, v) => { nz(t, .12, 'highpass', 2500, 900, .5, .5 * v); nz(t + .03, 2.3, 'lowpass', 480, 50, .6, 1.1 * v).connect(verb); },
  roar: (t, v) => { for (const f of [62, 93, 141]) osc(t, 'sawtooth', f, f * 1.5, 1.3, .13 * v, sfx, .2).connect(verb); nz(t, 1.3, 'bandpass', 420, 900, 2, .35 * v, sfx, .2); },
  hoof: (t, v) => { osc(t, 'sine', 95, 45, .07, .3 * v); nz(t, .04, 'lowpass', 1100, 400, 1, .2 * v); },
  horn: (t, v) => { for (const f of [98, 147, 196]) osc(t, 'sawtooth', f * .97, f, 1.7, .07 * v, sfx, .3).connect(verb); },
  pick: (t, v) => [0, 7, 12].forEach((n, i) => pluck(t + i * .07, 294 * 2 ** (n / 12), .3 * v, sfx)),
  ui: (t, v) => pluck(t, 440, .16 * v, sfx),
};
export function play(n, v = 1, gap = .03) { if (!ac || ac.state !== 'running') return; const t = ac.currentTime; if (t - (last[n] || 0) < gap) return; last[n] = t; S[n](t, v); }
function pluck(t, f, v, out) { osc(t, 'triangle', f, f, 1.1, v, out).connect(verb); osc(t, 'sine', f * 2, f * 2, .5, v * .35, out); }
function surf() { const s = ac.createBufferSource(); s.buffer = noise; s.loop = true; const f = ac.createBiquadFilter(); f.type = 'lowpass'; f.frequency.value = 420; const g = ac.createGain(); g.gain.value = .06; const l = ac.createOscillator(), lg = ac.createGain(); l.frequency.value = .11; lg.gain.value = .035; l.connect(lg); lg.connect(g.gain); s.connect(f); f.connect(g); g.connect(master); s.start(); l.start(); }
let choir, choirF; const CH = [[73.4, 110, 146.8, 174.6], [65.4, 98, 130.8, 164.8], [58.3, 87.3, 116.5, 146.8], [55, 82.4, 110, 138.6]];
function choirStart() { choir = ac.createGain(); choir.gain.value = 0; const f = ac.createBiquadFilter(); f.type = 'lowpass'; f.frequency.value = 700; choir.connect(f); f.connect(music); f.connect(verb); choirF = CH[0].map(h => [-5, 5].map(d => { const o = ac.createOscillator(); o.type = 'sawtooth'; o.frequency.value = h; o.detune.value = d; const g = ac.createGain(); g.gain.value = .045; o.connect(g); g.connect(choir); o.start(); return o; })); }
let next = 0, step = 0; const LY = [0, 3, 7, 10, 12, 10, 7, 3, 0, 2, 7, 8, 12, 14, 12, 7];
const drum = (t, f, v, d = .4) => { osc(t, 'sine', f * 2.1, f, d, v, music); nz(t, .06, 'lowpass', 900, 200, .7, v * .45, music); };
function tick() {
  if (ac.state !== 'running') return; if (next < ac.currentTime - .5) next = ac.currentTime + .05;
  while (next < ac.currentTime + .15) {
    const I = A.intensity, t = next, s = step % 16, bar = Math.floor(step / 16) % 8, sp = 60 / (A.mode === 'battle' ? 104 + I * 26 : 72) / 4, c = CH[Math.floor(bar / 2)];
    if (s === 0) { choirF.forEach((p, i) => p.forEach(o => o.frequency.setTargetAtTime(c[i], t, .35))); choir.gain.setTargetAtTime(A.mode === 'dead' ? .5 : A.mode === 'battle' ? .16 + I * .34 : .28, t, 1); }
    if (A.mode === 'battle') {
      if ([0, 6, 10].includes(s)) drum(t, 48, .75); if (s === 8) drum(t, 62, .55); if (I > .3 && [3, 11, 14].includes(s)) drum(t, 86, .32, .2); if (I > .6 && s % 2) drum(t, 120, .16, .1); if (I > .45 && s % 4 === 2) nz(t, .05, 'highpass', 5000, 4000, .7, .07, music);
      if (I > .5 && s === 0 && bar % 2 === 0) for (const f of [c[0], c[1]]) osc(t, 'sawtooth', f * 2, f * 2, sp * 14, .03, music, .3);
    } else if (A.mode === 'menu') { if (s % 2 === 0) pluck(t, 146.8 * 2 ** (LY[(step / 2 + bar * 3) % 16] / 12), .1, music); if (s === 0) drum(t, 46, .4, .7); }
    else if (s === 0) drum(t, 44, .5, .8);
    next += sp; step++;
  }
}
