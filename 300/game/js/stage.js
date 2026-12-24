// The painted stage: cut-out figures standing in a real 3D space, drawn back to front in one batch.
const FLOATS = 15, MAXV = 65000;
export const T = { fig: 0, sky: 1, temple: 2, rock: 3, ground: 4, fx: 5 };
const VS = `#version 300 es
layout(location=0) in vec3 p;layout(location=1) in vec2 uv;layout(location=2) in vec4 c;layout(location=3) in vec4 e;layout(location=4) in vec2 g;
uniform mat4 M;out vec2 u;out vec4 col;out vec4 ex;out float rim;flat out int tx;void main(){u=uv;col=c;ex=e;rim=g.y;tx=int(g.x+.5);gl_Position=M*vec4(p,1.);}`;
const FS = `#version 300 es
precision highp float;in vec2 u;in vec4 col;in vec4 ex;in float rim;flat in int tx;uniform sampler2D t0,t1,t2,t3,t4,t5;uniform vec3 fog,glow;uniform vec2 px;out vec4 o;
void main(){vec2 a=dFdx(u),b=dFdy(u);vec4 t;float r=0.;
 if(tx==0){t=textureGrad(t0,u,a,b);if(rim>0.){float q=textureGrad(t0,u+vec2(0.,-3.5*px.y),a,b).a*.5+textureGrad(t0,u+vec2(3.*px.x,-1.5*px.y),a,b).a*.5;r=max(0.,t.a-q)*rim;}}
 else if(tx==1)t=textureGrad(t1,u,a,b);else if(tx==2)t=textureGrad(t2,u,a,b);else if(tx==3)t=textureGrad(t3,u,a,b);else if(tx==4)t=textureGrad(t4,u,a,b);else t=textureGrad(t5,u,a,b);
 vec3 k=t.rgb*col.rgb+r*glow*t.a+min(ex.y,.36)*t.a*vec3(1.,.66,.45);float l=dot(k,vec3(.35,.5,.15));k=mix(k,vec3(.62,.58,.52)*(l*1.5+.1*t.a),ex.w);
 k=mix(k,fog*t.a,ex.x);o=vec4(k*col.a,t.a*col.a*(1.-ex.z));}`;
const PV = `#version 300 es
void main(){vec2 p=vec2(gl_VertexID==1?3.:-1.,gl_VertexID==2?3.:-1.);gl_Position=vec4(p,0.,1.);}`;
const PF = `#version 300 es
precision highp float;uniform sampler2D t;uniform vec2 px;uniform float time,hurt,low,wrath,fade,soft;out vec4 o;
float h(vec2 p){vec3 q=fract(vec3(p.xyx)*.1031);q+=dot(q,q.yzx+33.33);return fract((q.x+q.y)*q.z);}
float n(vec2 x){vec2 i=floor(x),f=fract(x);f=f*f*(3.-2.*f);return mix(mix(h(i),h(i+vec2(1,0)),f.x),mix(h(i+vec2(0,1)),h(i+vec2(1,1)),f.x),f.y);}
void main(){vec2 fc=gl_FragCoord.xy,u=fc*px;vec3 c=texture(t,u).rgb;vec3 b=textureLod(t,u,4.).rgb*.45+textureLod(t,u,5.5).rgb*.55;c+=max(b-.5,0.)*vec3(.5,.42,.32);
 float l=dot(c,vec3(.3,.59,.11));c=mix(c,c*c*(3.-2.*c),.38);c*=mix(vec3(.95,.93,.97),vec3(1.05,1.,.93),smoothstep(.1,.7,l));
 c=mix(vec3(dot(c,vec3(.3,.59,.11))),c,.88); vec2 q=u-.5;float v=dot(q,q),k=1./(px.y*900.);float e=n(fc/k*.016)*.3+n(fc/k*.07)*.14;c*=1.-smoothstep(.17,.6,v+e*.2)*.78;
 c*=.95+.1*n(fc/k*vec2(.5,.2))*n(fc/k*.7);c+=(h(fc+fract(time)*91.)-.5)*.03;
 c=mix(c,vec3(.5,.03,.02)*(.35+l),clamp(smoothstep(.07,.4,v+e*.32)*(hurt+low*(.4+.2*sin(time*5.))),0.,.9));
 c=mix(c,c*vec3(1.28,1.02,.66)+vec3(.05,.02,0.),wrath*.8);o=vec4(c*(1.-fade),1.);}`;

