// Builds the mountain: course ribbon, ramps, rails, scenery, sky.
import * as THREE from '../vendor/three.module.js';
import * as T from './track.js';
import { SKINS } from './roster.js';

let seed = 7;
const rnd = () => { seed = (seed * 16807) % 2147483647; return seed / 2147483647; };
const pick = (a) => a[Math.floor(rnd() * a.length)];
const lerp = (a, b, t) => a + (b - a) * t;
const P = (s, x, y) => T.toWorld(s, x, y, new THREE.Vector3());
const C = (hex) => new THREE.Color(hex);

/** Collects loose triangles for one material. */
class Buf {
  constructor() { this.p = []; this.u = []; this.c = []; }
  quad(a, b, c, d, color, uv = [0, 0, 1, 1]) {
    for (const q of [a, b, c, a, c, d]) this.p.push(q.x, q.y, q.z);
    const [u0, v0, u1, v1] = uv;
    this.u.push(u0, v0, u1, v0, u1, v1, u0, v0, u1, v1, u0, v1);
    const k = color || WHITE;
    for (let i = 0; i < 6; i++) this.c.push(k.r, k.g, k.b);
  }
  mesh(material) {
    const g = new THREE.BufferGeometry();
    g.setAttribute('position', new THREE.Float32BufferAttribute(this.p, 3));
    g.setAttribute('uv', new THREE.Float32BufferAttribute(this.u, 2));
    g.setAttribute('color', new THREE.Float32BufferAttribute(this.c, 3));
    g.computeVertexNormals();
    return new THREE.Mesh(g, material);
  }
}
const WHITE = C(0xffffff);

function canvas(w, h, draw) {
  const c = document.createElement('canvas'); c.width = w; c.height = h;
  draw(c.getContext('2d'), w, h);
  const t = new THREE.CanvasTexture(c);
  t.colorSpace = THREE.SRGBColorSpace; t.wrapS = t.wrapT = THREE.RepeatWrapping; t.anisotropy = 8;
  return t;
}

function trackTexture(z) {
  const base = ['#d98b52', '#a86b43', '#c8623f', '#5a3f7a', '#3a3560'][z];
  const edge = [['#ffffff', '#ff3d6e'], ['#fff3c4', '#1fb8a6'], ['#ffe08a', '#7a1f3d'], ['#19e3d2', '#ff2e9a'], ['#ffd23c', '#ffffff']][z];
  return canvas(512, 512, (g, w, h) => {
    g.fillStyle = base; g.fillRect(0, 0, w, h);
    if (z === 3) {
      for (let i = 0; i < 16; i++) {
        g.fillStyle = `hsl(${268 + rnd() * 24} ${28 + rnd() * 12}% ${32 + rnd() * 10}%)`; g.fillRect(0, i * 32, w, 30);
        g.fillStyle = '#251a38'; g.fillRect(0, i * 32 + 30, w, 2); g.fillRect(pick([128, 200, 300, 380]), i * 32, 2, 30);
      }
    } else {
      for (let i = 0; i < 900; i++) {
        g.fillStyle = rnd() < 0.5 ? 'rgba(0,0,0,.07)' : 'rgba(255,235,200,.09)';
        g.fillRect(rnd() * w, rnd() * h, 2 + rnd() * 14, 2 + rnd() * 5);
      }
      for (let i = 0; i < 9; i++) {
        const x = w * (0.2 + rnd() * 0.6);
        g.fillStyle = 'rgba(40,15,20,.1)'; g.fillRect(x, 0, 5, h);
      }
    }
    if (z === 4) {
      g.strokeStyle = 'rgba(25,227,210,.55)'; g.lineWidth = 16;
      for (const y of [120, 376]) { g.beginPath(); g.moveTo(176, y + 60); g.lineTo(256, y); g.lineTo(336, y + 60); g.stroke(); }
    }
    for (let i = 0; i < 8; i++) { g.fillStyle = edge[i % 2]; g.fillRect(0, i * 64, 15, 64); g.fillRect(w - 15, i * 64, 15, 64); }
  });
}
const rampTexture = () => canvas(256, 256, (g, w, h) => {
  g.fillStyle = '#ffc62e'; g.fillRect(0, 0, w, h);
  g.fillStyle = 'rgba(120,50,0,.14)'; for (let i = 0; i < 8; i++) g.fillRect(0, i * 32, w, 3);
  g.strokeStyle = '#ff2e7e'; g.lineWidth = 26; g.lineJoin = 'miter';
  for (const y of [60, 188]) { g.beginPath(); g.moveTo(44, y + 46); g.lineTo(128, y - 26); g.lineTo(212, y + 46); g.stroke(); }
  g.fillStyle = '#fff'; g.fillRect(0, 0, 10, h); g.fillRect(w - 10, 0, 10, h);
});
const windowTexture = () => canvas(128, 256, (g, w, h) => {
  g.fillStyle = '#241c46'; g.fillRect(0, 0, w, h);
  for (let y = 6; y < h; y += 20) for (let x = 6; x < w; x += 20) {
    g.fillStyle = rnd() < 0.5 ? pick(['#ffd98a', '#ff9d5c', '#7de8ff', '#ff86c8']) : '#322a5c';
    g.fillRect(x, y, 12, 12);
  }
});
function signTexture(text, fg, bg) {
  return canvas(512, 128, (g, w, h) => {
    g.fillStyle = bg; g.fillRect(0, 0, w, h);
    g.strokeStyle = fg; g.lineWidth = 8; g.strokeRect(10, 10, w - 20, h - 20);
    g.fillStyle = fg; g.shadowColor = fg; g.shadowBlur = 16; g.textAlign = 'center'; g.textBaseline = 'middle';
    let px = 74; do g.font = `italic 900 ${px--}px Kanit, "Arial Black", Impact, sans-serif`; while (g.measureText(text).width > w - 60);
    g.fillText(text, w / 2, h / 2 + 5);
  });
}

