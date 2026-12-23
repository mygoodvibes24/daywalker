// The course. Everything lives in "track space": s = metres along the centre
// line, x = metres right of it, y = world height. No rendering code in here.

export const LENGTH = 3480;
export const START = 26;
export const FINISH = 3320;
export const GAP = { s0: 1316, s1: 1361, depth: 75 };

export const ZONES = [
  { name: 'SUMMIT GATE', s: 0 },
  { name: 'PINE DROP', s: 350 },
  { name: 'CANYON GAP', s: 1000 },
  { name: 'NEON BOARDWALK', s: 1650 },
  { name: 'STADIUM FINISH', s: 2680 },
];
export const zoneAt = (s) => {
  let z = 0;
  while (z < ZONES.length - 1 && s >= ZONES[z + 1].s) z++;
  return z;
};

const SLOPE = [
  [0, 0], [26, -0.03], [60, -0.26], [300, -0.18], [650, -0.16], [1000, -0.2], [1250, -0.12],
  [1320, -0.2], [1650, -0.16], [2000, -0.13], [2600, -0.14], [2720, -0.1], [2900, -0.18],
  [2930, -0.3], [3080, -0.3], [3170, -0.08], [3480, 0],
];
const WIDTH = [[0, 9], [350, 10], [1000, 11], [1650, 11.5], [2700, 13], [3480, 14]];
// Turns: start, length, curvature at the middle (positive = right)
const TURNS = [
  [110, 160, 0.0045], [350, 170, -0.0055], [560, 180, 0.006], [745, 170, -0.006], [1010, 170, 0.0055],
  [1390, 180, -0.0055], [1580, 170, 0.0055], [1780, 200, -0.005], [2060, 200, 0.0055], [2350, 190, -0.0055],
  [2620, 180, 0.005], [3130, 160, -0.003],
];

// Kickers end in a lip; tables roll up and back down.
export const RAMPS = [
  { s: 92, len: 10, h: 2.4, x: 0, w: 8 },
  { s: 212, len: 12, h: 3.2, x: -4.8, w: 6 },
  { s: 218, len: 14, h: 4.2, x: 4.8, w: 6 },
  { s: 400, len: 15, h: 1.7, x: 0, w: 14, table: true },
  { s: 428, len: 15, h: 1.7, x: 0, w: 14, table: true },
  { s: 456, len: 15, h: 1.9, x: 0, w: 14, table: true },
  { s: 545, len: 14, h: 4.2, x: 0, w: 9 },
  { s: 682, len: 14, h: 4.6, x: -6, w: 6 },
  { s: 800, len: 15, h: 5.6, x: 6, w: 6 },
  { s: 800, len: 11, h: 2.6, x: -4, w: 7 },
  { s: 936, len: 15, h: 4.6, x: 0, w: 10 },
  { s: 1085, len: 14, h: 4.4, x: -5.5, w: 7 },
  { s: 1085, len: 12, h: 3.4, x: 5.5, w: 7 },
  { s: 1290, len: 26, h: 7.5, x: 0, w: 22 },
  { s: 1475, len: 16, h: 5.2, x: 1, w: 9 },
  { s: 1705, len: 14, h: 4.4, x: 0, w: 9 },
  { s: 1880, len: 16, h: 6.2, x: -6, w: 7 },
  { s: 1885, len: 12, h: 3.4, x: 5, w: 7 },
  { s: 2168, len: 15, h: 5, x: 3, w: 9 },
  { s: 2400, len: 16, h: 6.2, x: 5.5, w: 7 },
  { s: 2404, len: 13, h: 3.8, x: -5, w: 7 },
  { s: 2590, len: 15, h: 5, x: 0, w: 10 },
  { s: 2888, len: 38, h: 14, x: 0, w: 18, mega: true },
  { s: 3200, len: 14, h: 4.2, x: 0, w: 12 },
];
// High lines: ride on top, or underneath.
export const PLATFORMS = [
  { s: 832, len: 68, x: 6, w: 7, h: 4.8 },
  { s: 1914, len: 92, x: -6, w: 8, h: 5.2 },
  { s: 2026, len: 86, x: -6, w: 8, h: 4.6 },
  { s: 2436, len: 104, x: 5.5, w: 8, h: 5.2 },
];
export const RAILS = [
  { s: 292, len: 48, x: 0, h: 1 },
  { s: 690, len: 52, x: 5, h: 1 },
  { s: 1140, len: 50, x: -5, h: 1.1 },
  { s: 1155, len: 50, x: 5, h: 1.1 },
  { s: 1540, len: 62, x: 0, h: 1.2 },
  { s: 1765, len: 62, x: -4.5, h: 1 },
  { s: 1780, len: 62, x: 4.5, h: 1 },
  { s: 1938, len: 56, x: -6, h: 6.2 },
  { s: 2050, len: 50, x: -6, h: 5.6 },
  { s: 2250, len: 104, x: 0, h: 1.2 },
  { s: 2460, len: 66, x: 5.5, h: 6.2 },
  { s: 2740, len: 60, x: -6, h: 1.1 },
  { s: 2740, len: 60, x: 6, h: 1.1 },
];
export const PADS = [
  { s: 165, x: 0 }, { s: 510, x: 0 }, { s: 770, x: 6 }, { s: 900, x: -3 },
  { s: 1235, x: -7 }, { s: 1235, x: 0 }, { s: 1235, x: 7 }, { s: 1272, x: -7 }, { s: 1272, x: 0 }, { s: 1272, x: 7 },
  { s: 1450, x: 1 }, { s: 1680, x: 0 }, { s: 1850, x: -6 }, { s: 2140, x: 3 }, { s: 2375, x: 5.5 },
  { s: 2560, x: 0 }, { s: 2830, x: -5 }, { s: 2830, x: 5 }, { s: 2862, x: 0 }, { s: 3150, x: 0 },
];
export const PAD_W = 4.6, PAD_L = 7;

