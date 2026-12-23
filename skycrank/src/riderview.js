// Rider and bike model. Limbs are solved each frame from hand, foot and hip
// targets, so every trick is just a different set of targets.
import * as THREE from '../vendor/three.module.js';
import * as T from './track.js';

const V = (x, y, z) => new THREE.Vector3(x, y, z);
const mat = (color, extra) => new THREE.MeshLambertMaterial({ color, flatShading: true, ...extra });
const cyl = new THREE.CylinderGeometry(1, 1, 1, 8).translate(0, 0.5, 0);
const taper = new THREE.CylinderGeometry(0.78, 1, 1, 8).translate(0, 0.5, 0);
const ball = new THREE.IcosahedronGeometry(1, 1), smoothBall = new THREE.IcosahedronGeometry(1, 2);
const box = new THREE.BoxGeometry(1, 1, 1);
const UP = V(0, 1, 0), tmp = V(0, 0, 0), dir = V(0, 0, 0);

function between(m, a, b, r) {
  dir.subVectors(b, a);
  const len = dir.length() || 1e-4;
  m.position.copy(a);
  m.quaternion.setFromUnitVectors(UP, dir.divideScalar(len));
  m.scale.set(r, len, r);
  return m;
}
const tube = (parent, a, b, r, material, geo = cyl) => { const m = new THREE.Mesh(geo, material); between(m, a, b, r); parent.add(m); return m; };
const blob = (parent, p, sx, sy, sz, material, geo = ball) => {
  const m = new THREE.Mesh(geo, material); m.position.copy(p); m.scale.set(sx, sy, sz); parent.add(m); return m;
};

/** Merge a group's own meshes into one vertex-coloured mesh to save draw calls. */
const paintwork = new THREE.MeshLambertMaterial({ vertexColors: true, flatShading: true });
function bake(group) {
  const pos = [], col = [], v = V(0, 0, 0), parts = group.children.filter((c) => c.isMesh);
  for (const m of parts) {
    m.updateMatrix();
    const g = m.geometry.index ? m.geometry.toNonIndexed() : m.geometry, a = g.attributes.position, c = m.material.color;
    for (let i = 0; i < a.count; i++) { v.fromBufferAttribute(a, i).applyMatrix4(m.matrix); pos.push(v.x, v.y, v.z); col.push(c.r, c.g, c.b); }
    group.remove(m);
  }
  const g = new THREE.BufferGeometry();
  g.setAttribute('position', new THREE.Float32BufferAttribute(pos, 3)); g.setAttribute('color', new THREE.Float32BufferAttribute(col, 3));
  g.computeVertexNormals();
  group.add(new THREE.Mesh(g, paintwork));
}

const STEER = V(0, 0, -0.4), CRANK = V(0, 0.33, 0.04);
const LIMB = { arm: 0.31, leg: 0.43 };

function wheel(tyre, rim) {
  const g = new THREE.Group();
  const t = new THREE.Mesh(new THREE.TorusGeometry(0.25, 0.045, 8, 20).rotateY(Math.PI / 2), tyre);
  const r = new THREE.Mesh(new THREE.TorusGeometry(0.205, 0.016, 5, 20).rotateY(Math.PI / 2), rim);
  g.add(t, r);
  for (let i = 0; i < 4; i++) {
    const a = (i / 4) * Math.PI;
    tube(g, V(0, Math.cos(a) * 0.2, Math.sin(a) * 0.2), V(0, -Math.cos(a) * 0.2, -Math.sin(a) * 0.2), 0.007, rim);
  }
  tube(g, V(-0.06, 0, 0), V(0.06, 0, 0), 0.03, rim);
  return g;
}

export class RiderView {
  constructor(look) {
    this.look = look;
    this.root = new THREE.Group();
    this.root.rotation.order = 'YXZ';
    this.pivot = new THREE.Group(); // turns around the centre of mass
    this.body = new THREE.Group(); // everything, offset back down
    this.root.add(this.pivot); this.pivot.add(this.body);
    this.root.scale.setScalar(1.22);
    this.bike = new THREE.Group(); this.rider = new THREE.Group();
    this.body.add(this.bike, this.rider);
    this.whip = 0; this.pedal = 0; this.time = 0; this.pose = null; this.lookYaw = 0;
    this.buildBike(); this.buildRider();
    for (const g of [this.fw, this.rw, this.cranks, this.front, this.rear, this.torso, this.head, this.hair]) bake(g);
    this.root.traverse((o) => { if (o.isMesh) o.castShadow = true; });
  }