// ---------- land either side of the course ----------
const SIDE_D = [0, 2.5, 6, 12, 22, 36, 56, 82, 112];
const LAND = [0xcf7a45, 0x3f9a62, 0xb9482f, 0x2f2757, 0x6b4bb0].map(C);
const LAND2 = [0xa8543a, 0x2d7a58, 0x8f2f2c, 0x241d49, 0x553a96].map(C);
const hash = (a, b) => { const v = Math.sin(a * 127.1 + b * 311.7) * 43758.5453; return v - Math.floor(v); };
function sideHeight(z, s, d, sd) {
  const n = hash(Math.round(s / 12) + z * 50, Math.round(d) * sd + 3);
  if (d < 1) return 0;
  switch (z) {
    case 0: return (sd > 0 ? d * 0.42 : d * 0.18) * (0.6 + n * 0.8) + (d > 80 ? 14 : 0);
    case 1: return d * 0.24 * (0.7 + n * 0.6) + Math.sin(s * 0.03 + sd) * d * 0.05;
    case 2: return d < 4 ? 0.6 * n : (14 + d * 0.42) * (0.7 + n * 0.55);
    case 3: return -7 - (d > 100 ? 40 : 0);
    default: return d < 9 ? 0.2 : Math.min(26, (d - 9) * 0.62) + (d > 80 ? -30 : 0);
  }
}
function zoneBlend(s) {
  const z = T.zoneAt(s), start = T.ZONES[z].s;
  const t = z && s < start + 45 ? (s - start) / 45 : 1;
  return { z, prev: Math.max(0, z - 1), t: t * t * (3 - 2 * t) };
}
const gapDrop = (s) => (T.inGap(s) ? T.GAP.depth : 0);
function landY(s, d, sd) {
  const { z, prev, t } = zoneBlend(s);
  return T.baseY(s, sd * T.halfWidth(s)) + lerp(sideHeight(prev, s, d, sd), sideHeight(z, s, d, sd), t) - gapDrop(s);
}
function landColor(s, d, sd) {
  const { z, prev, t } = zoneBlend(s);
  const n = hash(Math.round(s / 5), d * sd);
  return LAND[prev].clone().lerp(LAND[z], t).lerp(LAND2[prev].clone().lerp(LAND2[z], t), n * 0.8);
}

