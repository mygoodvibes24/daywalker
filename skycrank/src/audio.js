// All sound is synthesised: a small breakbeat sequencer plus one-shot effects.
const hz = (m) => 440 * 2 ** ((m - 69) / 12);
const BPM = 138, STEP = 60 / BPM / 4;
const KICK = 'x.....x...x.....x..x..x...x.....', SNARE = '....x..x.x..x.......x..x.x..x.xx', HAT = 'x.xxx.x.x.xxx.xxx.xxx.x.x.xxx.xx';
const ROOTS = [40, 40, 43, 38]; // E E G D
const BASS = 'x..x..x.x..x.xx.', LEAD = [12, 0, 15, 0, 19, 0, 0, 22, 0, 19, 0, 15, 17, 0, 12, 0];

export class Sound {
  constructor() { this.ctx = null; this.muted = false; this.hot = false; this.playing = false; }
  /** Must be called from a key press or tap. */
  unlock() {
    if (this.ctx) { if (this.ctx.state === 'suspended') this.ctx.resume(); return; }
    const AC = window.AudioContext || window.webkitAudioContext;
    if (!AC) return;
    const c = (this.ctx = new AC());
    this.master = c.createGain(); this.master.gain.value = this.muted ? 0 : 0.75;
    const comp = c.createDynamicsCompressor(); this.master.connect(comp).connect(c.destination);
    this.music = c.createGain(); this.music.gain.value = 0.42;
    this.filter = c.createBiquadFilter(); this.filter.type = 'lowpass'; this.filter.frequency.value = 900;
    this.music.connect(this.filter).connect(this.master);
    this.noise = c.createBuffer(1, c.sampleRate, c.sampleRate);
    const d = this.noise.getChannelData(0); for (let i = 0; i < d.length; i++) d[i] = Math.random() * 2 - 1;
    this.wind = this.loop('bandpass', 700, 0.6); this.crowd = this.loop('bandpass', 1100, 0.5);
    this.grindL = this.loop('bandpass', 3200, 6); this.boostL = this.loop('lowpass', 500, 1);
    this.step = 0; this.next = c.currentTime + 0.1; this.tick = 0;
    setInterval(() => this.schedule(), 40);
  }
  loop(type, f, q) {
    const c = this.ctx, src = c.createBufferSource(), fl = c.createBiquadFilter(), g = c.createGain();
    src.buffer = this.noise; src.loop = true; fl.type = type; fl.frequency.value = f; fl.Q.value = q; g.gain.value = 0;
    src.connect(fl).connect(g).connect(this.master); src.start();
    return { g: g.gain, f: fl.frequency };
  }
  setMuted(m) { this.muted = m; if (this.ctx) this.master.gain.setTargetAtTime(m ? 0 : 0.75, this.ctx.currentTime, 0.02); }
  tone(f, t, dur, { type = 'square', gain = 0.2, to, out = this.music } = {}) {
    const c = this.ctx, o = c.createOscillator(), g = c.createGain();
    o.type = type; o.frequency.setValueAtTime(f, t); if (to) o.frequency.exponentialRampToValueAtTime(to, t + dur);
    g.gain.setValueAtTime(gain, t); g.gain.exponentialRampToValueAtTime(0.001, t + dur);
    o.connect(g).connect(out); o.start(t); o.stop(t + dur + 0.02);
  }
  hiss(t, dur, f, gain, { type = 'highpass', out = this.music, to } = {}) {
    const c = this.ctx, s = c.createBufferSource(), fl = c.createBiquadFilter(), g = c.createGain();
    s.buffer = this.noise; fl.type = type; fl.frequency.setValueAtTime(f, t); if (to) fl.frequency.exponentialRampToValueAtTime(to, t + dur);
    g.gain.setValueAtTime(gain, t); g.gain.exponentialRampToValueAtTime(0.001, t + dur);
    s.connect(fl).connect(g).connect(out); s.start(t, Math.random() * 0.5, dur + 0.02);
  }
  schedule() {
    const c = this.ctx;
    if (this.next < c.currentTime - 0.3) this.next = c.currentTime + 0.05; // tab was asleep
    while (this.next < c.currentTime + 0.14) {
      if (this.playing) this.beat(this.step, this.next);
      this.step = (this.step + 1) % 128; this.next += STEP;
    }
  }
  beat(n, t) {
    const i = n % 32, bar = Math.floor(n / 32), root = ROOTS[bar], q = n % 16;
    if (KICK[i] === 'x') this.tone(150, t, 0.2, { type: 'sine', gain: 0.95, to: 42 });
    if (SNARE[i] === 'x') { const g = q === 4 || q === 12 ? 0.5 : 0.18; this.hiss(t, 0.15, 1500, g); this.tone(210, t, 0.09, { type: 'triangle', gain: g, to: 130 }); }
    if (HAT[i] === 'x') this.hiss(t, 0.045, 7500, i % 4 === 2 ? 0.22 : 0.12);
    if (BASS[q] === 'x') this.tone(hz(root - 12 + (q === 11 ? 12 : 0)), t, 0.19, { type: 'sawtooth', gain: 0.42 });
    if (q === 0) for (const k of [0, 7, 10, 15]) this.tone(hz(root + 12 + k), t, STEP * 13, { type: 'sawtooth', gain: 0.055 });
    if ((this.hot || bar % 2 === 1) && LEAD[q]) this.tone(hz(root + 12 + LEAD[q]), t, 0.17, { type: 'square', gain: this.hot ? 0.15 : 0.08 });
    if (this.hot && i === 0) this.hiss(t, 0.7, 5000, 0.28);
  }
  /** Continuous sounds follow the ride. */
  ride({ v = 0, ground, grind, boost, crowd = 0, active }) {
    if (!this.ctx) return;
    const t = this.ctx.currentTime, set = (p, x) => p.setTargetAtTime(x, t, 0.08);
    set(this.wind.g, active ? Math.min(0.22, (v / 38) ** 2 * 0.2) : 0); set(this.wind.f, 380 + v * 24);
    set(this.grindL.g, active && grind ? 0.5 : 0); set(this.boostL.g, active && boost ? 0.45 : 0); set(this.crowd.g, crowd * 0.16);
    set(this.filter.frequency, !active ? 900 : this.hot ? 15000 : 4200);
    if (active && ground && v > 3 && t > this.tick) { this.tick = t + 1.6 / v; this.hiss(t, 0.012, 5200, 0.05, { out: this.master }); }
  }
  play(name) {
    if (!this.ctx) return;
    const t = this.ctx.currentTime, o = this.master, T = (f, d, dur, opt) => this.tone(f, t + d, dur, { out: o, ...opt });
    switch (name) {
      case 'jump': T(220, 0, 0.18, { type: 'triangle', gain: 0.3, to: 620 }); break;
      case 'land': T(120, 0, 0.16, { type: 'sine', gain: 0.6, to: 45 }); this.hiss(t, 0.12, 900, 0.25, { type: 'lowpass', out: o }); break;
      case 'trick': this.hiss(t, 0.22, 700, 0.3, { type: 'bandpass', to: 3500, out: o }); break;
      case 'token': T(hz(83), 0, 0.09, { gain: 0.1 }); T(hz(88), 0.06, 0.16, { gain: 0.1 }); break;
      case 'score': [76, 80, 83, 88].forEach((m, i) => T(hz(m), i * 0.055, 0.2, { gain: 0.11 })); break;
      case 'pad': T(180, 0, 0.45, { type: 'sawtooth', gain: 0.2, to: 900 }); break;
      case 'grind': T(1800, 0, 0.12, { type: 'square', gain: 0.1, to: 900 }); break;
      case 'bump': T(140, 0, 0.1, { type: 'square', gain: 0.18, to: 70 }); break;
      case 'bail': T(300, 0, 0.5, { type: 'sawtooth', gain: 0.22, to: 50 }); this.hiss(t, 0.5, 1400, 0.5, { type: 'lowpass', to: 200, out: o }); break;
      case 'cranked': [64, 68, 71, 76, 80, 83, 88].forEach((m, i) => T(hz(m), i * 0.05, 0.4, { type: 'sawtooth', gain: 0.12 })); this.hiss(t, 1.2, 3000, 0.35, { out: o }); break;
      case 'letter': [88, 92, 95].forEach((m, i) => T(hz(m), i * 0.07, 0.3, { gain: 0.12 })); break;
      case 'count': T(hz(69), 0, 0.2, { gain: 0.2 }); break;
      case 'go': T(hz(81), 0, 0.6, { gain: 0.24 }); this.hiss(t, 0.6, 2500, 0.3, { out: o }); break;
      case 'boom': T(90, 0, 0.5, { type: 'sine', gain: 0.4, to: 35 }); this.hiss(t, 0.7, 1800, 0.14, { type: 'lowpass', to: 200, out: o }); break;
      case 'ui': T(hz(76), 0, 0.07, { gain: 0.1 }); break;
    }
  }
}