  buildBike() {
    const paint = mat(this.look.bike), dark = mat(0x15161c), metal = mat(0xc9cede), grip = mat(this.look.jersey);
    this.front = new THREE.Group(); this.rear = new THREE.Group();
    this.front.position.copy(STEER); this.rear.position.copy(STEER);
    this.bike.add(this.front, this.rear);
    const f = (x, y, z) => V(x, y, z).sub(STEER);
    this.fw = wheel(dark, metal); this.fw.position.copy(f(0, 0.29, -0.5)); this.front.add(this.fw);
    this.rw = wheel(dark, metal); this.rw.position.copy(f(0, 0.29, 0.48)); this.rear.add(this.rw);
    for (const x of [-0.065, 0.065]) {
      tube(this.front, f(x, 0.29, -0.5), f(x, 0.62, -0.42), 0.02, metal);
      tube(this.front, f(x * 0.6, 0.72, -0.39), f(x * 3.4, 0.96, -0.37), 0.017, metal);
      tube(this.front, f(x * 3.2, 0.95, -0.37), f(x * 5.6, 0.98, -0.33), 0.027, grip);
      tube(this.rear, f(x, 0.29, 0.48), f(x * 0.5, 0.33, 0.04), 0.017, paint);
      tube(this.rear, f(x, 0.29, 0.48), f(x * 0.4, 0.58, 0.2), 0.014, paint);
    }
    tube(this.front, f(-0.21, 0.88, -0.38), f(0.21, 0.88, -0.38), 0.015, metal);
    tube(this.front, f(0, 0.6, -0.42), f(0, 0.76, -0.39), 0.035, paint);
    tube(this.rear, f(0, 0.68, -0.39), f(0, 0.56, 0.18), 0.028, paint);
    tube(this.rear, f(0, 0.62, -0.4), f(0, 0.33, 0.04), 0.033, paint);
    tube(this.rear, f(0, 0.33, 0.04), f(0, 0.62, 0.21), 0.026, paint);
    blob(this.rear, f(0, 0.65, 0.23), 0.06, 0.035, 0.13, dark);
    this.cranks = new THREE.Group(); this.cranks.position.copy(f(0, 0.33, 0.04)); this.rear.add(this.cranks);
    tube(this.cranks, V(0.05, 0, 0), V(0.062, 0, 0), 0.085, metal);
    for (const sd of [-1, 1]) {
      tube(this.cranks, V(0.07 * sd, 0, 0), V(0.08 * sd, 0, -0.16 * sd), 0.016, metal);
      blob(this.cranks, V(0.14 * sd, 0, -0.16 * sd), 0.11, 0.022, 0.09, dark, box);
    }
  }

