import * as THREE from '../vendor/three.module.js';
import * as T from './track.js';
import { Bike, WORD, CRANK_TIME, NO_INPUT } from './bike.js';
import { Rival } from './ai.js';
import { ROSTER } from './roster.js';
import { RiderView } from './riderview.js';
import { buildWorld } from './world.js';
import { Particles, Trail, Marker, SpeedLines, PARTY } from './fx.js';
import { Sound } from './audio.js';
import { Input } from './input.js';

const $ = (id) => document.getElementById(id);
const DT = 1 / 120, ATTACK_TIME = 150;
const ATTACK_MEDALS = [[400000, 'GOLD MEDAL'], [200000, 'SILVER MEDAL'], [75000, 'BRONZE MEDAL']];
const calm = matchMedia('(prefers-reduced-motion: reduce)').matches;
const ord = (n) => n + (['th', 'st', 'nd', 'rd'][n] || 'th');
const clock = (t) => `${Math.floor(t / 60)}:${(t % 60).toFixed(1).padStart(4, '0')}`;
const num = (n) => Math.round(n).toLocaleString('en-US');

const save = { rider: 0, race: 0, raceTime: 0, attack: 0, seen: false };
try { Object.assign(save, JSON.parse(localStorage.getItem('skycrank') || '{}')); } catch { /* storage unavailable */ }
const store = () => { try { localStorage.setItem('skycrank', JSON.stringify(save)); } catch { /* fine without it */ } };
if (!ROSTER[save.rider]) save.rider = 0;

let renderer;
try { renderer = new THREE.WebGLRenderer({ canvas: $('view'), antialias: true, powerPreference: 'high-performance' }); } catch (e) { $('fail').hidden = false; $('menu').hidden = true; throw e; }
renderer.shadowMap.enabled = true; renderer.shadowMap.type = THREE.PCFShadowMap;
renderer.toneMapping = THREE.ACESFilmicToneMapping; renderer.toneMappingExposure = 1.12;
const scene = new THREE.Scene(), camera = new THREE.PerspectiveCamera(66, 1, 0.1, 3200);
scene.add(camera);
let pixel = Math.min(devicePixelRatio || 1, 2);
function resize() {
  const w = innerWidth || 1, h = innerHeight || 1;
  renderer.setPixelRatio(pixel); renderer.setSize(w, h, false); camera.aspect = w / h; camera.updateProjectionMatrix();
}
addEventListener('resize', resize); resize();

const world = buildWorld(scene), parts = new Particles(scene), lines = new SpeedLines(camera), sound = new Sound();
const game = { state: 'menu', mode: 'race', time: 0, clock: 0, racers: [], player: null, shake: 0, crowd: 0, finished: [], count: 0 };
const input = new Input({ onAction, touchRoot: $('touch') });

// ---------- line-up ----------
function clearRacers() {
  for (const r of game.racers) { scene.remove(r.view.root); r.trail.dispose(scene); r.marker.dispose(scene); }
  game.racers = [];
}
function addRacer(look, s, x, brain) {
  const bike = new Bike(s, x), view = new RiderView(look), color = look.bike;
  scene.add(view.root);
  const r = { look, bike, view, trail: new Trail(scene, color), marker: new Marker(scene, 0xffd23c), brain: brain ? new Rival(bike, { skill: look.skill }) : null, done: 0 };
  game.racers.push(r); return r;
}
function lineUp(mode) {
  clearRacers();
  game.player = addRacer(ROSTER[save.rider], T.START, 0, false);
  if (mode === 'race') {
    const lanes = [-6, -3.6, 3.6, 6, 1.9]; let i = 0;
    ROSTER.forEach((look, k) => { if (k !== save.rider) { addRacer(look, T.START + (i % 2 ? 1.4 : -0.6) - (i === 4 ? 2.4 : 0), lanes[i], true); i++; } });
  }
  document.querySelectorAll('.bar i:not(#me)').forEach((e) => e.remove());
  for (const r of game.racers) {
    if (r === game.player) r.dot = $('me');
    else { r.dot = document.createElement('i'); $('me').parentElement.append(r.dot); }
    r.dot.style.background = '#' + r.look.jersey.toString(16).padStart(6, '0');
  }
}

