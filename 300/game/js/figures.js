// Jointed cut-outs: every pose is a handful of painted pieces turning on their pivots.
import { mat, mul } from './stage.js';
export function loadParts(j) { const P = {}; for (const n in j.parts) { const [x, y, w, h, px, py, s] = j.parts[n]; P[n] = { t: 0, u0: x / j.w, v0: y / j.h, u1: (x + w) / j.w, v1: (y + h) / j.h, x0: -px / s, x1: (w - px) / s, y0: -(h - py) / s, y1: py / s }; } return P; }
const { sin, cos, PI, max, min, abs } = Math; export const lerp = (a, b, t) => a + (b - a) * t, clamp = (v, a, b) => max(a, min(b, v)), ease = (t) => t * t * (3 - 2 * t);
const key = (k, t) => { for (let i = 1; i < k.length; i++) if (t <= k[i][0]) { const a = k[i - 1], b = k[i], q = ease(clamp((t - a[0]) / (b[0] - a[0] || 1), 0, 1)); return a.map((v, n) => lerp(v, b[n], q)); } return k[k.length - 1]; };
// each pose: time, upper arm, forearm, wrist, blade length, body lean, forward dip
const SW = [
  [[0, 1.5, .5, .1, 1, -.05, 0], [.3, 2.35, .5, .3, 1, -.12, 0], [.52, 3.7, .4, .2, .85, .12, .07], [.72, 4.5, .5, .5, .9, .16, .08], [1, 3.2, .7, .2, 1, .04, 0]],
  [[0, 3.9, .6, .4, 1, .1, 0], [.28, 4.6, .6, .5, 1, .16, 0], [.52, 2.9, .2, -.2, .85, -.08, .07], [.72, 1.7, .1, -.6, .95, -.16, .08], [1, 1, .4, .2, 1, 0, 0]],
  [[0, 2.2, .5, .1, 1, -.06, 0], [.36, 2.95, .7, .2, 1.1, -.12, -.06], [.55, 2.75, .1, 0, .55, .05, .16], [.75, 1.5, .1, -.3, 1.05, .08, .13], [1, .7, .4, .4, 1, 0, 0]],
  [[0, 1.4, .5, 0, 1, -.1, 0], [.3, 1.1, .2, -.4, 1.1, -.2, .05], [.5, 3.6, .2, 0, 1.15, .2, .1], [.72, 6.2, .1, 0, 1.15, -.1, .1], [1, 6.9, .4, .4, 1, 0, 0]]];
const SP = [[[0, 1, 1, 0, .9, 0, 0], [.28, 1.35, 1.25, 0, .8, -.1, -.04], [.5, 2.2, .5, 0, .5, .1, .15], [.68, 2.15, .5, 0, .55, .1, .13], [1, .8, .9, 0, 1, 0, 0]],
  [[0, 1, 1, 0, .9, 0, 0], [.36, 1.2, 1.5, 0, .85, -.16, -.06], [.52, 2.35, .4, 0, .42, .14, .24], [.76, 2.3, .4, 0, .45, .14, .22], [1, .8, .9, 0, 1, 0, 0]]];