export function makeStage(cv) {
  const gl = cv.getContext('webgl2', { antialias: false, alpha: false, powerPreference: 'high-performance' }); if (!gl) return null;
  const S = { gl, w: 0, h: 0, cam: { x: 0, y: 2.6, z: -5, pitch: .1, fov: .85, roll: 0 }, fog: [.8, .66, .5], glow: [1, .8, .5], fogD: 40, post: { hurt: 0, low: 0, wrath: 0, fade: 0 }, shadow: null };
  const sh = (t, s) => { const x = gl.createShader(t); gl.shaderSource(x, s); gl.compileShader(x); if (!gl.getShaderParameter(x, gl.COMPILE_STATUS)) throw new Error(gl.getShaderInfoLog(x)); return x; };
  const prog = (a, b) => { const p = gl.createProgram(); gl.attachShader(p, sh(gl.VERTEX_SHADER, a)); gl.attachShader(p, sh(gl.FRAGMENT_SHADER, b)); gl.linkProgram(p); const u = {}; return { p, u: (n) => u[n] ??= gl.getUniformLocation(p, n) }; };
  const A = prog(VS, FS), Q = prog(PV, PF), vao = gl.createVertexArray(), vb = gl.createBuffer(), ib = gl.createBuffer(), D = new Float32Array(MAXV * FLOATS), I = new Uint16Array(MAXV * 3); let nv = 0, ni = 0;
  gl.bindVertexArray(vao); gl.bindBuffer(gl.ARRAY_BUFFER, vb); gl.bufferData(gl.ARRAY_BUFFER, D.byteLength, gl.DYNAMIC_DRAW); gl.bindBuffer(gl.ELEMENT_ARRAY_BUFFER, ib); gl.bufferData(gl.ELEMENT_ARRAY_BUFFER, I.byteLength, gl.DYNAMIC_DRAW);
  [[3, 0], [2, 3], [4, 5], [4, 9], [2, 13]].forEach(([n, o], i) => { gl.enableVertexAttribArray(i); gl.vertexAttribPointer(i, n, gl.FLOAT, false, FLOATS * 4, o * 4); }); gl.bindVertexArray(null);
  const post = gl.createVertexArray(), fb = gl.createFramebuffer(), ft = gl.createTexture(), M = new Float32Array(16), tex = []; const sz = [[1, 1]];
  S.setTex = (i, img, rep) => { const t = tex[i] = gl.createTexture(); gl.activeTexture(gl.TEXTURE0); gl.bindTexture(gl.TEXTURE_2D, t); gl.pixelStorei(gl.UNPACK_PREMULTIPLY_ALPHA_WEBGL, true); gl.texImage2D(gl.TEXTURE_2D, 0, gl.RGBA, gl.RGBA, gl.UNSIGNED_BYTE, img); gl.generateMipmap(gl.TEXTURE_2D); gl.texParameteri(gl.TEXTURE_2D, gl.TEXTURE_MIN_FILTER, gl.LINEAR_MIPMAP_LINEAR); const w = rep ? gl.REPEAT : gl.CLAMP_TO_EDGE; gl.texParameteri(gl.TEXTURE_2D, gl.TEXTURE_WRAP_S, w); gl.texParameteri(gl.TEXTURE_2D, gl.TEXTURE_WRAP_T, w); const an = gl.getExtension('EXT_texture_filter_anisotropic'); if (an && rep) gl.texParameterf(gl.TEXTURE_2D, an.TEXTURE_MAX_ANISOTROPY_EXT, 8); sz[i] = [img.width, img.height]; };
  S.resize = (w, h) => { if (w === S.w && h === S.h) return; S.w = cv.width = w; S.h = cv.height = h; gl.activeTexture(gl.TEXTURE0); gl.bindTexture(gl.TEXTURE_2D, ft); gl.texImage2D(gl.TEXTURE_2D, 0, gl.RGBA8, w, h, 0, gl.RGBA, gl.UNSIGNED_BYTE, null); gl.texParameteri(gl.TEXTURE_2D, gl.TEXTURE_MIN_FILTER, gl.LINEAR_MIPMAP_LINEAR); gl.texParameteri(gl.TEXTURE_2D, gl.TEXTURE_WRAP_S, gl.CLAMP_TO_EDGE); gl.texParameteri(gl.TEXTURE_2D, gl.TEXTURE_WRAP_T, gl.CLAMP_TO_EDGE); gl.bindFramebuffer(gl.FRAMEBUFFER, fb); gl.framebufferTexture2D(gl.FRAMEBUFFER, gl.COLOR_ATTACHMENT0, gl.TEXTURE_2D, ft, 0); };
  const flush = () => { if (!ni) return; gl.bufferSubData(gl.ARRAY_BUFFER, 0, D, 0, nv * FLOATS); gl.bufferSubData(gl.ELEMENT_ARRAY_BUFFER, 0, I, 0, ni); gl.drawElements(gl.TRIANGLES, ni, gl.UNSIGNED_SHORT, 0); nv = ni = 0; };
  S.begin = () => {
    const c = S.cam, f = 1 / Math.tan(c.fov / 2), as = S.w / S.h, cp = Math.cos(c.pitch), sp = Math.sin(c.pitch), cr = Math.cos(c.roll), sr = Math.sin(c.roll), N = .15, F = 700;
    // rows: right, up, forward (left-handed: +z runs away from the viewer)
    const R = [cr, sr * cp, sr * sp * 0], X = [cr, sr, 0], Y = [-sr * cp, cr * cp, sp], Z = [sr * sp, -cr * sp, cp]; const dt = (v) => -(v[0] * c.x + v[1] * c.y + v[2] * c.z); void R;
    const x = f / as, a = (F + N) / (F - N), b = -2 * F * N / (F - N); M.set([X[0] * x, Y[0] * f, Z[0] * a, Z[0], X[1] * x, Y[1] * f, Z[1] * a, Z[1], X[2] * x, Y[2] * f, Z[2] * a, Z[2], dt(X) * x, dt(Y) * f, dt(Z) * a + b, dt(Z)]);
    gl.bindFramebuffer(gl.FRAMEBUFFER, fb); gl.viewport(0, 0, S.w, S.h); gl.clearColor(...S.fog, 1); gl.clear(gl.COLOR_BUFFER_BIT); gl.useProgram(A.p); gl.uniformMatrix4fv(A.u('M'), false, M); gl.uniform3fv(A.u('fog'), S.fog); gl.uniform3fv(A.u('glow'), S.glow); gl.uniform2f(A.u('px'), 1 / sz[0][0], 1 / sz[0][1]);
    for (let i = 0; i < 6; i++) { gl.activeTexture(gl.TEXTURE0 + i); gl.bindTexture(gl.TEXTURE_2D, tex[i]); gl.uniform1i(A.u('t' + i), i); }
    gl.enable(gl.BLEND); gl.blendFunc(gl.ONE, gl.ONE_MINUS_SRC_ALPHA); gl.bindVertexArray(vao); gl.bindBuffer(gl.ARRAY_BUFFER, vb);
  };
  S.project = (x, y, z) => { const w = M[3] * x + M[7] * y + M[11] * z + M[15]; return [(M[0] * x + M[4] * y + M[8] * z + M[12]) / w, (M[1] * x + M[5] * y + M[9] * z + M[13]) / w, w]; };
  S.fogAt = (z) => { const d = Math.max(0, z - S.cam.z - 6); return .86 * (1 - Math.exp(-Math.pow(d / S.fogD, 1.25))); };
  const vert = (x, y, z, u, v, r, g, b, a, fog, fl, ad, st, tx, rim) => { const k = nv++ * FLOATS; D[k] = x; D[k + 1] = y; D[k + 2] = z; D[k + 3] = u; D[k + 4] = v; D[k + 5] = r; D[k + 6] = g; D[k + 7] = b; D[k + 8] = a; D[k + 9] = fog; D[k + 10] = fl; D[k + 11] = ad; D[k + 12] = st; D[k + 13] = tx; D[k + 14] = rim; };
  const cells = (b, nx, ny) => { for (let j = 0; j < ny; j++) for (let i = 0; i < nx; i++) { const k = b + j * (nx + 1) + i, q = k + nx + 1; I[ni++] = k; I[ni++] = k + 1; I[ni++] = q; I[ni++] = k + 1; I[ni++] = q + 1; I[ni++] = q; } };
  const W3 = [1, 1, 1, 1], L = [0, 0];
  /** Draws a cut-out. m: 2D affine [a b c d tx ty] from part metres to world x,y. o: {c,flash,add,stone,rim,nx,ny,warp,fog,dz} */
  S.part = (p, m, z, o = {}) => {
    const nx = o.nx || 1, ny = o.ny || 1; if (nv + (nx + 1) * (ny + 1) > MAXV - 8) flush(); const b = nv, c = o.c || W3, s = S.shadow, fog = s ? 0 : o.fog ?? S.fogAt(z), W = o.warp;
    for (let j = 0; j <= ny; j++) for (let i = 0; i <= nx; i++) {
      const fu = i / nx, fv = j / ny; L[0] = p.x0 + (p.x1 - p.x0) * fu; L[1] = p.y1 + (p.y0 - p.y1) * fv; if (W) W(L, fu, 1 - fv);
      const x = m[0] * L[0] + m[2] * L[1] + m[4], y = m[1] * L[0] + m[3] * L[1] + m[5], u = p.u0 + (p.u1 - p.u0) * fu, v = p.v0 + (p.v1 - p.v0) * fv;
      if (s) { const h = Math.max(0, y); vert(x + h * s.kx, .012, z - h * s.kz, u, v, 0, 0, 0, s.a * c[3] * Math.max(.15, 1 - h * .28), 0, 0, 0, 0, p.t, 0); }
      else vert(x, y, z + (o.dz ? o.dz * L[1] : 0), u, v, c[0], c[1], c[2], c[3], fog, o.flash || 0, o.add || 0, o.stone || 0, p.t, o.rim ?? .8);
    }
    cells(b, nx, ny);
  };
  /** Free grid in world space; f(i,j) returns [x,y,z,u,v,r,g,b,a,fog]. */
  S.grid = (nx, ny, tx, f) => { if (nv + (nx + 1) * (ny + 1) > MAXV - 8) flush(); const b = nv; for (let j = 0; j <= ny; j++) for (let i = 0; i <= nx; i++) { const q = f(i, j); vert(q[0], q[1], q[2], q[3], q[4], q[5], q[6], q[7], q[8], q[9], 0, q[10] || 0, 0, tx, 0); } cells(b, nx, ny); };
  S.flat = (p, x, z, sx, sz, rot, c, add = 0, y = .02) => { if (nv > MAXV - 16) flush(); const b = nv, C = Math.cos(rot), s = Math.sin(rot), f = S.fogAt(z) * (add ? .4 : 1); for (const [i, j] of [[0, 0], [1, 0], [0, 1], [1, 1]]) { const a = (i * 2 - 1) * sx, d = (1 - j * 2) * sz; vert(x + a * C - d * s, y, z + a * s + d * C, p.u0 + (p.u1 - p.u0) * i, p.v0 + (p.v1 - p.v0) * j, c[0], c[1], c[2], c[3], f, 0, add, 0, p.t, 0); } cells(b, 1, 1); };
  S.end = (time) => { flush(); gl.bindVertexArray(post); gl.disable(gl.BLEND); gl.activeTexture(gl.TEXTURE0); gl.bindTexture(gl.TEXTURE_2D, ft); gl.generateMipmap(gl.TEXTURE_2D); gl.bindFramebuffer(gl.FRAMEBUFFER, null); gl.viewport(0, 0, S.w, S.h); gl.useProgram(Q.p); gl.uniform1i(Q.u('t'), 0); gl.uniform2f(Q.u('px'), 1 / S.w, 1 / S.h); gl.uniform1f(Q.u('time'), time % 100); for (const k in S.post) gl.uniform1f(Q.u(k), S.post[k]); gl.drawArrays(gl.TRIANGLES, 0, 3); };
  return S;
}
export const mat = (tx, ty, rot = 0, sx = 1, sy = sx) => { const c = Math.cos(rot), s = Math.sin(rot); return [c * sx, s * sx, -s * sy, c * sy, tx, ty]; };
export const mul = (p, q) => [p[0] * q[0] + p[2] * q[1], p[1] * q[0] + p[3] * q[1], p[0] * q[2] + p[2] * q[3], p[1] * q[2] + p[3] * q[3], p[0] * q[4] + p[2] * q[5] + p[4], p[1] * q[4] + p[3] * q[5] + p[5]];