// ---------- screens ----------
const screens = ['menu', 'pause', 'results'];
function show(id) { for (const s of screens) $(s).hidden = s !== id; }
function toMenu() {
  game.state = 'menu'; input.enabled = false; show('menu'); $('hud').hidden = true; $('touch').hidden = true;
  sound.playing = true; sound.hot = false;
  $('bestrace').textContent = save.race ? `Best: ${ord(save.race)}, ${clock(save.raceTime)}` : 'First to the bottom wins';
  $('bestattack').textContent = save.attack ? `Best: ${num(save.attack)}` : 'Biggest score wins';
  lineUp('solo'); showRider();
}
function showRider() { const r = ROSTER[save.rider]; $('rname').textContent = r.name; $('rline').textContent = r.line; }
function cycle(d) { save.rider = (save.rider + d + ROSTER.length) % ROSTER.length; store(); sound.unlock(); sound.play('ui'); lineUp('solo'); showRider(); }
function start(mode) {
  sound.unlock(); sound.playing = true; sound.hot = false;
  Object.assign(game, { mode, state: 'count', count: 3.6, lastCount: 4, time: 0, finished: [], shake: 0, endT: 0, tip: 0, tipT: 0 });
  lineUp(mode); show(null);
  $('hud').hidden = false; $('touch').hidden = !input.touch; document.body.classList.toggle('touch', input.touch);
  $('call').className = ''; $('tip').textContent = ''; ui.moves = ''; $('moves').replaceChildren(); $('mult').textContent = '';
  input.clear(); input.enabled = true; camS = null; document.activeElement?.blur?.();
}
function onAction(a) {
  if (a === 'mute') return sound.setMuted(!sound.muted);
  if (a === 'pause' && game.state === 'paused') return resume();
  if ((a === 'pause' || a === 'blur') && (game.state === 'ride' || game.state === 'count')) {
    game.back = game.state; game.state = 'paused'; input.enabled = false; input.clear(); sound.playing = false; show('pause'); $('touch').hidden = true; $('resume').focus();
  }
  if (a === 'reset' && game.state === 'ride' && !game.player.done) { game.player.bike.reset(); camS = null; }
}
function resume() { game.state = game.back; input.enabled = true; sound.playing = true; show(null); $('touch').hidden = !input.touch; document.activeElement?.blur?.(); }
$('race').onclick = () => start('race'); $('attack').onclick = () => start('attack');
$('again').onclick = $('restart').onclick = () => start(game.mode);
$('resume').onclick = resume; $('quit').onclick = $('tomenu').onclick = toMenu; $('tpause').onclick = () => onAction('pause');
$('prev').onclick = () => cycle(-1); $('next').onclick = () => cycle(1);
addEventListener('keydown', (e) => {
  if (game.state !== 'menu') return;
  if (e.code === 'ArrowLeft') cycle(-1); if (e.code === 'ArrowRight') cycle(1);
});
document.addEventListener('visibilitychange', () => { if (document.hidden) onAction('blur'); });

function call(text, sub = '', color = '#fff') {
  const c = $('call'); c.className = ''; void c.offsetWidth;
  c.textContent = text; c.style.color = color;
  if (sub) { const s = document.createElement('small'); s.textContent = sub; c.append(s); }
  c.className = 'show';
}

// ---------- results ----------
function finish(timeUp = false) {
  const me = game.player;
  if (me.done) return;
  if (me.bike.state === 'air' && !timeUp) { me.bike.bankAir(); me.bike.cashIn(); }
  me.done = game.time; me.score = me.bike.score; game.endT = 3.2; me.place = rank(me);
  call(timeUp ? 'TIME!' : 'FINISH!', '', '#ffd23c'); sound.play('go'); game.crowd = 1;
}
function rank(r) { return 1 + game.racers.filter((o) => o !== r && (o.done ? !r.done || o.done < r.done : !r.done && o.bike.s > r.bike.s)).length; }
function results() {
  const me = game.player;
  game.state = 'results'; input.enabled = false; $('hud').hidden = true; $('touch').hidden = true; show('results'); sound.hot = false;
  let medal, rows, best = false;
  if (game.mode === 'race') {
    medal = [, 'GOLD MEDAL', 'SILVER MEDAL', 'BRONZE MEDAL'][me.place] || `${ord(me.place)} PLACE`;
    // riders still on the hill get an estimate from the distance left
    const est = (r) => r.done || game.time + (T.FINISH - r.bike.s) / 30;
    rows = [...game.racers].sort((a, b) => est(a) - est(b)).map((r, i) => [ord(i + 1), r === me ? `${r.look.name} (you)` : r.look.name, clock(est(r)), r === me]);
    if (!save.race || me.place < save.race || (me.place === save.race && me.done < save.raceTime)) { save.race = me.place; save.raceTime = me.done; }
    rows.push(['', 'Your trick score', num(me.score), false]);
  } else {
    medal = ATTACK_MEDALS.find(([n]) => me.score >= n)?.[1] || `BRONZE AT ${num(ATTACK_MEDALS[2][0])}`;
    if (me.score > save.attack) { save.attack = me.score; best = true; }
    rows = [['', best ? 'Score (new best!)' : 'Score', num(me.score)], ['', 'Best combo', num(me.bike.best)], ['', 'Time', clock(me.done)], ['', 'Letters', `${me.bike.letters} / 7`]];
  }
  save.seen = true; store();
  $('medal').textContent = medal;
  $('table').replaceChildren(...rows.map(([a, b, c, you]) => {
    const tr = document.createElement('tr'); if (you) tr.className = 'you';
    for (const v of [a, b, c]) { const td = document.createElement('td'); td.textContent = v; tr.append(td); }
    return tr;
  }));
  $('again').focus();
}

