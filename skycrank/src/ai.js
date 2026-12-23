// Rival brain: presses the same buttons a player does.
import * as T from './track.js';

const LINES = [
  ...T.RAMPS.filter((r) => !r.table).map((r) => ({ s: r.s, x: r.x, lip: r.s + r.len })),
  ...T.RAILS.filter((r) => r.h < 3).map((r) => ({ s: r.s, x: r.x })),
].sort((a, b) => a.s - b.s);

export class Rival {
  constructor(bike, { skill = 0.7, rand = Math.random } = {}) {
    this.bike = bike; this.skill = skill; this.rand = rand;
    this.inp = { x: 0, y: 1, jump: false, boost: false, trick: -1 };
    this.next = null; this.tx = bike.x; this.plan = null; this.boostT = 0;
  }
  think(dt) {
    const { bike: b, inp, rand } = this;
    inp.jump = false; inp.trick = -1; inp.x = 0; inp.y = 1;
    if (b.state === 'air') {
      if (!this.plan) this.plan = this.makePlan(b);
      const p = this.plan;
      inp.y = 0;
      if (b.airTime > 0.05) {
        if (Math.abs(b.spin.a) < p.spin && b.eta > 0.25) inp.x = p.dir;
        if (Math.abs(b.flip.a) < p.flip && b.eta > 0.3) inp.y = p.fdir;
        if (b.eta > p.hold && p.trick >= 0) inp.trick = p.trick;
      }
    } else {
      this.plan = null;
      if (!this.next || b.s > this.next.s) {
        const near = LINES.filter((l) => l.s > b.s + 20);
        const first = near[0];
        const choices = first ? near.filter((l) => l.s < first.s + 25) : [];
        this.next = choices[Math.floor(rand() * choices.length)] || { s: 1e9, x: 0 };
        this.tx = this.next.x + (rand() - 0.5) * 1.4;
      }
      inp.x = Math.max(-1, Math.min(1, (this.tx - b.x) * 0.35));
      if (Math.abs(inp.x) < 0.06) inp.x = 0;
      // preload up the ramp, let go near the lip
      const r = T.RAMPS.find((q) => !q.table && b.s > q.s - 4 && b.s < q.s + q.len && Math.abs(b.x - q.x) < q.w / 2);
      if (r && b.s < r.s + r.len - 1.5) inp.jump = true;
    }
    this.boostT -= dt;
    if (this.boostT < -2 && b.boost > 35 && rand() < dt * 0.8) this.boostT = 1.2;
    const run = b.s > T.GAP.s0 - 160 && b.s < T.GAP.s0;
    inp.boost = this.boostT > 0 || b.isCranked || run;
    return inp;
  }
  makePlan(b) {
    const { rand, skill } = this;
    const usable = b.airDur - 0.35;
    const p = { spin: 0, flip: 0, dir: rand() < 0.5 ? 1 : -1, fdir: rand() < 0.6 ? -1 : 1, trick: -1, hold: 0.4 };
    if (usable < 0.6) return p;
    const go = 0.4 + skill * 0.6;
    if (rand() < go) {
      const halves = Math.floor((usable * 6.3) / Math.PI);
      p.spin = Math.max(0, Math.ceil(halves * (0.5 + rand() * 0.5)) * Math.PI - 0.5);
    }
    if (usable > 1.15 && rand() < go * 0.6) p.flip = Math.floor((usable * 5.4) / (Math.PI * 2)) * Math.PI * 2 - 0.6;
    if (rand() < go) p.trick = Math.floor(rand() * 3);
    if (rand() > 0.88 + skill * 0.12) p.hold = -1; // held too long: bail
    return p;
  }
}