  buildRider() {
    const { look, rider } = this;
    const skin = mat(look.skin), shirt = mat(look.jersey), pants = mat(look.pants), shoe = mat(0xf2f2f2);
    const hair = mat(look.hairColor), tip = mat(look.tip), trim = mat(look.bike);
    this.torso = new THREE.Group(); rider.add(this.torso);
    blob(this.torso, V(0, 0.02, 0), 0.155, 0.13, 0.125, pants);
    tube(this.torso, V(0, 0.06, 0), V(0, 0.5, 0), 0.165, shirt, new THREE.CylinderGeometry(1.12, 0.88, 1, 9).translate(0, 0.5, 0));
    blob(this.torso, V(0, 0.49, 0), 0.19, 0.075, 0.13, shirt);
    blob(this.torso, V(0, 0.29, 0), 0.184, 0.045, 0.184, trim, new THREE.CylinderGeometry(1, 1, 1, 9));
    tube(this.torso, V(0, 0.5, 0), V(0, 0.62, 0), 0.055, skin);
    this.head = new THREE.Group(); this.head.position.set(0, 0.7, 0); this.torso.add(this.head);
    const h = this.head;
    blob(h, V(0, 0, 0), 0.125, 0.15, 0.135, skin, smoothBall);
    blob(h, V(0, -0.025, -0.135), 0.024, 0.024, 0.025, skin);
    const white = mat(0xffffff), black = mat(0x120c0a);
    const lip = mat(new THREE.Color(look.skin).multiplyScalar(0.55).lerp(new THREE.Color(0x8c2f3a), 0.35));
    for (const sd of [-1, 1]) {
      blob(h, V(0.05 * sd, 0.02, -0.12), 0.024, 0.02, 0.015, white);
      blob(h, V(0.05 * sd, 0.02, -0.134), 0.011, 0.013, 0.006, black);
      blob(h, V(0.128 * sd, -0.01, 0.01), 0.018, 0.034, 0.024, skin);
      tube(h, V(0.025 * sd, 0.05, -0.133), V(0.078 * sd, 0.054, -0.118), 0.007, black);
    }
    // easy smile
    const smile = [V(-0.045, -0.064, -0.114), V(-0.02, -0.08, -0.12), V(0.02, -0.08, -0.12), V(0.045, -0.064, -0.114)];
    for (let i = 0; i < 3; i++) tube(h, smile[i], smile[i + 1], 0.0075, lip);
    // open-face skate-style lid so faces and hair stay visible
    const helmet = mat(look.helmet);
    const shell = new THREE.Mesh(new THREE.SphereGeometry(1, 14, 7, 0, Math.PI * 2, 0, Math.PI * 0.53), helmet);
    shell.position.set(0, 0.045, 0.008); shell.scale.set(0.158, 0.15, 0.172); h.add(shell);
    blob(h, V(0, 0.065, -0.17), 0.115, 0.012, 0.065, helmet, box);
    for (const x of [-0.05, 0, 0.05]) blob(h, V(x, 0.178 - Math.abs(x) * 0.35, 0.02), 0.012, 0.018, 0.09, trim, box);
    this.hair = new THREE.Group(); h.add(this.hair);
    this.buildHair(look.hair, hair, tip);

    const limb = (r1, r2, m1, m2, joint) => ({
      a: rider.add(new THREE.Mesh(taper, m1)).children.at(-1), b: rider.add(new THREE.Mesh(taper, m2)).children.at(-1),
      j: blob(rider, V(0, 0, 0), joint, joint, joint, m1), r1, r2,
    });
    this.arms = [-1, 1].map(() => ({ ...limb(0.058, 0.044, shirt, skin, 0.052), end: blob(rider, V(0, 0, 0), 0.05, 0.045, 0.055, skin) }));
    this.legs = [-1, 1].map(() => ({ ...limb(0.088, 0.066, pants, pants, 0.076), end: blob(rider, V(0, 0, 0), 0.055, 0.045, 0.125, shoe) }));
  }

  buildHair(style, hair, tip) {
    const g = this.hair;
    if (style === 'braids') {
      for (let i = -3; i <= 3; i++) {
        const a = V(i * 0.034, -0.02, 0.13 - Math.abs(i) * 0.012), b = V(i * 0.052, -0.36 + Math.abs(i) * 0.02, 0.17);
        for (let k = 0; k < 6; k++) blob(g, a.clone().lerp(b, k / 5), 0.021, 0.038, 0.021, k === 4 ? tip : hair);
      }
    } else if (style === 'locs') {
      for (let i = 0; i < 15; i++) {
        const t = -0.12 + (i / 14) * (Math.PI + 0.24), r = 0.128;
        const a = V(Math.cos(t) * r, 0.02, Math.sin(t) * r);
        tube(g, a, V(a.x * 1.28, -0.2 - (i % 3) * 0.025, a.z * 1.28), 0.02, hair);
      }
    } else if (style === 'afro') {
      // full and round behind the ears, clear of the face
      for (const [y, r, n, k] of [[0.035, 0.15, 9, 0.075], [-0.045, 0.145, 8, 0.082], [-0.11, 0.1, 5, 0.07]]) {
        for (let i = 0; i < n; i++) {
          const t = 0.12 + (i / (n - 1)) * (Math.PI - 0.24);
          blob(g, V(Math.cos(t) * r, y, 0.015 + Math.sin(t) * r), k, k, k, hair);
        }
      }
    } else if (style === 'ponytail') {
      tube(g, V(0, 0, 0.13), V(0, -0.1, 0.25), 0.04, hair); tube(g, V(0, -0.08, 0.24), V(0, -0.34, 0.27), 0.05, hair, taper);
    } else if (style === 'spikes') {
      for (let i = 0; i < 5; i++) tube(g, V(0, 0.15 - Math.abs(i - 1) * 0.02, -0.1 + i * 0.065), V(0, 0.3 - i * 0.025, -0.08 + i * 0.085), 0.03, hair, new THREE.ConeGeometry(1, 1, 5).translate(0, 0.5, 0));
    } else blob(g, V(0, -0.02, 0.05), 0.135, 0.09, 0.115, hair);
  }