// ---------- simulation ----------
const tmp = new THREE.Vector3(), tmp2 = new THREE.Vector3(), right = new THREE.Vector3();
const at = (b, up = 0) => T.toWorld(b.s, b.x, b.y + up, tmp);
const forward = (b, k) => { const h = T.heading(b.s) + b.yaw; return tmp2.set(Math.sin(h) * b.v * k, 1.5, -Math.cos(h) * b.v * k); };

function step() {
  const me = game.player;
  game.time += DT;
  for (const r of game.racers) {
    let inp;
    if (r.brain) {
      // keep the pack in sight without letting it feel glued to you
      const gap = r.bike.s - me.bike.s;
      const pace = 0.9 + r.look.skill * 0.1;
      r.bike.speedMul = me.done ? 1 : pace * (1 - Math.max(-0.1, Math.min(0.13, gap / 900)));
      inp = r.brain.think(DT);
    } else if (r.done) inp = { ...NO_INPUT, y: r.bike.state === 'ground' ? -0.5 : 0 };
    else inp = r.inp;
    if (r.done && r.brain) inp = { ...NO_INPUT, y: -0.5 };
    r.bike.step(DT, inp);
    if (r.bike.s > T.LENGTH - 45) { r.bike.v *= 0.96; r.bike.s = Math.min(r.bike.s, T.LENGTH - 12); }
    if (!r.done && r.bike.s >= T.FINISH) { if (r === me) finish(); else r.done = game.time; }
    for (const e of r.bike.events) react(r, e);
    r.bike.events.length = 0;
  }
  // shoulder to shoulder
  const rs = game.racers;
  for (let i = 0; i < rs.length; i++) for (let j = i + 1; j < rs.length; j++) {
    const a = rs[i].bike, b = rs[j].bike, dx = b.x - a.x;
    if (Math.abs(a.s - b.s) < 1.5 && Math.abs(dx) < 0.95 && Math.abs(a.y - b.y) < 1.4 && !a.rail && !b.rail && game.time > 1) {
      const push = (0.95 - Math.abs(dx)) * 5 * DT * (dx < 0 ? -1 : 1);
      a.x -= push; b.x += push;
    }
  }
  if (game.mode === 'attack' && !me.done && game.time >= ATTACK_TIME) finish(true);
}