function buildGround(scene) {
  const landMat = new THREE.MeshLambertMaterial({ vertexColors: true, flatShading: true, side: THREE.DoubleSide });
  // section boundaries: regular steps plus exact chasm edges
  const steps = [];
  for (let s = 0; s < T.LENGTH - 4; s += 4) steps.push(s);
  steps.push(T.LENGTH - 2, T.GAP.s0, T.GAP.s0 + 0.05, T.GAP.s1 - 0.05, T.GAP.s1);
  steps.sort((a, b) => a - b);
  const mats = T.ZONES.map((_, z) => new THREE.MeshLambertMaterial({ map: trackTexture(z) }));
  let i = 0;
  while (i < steps.length - 1) {
    const z = T.zoneAt(steps[i]), road = new Buf(), land = new Buf();
    const from = i;
    for (; i < steps.length - 1 && i < from + 26 && T.zoneAt(steps[i]) === z; i++) {
      const a = steps[i], b = steps[i + 1], wa = T.halfWidth(a), wb = T.halfWidth(b);
      for (let k = 0; k < 8; k++) {
        const u0 = k / 8, u1 = (k + 1) / 8, x = (u, w) => (u * 2 - 1) * w;
        const y = (s, xx) => T.baseY(s, xx) - gapDrop(s);
        road.quad(P(a, x(u0, wa), y(a, x(u0, wa))), P(a, x(u1, wa), y(a, x(u1, wa))), P(b, x(u1, wb), y(b, x(u1, wb))), P(b, x(u0, wb), y(b, x(u0, wb))), null, [u0, a / 24, u1, b / 24]);
      }
      for (const sd of [-1, 1]) for (let k = 0; k < SIDE_D.length - 1; k++) {
        const d0 = SIDE_D[k], d1 = SIDE_D[k + 1];
        const q = (s, w, d) => P(s, sd * (w + d), landY(s, d, sd));
        const pts = [q(a, wa, d0), q(a, wa, d1), q(b, wb, d1), q(b, wb, d0)];
        if (sd < 0) pts.reverse();
        land.quad(...pts, landColor(a, d0, sd));
      }
    }
    const r = road.mesh(mats[z]); r.receiveShadow = true;
    const l = land.mesh(landMat); l.receiveShadow = true;
    scene.add(r, l);
  }
}

/** Solid strip that follows the course. top/bottom are heights above the base. */
function slab(topBuf, sideBuf, s0, len, x, w, top, bottom, color, vScale) {
  const n = Math.max(1, Math.ceil(len / 1.5));
  for (let i = 0; i < n; i++) {
    const a = s0 + (len * i) / n, b = s0 + (len * (i + 1)) / n, l = x - w / 2, r = x + w / 2;
    const q = (s, xx, h) => P(s, xx, T.baseY(s, xx) + h);
    topBuf.quad(q(a, l, top(a)), q(a, r, top(a)), q(b, r, top(b)), q(b, l, top(b)), null, [0, (a - s0) / vScale, 1, (b - s0) / vScale]);
    sideBuf.quad(q(b, l, bottom(b)), q(a, l, bottom(a)), q(a, l, top(a)), q(b, l, top(b)), color);
    sideBuf.quad(q(a, r, bottom(a)), q(b, r, bottom(b)), q(b, r, top(b)), q(a, r, top(a)), color);
    if (i === n - 1) sideBuf.quad(q(b, l, bottom(b)), q(b, r, bottom(b)), q(b, r, top(b)), q(b, l, top(b)), color);
    if (i === 0) sideBuf.quad(q(a, l, bottom(a)), q(a, r, bottom(a)), q(a, r, top(a)), q(a, l, top(a)), color);
  }
}