  /** Two-bone solve. pole says which way the joint bends. */
  solve(l, a, target, len, pole, footQ) {
    dir.subVectors(target, a);
    let d = dir.length();
    const end = tmp.copy(target);
    if (d > len * 1.98) { d = len * 1.98; end.copy(a).addScaledVector(dir.normalize(), d); } else dir.divideScalar(d || 1);
    const bend = Math.sqrt(Math.max(0, len * len - (d * d) / 4));
    const side = pole.clone().addScaledVector(dir, -pole.dot(dir)).normalize();
    const mid = a.clone().addScaledVector(dir, d / 2).addScaledVector(side, bend);
    const e = end.clone();
    between(l.a, a, mid, l.r1); between(l.b, mid, e, l.r2);
    l.j.position.copy(mid); l.end.position.copy(e);
    if (footQ) l.end.quaternion.copy(footQ);
  }

  targets(id, uber, t, crouch, tuck) {
    const c = Math.cos(this.pedal) * 0.16, s = Math.sin(this.pedal) * 0.16;
    const p = {
      hip: V(0, 1.02 - crouch * 0.27, 0.27 + crouch * 0.08), lean: 0.86 + crouch * 0.24, yaw: 0, bikeRoll: 0, bikeLift: 0,
      hands: [V(-0.33, 1.0, -0.35), V(0.33, 1.0, -0.35)],
      feet: [V(-0.14, CRANK.y + 0.06 + s, CRANK.z + c), V(0.14, CRANK.y + 0.06 - s, CRANK.z - c)],
    };
    if (tuck) { p.hip.y -= 0.1 * tuck; p.lean += 0.12 * tuck; }
    if (id < 0) return p;
    if (!uber && id === 0) { // tailwhip
      p.hip.set(0, 1.2, 0.12); p.lean = 0.7;
      p.feet = [V(-0.17, 0.78, -0.02), V(0.17, 0.86, -0.06)];
    } else if (!uber && id === 1) { // superman
      p.hip.set(0, 1.22, 0.5); p.lean = 1.42;
      p.feet = [V(-0.2, 1.24, 1.36), V(0.2, 1.34, 1.34)];
    } else if (!uber) { // no hander
      p.hip.set(0, 0.92, 0.26); p.lean = 0.02;
      p.hands = [V(-0.75, 1.62 + Math.sin(t * 9) * 0.05, 0.12), V(0.75, 1.62 + Math.sin(t * 9) * 0.05, 0.12)];
    } else if (id === 0) { // helicopter
      const w = t * 11;
      p.hip.set(0, 1.93, -0.36); p.lean = Math.PI; p.yaw = w;
      p.hands = [V(-Math.cos(w) * 0.12, 1.0, -0.36 + Math.sin(w) * 0.12), V(Math.cos(w) * 0.12, 1.0, -0.36 - Math.sin(w) * 0.12)];
      p.feet = [-1, 1].map((q) => V(Math.cos(w) * 0.62 * q, 2.4, -0.36 - Math.sin(w) * 0.62 * q));
    } else if (id === 1) { // magic carpet
      p.bikeRoll = Math.PI / 2; p.bikeLift = 0.36;
      p.hip.set(0, 1.12 + Math.sin(t * 7) * 0.03, 0); p.lean = 0.12; p.yaw = Math.PI / 2;
      p.feet = [V(0, 0.44, 0.34), V(0, 0.44, -0.34)];
      p.hands = [V(0.05, 1.5 + Math.sin(t * 7) * 0.1, 0.72), V(0.05, 1.5 - Math.sin(t * 7) * 0.1, -0.72)];
    } else { // rocket rodeo
      p.hip.set(0, 1.12, -0.36); p.lean = -0.1; p.yaw = Math.PI;
      p.hands = [V(0.12, 0.78, 0.18), V(-0.42 + Math.sin(t * 14) * 0.16, 2.05, -0.3)];
      p.feet = [V(0.34, 0.72, -0.02), V(-0.34, 0.72, -0.02)];
    }
    return p;
  }

