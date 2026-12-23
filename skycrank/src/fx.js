// Confetti, dust, sparks, boost trails, shadows and speed lines.
import * as THREE from '../vendor/three.module.js';
import * as T from './track.js';

const MAX = 900;
export const PARTY = [0xff2e7e, 0x19e3d2, 0xffd23c, 0xffffff, 0x8a4bff];
export class Particles {
  constructor(scene) {
    this.mesh = new THREE.InstancedMesh(new THREE.BoxGeometry(1, 1, 1), new THREE.MeshBasicMaterial(), MAX);
    this.mesh.frustumCulled = false; scene.add(this.mesh);
    this.p = Array.from({ length: MAX }, () => ({ life: 0, pos: new THREE.Vector3(), vel: new THREE.Vector3(), size: 0, g: 0, max: 1 }));
    this.i = 0; this.o = new THREE.Object3D(); this.c = new THREE.Color();
    this.o.scale.setScalar(0); this.o.updateMatrix();
    for (let i = 0; i < MAX; i++) { this.mesh.setMatrixAt(i, this.o.matrix); this.mesh.setColorAt(i, this.c); }
  }
  emit(pos, { n = 1, color = 0xffffff, spread = 3, vel, size = 0.12, life = 0.7, g = 9 }) {
    for (let k = 0; k < n; k++) {
      const q = this.p[this.i];
      q.pos.copy(pos);
      q.vel.set(Math.random() - 0.5, Math.random() - 0.5, Math.random() - 0.5).normalize().multiplyScalar(spread * (0.4 + Math.random() * 0.6));
      if (vel) q.vel.add(vel);
      q.size = size * (0.6 + Math.random() * 0.8); q.life = q.max = life * (0.6 + Math.random() * 0.6); q.g = g;
      this.c.set(Array.isArray(color) ? color[Math.floor(Math.random() * color.length)] : color);
      this.mesh.setColorAt(this.i, this.c);
      this.i = (this.i + 1) % MAX;
    }
    this.mesh.instanceColor.needsUpdate = true;
  }
  update(dt) {
    for (let i = 0; i < MAX; i++) {
      const q = this.p[i];
      if (q.life <= 0) continue;
      q.life -= dt; q.vel.y -= q.g * dt; q.vel.multiplyScalar(1 - 0.9 * dt); q.pos.addScaledVector(q.vel, dt);
      this.o.position.copy(q.pos); this.o.rotation.set(q.life * 9, q.life * 7, i);
      this.o.scale.setScalar(q.life > 0 ? q.size * Math.min(1, (q.life / q.max) * 2) : 0); this.o.updateMatrix();
      this.mesh.setMatrixAt(i, this.o.matrix);
    }
    this.mesh.instanceMatrix.needsUpdate = true;
  }
}

/** Ribbon of light behind the back wheel. */
export class Trail {
  constructor(scene, color) {
    this.n = 15; this.pts = [];
    this.pos = new Float32Array(this.n * 6); this.col = new Float32Array(this.n * 6);
    const g = new THREE.BufferGeometry();
    g.setAttribute('position', new THREE.BufferAttribute(this.pos, 3)); g.setAttribute('color', new THREE.BufferAttribute(this.col, 3));
    const idx = []; for (let i = 0; i < this.n - 1; i++) idx.push(i * 2, i * 2 + 1, i * 2 + 2, i * 2 + 1, i * 2 + 3, i * 2 + 2);
    g.setIndex(idx);
    this.mesh = new THREE.Mesh(g, new THREE.MeshBasicMaterial({ vertexColors: true, transparent: true, blending: THREE.AdditiveBlending, depthWrite: false, side: THREE.DoubleSide, fog: false }));
    this.mesh.frustumCulled = false; scene.add(this.mesh);
    this.color = new THREE.Color(color); this.power = 0;
  }
  update(dt, at, right, on, rainbow, time) {
    this.power += ((on ? 1 : 0) - this.power) * Math.min(1, dt * 7);
    this.pts.unshift({ p: at.clone(), r: right.clone() }); if (this.pts.length > this.n) this.pts.pop();
    this.mesh.visible = this.power > 0.02;
    if (!this.mesh.visible) return;
    if (rainbow) this.color.setHSL((time * 0.9) % 1, 1, 0.55);
    for (let i = 0; i < this.n; i++) {
      const q = this.pts[Math.min(i, this.pts.length - 1)], f = (1 - i / (this.n - 1)) * this.power * 0.6, w = 0.05 + 0.1 * (i / this.n);
      for (const k of [0, 1]) {
        const j = (i * 2 + k) * 3, sd = k ? w : -w;
        this.pos[j] = q.p.x + q.r.x * sd; this.pos[j + 1] = q.p.y + 0.3 + sd * 0.4; this.pos[j + 2] = q.p.z + q.r.z * sd;
        this.col[j] = this.color.r * f; this.col[j + 1] = this.color.g * f; this.col[j + 2] = this.color.b * f;
      }
    }
    this.mesh.geometry.attributes.position.needsUpdate = this.mesh.geometry.attributes.color.needsUpdate = true;
  }
  dispose(scene) { scene.remove(this.mesh); this.mesh.geometry.dispose(); }
}

