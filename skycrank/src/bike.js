// Bike physics, tricks and scoring. Pure logic: main.js drives it, view code reads it.
import * as T from './track.js';

export const G = 15.5;
const STICK = 48; // how hard the tyres hug the ground before a crest throws you
const TAU = Math.PI * 2;
const DEG = Math.PI / 180;
const clamp = (v, a, b) => (v < a ? a : v > b ? b : v);
const toward = (v, t, d) => (v < t ? Math.min(t, v + d) : Math.max(t, v - d));

export const TRICKS = [
  { name: 'TAILWHIP', base: 400, rate: 900, uber: { name: 'HELICOPTER', base: 1200, rate: 1600 } },
  { name: 'SUPERMAN', base: 500, rate: 1000, uber: { name: 'MAGIC CARPET', base: 1300, rate: 1700 } },
  { name: 'NO HANDER', base: 350, rate: 850, uber: { name: 'ROCKET RODEO', base: 1400, rate: 1800 } },
];
export const WORD = 'CRANKED';
export const CRANK_TIME = 12;
export const NO_INPUT = { x: 0, y: 0, jump: false, boost: false, trick: -1 };

/** Rotation on one axis: spins while held, then settles on the nearest landable angle. */
class Spinner {
  constructor(unit, rate) { this.unit = unit; this.rate = rate; this.reset(); }
  reset() { this.a = 0; this.v = 0; this.goal = null; }
  step(dt, dir) {
    if (dir) {
      this.goal = null;
      this.v = toward(this.v, dir * this.rate, this.rate * 6 * dt);
      this.a += this.v * dt;
      return;
    }
    if (this.goal === null) {
      const turns = this.a / this.unit, sign = Math.sign(this.v);
      const past = sign >= 0 ? turns - Math.floor(turns) : Math.ceil(turns) - turns;
      // carry on in the same direction once a third of the way round
      if (!sign || past < 1e-6) this.goal = Math.round(turns) * this.unit;
      else if (past > 0.33) this.goal = (sign > 0 ? Math.ceil(turns) : Math.floor(turns)) * this.unit;
      else this.goal = (sign > 0 ? Math.floor(turns) : Math.ceil(turns)) * this.unit;
    }
    this.v = 0;
    this.a = toward(this.a, this.goal, this.rate * dt);
  }
  get error() { return Math.abs(this.a - Math.round(this.a / this.unit) * this.unit); }
}

export class Bike {
  constructor(s = T.START, x = 0) {
    this.speedMul = 1;
    this.events = [];
    this.spin = new Spinner(Math.PI, 6.9);
    this.flip = new Spinner(TAU, 5.9);
    this.score = 0; this.best = 0; this.boost = 30;
    this.cranked = 0; this.letters = 0; this.boosting = false;
    this.tokens = new Set();
    this.place(s, x, 0);
  }
  place(s, x, v) {
    this.s = s; this.x = x; this.v = v; this.yaw = 0;
    this.y = T.baseY(s, x);
    this.state = 'ground';
    this.pitch = Math.atan(T.baseY(s + 1, x) - T.baseY(s, x));
    this.vy = this.groundVy();
    this.charge = 0; this.airTime = 0; this.eta = 0; this.airDur = 0;
    this.trick = -1; this.trickAmt = 0; this.trickHeld = 0; this.uber = false;
    this.latchX = 0; this.latchY = 0; this.latchT = -1; this.trickOff = 0;
    this.rail = null; this.railCool = 0; this.bailT = 0; this.squash = 0; this.revert = 0; this.lean = 0;
    this.spin.reset(); this.flip.reset(); this.clearCombo();
  }
  /** Vertical speed that follows the hill at the current pace. */
  groundVy() { return (T.baseY(this.s + 1, this.x) - T.baseY(this.s, this.x)) * this.v; }
  clearCombo() { this.combo = { items: [], names: new Set(), pts: 0, ubers: 0, grind: 0 }; }
  get endless() { return this.letters >= WORD.length; }
  get isCranked() { return this.cranked > 0 || this.endless; }
  get mult() { return Math.min(10, Math.max(1, this.combo.names.size)); }
  emit(type, data) { this.events.push({ type, ...data }); }
  add(name, pts) { this.combo.items.push(name); this.combo.names.add(name); this.combo.pts += pts; }