const smooth = (t) => (t <= 0 ? 0 : t >= 1 ? 1 : t * t * (3 - 2 * t));
function keyed(keys, s) {
  if (s <= keys[0][0]) return keys[0][1];
  for (let i = 1; i < keys.length; i++) {
    if (s <= keys[i][0]) {
      const [a, va] = keys[i - 1], [b, vb] = keys[i];
      return va + (vb - va) * smooth((s - a) / (b - a));
    }
  }
  return keys[keys.length - 1][1];
}

// Integrate heading and slope into a 1 m lookup table.
const N = LENGTH + 1;
const T = { x: new Float64Array(N), z: new Float64Array(N), y: new Float64Array(N), th: new Float64Array(N), k: new Float64Array(N), w: new Float64Array(N) };
{
  let x = 0, z = 0, y = 0, th = 0;
  for (let i = 0; i < N; i++) {
    let k = 0;
    for (const [s, len, kk] of TURNS) if (i > s && i < s + len) k += kk * Math.sin(((i - s) / len) * Math.PI) ** 2;
    T.x[i] = x; T.z[i] = z; T.y[i] = y; T.th[i] = th; T.k[i] = k; T.w[i] = keyed(WIDTH, i);
    th += k; x += Math.sin(th); z -= Math.cos(th); y += keyed(SLOPE, i);
  }
}
const look = (arr, s) => {
  const c = s < 0 ? 0 : s > LENGTH - 1.001 ? LENGTH - 1.001 : s;
  const i = c | 0;
  return arr[i] + (arr[i + 1] - arr[i]) * (c - i);
};
export const curvature = (s) => look(T.k, s);
export const heading = (s) => look(T.th, s);
export const halfWidth = (s) => look(T.w, s);
/** Riding surface without ramps, platforms or the chasm. Turns are banked. */
export const baseY = (s, x) => look(T.y, s) - x * look(T.k, s) * 40;
export const inGap = (s) => s > GAP.s0 && s < GAP.s1;

/** Track space to world position. */
export function toWorld(s, x, y, out) {
  const th = look(T.th, s);
  out.x = look(T.x, s) + Math.cos(th) * x;
  out.y = y;
  out.z = look(T.z, s) + Math.sin(th) * x;
  return out;
}

export function rampHeight(r, s) {
  const u = (s - r.s) / r.len;
  if (u < 0 || u > 1) return 0;
  if (r.table) return r.h * smooth(Math.min(u, 1 - u) * 2.6);
  return r.h * u ** 1.7;
}
export const railY = (r, s) => baseY(s, r.x) + (r.h > 3 ? r.h : 0.35 + (r.h - 0.35) * smooth((s - r.s) / 6));

const surf = { y: 0, blocked: null };
/** Highest surface a bike at height y can stand on. Reuses its return object. */
export function surface(s, x, y) {
  const b = baseY(s, x);
  let top = inGap(s) ? b - GAP.depth : b;
  surf.blocked = null;
  for (const r of RAMPS) {
    if (s < r.s) break;
    if (s > r.s + r.len || Math.abs(x - r.x) > r.w / 2) continue;
    const h = b + rampHeight(r, s);
    if (h <= y + 1) top = Math.max(top, h);
    else surf.blocked = r;
  }
  for (const p of PLATFORMS) {
    if (s < p.s || s > p.s + p.len || Math.abs(x - p.x) > p.w / 2) continue;
    const h = b + p.h;
    if (h <= y + 1) top = Math.max(top, h);
  }
  surf.y = top;
  return surf;
}

/** Score tokens: strings along rails and arcs over the ramps. */
export const TOKENS = [];
for (const r of RAILS) for (let i = 1; i < 5; i++) {
  const s = r.s + (r.len * i) / 5;
  TOKENS.push({ s, x: r.x, y: railY(r, s) + 1.5 });
}
for (const r of RAMPS) {
  if (r.table) continue;
  const end = r.s + r.len, lip = baseY(end, r.x) + r.h, v = r.mega ? 36 : 29;
  const vy = v * ((1.7 * r.h) / r.len + (baseY(end, r.x) - baseY(end - 1, r.x)));
  for (let i = 1; i < 5; i++) {
    const t = i * (r.mega ? 0.55 : 0.3);
    TOKENS.push({ s: end + v * t, x: r.x, y: lip + vy * t - 7.75 * t * t + 1.2 });
  }
}