/** Landing marker: a soft disc straight below the bike. */
export class Marker {
  constructor(scene, color) {
    this.mesh = new THREE.Mesh(new THREE.RingGeometry(0.55, 0.85, 24).rotateX(-Math.PI / 2), new THREE.MeshBasicMaterial({ color, transparent: true, opacity: 0.8, depthWrite: false }));
    this.disc = new THREE.Mesh(new THREE.CircleGeometry(0.75, 20).rotateX(-Math.PI / 2), new THREE.MeshBasicMaterial({ color: 0x1a0a20, transparent: true, opacity: 0.4, depthWrite: false }));
    scene.add(this.mesh, this.disc);
  }
  update(b, ring) {
    const y = T.surface(b.s, b.x, b.y).y, h = b.y - y;
    T.toWorld(b.s, b.x, y + 0.1, this.disc.position); this.mesh.position.copy(this.disc.position); this.mesh.position.y += 0.02;
    const pitch = Math.atan(T.baseY(b.s + 1, b.x) - T.baseY(b.s, b.x));
    for (const m of [this.mesh, this.disc]) m.rotation.set(pitch, -T.heading(b.s), 0, 'YXZ');
    this.disc.scale.setScalar(1 + Math.min(1.2, h * 0.08));
    this.mesh.visible = ring && h > 1.2; this.mesh.scale.setScalar(1 + Math.min(2.5, h * 0.14));
  }
  dispose(scene) { scene.remove(this.mesh, this.disc); }
}

export class SpeedLines {
  constructor(camera) {
    this.n = 70; this.d = Array.from({ length: this.n }, () => this.fresh({}, true));
    this.pos = new Float32Array(this.n * 6);
    const g = new THREE.BufferGeometry(); g.setAttribute('position', new THREE.BufferAttribute(this.pos, 3));
    this.mesh = new THREE.LineSegments(g, new THREE.LineBasicMaterial({ color: 0xffffff, transparent: true, opacity: 0, blending: THREE.AdditiveBlending, depthTest: false, fog: false }));
    this.mesh.frustumCulled = false; camera.add(this.mesh);
  }
  fresh(l, any) { const a = Math.random() * 6.28, r = 3.4 + Math.random() * 5; l.x = Math.cos(a) * r; l.y = Math.sin(a) * r; l.z = any ? -Math.random() * 40 : -40; return l; }
  update(dt, v, k) {
    this.mesh.material.opacity = k * 0.5; this.mesh.visible = k > 0.02;
    if (!this.mesh.visible) return;
    this.d.forEach((l, i) => {
      l.z += v * 2.4 * dt; if (l.z > -1) this.fresh(l);
      this.pos.set([l.x, l.y, l.z, l.x, l.y, l.z - 1.5 - k * 3], i * 6);
    });
    this.mesh.geometry.attributes.position.needsUpdate = true;
  }
}