function buildFeatures(scene) {
  const ramp = new Buf(), side = new Buf(), glow = new Buf(), deck = new Buf(), metal = new Buf();
  const teal = C(0x19e3d2), pink = C(0xff2e7e), yellow = C(0xffd23c), violet = C(0x5b2a86), brown = C(0x8a4b2d);
  for (const r of T.RAMPS) {
    const lift = (s) => T.rampHeight(r, Math.min(s, r.s + r.len)) + 0.03;
    slab(ramp, side, r.s, r.len, r.x, r.w, lift, () => -0.4, r.s < 1650 ? brown : violet, 7);
    if (r.table) continue;
    const end = r.s + r.len; // bright lip
    slab(glow, glow, end - 0.35, 0.35, r.x, r.w, () => r.h + 0.08, () => r.h - 0.25, r.mega ? yellow : teal, 1);
  }
  for (const p of T.PLATFORMS) {
    slab(deck, side, p.s, p.len, p.x, p.w, () => p.h, () => p.h - 0.5, violet, 6);
    for (const sd of [-1, 1]) slab(glow, glow, p.s, p.len, p.x + sd * (p.w / 2 + 0.06), 0.14, () => p.h + 0.05, () => p.h - 0.25, sd < 0 ? pink : teal, 1);
    for (let s = p.s + 1; s < p.s + p.len; s += 11) for (const sd of [-1, 1]) slab(side, side, s, 0.5, p.x + sd * (p.w / 2 - 0.4), 0.5, () => p.h - 0.4, () => -0.5, violet, 1);
  }
  for (const p of T.PADS) {
    slab(glow, glow, p.s - T.PAD_L / 2, T.PAD_L, p.x, T.PAD_W, () => 0.05, () => 0, C(0x0f8f98), 1);
    for (let i = 0; i < 3; i++) for (const sd of [-1, 1]) {
      const s = p.s - 2.4 + i * 2.1, q = (ds, x) => P(s + ds, p.x + sd * x, T.baseY(s + ds, p.x + sd * x) + 0.12);
      const pts = [q(1.1, 0), q(0, 1.7), q(0.9, 1.7), q(2, 0)];
      if (sd < 0) pts.reverse();
      glow.quad(...pts, yellow);
    }
  }
  for (const r of T.RAILS) {
    for (let s = r.s; s < r.s + r.len - 0.1; s += 2) {
      const e = Math.min(s + 2, r.s + r.len), h = (q) => T.railY(r, q) - T.baseY(q, r.x);
      slab(metal, metal, s, e - s, r.x, 0.2, h, (q) => h(q) - 0.18, C(0xffffff), 1);
    }
    for (let s = r.s + 0.5; s < r.s + r.len; s += 6) slab(side, side, s, 0.16, r.x, 0.16, () => T.railY(r, s) - T.baseY(s, r.x) - 0.1, () => (r.h > 3 ? r.h - 1 : -0.3), violet, 1);
  }
  // course edges: low rail with a glowing top
  for (let s = 0; s < T.LENGTH - 8; s += 6) {
    if (s + 6 > T.GAP.s0 && s < T.GAP.s1) continue;
    const z = T.zoneAt(s), col = [C(0xffffff), C(0xffe2a0), C(0xff8a5c), teal, yellow][z];
    for (const sd of [-1, 1]) {
      const x = (T.halfWidth(s) + 0.25) * sd, tgt = z >= 3 ? glow : side;
      slab(tgt, tgt, s, 6, x, 0.16, () => 0.85, () => 0.68, z >= 3 && sd < 0 ? pink : col, 1);
      slab(side, side, s, 0.2, x, 0.2, () => 0.75, () => -0.4, violet, 1);
    }
  }
  // finish line
  const checks = new Buf(), w = T.halfWidth(T.FINISH);
  for (let i = 0; i < 24; i++) for (let k = 0; k < 3; k++) {
    const x0 = -w + (i * w) / 12, x1 = x0 + w / 12, s = T.FINISH + k, q = (ss, x) => P(ss, x, T.baseY(ss, x) + 0.05);
    checks.quad(q(s, x0), q(s, x1), q(s + 1, x1), q(s + 1, x0), (i + k) % 2 ? WHITE : C(0x111118));
  }
  const vc = { vertexColors: true, side: THREE.DoubleSide };
  const add = (m, cast) => { m.receiveShadow = true; m.castShadow = !!cast; scene.add(m); };
  add(ramp.mesh(new THREE.MeshLambertMaterial({ map: rampTexture() })), true);
  add(deck.mesh(new THREE.MeshLambertMaterial({ map: trackTexture(3) })), true);
  add(side.mesh(new THREE.MeshLambertMaterial({ ...vc, flatShading: true })), true);
  add(checks.mesh(new THREE.MeshBasicMaterial(vc)));
  add(metal.mesh(new THREE.MeshStandardMaterial({ color: 0xe9f4ff, metalness: 0.4, roughness: 0.25, emissive: 0x2a7f96, side: THREE.DoubleSide })), true);
  const g = glow.mesh(new THREE.MeshBasicMaterial(vc)); scene.add(g);
}