/** Perseus, seen from behind. a: {x,y,z,run,phase,t,atk:{w,k,t},block,shield,weapon,flash,tilt,c,aim} */
export function perseus(S, P, a) {
  const o = { c: a.c, flash: a.flash, rim: 1 }, ph = a.phase, run = a.run, bob = abs(sin(ph)) * .07 * run + sin(a.t * 2.2) * .008;
  let A = a.weapon ? [0, .55, .75, 0, 1, 0, 0] : [0, .3 + .1 * sin(ph) * run, .25 + run * .25, .25, 1, 0, 0]; if (a.atk) A = key(a.atk.w ? SP[a.atk.k > 2 ? 1 : 0] : SW[a.atk.k], a.atk.t); else if (a.block > .1) { A = [0, lerp(A[1], .9, a.block), lerp(A[2], .9, a.block), .2, 1, 0, .04 * a.block]; }
  const R = mat(a.x, a.y + bob - A[6] * .35, -A[5] - sin(ph) * .03 * run + (a.tilt || 0), 1 - A[6] * .1, 1 - A[6] * .35), z = a.z, J = (x, y, r, sx = 1, sy = sx) => mul(R, mat(x, y, r, sx, sy)), s = sin(ph);
  S.part(P.per_legl, J(-.181, .74, .03 * s * run, 1, 1 - max(0, s) * .34 * run), z, o); S.part(P.per_legr, J(.223, .48, .03 * s * run, 1, 1 - max(0, -s) * .5 * run), z, o);
  const sh = P['sh_' + a.shield], bl = a.block, larm = lerp(-.12 - run * .1 * s, -.95, bl), hx = -.234 + sin(larm) * .47, hy = 1.344 - cos(larm) * .47, bash = a.bash || 0;
  const drawShield = () => { const front = bl < .5 && !bash, m = J(lerp(hx - .06, -.12, max(bl, bash)), lerp(hy + .12, 1.15 + bash * .25, max(bl, bash)), front ? .12 + .05 * s * run : -.1, front ? lerp(.74, .2, bl * 2) : lerp(.5, 1.02, bash || (bl - .5) * 2), 1 - bash * .15); S.part(front ? sh : P.sh_back, m, z, o); };
  if (bl >= .5 || bash) drawShield();
  const u = A[1], f = A[1] + A[2], U = J(.234, 1.5, u), F = mul(U, mat(.064, -.297, A[2])), up = cos(u) < .1; // a raised arm is on the far side of the body
  const arm = () => {
    S.part(P.per_uarm, U, z, o); const h = mul(F, mat(.03, -.33, 0));
    if (a.weapon) { const th = a.atk ? clamp(-(a.aim || 0) * .16 - .02, -.5, .5) - f + A[5] : lerp(-.12, .1, bl) - f, q = a.atk ? sin(clamp((a.atk.t - .3) / .5, 0, 1) * PI) * .6 : 0; S.part(P.spear, mul(h, mul(mat(0, 0, th, 1.7 - A[6], A[4]), mat(0, q, 0))), z, o); }
    else S.part(P.sword, mul(h, mat(0, 0, PI + A[3], 1, A[4])), z, o);
    S.part(P.per_farm, F, z, o);
  };
  if (up) arm();
  S.part(P.per_larm, J(-.234, 1.344, larm), z, o);
  const wind = a.wind, spd = run * .16 + .05; S.part(P.per_body, R, z, { ...o, nx: 4, ny: 10, warp: (L, u, v) => { const k = clamp(.72 - v, 0, .72); L[0] += (sin(a.t * 3.1 - v * 5 + ph * .5) * .07 + wind * .16 + (u - .5) * sin(a.t * 4 + v * 7) * .09) * k * (1 + spd * 5); L[1] += k * k * (run * .22 + .03 * sin(a.t * 2.6 + u * 5)); } });
  if (!up) arm(); if (bl < .5 && !bash) drawShield();
}
const sway = (a, k = 1) => (L, u, v) => { const q = clamp(.55 - v, 0, .55) * k; L[0] += sin(a.t * 3 + a.id - v * 5) * .09 * q + (a.wind || 0) * .08 * q; };
/** Persian foot soldier or Immortal. w: wind-up 0..1, s: strike 0..1 */
export function levy(S, P, a) {
  const imm = a.kind === 'immortal', o = { c: a.c, flash: a.flash, stone: a.stone, fog: a.fog }, w = a.w, s = a.s, st = sin(a.phase), R = mat(a.x, a.y + abs(st) * .06 * a.run, (a.tilt || 0) - st * .035 * a.run - w * .14 + s * .12, a.k * (1 + s * .1), a.k * (1 + s * .1 - w * .03));
  const z = a.z, tgt = clamp(a.aim || 0, -1.2, 1.2), hx = -.281, hy = 1.42;
  const spear = () => { const h = mul(R, mat(hx + s * .1, hy + w * .2 - s * .35 - .06, 0)); if (imm) S.part(P.sabre, mul(h, mat(0, 0, .35 - w * .9 + s * (2.5 - tgt * .3))), z, o); else { const r = lerp(lerp(.04, -.16, w), 2.72 - tgt * .42, s > 0 ? 1 : 0); S.part(P.spear, mul(h, mul(mat(0, 0, r, 1 + s * .5, s > 0 ? .4 + s * .35 : 1), mat(0, s * .5 + w * .1, 0))), z, o); } };
  if (!s) spear(); S.part(imm ? P.imm_body : P.levy_body, R, z, { ...o, nx: 3, ny: 6, warp: sway(a) });
  if (imm) S.part(P.sabre, mul(R, mat(.24, .74, -2.5 + w * 1.7 - s * .9)), z, o);
  S.part(P.levy_hand, mul(R, mat(hx + s * .1, 1.471 + w * .2 - s * .35, 0)), z, o); if (s) spear();
}
/** Shield-bearer, and the God-King's Champion at a larger scale. */
export function guard(S, P, a) {
  const o = { c: a.c, flash: a.flash, stone: a.stone, fog: a.fog }, w = a.w, s = a.s, st = sin(a.phase), g = a.guard ? .06 : 0, R = mat(a.x, a.y + abs(st) * .05 * a.run, (a.tilt || 0) - st * .03 * a.run - w * .1 + s * .1, a.k * (1 + s * .12 + g), a.k * (1 + s * .12 + g * .5)), tgt = clamp(a.aim || 0, -1.2, 1.2);
  const h = mul(R, mat(-.44, .86 + w * .35 + s * .1, 0)), sp = () => S.part(P.spear, mul(h, mul(mat(0, 0, s > 0 ? 2.75 - tgt * .4 : lerp(-.07, -.3, w), 1.1 + s * .5, s > 0 ? .4 + s * .35 : 1.05), mat(0, s * .5 + .15, 0))), a.z, o);
  if (!s) sp(); S.part(a.kind === 'champion' ? P.champ : P.guard, R, a.z, { ...o, nx: 3, ny: 6, warp: sway(a, .7) }); if (s) sp();
}
export function whole(S, P, n, a) { const st = sin(a.phase), big = n === 'elephant', gal = n === 'rider'; S.part(P[n], mat(a.x, a.y + abs(st) * (gal ? .2 : .06) * a.run, (a.tilt || 0) - st * (big ? .02 : .035) * a.run - a.w * .1 + a.s * .08, a.k * (1 + a.s * .12), a.k * (1 + a.s * .1 + (gal ? st * .03 * a.run : 0) + (big ? a.w * .06 : 0))), a.z, { c: a.c, flash: a.flash, stone: a.stone, fog: a.fog, nx: big ? 6 : 3, ny: 8, warp: big ? (L, u, v) => { const tr = clamp(.62 - v, 0, .5) * max(0, 1 - abs(u - .5) * 7); L[0] += sin(a.t * 1.7) * .5 * tr; if (v > .45 && v < .72) L[0] += (u - .5) * sin(a.t * 2.3) * .12; } : sway(a, .8) }); }
export function giant(S, P, a) {
  const o = { c: a.c, flash: a.flash, stone: a.stone }, st = sin(a.phase), R = mat(a.x, a.y + abs(st) * .08 * a.run, (a.tilt || 0) - st * .03 * a.run - a.w * .12 + a.s * .16, a.k * (1 + a.s * .1), a.k * (1 + a.s * .06)), arm = () => S.part(P.giant_arm, mul(R, mat(-.6, 2.25 + a.w * .3, lerp(-a.w * .75, 2.3, a.s), 1 + a.s * .25)), a.z, o);
  if (!a.s) arm(); S.part(P.giant, R, a.z, { ...o, nx: 3, ny: 6, warp: sway(a, .4) }); if (a.s) arm();
}
/** Spartans and the king, seen from behind. s: thrust 0..1 */
export function spartan(S, P, a) {
  const st = sin(a.phase), s = a.s, R = mat(a.x, a.y + abs(st) * .06 * a.run, (a.tilt || 0) - st * .03 * a.run - s * .08, a.k * (1 - s * .04), a.k * (1 - s * .1)), o = { c: a.c, flash: a.flash };
  if (s > .05) S.part(P.spa_arm, mul(R, mat(.233, 1.398 + s * .35, clamp(-(a.aim || 0) * .16, -.4, .4) * s + .1 * s, 1 - s * .12, 1 - s * .3)), a.z, o);
  S.part(P[a.body || 'spa_body'], R, a.z, { ...o, nx: 3, ny: 7, warp: (L, u, v) => { const k = clamp(.62 - v, 0, .62) * clamp(1.3 - u * 1.6, 0, 1); L[0] += (sin(a.t * 3 + a.id - v * 5) * .12 + (a.wind || 0) * .15 - .1 * a.run) * k; L[1] += k * a.run * .12; } });
  if (s <= .05) S.part(P.spa_arm, mul(R, mat(.233, 1.398, .03 * st * a.run - (a.wall || 0) * .1)), a.z, o);
}
