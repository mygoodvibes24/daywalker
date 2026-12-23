import test from 'node:test';
import assert from 'node:assert/strict';
import * as T from '../src/track.js';
import { Bike, NO_INPUT, WORD } from '../src/bike.js';
import { Rival } from '../src/ai.js';

const DT = 1 / 120;
const rng = (seed) => () => { seed = (seed * 16807) % 2147483647; return seed / 2147483647; };
function ride(brain, bike, max = 240) {
  const ev = {};
  let t = 0;
  for (; t < max && bike.s < T.FINISH; t += DT) {
    bike.step(DT, brain(DT, t));
    assert.ok([bike.s, bike.x, bike.y, bike.v].every(Number.isFinite), 'state stays finite');
    assert.ok(Math.abs(bike.x) <= T.halfWidth(bike.s) + 0.5, `stays on course, x=${bike.x} at ${bike.s}`);
    for (const e of bike.events) ev[e.type] = (ev[e.type] || 0) + 1;
    bike.events.length = 0;
  }
  return { t, ev };
}

test('rivals finish in a sensible time and score', () => {
  for (let i = 1; i <= 12; i++) {
    const b = new Bike(); const r = new Rival(b, { skill: i / 12, rand: rng(i * 977) });
    const { t, ev } = ride((dt) => r.think(dt), b);
    if (process.env.VERBOSE) console.log(i, t.toFixed(1), b.score, 'best', b.best, 'letters', b.letters, JSON.stringify(ev));
    assert.ok(b.s >= T.FINISH && t > 70 && t < 150, `time ${t}`);
    assert.ok(b.score > 5000);
  }
});

test('holding only pedal reaches the finish without a crash or accidental tricks', () => {
  const b = new Bike();
  const { t, ev } = ride(() => ({ ...NO_INPUT, y: 1 }), b);
  if (process.env.VERBOSE) console.log('pedal', t.toFixed(1), b.score, JSON.stringify(ev));
  assert.ok(b.s >= T.FINISH);
  assert.equal(ev.bail, undefined);
  assert.equal(ev.fall, undefined);
});

test('a newcomer who touches nothing still gets across the canyon', () => {
  const b = new Bike();
  const { ev } = ride(() => NO_INPUT, b);
  assert.ok(b.s >= T.FINISH);
  assert.equal(ev.fall, undefined);
});

const launch = () => { const b = new Bike(1200); b.v = 35; b.state = 'air'; b.y += 25; b.vy = 12; b.airDur = b.eta = b.predict(); return b; };

test('landing in the middle of a trick is a bail, letting go first scores', () => {
  let b = launch();
  while (b.state === 'air') b.step(DT, { ...NO_INPUT, trick: 1 });
  assert.equal(b.state, 'bail'); assert.equal(b.best, 0);
  b = launch();
  while (b.state === 'air') b.step(DT, { ...NO_INPUT, trick: b.eta > 0.6 ? 1 : -1 });
  assert.equal(b.state, 'ground'); assert.ok(b.best > 500);
});

test('landing upside down is a bail', () => {
  const b = launch();
  while (b.state === 'air') { b.step(DT, NO_INPUT); b.flip.a = Math.PI; }
  assert.equal(b.state, 'bail');
});

test('full meter goes cranked, and seven landed ubers give endless boost', () => {
  const b = launch();
  b.addBoost(100);
  assert.ok(b.isCranked);
  for (let i = 0; i < WORD.length; i++) {
    b.cranked = 12; b.place(980, 0, 30); b.state = 'air'; b.y += 25; b.vy = 12; b.airDur = b.eta = b.predict();
    while (b.state !== 'ground') b.step(DT, { ...NO_INPUT, trick: b.eta > 0.6 && b.state === 'air' ? 0 : -1 });
  }
  assert.ok(b.endless);
  b.cranked = 0;
  assert.ok(b.isCranked);
});

test('rails catch a rider who steers onto them', () => {
  const r = T.RAILS[0], b = new Bike(r.s - 10, r.x);
  b.v = 28; let ground = false;
  for (let t = 0; t < 1.2; t += DT) { b.step(DT, NO_INPUT); ground ||= b.state === 'grind'; }
  assert.ok(ground);
});