function react(r, e) {
  const b = r.bike, mine = r === game.player;
  if (e.type === 'takeoff' && mine && e.dur > 0.5) sound.play('jump');
  if (e.type === 'land') {
    if (e.air > 0.35) parts.emit(at(b, 0.1), { n: mine ? 16 : 7, color: T.zoneAt(b.s) > 2 ? 0xc9b8ff : 0xffcf9a, spread: 3.4, vel: forward(b, 0.35), size: 0.16, g: 5 });
    if (mine && e.air > 0.35) { sound.play('land'); game.shake = Math.min(0.5, e.air * 0.14); }
  }
  if (e.type === 'bail') parts.emit(at(b, 0.5), { n: 26, color: [0xffcf9a, 0xffffff], spread: 6, size: 0.2, g: 8 });
  if (e.type === 'cranked') { parts.emit(at(b, 1), { n: 60, color: PARTY, spread: 9, vel: forward(b, 0.9), size: 0.2, life: 1.3 }); }
  if (!mine || r.done && e.type !== 'score') return;
  switch (e.type) {
    case 'land': r.quality = e.quality; break;
    case 'score':
      if (e.total >= 1000) {
        call(r.quality || 'NICE!', `+${num(e.total)}`, r.quality === 'SKETCHY' ? '#ffb27a' : '#19e3d2'); sound.play('score');
        parts.emit(at(b, 1), { n: Math.min(70, 12 + e.total / 300), color: PARTY, spread: 7, vel: forward(b, 0.95), size: 0.17, life: 1.2 });
        if (e.total > 15000) { game.crowd = 1; boom(b); }
      }
      break;
    case 'trick': sound.play('trick'); if (e.uber) { game.crowd = 1; parts.emit(at(b, 1), { n: 24, color: PARTY, spread: 6, vel: forward(b, 1), life: 1 }); } break;
    case 'token': sound.play('token'); T.toWorld(T.TOKENS[e.i].s, T.TOKENS[e.i].x, T.TOKENS[e.i].y, tmp); parts.emit(tmp, { n: 9, color: 0xffd23c, spread: 5, vel: forward(b, 0.8), g: 3 }); break;
    case 'pad': sound.play('pad'); game.shake = 0.12; break;
    case 'grind': sound.play('grind'); break;
    case 'bump': sound.play('bump'); game.shake = 0.12; break;
    case 'bail': call('BAIL!', '', '#ff5a5a'); sound.play('bail'); game.shake = 0.6; break;
    case 'fall': call('LONG WAY DOWN', '', '#ff5a5a'); sound.play('bail'); camS = null; break;
    case 'cranked': call('CRANKED!', 'UBER TRICKS UNLOCKED', '#ffd23c'); sound.play('cranked'); game.crowd = 1; break;
    case 'letter': sound.play('letter'); break;
    case 'endless': call('ENDLESS BOOST!', 'C-R-A-N-K-E-D', '#ffd23c'); sound.play('cranked'); game.crowd = 1; break;
  }
}
/** Firework over the course ahead. */
function boom(b, ahead = 60) {
  const s = Math.min(T.LENGTH - 5, b.s + ahead + Math.random() * 60), x = (Math.random() - 0.5) * 60;
  T.toWorld(s, x, T.baseY(s, 0) + 26 + Math.random() * 16, tmp);
  parts.emit(tmp, { n: 60, color: [PARTY[Math.floor(Math.random() * PARTY.length)], 0xffffff], spread: 24, size: 0.6, life: 1.7, g: 6 });
  if (Math.random() < 0.6) sound.play('boom');
}

// ---------- first-run coaching ----------
const TIPS = [
  [36, 'Hold SPACE on the ramp, let go at the lip', 'Hold JUMP on the ramp, let go at the lip'],
  [170, 'In the air: A / D to spin, W / S to flip. Let go and you level out', 'In the air: arrows spin and flip. Let go and you level out'],
  [300, 'Ride onto rails to grind', 'Ride onto rails to grind'],
  [480, 'In the air: hold J, K or L for tricks. Let go before you land', 'In the air: hold a trick button. Let go before you land'],
  [660, 'SHIFT to boost. Clean tricks refill it', 'Tap and hold BOOST. Clean tricks refill it'],
  [1180, 'Canyon ahead. Boost!', 'Canyon ahead. Boost!'],
  [2780, 'Mega ramp. Hold SPACE and throw everything', 'Mega ramp. Hold JUMP and throw everything'],
];
function coach(b, dt) {
  const t = TIPS[game.tip];
  if (t && b.s > t[0]) { if ((!save.seen || t[0] > 2700) && b.s < t[0] + 60) { $('tip').textContent = t[input.touch ? 2 : 1]; game.tipT = 4; } game.tip++; }
  if (game.tipT > 0 && (game.tipT -= dt) <= 0) $('tip').textContent = '';
}