/** Ink, smoke, slashes and arrows, painted on a canvas at start-up. */
export function makeFx() {
  const c = document.createElement('canvas'); c.width = c.height = 1024; const g = c.getContext('2d'), P = {}; let sd = 5; const r = (a = 1, b) => { sd = (sd * 16807) % 2147483647; const v = sd / 2147483647; return b === undefined ? v * a : a + v * (b - a); };
  const cell = (n, x, y, w, h, f, m = 1) => { g.save(); g.beginPath(); g.rect(x + 2, y + 2, w - 4, h - 4); g.clip(); g.translate(x, y); f(w, h); g.restore(); P[n] = { t: T.fx, u0: (x + 2) / 1024, v0: (y + 2) / 1024, u1: (x + w - 2) / 1024, v1: (y + h - 2) / 1024, x0: -m / 2, x1: m / 2, y0: -m * h / w / 2, y1: m * h / w / 2 }; };
  cell('soft', 0, 0, 128, 128, (w) => { const q = g.createRadialGradient(64, 64, 0, 64, 64, 60); q.addColorStop(0, 'rgba(255,255,255,1)'); q.addColorStop(.4, 'rgba(255,255,255,.45)'); q.addColorStop(1, 'rgba(255,255,255,0)'); g.fillStyle = q; g.fillRect(0, 0, w, w); });
  for (let k = 0; k < 3; k++) cell('smoke' + k, 128 + k * 160, 0, 160, 160, () => { for (let i = 0; i < 70; i++) { const a = r(6.28), d = r(46) * Math.sqrt(r()), s = r(10, 30), x = 80 + Math.cos(a) * d, y = 80 + Math.sin(a) * d, q = g.createRadialGradient(x, y, 0, x, y, s); q.addColorStop(0, 'rgba(255,255,255,.17)'); q.addColorStop(1, 'rgba(255,255,255,0)'); g.fillStyle = q; g.fillRect(0, 0, 160, 160); } });
  for (let k = 0; k < 4; k++) cell('splat' + k, k * 192, 160, 192, 192, () => { g.fillStyle = '#fff'; for (let i = 0; i < 60; i++) { const a = r(6.28), far = i > 16, d = far ? r(26, 86) : r(22), s = far ? r(1.2, 7) * (1 - d / 120) + 1 : r(12, 28); g.beginPath(); g.ellipse(96 + Math.cos(a) * d, 96 + Math.sin(a) * d, s * (far ? r(1, 3) : 1), s * r(.5, 1), a, 0, 7); g.fill(); } });
  cell('arc', 0, 352, 512, 256, () => { g.lineCap = 'butt'; for (let i = 0; i < 90; i++) { const R = r(150, 242), f = (R - 150) / 92, a0 = Math.PI + .08 + r(.5) * (1.1 - f), a1 = Math.PI * 2 - .06 - r(.25); const q = g.createLinearGradient(0, 0, 512, 0); q.addColorStop(0, 'rgba(255,255,255,0)'); q.addColorStop(.55, `rgba(255,255,255,${.1 + f * .25})`); q.addColorStop(1, `rgba(255,255,255,${.25 + f * .55})`); g.strokeStyle = q; g.lineWidth = r(1, 4 + f * 5); g.beginPath(); g.ellipse(256, 250, R, R * .95, 0, a0, a1); g.stroke(); } });
  cell('streak', 512, 352, 512, 64, () => { for (let i = 0; i < 26; i++) { const y = 32 + (r() - .5) * 34 * r(), q = g.createLinearGradient(0, 0, 512, 0); q.addColorStop(0, 'rgba(255,255,255,0)'); q.addColorStop(.8, 'rgba(255,255,255,.5)'); q.addColorStop(1, 'rgba(255,255,255,0)'); g.fillStyle = q; g.fillRect(r(120), y, 390 - r(60), r(1, 6)); } });
  cell('ring', 512, 416, 256, 256, () => { for (let i = 0; i < 40; i++) { g.strokeStyle = `rgba(255,255,255,${r(.1, .5)})`; g.lineWidth = r(1, 5); const a = r(6.28); g.beginPath(); g.arc(128 + r(-2, 2), 128 + r(-2, 2), r(106, 120), a, a + r(1, 4)); g.stroke(); } });
  cell('disc', 768, 416, 256, 256, () => { const q = g.createRadialGradient(128, 128, 20, 128, 128, 120); q.addColorStop(0, 'rgba(255,255,255,.35)'); q.addColorStop(.95, 'rgba(255,255,255,.75)'); q.addColorStop(1, 'rgba(255,255,255,0)'); g.fillStyle = q; g.fillRect(0, 0, 256, 256); });
  cell('arrow', 0, 608, 256, 32, () => { g.fillStyle = '#3a2a1e'; g.fillRect(14, 14, 214, 4); g.fillStyle = '#b9ad9c'; g.beginPath(); g.moveTo(252, 16); g.lineTo(222, 7); g.lineTo(228, 16); g.lineTo(222, 25); g.fill(); g.fillStyle = '#17120f'; for (const y of [4, 18]) { g.beginPath(); g.moveTo(6, y); g.lineTo(44, 14 + (y > 10 ? 2 : 0)); g.lineTo(18, 16); g.lineTo(4, y + 10); g.fill(); } });
  cell('spark', 0, 640, 128, 128, () => { g.fillStyle = '#fff'; for (let i = 0; i < 14; i++) { const a = r(6.28), l = r(18, 60); g.save(); g.translate(64, 64); g.rotate(a); g.beginPath(); g.moveTo(0, -3); g.lineTo(l, 0); g.lineTo(0, 3); g.fill(); g.restore(); } g.beginPath(); g.arc(64, 64, 9, 0, 7); g.fill(); });
  cell('chunk', 128, 640, 64, 64, () => { g.fillStyle = '#fff'; g.beginPath(); g.moveTo(8, 36); g.lineTo(24, 10); g.lineTo(52, 18); g.lineTo(56, 44); g.lineTo(30, 56); g.fill(); });
  cell('white', 192, 640, 32, 32, (w) => { g.fillStyle = '#fff'; g.fillRect(0, 0, w, w); });
  return { canvas: c, P };
}