  /** Seconds until this trajectory meets the ground. */
  predict() {
    let { s, y, vy } = this;
    const h = 1 / 30;
    for (let t = h; t < 7; t += h) {
      s += this.v * h; vy -= G * h; y += vy * h;
      if (y <= T.surface(s, this.x, y - vy * h).y) return t;
    }
    return 7;
  }

  step(dt, inp) {
    this.squash = Math.max(0, this.squash - dt * 3);
    this.revert = toward(this.revert, 0, dt * 9);
    this.railCool -= dt;
    if (this.cranked > 0) {
      this.cranked -= dt;
      if (this.cranked <= 0 && !this.endless) { this.cranked = 0; this.boost = 20; this.emit('crankEnd'); }
    }
    if (this.state === 'bail') return this.stepBail(dt);

    this.boosting = inp.boost && (this.isCranked || this.boost > 0);
    if (this.boosting && !this.isCranked) this.boost = Math.max(0, this.boost - 20 * dt);

    if (this.state === 'ground') this.stepGround(dt, inp);
    else if (this.state === 'air') this.stepAir(dt, inp);
    else this.stepGrind(dt, inp);

    // side barriers
    const lim = T.halfWidth(this.s) - 0.7;
    if (Math.abs(this.x) > lim && !this.rail) {
      if (Math.abs(this.yaw) > 0.2) { this.v *= 0.94; this.emit('bump'); }
      this.x = clamp(this.x, -lim, lim);
      this.yaw *= -0.35;
    }
    // chasm
    if (T.inGap(this.s) && this.y < T.baseY(this.s, this.x) - 14) this.fall();
    this.collect();
  }

  fall() {
    this.clearCombo();
    this.boost = Math.max(0, this.boost - 15);
    this.place(T.GAP.s1 + 6, 0, 10);
    this.emit('fall');
  }
  reset() { this.place(T.inGap(this.s) ? T.GAP.s1 + 6 : this.s, 0, 12); }

  travel(dt, curveFollow) {
    const k = T.curvature(this.s);
    const ds = (this.v * Math.cos(this.yaw) * dt) / (1 - this.x * k);
    this.s += ds;
    this.x += this.v * Math.sin(this.yaw) * dt;
    this.yaw -= k * ds * (1 - curveFollow);
    return k;
  }

  drive(dt, inp, slope) {
    let target = 21.5;
    if (inp.y > 0) target = 26.5;
    if (inp.y < 0) target = 9;
    if (this.boosting) target = 37;
    target = (target - slope * 9) * this.speedMul;
    const rate = this.boosting ? 1.7 : inp.y < 0 ? 1.6 : this.v > target ? 0.35 : 0.75;
    this.v += (target - this.v) * rate * dt;
  }

  stepGround(dt, inp) {
    const slope = Math.tan(this.pitch);
    this.drive(dt, inp, slope);
    this.yaw += (inp.x * 0.42 - this.yaw) * Math.min(1, 5.5 * dt);
    this.lean += (inp.x * 0.4 - this.lean) * Math.min(1, 8 * dt);
    const k = this.travel(dt, 0.85);
    this.x -= k * this.v * this.v * 0.3 * dt; // turns push you wide

    // Preload, then pop on release
    let pop = 0;
    if (inp.jump) this.charge = Math.min(1, this.charge + dt * 2.2);
    else if (this.charge > 0) { pop = 3.4 + 5.2 * this.charge; this.charge = 0; }

    const g = T.surface(this.s, this.x, this.y);
    if (g.blocked) this.x += Math.sign(this.x - g.blocked.x || 1) * 6 * dt;
    const free = this.y + this.vy * dt - STICK * dt * dt;
    if (pop || g.y < free) {
      // flew off a lip while still holding jump: take the pop anyway
      if (!pop && this.charge > 0.1) { pop = 2.5 + 4 * this.charge; this.charge = 0; }
      this.y += this.vy * dt;
      this.takeoff(this.vy + pop, inp, pop > 0);
      return;
    }
    const vy = (g.y - this.y) / dt;
    this.vy = clamp(vy, -60, 60);
    this.y = g.y;
    this.pitch += (Math.atan2(vy, Math.max(this.v, 4)) - this.pitch) * Math.min(1, 22 * dt);

    for (const p of T.PADS) {
      if (Math.abs(this.s - p.s) < T.PAD_L / 2 && Math.abs(this.x - p.x) < T.PAD_W / 2 && this.v < 36) {
        this.v = 38; this.emit('pad');
      }
    }
    this.tryRail();
  }