  update(b, dt, idle = false) {
    this.time += dt;
    // placement
    T.toWorld(b.s, b.x, b.y, this.root.position);
    this.lookYaw = -T.heading(b.s) - b.yaw;
    this.root.rotation.set(b.pitch, this.lookYaw, 0);
    this.body.position.y = -0.85; this.pivot.position.y = 0.85;
    const flip = new THREE.Quaternion().setFromAxisAngle(V(1, 0, 0), b.flip.a);
    const spin = new THREE.Quaternion().setFromAxisAngle(UP, -(b.spin.a + b.revert));
    const lean = new THREE.Quaternion().setFromAxisAngle(V(0, 0, 1), -b.lean);
    this.pivot.quaternion.copy(flip).multiply(spin).multiply(lean);

    // wheels and cranks
    this.fw.rotation.x -= (b.v * dt) / 0.36; this.rw.rotation.x -= (b.v * dt) / 0.36;
    if (b.state === 'ground' && !idle) this.pedal += dt * (b.boosting ? 15 : 9);
    this.cranks.rotation.x = -this.pedal + Math.PI;
    this.front.rotation.y = b.state === 'ground' ? -b.lean * 0.5 : 0;

    // tailwhip keeps turning until the frame is back in line
    const TAU = Math.PI * 2;
    if (b.trick === 0 && !b.uber && b.trickHeld > 0.05 && b.trickAmt > 0.5) this.whip += dt * 11;
    else if (this.whip % TAU > 0.01) this.whip = Math.min(this.whip + dt * 16, Math.ceil(this.whip / TAU) * TAU);
    else this.whip = 0;
    this.rear.rotation.y = this.whip;

    // blend targets
    const crouch = Math.max(b.charge * 0.9, b.squash, b.state === 'air' ? 0.25 : 0);
    const want = this.targets(b.trick, b.uber, b.trickHeld, crouch, b.boosting ? 1 : 0);
    const releasing = b.trick >= 0 && b.trickAmt < 1;
    const rest = releasing ? this.targets(-1, false, 0, crouch, 0) : null;
    const mix = (a, c) => (rest ? c.clone().lerp(a, b.trickAmt) : a);
    const n = (a, c) => (rest ? c + (a - c) * b.trickAmt : a);
    const p = rest ? {
      hip: mix(want.hip, rest.hip), lean: n(want.lean, rest.lean), yaw: want.yaw % TAU * b.trickAmt,
      bikeRoll: n(want.bikeRoll, 0), bikeLift: n(want.bikeLift, 0),
      hands: want.hands.map((h, i) => mix(h, rest.hands[i])), feet: want.feet.map((h, i) => mix(h, rest.feet[i])),
    } : want;
    this.bike.rotation.set(0, 0, p.bikeRoll); this.bike.position.set(p.bikeRoll * 0.33, p.bikeLift, 0);
    if (b.state === 'grind') { this.bike.rotation.y = 0; this.rider.position.y = Math.sin(this.time * 30) * 0.008; } else this.rider.position.y = 0;

    this.torso.position.copy(p.hip);
    this.torso.rotation.set(-p.lean, p.yaw, 0, 'YXZ');
    // keep looking where you are going, except when upside down
    this.head.rotation.x = p.lean < 2 ? p.lean * 0.82 : 0.3;
    this.hair.rotation.x = Math.max(-0.7, Math.min(0.9, (b.state === 'air' ? b.vy * 0.04 : -b.v * 0.012) + Math.sin(this.time * 11) * 0.04));
    if (this.look.hair === 'spikes' || this.look.hair === 'afro' || this.look.hair === 'short') this.hair.rotation.x = 0;

    const q = this.torso.quaternion;
    const fwd = V(0, 0, -1).applyQuaternion(new THREE.Quaternion().setFromAxisAngle(UP, p.yaw));
    for (let i = 0; i < 2; i++) {
      const sd = i ? 1 : -1;
      const sh = V(0.2 * sd, 0.47, 0).applyQuaternion(q).add(p.hip);
      const hp = V(0.09 * sd, 0, 0).applyQuaternion(q).add(p.hip);
      this.solve(this.arms[i], sh, p.hands[i], LIMB.arm, V(sd * 0.8, -0.5, 0.5).applyQuaternion(new THREE.Quaternion().setFromAxisAngle(UP, p.yaw)));
      const knee = fwd.clone().add(V(sd * 0.25, 0.2, 0));
      this.solve(this.legs[i], hp, p.feet[i], LIMB.leg, knee, b.trick === 1 && !b.uber ? undefined : new THREE.Quaternion().setFromAxisAngle(UP, p.yaw));
    }

    // wipeout: rider and bike part company
    if (b.state === 'bail') {
      const t = 1.5 - b.bailT, k = Math.min(1, t / 0.9), hop = Math.sin(k * Math.PI);
      this.rider.position.set(-0.5 * k, hop * 1.1 - 0.5 * k, -1.6 * k); this.rider.rotation.set(-k * 7.4, k * 2, 0);
      this.bike.position.set(0.8 * k, hop * 0.7 + 0.1, 0.4 * k); this.bike.rotation.set(k * 2, k * 5, 1.45 * k);
    } else { this.rider.rotation.set(0, 0, 0); this.rider.position.x = this.rider.position.z = 0; }
  }
}