// ---------- HUD ----------
const ui = { moves: '' };
$('letters').replaceChildren(...[...WORD].map((c) => { const i = document.createElement('i'); i.textContent = c; return i; }));
const set = (id, v) => { if (ui[id] !== v) { ui[id] = v; $(id).textContent = v; } };
function hud() {
  const me = game.player, b = me.bike;
  set('place', game.mode === 'race' ? `${ord(me.done ? me.place : rank(me))} / ${game.racers.length}` : 'TRICKS');
  set('clock', clock(game.mode === 'race' ? me.done || game.time : Math.max(0, ATTACK_TIME - (me.done || game.time))));
  set('score', num(b.score)); set('speed', String(Math.round(b.v * 2.4)));
  const hot = b.isCranked;
  $('meter').classList.toggle('hot', hot); set('mlabel', b.endless ? 'ENDLESS BOOST' : hot ? 'CRANKED!' : 'BOOST');
  $('fill').style.transform = `scaleX(${b.endless ? 1 : hot ? b.cranked / CRANK_TIME : b.boost / 100})`;
  [...$('letters').children].forEach((e, i) => e.classList.toggle('on', i < b.letters));
  for (const r of game.racers) r.dot.style.left = `${Math.min(100, (r.bike.s / T.FINISH) * 100)}%`;
  // live combo: banked moves plus whatever is happening now
  const moves = [...b.combo.items], names = new Set(b.combo.names);
  if (b.state === 'air') {
    const deg = Math.floor(Math.abs(b.spin.a) / Math.PI + 0.12) * 180, flips = Math.floor(Math.abs(b.flip.a) / (Math.PI * 2) + 0.15);
    if (deg) moves.push(`${deg} SPIN`); if (flips) moves.push(`${flips > 1 ? flips + 'X ' : ''}${b.flip.a > 0 ? 'BACKFLIP' : 'FRONT FLIP'}`);
    if (b.trick >= 0) moves.push(TRICK_NAME(b));
  }
  if (b.state === 'grind') moves.push('GRIND');
  moves.forEach((m) => names.add(m));
  const key = moves.join('|');
  if (key !== ui.moves) {
    ui.moves = key;
    const ul = $('moves'), last = moves.slice(-6);
    while (ul.children.length > last.length) ul.lastChild.remove();
    last.forEach((m, i) => { let li = ul.children[i]; if (!li) { li = document.createElement('li'); ul.append(li); } if (li.textContent !== m) li.textContent = m; });
    $('mult').textContent = names.size > 1 ? `x${Math.min(10, names.size)}` : '';
  }
}
const TRICK_NAME = (b) => (b.uber ? ['HELICOPTER', 'MAGIC CARPET', 'ROCKET RODEO'] : ['TAILWHIP', 'SUPERMAN', 'NO HANDER'])[b.trick];

// ---------- camera ----------
let camS = null, fov = 66;
const camPos = new THREE.Vector3(), camLook = new THREE.Vector3();
function moveCamera(dt) {
  const b = game.player.bike;
  if (game.state === 'menu') {
    // framed so the rider sits clear of the title and buttons
    const a = Math.sin(game.clock * 0.35) * 0.55 + 0.35, tall = camera.aspect < 1, d = tall ? 5.6 : 4.3;
    const s = b.s + Math.cos(a) * d, x = b.x + Math.sin(a) * d;
    T.toWorld(s, x, b.y + 1.35, camera.position); T.toWorld(b.s, b.x, b.y + (tall ? 0.7 : 0.75), camLook);
    camera.fov = 48; camera.updateProjectionMatrix(); camera.lookAt(camLook); camS = null; return;
  }
  // Smooth the offsets, not the world position, so speed never leaves the camera behind.
  const air = b.state === 'air' && b.airDur > 0.6 ? Math.min(1, b.airTime * 1.4) : 0;
  const hill = (d) => T.baseY(Math.max(0, b.s + d), b.x) - T.baseY(b.s, b.x);
  const want = { x: b.x, y: b.y, yaw: b.yaw, back: 5 + air * 1.9 + (b.boosting ? 0.7 : 0), up: 2.15 + air * 0.5 };
  if (camS === null) camS = { ...want };
  const ease = (k, r) => { camS[k] += (want[k] - camS[k]) * (1 - Math.exp(-dt * r)); };
  ease('x', 9); ease('yaw', 6); ease('back', 3.5); ease('up', 4);
  // follow the hill exactly, soften only bumps and landings
  camS.y += b.s === camS.s ? 0 : T.baseY(b.s, b.x) - T.baseY(camS.s ?? b.s, b.x); camS.s = b.s; ease('y', 13);
  const cs = Math.max(1, b.s - camS.back), cx = camS.x * 0.95 - camS.yaw * 1.8;
  T.toWorld(cs, cx, Math.max(camS.y + hill(-camS.back) * 0.85 + camS.up, T.baseY(cs, cx) + 1.3), camPos);
  T.toWorld(b.s + 5, camS.x + camS.yaw * 3, camS.y + hill(5) * 0.8 + 1.15 - air * 0.35, camLook);
  camera.position.copy(camPos);
  if (!calm && game.shake > 0) { for (const k of ['x', 'y', 'z']) camera.position[k] += (Math.random() - 0.5) * game.shake * 0.6; }
  camera.lookAt(camLook);
  if (!calm) camera.rotateZ(-b.lean * 0.13);
  const wide = calm ? 70 : 66 + Math.max(0, b.v - 20) * 0.85 + (b.boosting ? 5 : 0);
  fov += (wide - fov) * Math.min(1, dt * 5); camera.fov = camera.aspect < 1 ? fov + 12 : fov; camera.updateProjectionMatrix();
}