  takeoff(vy, inp, popped) {
    this.state = 'air';
    this.vy = vy;
    this.airTime = 0;
    this.spin.reset(); this.flip.reset(); this.revert = 0;
    this.eta = this.airDur = this.predict();
    // Keys still held from riding must be re-pressed, except steering into a big jump.
    this.latchX = popped && this.airDur > 1 ? 0 : Math.sign(inp.x);
    this.latchY = Math.sign(inp.y);
    this.emit('takeoff', { dur: this.airDur, popped });
  }

  stepAir(dt, inp) {
    this.airTime += dt; this.eta -= dt;
    if (Math.sign(inp.x) !== this.latchX) this.latchX = 0;
    if (Math.sign(inp.y) !== this.latchY) this.latchY = 0;
    this.spin.step(dt, this.latchX ? 0 : Math.sign(inp.x));
    this.flip.step(dt, this.latchY ? 0 : -Math.sign(inp.y)); // up = front flip = negative
    this.stepTrick(dt, inp.trick);
    if (this.boosting && this.v < 37 * this.speedMul) this.v += 9 * dt;
    this.travel(dt, 0.6);
    this.x += inp.x * 1.6 * dt;
    this.lean *= 1 - Math.min(1, 4 * dt);
    this.vy -= G * dt;
    const prev = this.y;
    this.y += this.vy * dt;
    const g = T.surface(this.s, this.x, prev);
    const ahead = Math.atan(T.baseY(this.s + 2, this.x) - T.baseY(this.s + 1, this.x));
    this.pitch += (ahead - this.pitch) * Math.min(1, 1.6 * dt);
    if (this.tryRail()) return;
    if (this.y <= g.y) { this.y = g.y; this.land(); }
  }

  stepTrick(dt, id) {
    if (this.trick < 0 && id >= 0 && this.airTime > 0.08) {
      this.trick = id; this.trickHeld = 0; this.trickAmt = 0; this.uber = this.isCranked;
      this.emit('trick', { uber: this.uber });
    }
    if (this.trick < 0) return;
    if (id === this.trick) {
      this.trickHeld += dt;
      this.trickAmt = Math.min(1, this.trickAmt + dt * 5);
    } else {
      this.trickAmt -= dt * 5;
      if (this.trickAmt <= 0) this.endTrick();
    }
  }
  endTrick() {
    if (this.trick >= 0 && this.trickHeld > 0.12) {
      const t = this.uber ? TRICKS[this.trick].uber : TRICKS[this.trick];
      this.add(t.name, Math.round(t.base + t.rate * this.trickHeld));
      if (this.uber) this.combo.ubers++;
    }
    this.trick = -1; this.trickAmt = 0; this.uber = false;
  }

  /** Turn the rotation done so far into named tricks. */
  bankAir() {
    this.endTrick();
    const halves = Math.round(Math.abs(this.spin.a) / Math.PI);
    if (halves) this.add(`${halves * 180} SPIN`, 300 * halves + 150 * halves * (halves - 1));
    const flips = Math.round(Math.abs(this.flip.a) / TAU);
    if (flips) {
      const pre = ['', '', 'DOUBLE ', 'TRIPLE '][flips] ?? `${flips}X `;
      this.add(pre + (this.flip.a > 0 ? 'BACKFLIP' : 'FRONT FLIP'), 1000 * flips + 500 * flips * (flips - 1));
    }
    if (this.airTime > 1.8) this.add('BIG AIR', Math.round(this.airTime * 250));
    this.revert = this.spin.a - Math.round(this.spin.a / TAU) * TAU;
    this.spin.reset(); this.flip.reset();
  }

  land() {
    const err = Math.max(this.flip.error, this.spin.error);
    const ahead = T.surface(this.s + 0.3, this.x, this.y + 0.3).y - this.y;
    this.vy = T.inGap(this.s) ? 0 : clamp((ahead / 0.3) * this.v, -30, 30);
    if (err > 58 * DEG || this.trickAmt > 0.6) return this.bail();
    this.bankAir();
    this.state = 'ground';
    this.squash = clamp(this.airTime * 0.6, 0.15, 1);
    this.lean = 0;
    const total = this.combo.pts * this.mult;
    const quality = err > 24 * DEG ? 'SKETCHY' : 'CLEAN!';
    if (quality === 'SKETCHY') this.v *= 0.85;
    else if (total) this.v = Math.min(39, this.v + 1.5);
    this.emit('land', { air: this.airTime, quality });
    this.cashIn(quality === 'SKETCHY' ? 0.6 : 1);
  }