// ---------- scenery ----------
function scatter(scene, geo, material, items, cast = false) {
  if (!items.length) return null;
  const m = new THREE.InstancedMesh(geo, material, items.length), o = new THREE.Object3D();
  items.forEach((it, i) => {
    o.position.copy(it.p); o.rotation.set(it.rx || 0, it.r || 0, 0); o.scale.set(...(Array.isArray(it.k) ? it.k : [it.k, it.k, it.k])); o.updateMatrix();
    m.setMatrixAt(i, o.matrix);
    if (it.c !== undefined) m.setColorAt(i, C(it.c));
  });
  m.castShadow = cast; m.computeBoundingSphere(); scene.add(m);
  return m;
}
/** Split by distance so off-screen scenery is culled. */
function scatterChunks(scene, geo, material, items, cast) {
  const groups = new Map();
  for (const it of items) { const k = Math.floor(it.s / 180); groups.has(k) ? groups.get(k).push(it) : groups.set(k, [it]); }
  return [...groups.values()].map((g) => scatter(scene, geo, material, g, cast));
}

function banner(scene, s, text, fg, bg, height = 9) {
  const w = T.halfWidth(s) + 1.4, g = new THREE.Group(), y = T.baseY(s, 0);
  T.toWorld(s, 0, y, g.position); g.rotation.y = -T.heading(s);
  const post = new THREE.MeshLambertMaterial({ color: 0x5b2a86 });
  for (const x of [-w, w]) { const m = new THREE.Mesh(new THREE.BoxGeometry(0.8, height + 6, 0.8), post); m.position.set(x, height / 2 - 1, 0); g.add(m); }
  const sign = new THREE.Mesh(new THREE.PlaneGeometry(w * 2, 4), new THREE.MeshBasicMaterial({ map: signTexture(text, fg, bg), side: THREE.DoubleSide }));
  sign.position.set(0, height + 0.8, 0.45); g.add(sign);
  scene.add(g);
}