// ---------- frame ----------
let last = performance.now(), acc = 0, slow = 0, frames = 0, spark = 0;
function frame(now) {
  requestAnimationFrame(frame);
  const raw = (now - last) / 1000, dt = Math.min(0.05, raw); last = now;
  advance(dt);
  renderer.render(scene, camera);
  // drop resolution if the machine is struggling
  if (game.state === 'ride' && raw < 0.5) { slow += raw; if (++frames === 90) { if (slow / 90 > 0.024 && pixel > 0.75) { pixel = Math.max(0.75, pixel * 0.8); resize(); } slow = frames = 0; } }
}
function advance(dt) {
  if (game.state === 'paused') { sound.ride({}); return; }
  game.clock += dt;
  const me = game.player, b = me.bike;
  if (game.state === 'count') {
    game.count -= dt;
    const n = Math.ceil(game.count - 0.6);
    if (n !== game.lastCount) {
      game.lastCount = n;
      if (n > 0) { call(String(n), '', '#ffd23c'); sound.play('count'); } else { call('DROP IN!', '', '#19e3d2'); sound.play('go'); game.state = 'ride'; for (const r of game.racers) r.bike.v = 11; }
    }
  }
  if (game.state === 'ride' || game.state === 'results') {
    if (game.state === 'ride') me.inp = input.read(b.state === 'ground');
    acc = Math.min(acc + dt, 0.06);
    while (acc >= DT) { step(); acc -= DT; }
    if (game.state === 'ride') {
      coach(b, dt);
      if (me.done && (game.endT -= dt) <= 0) results();
    }
  }
  const idle = game.state === 'menu' || game.state === 'count';
  spark += dt; const puff = spark > 0.03; if (puff) spark = 0;
  for (const r of game.racers) {
    const q = r.bike; r.view.update(q, dt, idle);
    const h = T.heading(q.s); right.set(Math.cos(h), 0, Math.sin(h));
    r.trail.update(dt, at(q, 0.2), right, q.boosting || q.v > 34, q.isCranked, game.clock);
    r.marker.update(q, r === me);
    if (puff && !idle && Math.abs(q.s - b.s) < 120) {
      if (q.state === 'grind') parts.emit(at(q, 0.1), { n: 4, color: [0xffe27a, 0xffffff, 0xff9d3c], spread: 4, vel: forward(q, 0.55), size: 0.08, life: 0.45, g: 14 });
      else if (q.state === 'ground' && q.v > 14 && T.zoneAt(q.s) < 3) parts.emit(at(q, 0.1), { color: 0xe8b184, spread: 1.4, vel: forward(q, 0.25), size: 0.17, life: 0.5, g: 1 });
      if (q.isCranked) parts.emit(at(q, 0.8), { color: PARTY, spread: 2.5, vel: forward(q, 0.6), size: 0.12, life: 0.6, g: 2 });
    }
  }
  if (b.s > 2750 && !idle && Math.random() < dt * 1.6) boom(b, 90);
  game.shake = Math.max(0, game.shake - dt * 1.4); game.crowd = Math.max(0, game.crowd - dt * 0.35);
  moveCamera(dt); parts.update(dt);
  world.update(game.clock, b.s, me.view.root.position, b.tokens, camera.position, game.state === 'menu');
  const rush = game.state === 'ride' && !calm ? Math.max(0, (b.v - 27) / 11) : 0;
  lines.update(dt, b.v, Math.min(1, rush));
  sound.hot = b.isCranked && game.state === 'ride';
  const nearCrowd = b.s < 100 || b.s > 2750 ? 0.5 : 0;
  sound.ride({ v: b.v, ground: b.state === 'ground', grind: b.state === 'grind', boost: b.boosting, crowd: Math.max(game.crowd, nearCrowd), active: game.state === 'ride' });
  if (!idle || game.state === 'count') hud();
}

toMenu();
requestAnimationFrame(frame);
if (location.hostname === 'localhost') window.skycrank = { game, advance, start, input, render: () => renderer.render(scene, camera), Rival, T, finish, renderer, camera, scene };