  cashIn(factor = 1) {
    const { items, pts, ubers } = this.combo;
    const mult = this.mult;
    const total = Math.round((pts * mult * factor) / 10) * 10;
    this.clearCombo();
    if (!total) return;
    this.score += total; this.best = Math.max(this.best, total);
    this.emit('score', { total, mult, items });
    if (ubers && !this.endless) {
      this.letters = Math.min(WORD.length, this.letters + ubers);
      this.emit(this.endless ? 'endless' : 'letter');
    }
    this.addBoost(6 + Math.min(34, total / 260));
  }
  addBoost(n) {
    if (this.isCranked) { if (!this.endless) this.cranked = Math.min(CRANK_TIME, this.cranked + n * 0.08); return; }
    this.boost = Math.min(100, this.boost + n);
    if (this.boost >= 100) { this.cranked = CRANK_TIME; this.emit('cranked'); }
  }

  tryRail() {
    if (this.railCool > 0) return false;
    for (const r of T.RAILS) {
      if (this.s < r.s || this.s > r.s + r.len - 3) continue;
      const air = this.state === 'air';
      if (Math.abs(this.x - r.x) > (air ? 1.5 : 1)) continue;
      const dy = this.y - T.railY(r, this.s);
      if (air ? this.vy > 3 || dy > 0.5 || dy < -0.9 : this.s > r.s + 4 || Math.abs(dy) > 1.2) continue;
      if (air) {
        if (this.trickAmt > 0.6) continue;
        this.bankAir();
      }
      this.rail = r; this.state = 'grind'; this.charge = 0; this.combo.grind = 0; this.yaw = 0;
      this.emit('grind');
      return true;
    }
    return false;
  }

  stepGrind(dt, inp) {
    const r = this.rail;
    this.drive(dt, { ...inp, y: Math.max(0, inp.y) }, -0.1);
    this.s += this.v * dt;
    this.x += (r.x - this.x) * Math.min(1, 14 * dt);
    const y = T.railY(r, this.s);
    this.vy = clamp((y - this.y) / dt, -14, 6);
    this.y = y;
    this.pitch += (Math.atan(T.railY(r, this.s + 1) - y) - this.pitch) * Math.min(1, 12 * dt);
    this.lean += (inp.x * 0.25 - this.lean) * Math.min(1, 8 * dt);
    this.combo.grind += dt;
    let pop = 0;
    if (inp.jump) this.charge = Math.min(1, this.charge + dt * 2.2);
    else if (this.charge > 0) { pop = 4 + 5 * this.charge; this.charge = 0; }
    if (pop || this.s > r.s + r.len - 0.5) {
      this.add('GRIND', Math.round(300 + this.combo.grind * 900));
      this.rail = null; this.railCool = 0.35; this.charge = 0;
      this.yaw = pop ? inp.x * 0.25 : 0;
      this.takeoff(this.vy + (pop || 4.5), inp, true);
    }
  }

  bail() {
    this.state = 'bail'; this.bailT = 1.5; this.boosting = false;
    this.trick = -1; this.trickAmt = 0; this.charge = 0;
    this.spin.reset(); this.flip.reset(); this.clearCombo();
    if (!this.isCranked) this.boost = Math.max(0, this.boost - 18);
    this.emit('bail');
  }
  stepBail(dt) {
    this.bailT -= dt;
    this.v = Math.max(5, this.v - this.v * 1.6 * dt);
    this.travel(dt, 1);
    const lim = T.halfWidth(this.s) - 0.7;
    this.x = clamp(this.x, -lim, lim);
    if (T.inGap(this.s)) return this.fall();
    this.y = T.surface(this.s, this.x, this.y).y;
    if (this.bailT <= 0) {
      this.state = 'ground'; this.v = 15; this.vy = this.groundVy(); this.yaw = 0; this.lean = 0;
      this.pitch = Math.atan(T.baseY(this.s + 1, this.x) - T.baseY(this.s, this.x));
      this.emit('remount');
    }
  }

  collect() {
    for (let i = 0; i < T.TOKENS.length; i++) {
      const t = T.TOKENS[i];
      if (Math.abs(t.s - this.s) < 2 && Math.abs(t.x - this.x) < 2 && Math.abs(t.y - this.y - 1) < 2.8 && !this.tokens.has(i)) {
        this.tokens.add(i);
        this.score += 250;
        this.addBoost(3);
        this.emit('token', { i });
      }
    }
  }
}