function buildScenery(scene) {
  const lam = (color, extra) => new THREE.MeshLambertMaterial({ color, flatShading: true, ...extra });
  const clear = (s, w) => s < T.GAP.s0 - w || s > T.GAP.s1 + w;
  const spot = (s, sd, d) => P(s, sd * (T.halfWidth(s) + d), landY(s, d, sd) - 0.4);

  // pines
  const trunks = [], leaves = [];
  for (let s = 200; s < 1060; s += 2.6) {
    if (rnd() > (s < 350 ? 0.25 : 1)) continue;
    const sd = rnd() < 0.5 ? -1 : 1, d = 4 + rnd() ** 1.7 * 70, k = 0.9 + rnd() * 1.1, p = spot(s, sd, d);
    trunks.push({ s, p, k });
    for (let j = 0; j < 3; j++) leaves.push({ s, p: p.clone().add(new THREE.Vector3(0, (1.9 + j * 1.9) * k, 0)), k: k * (1 - j * 0.23), r: rnd() * 6, c: pick([0x1f7a5c, 0x2f9a5e, 0x18685a, 0x57ad4f]) });
  }
  scatterChunks(scene, new THREE.CylinderGeometry(0.25, 0.4, 3, 5).translate(0, 1, 0), lam(0x6b3f2a), trunks);
  scatterChunks(scene, new THREE.ConeGeometry(2.1, 3.2, 7).translate(0, 1, 0), lam(0xffffff), leaves);

  // boulders and canyon spires
  const rocks = [];
  for (let s = 10; s < 1650; s += 5) {
    const z = T.zoneAt(s); if (!clear(s, 8)) continue;
    const sd = rnd() < 0.5 ? -1 : 1, d = 3.5 + rnd() * 40, big = z === 2 && rnd() < 0.35;
    if (z === 1 && rnd() < 0.6) continue;
    rocks.push({ s, p: spot(s, sd, d + (big ? 12 : 0)), k: big ? [4 + rnd() * 5, 14 + rnd() * 24, 4 + rnd() * 5] : 0.7 + rnd() * 2, r: rnd() * 6, c: z === 2 ? pick([0xd15a35, 0xa83b2e, 0xe27a43]) : pick([0xd98a55, 0xb86244, 0x9c5546]) });
  }
  scatterChunks(scene, new THREE.DodecahedronGeometry(1, 0), lam(0xffffff), rocks);
  // rock arches over the canyon
  for (const s of [1130, 1440, 1600]) {
    const m = new THREE.Mesh(new THREE.TorusGeometry(19, 4.2, 5, 11, Math.PI), lam(0xc4502f));
    T.toWorld(s, 0, T.baseY(s, 0) - 2, m.position); m.rotation.y = -T.heading(s); scene.add(m);
  }
  // river at the bottom of the gap
  const mid = (T.GAP.s0 + T.GAP.s1) / 2, river = new THREE.Mesh(new THREE.PlaneGeometry(260, T.GAP.s1 - T.GAP.s0).rotateX(-Math.PI / 2), new THREE.MeshBasicMaterial({ color: 0x28d0d8 }));
  T.toWorld(mid, 0, T.baseY(mid, 0) - T.GAP.depth + 9, river.position); river.rotation.y = -T.heading(mid); scene.add(river);

  // boardwalk city
  const blocks = [];
  for (let s = 1675; s < 2690; s += 15) for (const sd of [-1, 1]) for (const [d, tall] of [[11, 12], [32, 26], [62, 46]]) {
    if (rnd() < 0.12) continue;
    const h = 9 + tall * (0.45 + rnd() * 0.75), w = 9 + rnd() * 5;
    blocks.push({ s, p: spot(s, sd, d + rnd() * 5), k: [w, h, w], r: -T.heading(s), c: pick([0xffffff, 0xffc4e4, 0xc4d4ff, 0xffe0b8]) });
  }
  const win = windowTexture();
  scatterChunks(scene, new THREE.BoxGeometry(1, 1, 1).translate(0, 0.5, 0), new THREE.MeshBasicMaterial({ map: win }), blocks);
  const words = [['AIR!', '#19e3d2', '#1b1240'], ['BOLTS & BREW', '#ffd23c', '#4a1030'], ['HOTEL ZENITH', '#ff5cae', '#160f36'], ['NOODLE BAR', '#ffffff', '#c0264f'], ['SEND IT', '#ffd23c', '#19105a'], ['ARCADE 24H', '#7dffb0', '#10203f'], ['LOOSE SPOKES', '#ff9d3c', '#2a0f45'], ['MOONLIGHT DINER', '#8fe9ff', '#3a1050']];
  const signGeo = new THREE.PlaneGeometry(9, 2.3);
  words.forEach(([w, fg, bg], i) => {
    const m = new THREE.MeshBasicMaterial({ map: signTexture(w, fg, bg), side: THREE.DoubleSide });
    for (let k = 0; k < 3; k++) {
      const s = 1690 + (i + k * words.length) * 40, sd = (i + k) % 2 ? 1 : -1;
      const sign = new THREE.Mesh(signGeo, m); T.toWorld(s, sd * (T.halfWidth(s) + 5), T.baseY(s, 0) + 4.5 + (i % 3) * 1.6, sign.position);
      sign.rotation.y = -T.heading(s) - sd * 0.45; scene.add(sign);
    }
  });
  // string lights across the boardwalk
  const bulbs = [];
  for (let s = 1700; s < 2680; s += 34) for (let i = 0; i <= 12; i++) {
    const u = i / 12, x = (u * 2 - 1) * (T.halfWidth(s) + 2);
    bulbs.push({ s, p: P(s, x, T.baseY(s, 0) + 13 - Math.sin(u * Math.PI) * 2), k: 0.22, c: pick([0xffd23c, 0xff5cae, 0x19e3d2, 0xffffff]) });
  }
  scatterChunks(scene, new THREE.IcosahedronGeometry(1, 0), new THREE.MeshBasicMaterial(), bulbs);

  // crowd: start gate and stadium stands
  const people = [[], []], heads = [[], []];
  const shirts = [0xff2e7e, 0x19c8e3, 0xffc21f, 0x7bdc3a, 0xff7a2f, 0xffffff, 0x8a4bff];
  const person = (s, sd, d) => {
    const p = spot(s, sd, d), g = rnd() < 0.5 ? 0 : 1;
    p.y += 0.4;
    people[g].push({ s, p, k: [0.62, 1.25, 0.45], r: rnd(), c: pick(shirts) });
    heads[g].push({ s, p: p.clone().add(new THREE.Vector3(0, 1.5, 0)), k: 0.27, c: pick(SKINS) });
  };
  for (let s = 8; s < 90; s += 1.1) for (const sd of [-1, 1]) if (rnd() < 0.8) person(s, sd, 1.4 + rnd() * 4);
  for (let s = 2760; s < 3440; s += 1.7) for (const sd of [-1, 1]) for (const d of [9.5, 12, 14.5, 17, 20, 23]) if (rnd() < 0.72) person(s, sd, d);
  const crowd = [0, 1].map((g) => {
    const group = new THREE.Group(); scene.add(group);
    scatterChunks(group, new THREE.BoxGeometry(1, 1, 1).translate(0, 0.5, 0), lam(0xffffff), people[g]);
    scatterChunks(group, new THREE.IcosahedronGeometry(1, 0), lam(0xffffff), heads[g]);
    return group;
  });
  // floodlights
  const poles = [], lamps = [];
  for (let s = 2760; s < 3440; s += 85) for (const sd of [-1, 1]) {
    const p = spot(s, sd, 40); poles.push({ s, p, k: [0.6, 34, 0.6] }); lamps.push({ s, p: p.clone().add(new THREE.Vector3(0, 34, 0)), k: [7, 3.4, 1], r: -T.heading(s) });
  }
  scatterChunks(scene, new THREE.BoxGeometry(1, 1, 1).translate(0, 0.5, 0), lam(0x6d5fa8), poles);
  scatterChunks(scene, new THREE.BoxGeometry(1, 1, 1), new THREE.MeshBasicMaterial({ color: 0xfff6d8 }), lamps);

  banner(scene, 38, 'SKYCRANK', '#ffd23c', '#c81e62', 8);
  banner(scene, 352, 'PINE DROP', '#ffffff', '#12806a');
  banner(scene, 1002, 'CANYON GAP', '#ffe08a', '#8f1f3c');
  banner(scene, 1262, 'GO BIG!', '#ffffff', '#e0312f', 10);
  banner(scene, 1652, 'NEON BOARDWALK', '#19e3d2', '#1b1240');
  banner(scene, 2684, 'STADIUM FINISH', '#ffd23c', '#3a1270');
  banner(scene, T.FINISH, 'FINISH', '#15121f', '#ffffff', 11);
  return crowd;
}

function buildSky(scene) {
  const sky = new THREE.Group(); scene.add(sky);
  const uniforms = { dusk: { value: 0 } };
  const dome = new THREE.Mesh(new THREE.SphereGeometry(1500, 32, 20), new THREE.ShaderMaterial({
    side: THREE.BackSide, depthWrite: false, fog: false, uniforms,
    vertexShader: 'varying vec3 d; void main(){ d = normalize(position); gl_Position = projectionMatrix * modelViewMatrix * vec4(position,1.); }',
    fragmentShader: `varying vec3 d; uniform float dusk;
      float h(vec3 p){ return fract(sin(dot(p, vec3(12.98,78.2,37.7)))*43758.5); }
      void main(){ vec3 n = normalize(d); float y = n.y;
        vec3 low = mix(vec3(1.,.66,.30), vec3(.93,.30,.42), dusk), mid = mix(vec3(.93,.30,.48), vec3(.36,.12,.50), dusk), top = mix(vec3(.24,.16,.52), vec3(.05,.03,.18), dusk);
        vec3 c = mix(low, mid, smoothstep(-.06,.22,y)); c = mix(c, top, smoothstep(.16,.62,y));
        vec3 sd = normalize(vec3(.12, .13 - dusk*.1, -1.)); float a = distance(n, sd);
        float band = step(.0, y - sd.y + .02) + step(.45, fract((y - sd.y) * 46.));
        c = mix(c, vec3(1.,.93,.62), smoothstep(.150,.146,a) * min(1., band)); c += vec3(1.,.45,.2) * .42 * exp(-a*3.4) * (1.-dusk*.4);
        vec3 g = floor(n*170.); c += step(.9965, h(g)) * smoothstep(.2,.6,y) * (.25+dusk*.75);
        gl_FragColor = vec4(c,1.);
#include <colorspace_fragment>
      }`,
  }));
  sky.add(dome);
  // layered far ridges
  [[900, 210, 0xa8406f], [760, 150, 0x7a2f68], [640, 95, 0x55265c]].forEach(([r, h, col], j) => {
    const b = new Buf(), n = 90;
    const hh = (i) => 20 + h * (0.35 + 0.65 * hash(i % n, j)) * (0.7 + 0.3 * Math.sin(i * 0.7));
    for (let i = 0; i < n; i++) {
      const a0 = (i / n) * Math.PI * 2, a1 = ((i + 1) / n) * Math.PI * 2, q = (a, y) => new THREE.Vector3(Math.sin(a) * r, y - 90, Math.cos(a) * r);
      b.quad(q(a0, -500), q(a1, -500), q(a1, hh(i + 1)), q(a0, hh(i)));
    }
    sky.add(b.mesh(new THREE.MeshBasicMaterial({ color: col, side: THREE.DoubleSide, fog: false })));
  });
  // clouds
  const puffs = [];
  for (let i = 0; i < 26; i++) {
    const a = rnd() * 6.28, r = 560 + rnd() * 100, y = 130 + rnd() * 190;
    for (let k = 0; k < 4; k++) puffs.push({ p: new THREE.Vector3(Math.sin(a) * r + k * 26 - 40, y + rnd() * 8, Math.cos(a) * r), k: [24 + rnd() * 18, 5 + rnd() * 5, 13], c: pick([0xffc09a, 0xff9f9a, 0xffd9ae]) });
  }
  scatter(sky, new THREE.IcosahedronGeometry(1, 1), new THREE.MeshBasicMaterial({ fog: false }), puffs);
  sky.traverse((o) => { o.frustumCulled = false; o.renderOrder = -1; });
  return { sky, uniforms };
}

export function buildWorld(scene) {
  scene.fog = new THREE.Fog(0xe88468, 160, 760);
  const { sky, uniforms } = buildSky(scene);
  const hemi = new THREE.HemisphereLight(0xffd9c4, 0x6a3f78, 2.1); scene.add(hemi);
  const sun = new THREE.DirectionalLight(0xfff0d0, 2.3);
  sun.castShadow = true; sun.shadow.mapSize.set(1536, 1536); sun.shadow.bias = -0.0006; sun.shadow.normalBias = 0.05;
  Object.assign(sun.shadow.camera, { left: -32, right: 32, top: 40, bottom: -40, near: 1, far: 170 });
  scene.add(sun, sun.target);
  buildGround(scene); buildFeatures(scene);
  const crowd = buildScenery(scene);

  const tokenGeo = new THREE.TorusGeometry(0.62, 0.2, 6, 8);
  const tokens = new THREE.InstancedMesh(tokenGeo, new THREE.MeshLambertMaterial({ color: 0xffd23c, emissive: 0xb06a00, flatShading: true }), T.TOKENS.length);
  tokens.frustumCulled = false; scene.add(tokens);
  const pts = T.TOKENS.map((t) => P(t.s, t.x, t.y)), o = new THREE.Object3D();
  const fogDay = C(0xe88468), fogNight = C(0x4a2468), rim = new THREE.Vector3();

  return {
    update(time, s, focus, taken, cam, portrait) {
      const d = Math.min(1, Math.max(0, (s - 1100) / 1300));
      uniforms.dusk.value = d;
      scene.fog.color.copy(fogDay).lerp(fogNight, d);
      hemi.intensity = 2.1 - d * 0.4; sun.intensity = 2.3 - d * 0.9;
      sky.position.copy(cam);
      // light comes over the rider's shoulder so faces and bikes stay readable
      const th = T.heading(s) + (portrait ? Math.PI * 0.95 : 0); rim.set(Math.cos(th) * 30 - Math.sin(th) * 34, 72, Math.sin(th) * 30 + Math.cos(th) * 34);
      sun.position.copy(focus).add(rim); sun.target.position.copy(focus);
      crowd.forEach((g, i) => { g.position.y = Math.abs(Math.sin(time * 6 + i * 1.6)) * 0.45; });
      for (let i = 0; i < pts.length; i++) {
        const near = Math.abs(T.TOKENS[i].s - s) < 260 && !taken.has(i);
        o.position.copy(pts[i]); o.rotation.y = time * 3 + i; o.scale.setScalar(near ? 1 : 0); o.updateMatrix(); tokens.setMatrixAt(i, o.matrix);
      }
      tokens.instanceMatrix.needsUpdate = true;
    },
  };
}
