extends Node3D
## The VFX kit (the owner: "the special effects, like the clash of swords, special powers, special moves,
## power-ups and taking hits, need to be better"). One node per world, made on first use under `main`,
## holding FIXED pools of everything an effect needs. Nothing is allocated per hit: an effect takes the
## oldest slot of its pool, re-aims it and restarts it. The smoke test counts `allocs` across a burst
## of hits and checks it does not move.
##
##   sprites   additive quads / arcs / rings / pillars with one procedural shader (no textures):
##             FLASH (camera-facing glow or radial streak star), FLAT (an oriented ring, disc or crack),
##             ARC (a tapered crescent that wipes across: slash arcs, the Blood Wave, the Whirlwind),
##             PILLAR (an open cylinder with a vertical fade: rank-ups, the Rite, the Nova's band)
##   decals    alpha-blended ground splats (blood, a crater's scorch) that fade over a few seconds
##   emitters  CPUParticles3D (the web build is GL Compatibility on one thread: CPU particles skip the
##             shader-compile hitches GPU particles cost there, and these counts are small):
##             SPARKS (velocity-stretched streaks), MIST (soft billboards: blood mist, dust), EMBERS
##             (small glows that rise: fire, pickups, the Rite), DEBRIS (grit and stone chips)
##   lights    two pooled OmniLights for the directional pop of a clash or a slam (Medium and High only)
##   screen    one CanvasLayer shader: the red edge vignette on a hit, the Frenzy's veins and heartbeat
##             throb, the crimson edge of a heal. Hidden when idle.
##   aura      two emitters riding on Sol: the Frenzy's red aura and the heal's crimson wisp
##
## Scaling: every particle count is (base x Settings.vfx_amount), halved again on the Low tier, fixed
## when the pool is built (rebuilt only if the setting changes, never per hit). Lights are off on Low.
## Settings.reduce_flashing softens every flash, the vignette and the heartbeat throb.
##
## Effects (all static, all take `main` first):
##   clash(main, pos, dir)                 parry / sword clash: sparks, radial streak, light pop, ring, punch
##   enemy_hit(main, e, pos, dir, amount, c)   a localised impact: slash arc on the hit side, mist, splat
##   player_hit(main, amount, dir)         Sol hurt: edge vignette, shake by damage, a blood burst
##   kick_hit(main, pos, dir, big)         boot impact: a shockwave ring in the kick's line, dust, punch
##   art(main, fx, ...)                    the nine Weapon Arts (see the art_* functions)
##   pillar_burst(main, pos, c)            rank-up / level-up / the Blood Rite pick
##   pickup(main, pos, c)                  loot sparkle
##   heal_wisp(main, seconds)              the crimson wisp + heartbeat of a Blood Tablet / Capsule

const SettingsScript = preload("res://scripts/settings.gd")

const SPRITE_SHADER := """
shader_type spatial;
render_mode unshaded, blend_add, cull_disabled, depth_draw_never, shadows_disabled, fog_disabled;
uniform vec4 color : source_color = vec4(1.0);
uniform float energy = 1.0;
uniform int mode = 0; // 0 glow, 1 star streak, 2 ring, 3 arc, 4 pillar, 5 streak line, 6 fireball
uniform float progress = 0.0; // 0..1 over the sprite's life
uniform float thick = 0.12;
uniform float spin = 0.0;
uniform bool billboard = false;
// sin-free hashes throughout (the old sine hash (fract of a huge sine) degenerates on phone GPUs: WebGL2 on iOS)
float h1(vec2 p) { vec3 p3 = fract(vec3(p.xyx) * 0.1031); p3 += dot(p3, p3.yzx + 33.33); return fract((p3.x + p3.y) * p3.z); }
float n1(vec2 p) {
	vec2 i = floor(p); vec2 f = fract(p); f = f * f * (3.0 - 2.0 * f);
	return mix(mix(h1(i), h1(i + vec2(1, 0)), f.x), mix(h1(i + vec2(0, 1)), h1(i + vec2(1, 1)), f.x), f.y);
}
void vertex() {
	if (billboard) {
		mat4 mv = VIEW_MATRIX * mat4(INV_VIEW_MATRIX[0], INV_VIEW_MATRIX[1], INV_VIEW_MATRIX[2], MODEL_MATRIX[3]);
		float sx = length(MODEL_MATRIX[0].xyz);
		float c = cos(spin); float s = sin(spin);
		vec2 r = vec2(VERTEX.x * c - VERTEX.y * s, VERTEX.x * s + VERTEX.y * c) * sx;
		VERTEX = vec3(r, 0.0);
		MODELVIEW_MATRIX = mv;
	}
}
void fragment() {
	vec2 q = UV * 2.0 - 1.0;
	float r = length(q);
	float a = 0.0;
	float core = 0.0;
	if (mode == 0) {
		a = exp(-r * r * 5.0);
		core = exp(-r * r * 40.0);
	} else if (mode == 1) {
		float rays = exp(-abs(q.x) * 30.0) * max(1.0 - abs(q.y), 0.0) + exp(-abs(q.y) * 30.0) * max(1.0 - abs(q.x), 0.0);
		vec2 d = vec2(q.x + q.y, q.x - q.y) * 0.7071;
		rays += 0.55 * (exp(-abs(d.x) * 40.0) * max(1.0 - abs(d.y) * 1.3, 0.0) + exp(-abs(d.y) * 40.0) * max(1.0 - abs(d.x) * 1.3, 0.0));
		a = clamp(rays + exp(-r * r * 9.0) * 0.6, 0.0, 1.0);
		core = exp(-r * r * 60.0);
	} else if (mode == 2) {
		// a torn front of dust and heat, not a drawn ring: the band wobbles, breaks into gaps and
		// trails a faint wash inside it (direction-based noise: no seam at the atan wrap)
		vec2 dq = q / max(r, 0.001);
		float rr = r + (n1(dq * 2.2 + vec2(spin * 3.1, progress * 2.0)) - 0.5) * thick * 1.8;
		float band = 1.0 - smoothstep(0.0, thick, abs(rr - (1.0 - thick)));
		float brk = smoothstep(0.22, 0.62, n1(dq * 4.5 + vec2(1.7 + spin, progress * 1.3)));
		float wash = (1.0 - smoothstep(0.0, 0.45, (1.0 - thick) - rr)) * step(rr, 1.0 - thick) * n1(q * 5.0 + spin);
		a = (band * (0.3 + 0.7 * brk) + wash * 0.22) * step(r, 1.0);
		core = band * band * band * band * brk;
	} else if (mode == 3) {
		float taper = pow(max(sin(3.14159 * UV.x), 0.0), 0.8);
		float head = progress < 0.0 ? 1.0 : smoothstep(progress * 1.4 - 0.05, progress * 1.4 - 0.35, UV.x); // the wipe's leading edge
		float tail = progress < 0.0 ? 1.0 : smoothstep(progress * 1.4 - 1.1, progress * 1.4 - 0.5, UV.x); // and its tail (progress < 0: held, fully drawn)
		float edge = pow(UV.y, 2.5);
		a = taper * head * tail * (0.25 + edge);
		core = taper * head * tail * pow(UV.y, 10.0);
	} else if (mode == 4) {
		float v = 1.0 - UV.y;
		a = pow(v, 1.6) * (0.55 + 0.45 * sin(UV.x * 37.7 + TIME * 6.0) * sin(UV.x * 12.6 - TIME * 3.0));
		core = pow(v, 6.0) * 0.5;
	} else if (mode == 5) {
		float across = exp(-q.y * q.y * 28.0);
		float along = smoothstep(-1.0, -0.4, q.x) * (1.0 - smoothstep(0.6, 1.0, q.x));
		a = across * along;
		core = exp(-q.y * q.y * 200.0) * along;
	} else {
		// a fireball: a lumpy, turbulent ball that billows outward while its hot core burns out,
		// leaving a dull red shell (the smoke emitter rolls up out of it). `spin` seeds the lumps.
		float t = clamp(progress, 0.0, 1.0);
		vec2 dr = vec2(spin * 1.7, spin * 0.9 - t * 1.8);
		vec2 p = q * 2.2;
		float n = n1(p * 1.1 + dr) * 0.5 + n1(p * 2.3 - dr * 1.3 + 4.0) * 0.3 + n1(p * 5.0 + dr * 2.0 + 9.0) * 0.2;
		float body = 1.0 - r * (1.0 + t * 0.5) + (n - 0.5) * (0.9 + t * 0.6);
		a = smoothstep(0.0, 0.32, body - t * 0.5);
		core = smoothstep(0.2, 0.75, body - t * 0.9);
	}
	vec3 c = color.rgb * (a + core * 1.2);
	if (mode == 6) {
		// dull blood-red at the rim, the theme's fire in the body, a white-yellow heart
		vec3 rim = color.rgb * vec3(0.4, 0.12, 0.06);
		vec3 body = color.rgb * vec3(0.85, 0.6, 0.45);
		c = mix(rim, body, smoothstep(0.1, 0.6, a)) * a * (1.0 - progress * 0.6);
		c = mix(c, vec3(1.0, 0.78, 0.42), clamp(core * (0.9 - progress), 0.0, 1.0));
	}
	ALBEDO = min(c * energy, vec3(1.5)) * color.a; // HDR capped at 1.5 (the critic's V6): glows, never blows out
	ALPHA = clamp(a * color.a, 0.0, 1.0);
}
"""

const DECAL_SHADER := """
shader_type spatial;
render_mode unshaded, blend_mix, cull_disabled, depth_draw_never, shadows_disabled;
uniform vec4 color : source_color = vec4(0.25, 0.0, 0.01, 0.8);
uniform float seed = 0.0;
uniform int mode = 0; // 0 blood splatter (thrown along +x), 1 crater scorch with cracks, 2 blast scorch (soot, cooling embers), 3 blood pool, 4 blood drip
uniform float heat = 0.0; // mode 2: 1 just burnt (cracks glowing) .. 0 cold soot
uniform float grow = 1.0; // mode 3: a pool spreading, 0 .. 1
float h(vec2 p) { vec3 p3 = fract(vec3(p.xyx + seed * 0.913) * 0.1031); p3 += dot(p3, p3.yzx + 33.33); return fract((p3.x + p3.y) * p3.z); }
float n2(vec2 p) {
	vec2 i = floor(p); vec2 f = fract(p); f = f * f * (3.0 - 2.0 * f);
	return mix(mix(h(i), h(i + vec2(1, 0)), f.x), mix(h(i + vec2(0, 1)), h(i + vec2(1, 1)), f.x), f.y);
}
vec2 h2(vec2 p) { return vec2(h(p), h(p + vec2(41.3, 17.9))); }
// distance to the nearest Voronoi cell edge: the cracks of a burnt slab
float cell_edge(vec2 x) {
	vec2 n = floor(x); vec2 f = fract(x);
	vec2 mg = vec2(0.0); vec2 mr = vec2(0.0); float md = 8.0;
	for (int j = -1; j <= 1; j++) { for (int i = -1; i <= 1; i++) {
		vec2 g = vec2(float(i), float(j)); vec2 rr = g + h2(n + g) - f; float d = dot(rr, rr);
		if (d < md) { md = d; mr = rr; mg = g; }
	} }
	md = 8.0;
	for (int j = -1; j <= 1; j++) { for (int i = -1; i <= 1; i++) {
		vec2 g = mg + vec2(float(i), float(j)); vec2 rr = g + h2(n + g) - f;
		if (dot(mr - rr, mr - rr) > 0.0001) { md = min(md, dot(0.5 * (mr + rr), normalize(rr - mr))); }
	} }
	return md;
}
void fragment() {
	vec2 q = UV * 2.0 - 1.0;
	float r = length(q);
	float ang = atan(q.y, q.x);
	float a = 0.0;
	if (mode == 0 || mode >= 3) {
		// BLOOD (mode 0 a splatter thrown along +x, 3 a pool spreading from a body by `grow`, 4 a
		// drip): an irregular thickness field `th`, a dark wet core, the thin edges a brighter red,
		// a soaked halo darkening the street round it and a wet sheen (fresnel: the street is seen
		// at a grazing angle) with a lit lip at the edge
		float th = 0.0; // 0 dry street .. 1 thick, wet blood
		float core = 0.0; // how pooled (dark) it is
		float soak = 0.0;
		if (mode == 0) {
			vec2 c0 = (q - vec2(-0.42, 0.0)) * vec2(0.9, 1.0);
			float r0 = length(c0);
			vec2 dq = c0 / max(r0, 0.001);
			float e0 = 0.27 + 0.1 * n2(dq * 2.3 + seed) + 0.05 * n2(q * 7.0 + seed);
			th = 1.0 - smoothstep(e0 - 0.06, e0, r0);
			core = 1.0 - smoothstep(0.0, e0 * 1.1, r0);
			soak = 1.0 - smoothstep(e0, e0 + 0.16, r0);
			// fingers torn out of the splash, longest down the throw
			float fing = smoothstep(0.58, 0.92, n2(dq * 7.0 + seed * 2.0));
			float reach = e0 + (0.12 + 0.3 * max(dq.x, 0.0)) * fing;
			th = max(th, fing * (1.0 - smoothstep(reach - 0.05, reach, r0)) * (1.0 - smoothstep(0.0, 0.08, abs(dot(c0, vec2(-dq.y, dq.x))) - 0.02 * fing)));
			// drops thrown along the blow, smaller and longer the farther they flew
			for (int i = 0; i < 7; i++) {
				float fi = float(i);
				vec2 hh = vec2(h(vec2(fi, 1.3)), h(vec2(2.1, fi + 3.0)));
				vec2 cp = vec2(-0.1 + fi * 0.15 + hh.x * 0.1, (hh.y - 0.5) * (0.12 + fi * 0.07));
				float rs = mix(0.1, 0.03, fi / 6.0) * (0.7 + 0.6 * hh.x);
				vec2 dd = q - cp;
				dd.x /= 1.0 + 0.9 * fi / 6.0 + 0.5 * hh.y; // stretched along the throw
				float dr = length(dd);
				th = max(th, 1.0 - smoothstep(rs * 0.75, rs, dr));
				soak = max(soak, (1.0 - smoothstep(rs, rs * 1.9, dr)) * 0.6);
			}
			// a fine mist of specks in the throw's cone
			float cone = smoothstep(-0.3, 0.1, q.x) * (1.0 - smoothstep(0.15 + max(q.x, 0.0) * 0.45, 0.3 + max(q.x, 0.0) * 0.5, abs(q.y)));
			th = max(th, step(0.84, n2(q * 18.0 + seed * 5.0)) * cone * 0.9);
		} else if (mode == 3) {
			// a pool: lobed, spreading out from under the body (grow 0..1), satellites round its edge
			vec2 dq = q / max(r, 0.001);
			float R = mix(0.18, 0.82, grow);
			float e = R * (0.78 + 0.34 * n2(dq * 1.8 + seed) + 0.12 * n2(dq * 4.5 + seed * 1.7)) + 0.04 * n2(q * 6.0 + seed);
			th = 1.0 - smoothstep(e - 0.05, e, r);
			core = 1.0 - smoothstep(0.0, e, r);
			soak = 1.0 - smoothstep(e, e + 0.12, r);
			float sat = step(0.8, n2(q * 7.0 + seed * 3.0)) * smoothstep(e * 0.9, e * 1.05, r) * (1.0 - smoothstep(e * 1.15, e * 1.3, r));
			th = max(th, sat);
		} else {
			// a drip: one drop with a ragged crown and a few satellites
			vec2 dq = q / max(r, 0.001);
			float e = 0.4 + 0.1 * n2(dq * 3.5 + seed) + 0.06 * n2(dq * 9.0 + seed);
			th = 1.0 - smoothstep(e - 0.07, e, r);
			core = (1.0 - smoothstep(0.0, e, r)) * 0.7;
			soak = 1.0 - smoothstep(e, e + 0.2, r);
			th = max(th, step(0.78, n2(q * 5.0 + seed * 3.0)) * smoothstep(e, e + 0.1, r) * (1.0 - smoothstep(0.8, 0.95, r)));
		}
		float n = n2(q * 11.0 + seed);
		float fres = 1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0);
		fres = fres * fres * fres;
		// (colours here are linear: `color` is converted from sRGB, the constants are not)
		vec3 thin = color.rgb * 0.95;
		vec3 deep = color.rgb * 0.8;
		vec3 col = mix(thin, deep, smoothstep(0.2, 0.9, core)) * (0.82 + 0.36 * n2(q * 3.5 + seed * 1.3));
		float lip = smoothstep(0.1, 0.55, th) * (1.0 - smoothstep(0.55, 1.0, core * 1.6));
		float sheen = smoothstep(0.4, 0.9, th) * (0.25 + 0.75 * fres) * (0.5 + 0.5 * n);
		col += vec3(0.05, 0.022, 0.02) * (sheen + lip * fres * 0.8);
		// the wet centre of a thick pool catches the street lights (a soft broken highlight)
		col += vec3(0.11, 0.06, 0.05) * core * core * fres * smoothstep(0.45, 0.8, n2(q * 2.2 + seed * 2.0 + 3.0));
		a = clamp(th + soak * 0.32 * (1.0 - th), 0.0, 1.0);
		ALBEDO = mix(vec3(0.004, 0.001, 0.001), col, clamp(th * 1.6, 0.0, 1.0));
	} else if (mode == 2) {
		// a blast scorch: a ragged soot burn, darkest at the heart, streaked outward, its cracks and
		// a few embers glowing, then cooling to black
		float n = n2(q * 3.0 + seed) * 0.6 + n2(q * 7.0 - seed) * 0.4;
		float edge = 0.62 + 0.22 * n2(vec2(ang * 2.5, seed)) + 0.12 * n;
		float body = 1.0 - smoothstep(edge - 0.35, edge, r);
		float streak = pow(n2(vec2(ang * 9.0, seed * 2.0)), 3.0) * (1.0 - smoothstep(0.5, 1.0, r)) * smoothstep(0.2, 0.5, r);
		a = clamp(body * (0.65 + 0.35 * n) + streak * 0.6, 0.0, 1.0);
		float e = cell_edge(q * 4.0 + (vec2(n2(q * 6.0), n2(q * 6.0 + 5.0)) - 0.5) * 0.8 + seed);
		float cr = 1.0 - smoothstep(0.02, 0.02 + fwidth(e) * 1.5 + 0.02, e);
		float glow = (cr * 0.8 + step(0.86, n2(q * 13.0 + seed)) * 0.9) * body * (1.0 - smoothstep(0.1, edge, r) * 0.6);
		vec3 hotc = mix(vec3(0.7, 0.08, 0.0), vec3(1.0, 0.55, 0.15), heat);
		ALBEDO = mix(color.rgb * (0.6 + 0.4 * n), hotc, clamp(glow * heat * heat * 1.4, 0.0, 1.0));
		a = max(a, glow * heat * 0.9);
	} else {
		// a crater: a scorched bowl with a hard lip and cracks running out past it
		float rim = 1.0 - smoothstep(0.0, 0.08, abs(r - 0.45 - 0.06 * n2(vec2(ang * 3.0, seed))));
		float bowl = (1.0 - smoothstep(0.3, 0.45, r)) * 0.55;
		float cr = 1.0 - smoothstep(0.0, 0.035, abs(fract(ang * 1.9099 + n2(vec2(r * 5.0, seed)) * 0.5) - 0.5) * max(r, 0.2) * 2.0);
		cr *= smoothstep(0.15, 0.3, r) * (1.0 - smoothstep(0.6, 1.0, r + 0.25 * n2(vec2(ang * 4.0, seed + 3.0))));
		a = max(max(bowl, rim * 0.9), cr * 0.85);
		ALBEDO = color.rgb * (1.0 - rim * 0.4);
	}
	ALPHA = clamp(a, 0.0, 1.0) * color.a;
}
"""

const SCREEN_SHADER := """
shader_type canvas_item;
uniform float hurt = 0.0;
uniform float frenzy = 0.0;
uniform float heal = 0.0;
uniform float beat = 0.0;
float h(vec2 p) { vec3 p3 = fract(vec3(p.xyx) * 0.1031); p3 += dot(p3, p3.yzx + 33.33); return fract((p3.x + p3.y) * p3.z); }
float n2(vec2 p) {
	vec2 i = floor(p); vec2 f = fract(p); f = f * f * (3.0 - 2.0 * f);
	return mix(mix(h(i), h(i + vec2(1, 0)), f.x), mix(h(i + vec2(0, 1)), h(i + vec2(1, 1)), f.x), f.y);
}
void fragment() {
	vec2 q = UV - 0.5;
	q.x *= 1.6;
	float d = length(q);
	float edge = smoothstep(0.42, 0.95, d);
	vec3 col = vec3(0.0);
	float a = 0.0;
	// the hit: a red edge that pulses in and out (no full-screen tint)
	float he = edge * hurt;
	col += vec3(0.75, 0.0, 0.02) * he;
	a = max(a, he * 0.85);
	// the Frenzy: dark red edge, veins crawling in from the border, throbbing with the heartbeat
	if (frenzy > 0.001) {
		vec2 p = q * 7.0;
		float n = n2(p + vec2(TIME * 0.15, 0.0)) * 0.6 + n2(p * 2.3 - TIME * 0.1) * 0.4;
		float vein = 1.0 - smoothstep(0.0, 0.022, abs(n - 0.5));
		float vmask = smoothstep(0.6, 1.05, d + beat * 0.05); // the veins stay in the outer band
		float fe = (edge * 0.4 + vein * vmask * 0.7) * frenzy * (0.7 + 0.3 * beat);
		col += vec3(0.55, 0.0, 0.03) * fe;
		a = max(a, fe * 0.8);
	}
	// a heal: a soft crimson glow at the edge
	float hl = smoothstep(0.5, 1.0, d) * heal;
	col += vec3(0.6, 0.05, 0.1) * hl;
	a = max(a, hl * 0.45);
	COLOR = vec4(col / max(a, 0.001), clamp(a, 0.0, 0.9));
}
"""

# sprite kinds
enum { FLASH, FLAT, ARC, PILLAR, STREAK }
# sprite modes (SPRITE_SHADER `mode`)
const M_GLOW := 0
const M_STAR := 1
const M_RING := 2
const M_ARC := 3
const M_PILLAR := 4
const M_STREAK := 5
const M_FIRE := 6

const POOL := {FLASH: 10, FLAT: 10, ARC: 10, PILLAR: 3, STREAK: 4}
## Ground decals alive at once (blood splats, craters, blast scorches): a fixed pool, the oldest reused.
const DECALS := 12
## Blood drips (a wounded or bitten enemy leaves a trail): their own small pool, so a trail never
## pushes a kill's pool or a scorch out of the decal pool.
const DRIPS := 10
const EMIT_POOL := {"sparks": 6, "mist": 6, "embers": 5, "debris": 3, "smoke": 4}
const EMIT_BASE := {"sparks": 26, "mist": 10, "embers": 18, "debris": 12, "smoke": 12}
## Each preset's own spread, speed and size (a burst re-aims a pooled emitter; these put back what
## the last caller changed).
const EMIT_SPREAD := {"sparks": 70.0, "mist": 35.0, "embers": 60.0, "debris": 50.0, "smoke": 40.0}
const EMIT_VEL := {"sparks": [3.5, 9.0], "mist": [0.8, 2.6], "embers": [1.0, 3.5], "debris": [3.5, 7.5], "smoke": [0.5, 1.8]}
const EMIT_SCALE := {"sparks": [0.6, 1.5], "mist": [0.5, 1.2], "embers": [0.5, 1.4], "debris": [0.5, 1.6], "smoke": [0.8, 1.5]}
const LIGHTS := 2

static var _kit: Node3D
static var allocs := 0 # nodes / resources the kit has created (the smoke test: flat across hits)
static var fired := {} # effect name -> times played (the smoke test reads it)

static var _sprite_shader: Shader
static var _decal_shader: Shader
static var _arc_mesh: ArrayMesh
static var _quad: QuadMesh
static var _pillar_mesh: CylinderMesh
static var _spark_mesh: ArrayMesh
static var _soft_mesh: QuadMesh
static var _ember_mesh: QuadMesh
static var _debris_mesh: SphereMesh
static var _smoke_mesh: QuadMesh

var main
var _sprites := {} # kind -> Array of slot dictionaries
var _next := {}
var _decals: Array = []
var _decal_next := 0
var _drips: Array = []
var _drip_next := 0
var _emit := {} # preset -> Array[CPUParticles3D]
var _emit_next := {}
var _emit_off := {} # emitter -> _clock_ms when its burst is over (hidden after)
var _clock_ms := 0.0 # the kit's own clock (frame time, not the wall clock: a hitch or a slow frame never hides a burst early)
var _built_k := -1.0
var _lights: Array[OmniLight3D] = []
var _light_t: Array = []
var _light_e: Array = []
var _light_next := 0
var _web_lights := OS.has_feature("web") or preload("res://scripts/atmosphere.gd").detect_tier() == "web" # PERF (lag round)
var _screen: CanvasLayer
var _screen_rect: ColorRect
var _screen_mat: ShaderMaterial
var hurt := 0.0
var heal := 0.0
var _beat_t := 0.0
var _beat := 0.0
var _heal_t := 0.0
var _aura: CPUParticles3D
var _wisp: CPUParticles3D
var _trail_emit: CPUParticles3D # follows the Blood Wave


# ---------------------------------------------------------------- access
## The kit for this world (made under `main` on first use; a new world makes a new one).
static func kit(m) -> Node3D:
	if m == null or not is_instance_valid(m) or not m.is_inside_tree():
		return null
	if _kit != null and is_instance_valid(_kit) and _kit.main == m and _kit.is_inside_tree():
		return _kit
	var k = load("res://scripts/vfx_kit.gd").new()
	k.name = "VfxKit"
	k.main = m
	m.add_child(k)
	allocs += 1
	_kit = k
	return k


## The particle multiplier: Settings.vfx_amount, halved on the Low tier.
static func amount_k() -> float:
	var k := clampf(float(SettingsScript.vfx_amount), 0.0, 1.5)
	if int(SettingsScript.quality) <= 0:
		k *= 0.5
	return k


static func _flash_k() -> float:
	return 0.45 if bool(SettingsScript.reduce_flashing) else 1.0


static func _bump(name: String) -> void:
	fired[name] = int(fired.get(name, 0)) + 1


# ---------------------------------------------------------------- build
func _ready() -> void:
	top_level = true
	global_transform = Transform3D.IDENTITY
	prewarm()


## Build every pool now (the first fight then never hitches on a pool being made).
func prewarm() -> void:
	_shared()
	for kind in POOL:
		if not _sprites.has(kind):
			_sprites[kind] = []
			_next[kind] = 0
			for i in POOL[kind]:
				_sprites[kind].append(_make_sprite(kind))
	if _decals.is_empty():
		for i in DECALS:
			var mi := MeshInstance3D.new()
			mi.mesh = _quad
			var m := ShaderMaterial.new()
			m.shader = _decal_shader
			mi.material_override = m
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			mi.visible = false
			add_child(mi)
			allocs += 2
			_decals.append({"mi": mi, "mat": m, "t": 0.0, "life": 0.0, "a": 0.0})
	if _drips.is_empty():
		for i in DRIPS:
			var mi := MeshInstance3D.new()
			mi.mesh = _quad
			var m := ShaderMaterial.new()
			m.shader = _decal_shader
			m.set_shader_parameter("mode", 4)
			mi.material_override = m
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			mi.visible = false
			add_child(mi)
			allocs += 2
			_drips.append({"mi": mi, "mat": m, "t": 0.0, "life": 0.0, "a": 0.0, "c": Color.BLACK, "mode": 4})
	_build_emitters()
	if _lights.is_empty():
		for i in LIGHTS:
			var l := OmniLight3D.new()
			l.shadow_enabled = false
			l.light_energy = 0.0
			l.omni_range = 5.0
			l.visible = false
			add_child(l)
			allocs += 1
			_lights.append(l)
			_light_t.append(0.0)
			_light_e.append(0.0)
	if _screen == null:
		_screen = CanvasLayer.new()
		_screen.layer = 1
		add_child(_screen)
		_screen_rect = ColorRect.new()
		_screen_rect.set_anchors_preset(Control.PRESET_FULL_RECT)
		_screen_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_screen_mat = ShaderMaterial.new()
		var sh := Shader.new()
		sh.code = SCREEN_SHADER
		_screen_mat.shader = sh
		_screen_rect.material = _screen_mat
		_screen_rect.visible = false
		_screen.add_child(_screen_rect)
		allocs += 4


static func _shared() -> void:
	if _sprite_shader != null:
		return
	_sprite_shader = Shader.new()
	_sprite_shader.code = SPRITE_SHADER
	_decal_shader = Shader.new()
	_decal_shader.code = DECAL_SHADER
	_quad = QuadMesh.new()
	_quad.size = Vector2(2.0, 2.0)
	_arc_mesh = _make_arc()
	_pillar_mesh = CylinderMesh.new()
	_pillar_mesh.top_radius = 1.0
	_pillar_mesh.bottom_radius = 1.0
	_pillar_mesh.height = 1.0
	_pillar_mesh.radial_segments = 24
	_pillar_mesh.rings = 1
	_pillar_mesh.cap_top = false
	_pillar_mesh.cap_bottom = false
	_spark_mesh = _make_spark()
	_soft_mesh = QuadMesh.new()
	_soft_mesh.size = Vector2(0.5, 0.5)
	_ember_mesh = QuadMesh.new()
	_ember_mesh.size = Vector2(0.09, 0.09)
	_debris_mesh = SphereMesh.new() # grit and chips, not grey cubes (V6)
	_debris_mesh.radius = 0.03
	_debris_mesh.height = 0.045
	_debris_mesh.radial_segments = 6
	_debris_mesh.rings = 3
	_smoke_mesh = QuadMesh.new()
	_smoke_mesh.size = Vector2(1.0, 1.0)
	allocs += 9


## A crescent with UVs: u along the arc (0..1), v across (0 inner .. 1 outer). Lies in XZ, opens to +Z.
static func _make_arc() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var n := 20
	for i in n:
		var u0 := float(i) / n
		var u1 := float(i + 1) / n
		var a0 := lerpf(-1.25, 1.25, u0)
		var a1 := lerpf(-1.25, 1.25, u1)
		var w0 := 0.42 * sin(PI * u0) + 0.03
		var w1 := 0.42 * sin(PI * u1) + 0.03
		var o0 := Vector3(sin(a0), 0, cos(a0))
		var o1 := Vector3(sin(a1), 0, cos(a1))
		var i0 := o0 * (1.0 - w0)
		var i1 := o1 * (1.0 - w1)
		var verts := [[i0, Vector2(u0, 0)], [o0, Vector2(u0, 1)], [o1, Vector2(u1, 1)], [i0, Vector2(u0, 0)], [o1, Vector2(u1, 1)], [i1, Vector2(u1, 0)]]
		for v in verts:
			st.set_uv(v[1])
			st.set_normal(Vector3.UP)
			st.add_vertex(v[0])
	return st.commit()


## A spark: two crossed quads along +Y (seen from any side), stretched along its velocity
## (CPUParticles3D align_y). ROUND 5 (V6): textured with _streak_tex, a glowing capsule with a round
## hot head and a fading tail, so a spark reads as a streaked ember, never a flat grey sliver.
static func _make_spark() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var w := 0.03
	var hgt := 0.24
	for ax in [Vector3.RIGHT, Vector3.BACK]:
		var side: Vector3 = ax * w
		var quad := [[-side, 0.0, 0.0], [side, 1.0, 0.0], [side + Vector3.UP * hgt, 1.0, 1.0], [-side, 0.0, 0.0], [side + Vector3.UP * hgt, 1.0, 1.0], [-side + Vector3.UP * hgt, 0.0, 1.0]]
		for v in quad:
			st.set_color(Color(1, 1, 1, lerpf(0.35, 1.0, v[2])))
			st.set_uv(Vector2(v[1], 1.0 - v[2]))
			st.add_vertex(v[0] - Vector3.UP * hgt * 0.5)
	return st.commit()


## The spark's texture: a soft capsule along v (head at v = 0, round), gaussian across u, the tail
## thinning out. White: the particle's colour ramp tints it.
static var _streak: ImageTexture
static func _streak_tex() -> ImageTexture:
	if _streak != null:
		return _streak
	var w := 16
	var h := 64
	var img := Image.create(w, h, false, Image.FORMAT_RGBA8)
	for y in h:
		for x in w:
			var u := ((x + 0.5) / w) * 2.0 - 1.0
			var v := (y + 0.5) / h # 0 head .. 1 tail
			var r := lerpf(1.0, 0.35, v) # the radius thins toward the tail
			var cy := clampf(v, 0.12, 0.95) # distance to the centre segment, in radii
			var dv := (v - cy) * 8.0
			var d := sqrt(u * u + dv * dv) / r
			var a := clampf(1.0 - d, 0.0, 1.0)
			a = a * a * (3.0 - 2.0 * a) * lerpf(1.0, 0.3, v)
			var hot := clampf(1.0 - d * 1.6, 0.0, 1.0) # a white-hot core
			img.set_pixel(x, y, Color(1.0, lerpf(0.85, 1.0, hot), lerpf(0.7, 1.0, hot), a))
	_streak = ImageTexture.create_from_image(img)
	allocs += 1
	return _streak


func _make_sprite(kind: int) -> Dictionary:
	var mi := MeshInstance3D.new()
	match kind:
		ARC:
			mi.mesh = _arc_mesh
		PILLAR:
			mi.mesh = _pillar_mesh
		_:
			mi.mesh = _quad
	var m := ShaderMaterial.new()
	m.shader = _sprite_shader
	m.set_shader_parameter("billboard", kind == FLASH)
	m.render_priority = 2
	mi.material_override = m
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.extra_cull_margin = 4.0
	mi.visible = false
	add_child(mi)
	allocs += 2
	return {"mi": mi, "mat": m, "t": 0.0, "life": 0.0, "s0": Vector3.ONE, "s1": Vector3.ONE, "a0": 1.0, "follow": null,
		"off": Vector3.ZERO, "hold": false, "mode": 0, "thick": 0.12, "spin": 0.0, "basis": Basis(), "vel": Vector3.ZERO, "c": Color.WHITE}


func _build_emitters() -> void:
	var k := amount_k()
	if absf(k - _built_k) < 0.05 and not _emit.is_empty():
		return
	_built_k = k
	for preset in EMIT_POOL:
		if not _emit.has(preset):
			_emit[preset] = []
			_emit_next[preset] = 0
			for i in EMIT_POOL[preset]:
				_emit[preset].append(_make_emitter(preset))
		for p in _emit[preset]:
			(p as CPUParticles3D).amount = maxi(3, roundi(EMIT_BASE[preset] * maxf(k, 0.15)))
	if _aura == null:
		_aura = _make_emitter("embers")
		_aura.one_shot = false
		_aura.explosiveness = 0.0
		_aura.lifetime = 0.9
		_aura.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE_SURFACE
		_aura.emission_sphere_radius = 0.45
		_aura.direction = Vector3.UP
		_aura.spread = 25.0
		_aura.gravity = Vector3(0, 2.2, 0)
		_aura.initial_velocity_min = 0.4
		_aura.initial_velocity_max = 1.4
		_aura.color = Color(1.0, 0.08, 0.06)
		_aura.local_coords = false
		_wisp = _make_emitter("mist")
		_wisp.one_shot = false
		_wisp.explosiveness = 0.0
		_wisp.lifetime = 1.0
		_wisp.emission_shape = CPUParticles3D.EMISSION_SHAPE_RING
		_wisp.emission_ring_axis = Vector3.UP
		_wisp.emission_ring_radius = 0.5
		_wisp.emission_ring_inner_radius = 0.35
		_wisp.emission_ring_height = 0.1
		_wisp.direction = Vector3.UP
		_wisp.spread = 10.0
		_wisp.gravity = Vector3(0, 2.6, 0)
		_wisp.initial_velocity_min = 0.3
		_wisp.initial_velocity_max = 0.8
		_wisp.tangential_accel_min = 2.5
		_wisp.tangential_accel_max = 4.0
		_wisp.scale_amount_min = 0.35
		_wisp.scale_amount_max = 0.6
		_wisp.color = Color(0.85, 0.05, 0.12, 0.75)
		_wisp.local_coords = false
		_trail_emit = _make_emitter("mist")
		_trail_emit.one_shot = false
		_trail_emit.explosiveness = 0.0
		_trail_emit.lifetime = 0.5
		_trail_emit.gravity = Vector3(0, -3.0, 0)
		_trail_emit.initial_velocity_min = 0.2
		_trail_emit.initial_velocity_max = 0.9
		_trail_emit.spread = 180.0
		_trail_emit.color = Color(0.6, 0.0, 0.04, 0.8)
	_aura.amount = maxi(6, roundi(28 * maxf(k, 0.2)))
	_wisp.amount = maxi(5, roundi(16 * maxf(k, 0.2)))
	_trail_emit.amount = maxi(6, roundi(24 * maxf(k, 0.2)))


func _make_emitter(preset: String) -> CPUParticles3D:
	var p := CPUParticles3D.new()
	p.one_shot = true
	p.emitting = false
	p.explosiveness = 0.95
	p.local_coords = false
	p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	p.visible = false
	p.extra_cull_margin = 4.0
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.vertex_color_use_as_albedo = true
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	var ramp := Gradient.new()
	match preset:
		"sparks":
			p.mesh = _spark_mesh
			m.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
			m.cull_mode = BaseMaterial3D.CULL_DISABLED
			m.albedo_texture = _streak_tex() # round-headed glowing streaks (V6)
			p.particle_flag_align_y = true
			p.lifetime = 0.3
			p.spread = 70.0
			p.initial_velocity_min = 3.5
			p.initial_velocity_max = 9.0
			p.gravity = Vector3(0, -12.0, 0)
			p.damping_min = 6.0
			p.damping_max = 12.0
			p.scale_amount_min = 0.6
			p.scale_amount_max = 1.5
			ramp.set_color(0, Color(1.0, 0.97, 0.85, 1.0))
			ramp.add_point(0.35, Color(1.0, 0.7, 0.3, 0.9))
			ramp.set_color(ramp.get_point_count() - 1, Color(0.9, 0.25, 0.05, 0.0))
		"mist":
			p.mesh = _soft_mesh
			m.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
			m.albedo_texture = _soft_tex()
			p.lifetime = 0.75
			p.spread = 35.0
			p.initial_velocity_min = 0.8
			p.initial_velocity_max = 2.6
			p.gravity = Vector3(0, -0.6, 0)
			p.damping_min = 2.0
			p.damping_max = 4.0
			p.scale_amount_min = 0.5
			p.scale_amount_max = 1.2
			var sc := Curve.new()
			sc.add_point(Vector2(0.0, 0.45))
			sc.add_point(Vector2(1.0, 1.0))
			p.scale_amount_curve = sc
			ramp.set_color(0, Color(1, 1, 1, 0.75))
			ramp.set_color(1, Color(1, 1, 1, 0.0))
			allocs += 1
		"embers":
			p.mesh = _ember_mesh
			m.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
			m.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
			m.albedo_texture = _soft_tex()
			p.lifetime = 0.9
			p.spread = 60.0
			p.initial_velocity_min = 1.0
			p.initial_velocity_max = 3.5
			p.gravity = Vector3(0, 1.5, 0)
			p.damping_min = 1.0
			p.damping_max = 2.5
			p.scale_amount_min = 0.5
			p.scale_amount_max = 1.4
			# white-hot when thrown, the caller's colour in flight, cooling to a dull red speck
			ramp.set_color(0, Color(1.0, 0.95, 0.85, 1.0))
			ramp.add_point(0.25, Color(1, 1, 1, 0.95))
			ramp.add_point(0.7, Color(0.75, 0.4, 0.3, 0.6))
			ramp.set_color(ramp.get_point_count() - 1, Color(0.4, 0.12, 0.08, 0.0))
		"smoke":
			# the smoke an explosion rolls into: soft lumpy billboards, lit by the fire at birth,
			# darkening to ash grey as they rise, spread and thin out (alpha, never additive)
			p.mesh = _smoke_mesh
			m.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
			m.albedo_texture = _smoke_tex()
			m.render_priority = 1
			p.lifetime = 1.9
			p.explosiveness = 0.8
			p.spread = 40.0
			p.direction = Vector3.UP
			p.initial_velocity_min = 0.5
			p.initial_velocity_max = 1.8
			p.gravity = Vector3(0, 1.1, 0)
			p.damping_min = 1.0
			p.damping_max = 2.2
			p.angle_min = -180.0
			p.angle_max = 180.0
			p.angular_velocity_min = -30.0
			p.angular_velocity_max = 30.0
			p.scale_amount_min = 0.8
			p.scale_amount_max = 1.5
			var sc2 := Curve.new()
			sc2.add_point(Vector2(0.0, 0.35))
			sc2.add_point(Vector2(0.4, 0.8))
			sc2.add_point(Vector2(1.0, 1.0))
			p.scale_amount_curve = sc2
			ramp.set_color(0, Color(1.0, 0.62, 0.32, 0.0))
			ramp.add_point(0.07, Color(0.75, 0.4, 0.2, 0.85))
			ramp.add_point(0.25, Color(0.4, 0.35, 0.31, 0.8))
			ramp.add_point(0.65, Color(0.3, 0.29, 0.28, 0.55))
			ramp.set_color(ramp.get_point_count() - 1, Color(0.24, 0.24, 0.24, 0.0))
			allocs += 1
		"debris":
			p.mesh = _debris_mesh
			m.transparency = BaseMaterial3D.TRANSPARENCY_DISABLED
			p.lifetime = 0.85
			p.spread = 50.0
			p.direction = Vector3.UP
			p.initial_velocity_min = 3.5
			p.initial_velocity_max = 7.5
			p.gravity = Vector3(0, -20.0, 0)
			p.angular_velocity_min = -500.0
			p.angular_velocity_max = 500.0
			p.scale_amount_min = 0.5
			p.scale_amount_max = 1.6
			ramp.set_color(0, Color(1, 1, 1, 1))
			ramp.set_color(1, Color(1, 1, 1, 1))
	p.color_ramp = ramp
	p.material_override = m
	add_child(p)
	allocs += 3
	return p


static var _soft: ImageTexture
static func _soft_tex() -> ImageTexture:
	if _soft != null:
		return _soft
	var n := 32
	var img := Image.create(n, n, false, Image.FORMAT_RGBA8)
	for y in n:
		for x in n:
			var u := (x + 0.5) / n * 2.0 - 1.0
			var v := (y + 0.5) / n * 2.0 - 1.0
			var a := clampf(1.0 - sqrt(u * u + v * v), 0.0, 1.0)
			img.set_pixel(x, y, Color(1, 1, 1, a * a))
	_soft = ImageTexture.create_from_image(img)
	allocs += 1
	return _soft


## A smoke puff: a soft round falloff broken up by two octaves of noise into lumps (48 px, one for
## the whole kit: a billboard rotated per particle never shows the same puff twice).
static var _smoke: ImageTexture
static func _smoke_tex() -> ImageTexture:
	if _smoke != null:
		return _smoke
	var n := 48
	var fn := FastNoiseLite.new()
	fn.seed = 11
	fn.frequency = 0.09
	fn.fractal_octaves = 2
	var img := Image.create(n, n, false, Image.FORMAT_RGBA8)
	for y in n:
		for x in n:
			var u := (x + 0.5) / n * 2.0 - 1.0
			var v := (y + 0.5) / n * 2.0 - 1.0
			var r := sqrt(u * u + v * v)
			var nz := fn.get_noise_2d(x, y) * 0.5 + 0.5
			var a := clampf(1.0 - r * (1.15 - 0.45 * nz), 0.0, 1.0)
			a = a * a * (3.0 - 2.0 * a) * (0.75 + 0.25 * nz)
			var shade := 0.75 + 0.25 * nz # lumps catch more light than the folds
			img.set_pixel(x, y, Color(shade, shade, shade, a))
	_smoke = ImageTexture.create_from_image(img)
	allocs += 1
	return _smoke


# ---------------------------------------------------------------- slots
func _take(kind: int) -> Dictionary:
	var arr: Array = _sprites[kind]
	# a free slot first, else the oldest (by its share of life used)
	var best := -1
	var best_f := -1.0
	for i in arr.size():
		var s: Dictionary = arr[(int(_next[kind]) + i) % arr.size()]
		if not (s.mi as MeshInstance3D).visible:
			best = (int(_next[kind]) + i) % arr.size()
			break
		var f: float = s.t / maxf(s.life, 0.001)
		if f > best_f:
			best_f = f
			best = (int(_next[kind]) + i) % arr.size()
	_next[kind] = (best + 1) % arr.size()
	return arr[best]


## Start a sprite: `xf` its transform at full scale 1, growing s0 -> s1 over `life`, alpha a0 -> 0.
func _sprite(kind: int, mode: int, xf: Transform3D, c: Color, life: float, s0: Vector3, s1: Vector3, energy := 1.0, thick := 0.12, follow: Node3D = null) -> Dictionary:
	var s := _take(kind)
	var mi: MeshInstance3D = s.mi
	var m: ShaderMaterial = s.mat
	m.set_shader_parameter("mode", mode)
	m.set_shader_parameter("energy", energy)
	m.set_shader_parameter("thick", thick)
	m.set_shader_parameter("progress", 0.0)
	m.set_shader_parameter("spin", randf() * TAU if kind == FLASH else 0.0)
	m.set_shader_parameter("color", c)
	s.t = 0.0
	s.life = maxf(life, 0.02)
	s.s0 = s0
	s.s1 = s1
	s.a0 = c.a
	s.c = c
	s.basis = xf.basis
	s.follow = follow
	s.off = xf.origin - (follow.global_position if follow != null else Vector3.ZERO)
	s.spin = 0.0
	s.hold = false
	s.mode = mode
	s.thick = thick
	s.vel = Vector3.ZERO
	mi.global_transform = Transform3D(xf.basis.scaled(s0), xf.origin)
	mi.visible = true
	return s


## A ground decal from the pool. `dir` (blood splatter, mode 0): the blow's direction, the drops are
## thrown along it (else a random turn). Mode 3 (a pool) spreads over its first seconds.
func _decal(pos: Vector3, radius: float, c: Color, life: float, mode := 0, dir := Vector3.ZERO) -> void:
	var d: Dictionary = _decals[_decal_next % _decals.size()]
	_decal_next = (_decal_next + 1) % preload("res://scripts/mobile_mode.gd").decals(_decals.size()) # MOBILE MODE: fewer decals
	_place(d, pos, radius, c, life, mode, dir)


## A blood drip (the drip pool; Mobile mode keeps fewer).
func _drip(pos: Vector3, radius: float, life := 9.0) -> void:
	var d: Dictionary = _drips[_drip_next % _drips.size()]
	_drip_next = (_drip_next + 1) % preload("res://scripts/mobile_mode.gd").drips(_drips.size()) # MOBILE MODE: fewer drips
	_place(d, pos, radius, Color(0.2, 0.0, 0.012, 0.9), life, 4, Vector3.ZERO)


func _place(d: Dictionary, pos: Vector3, radius: float, c: Color, life: float, mode: int, dir: Vector3) -> void:
	var mi: MeshInstance3D = d.mi
	var gy := _gy(pos)
	var yaw := randf() * TAU
	var fl := Vector2(dir.x, dir.z)
	if fl.length() > 0.01: # the quad's +x (the shader's throw) along the blow
		yaw = atan2(-fl.y, fl.x)
	mi.global_transform = Transform3D(Basis(Vector3.UP, yaw).scaled(Vector3(radius, 1.0, radius)) * Basis(Vector3.RIGHT, -PI / 2.0), Vector3(pos.x, gy + 0.12 + randf() * 0.01, pos.z))
	var m := d.mat as ShaderMaterial
	m.set_shader_parameter("color", c)
	m.set_shader_parameter("seed", randf() * 10.0)
	m.set_shader_parameter("mode", mode)
	m.set_shader_parameter("heat", 1.0 if mode == 2 else 0.0)
	m.set_shader_parameter("grow", 0.0 if mode == 3 else 1.0)
	d.t = 0.0
	d.life = life
	d.a = c.a
	d.c = c
	d.mode = mode
	mi.visible = true


func _tick_decals(arr: Array, delta: float) -> void:
	for d in arr:
		var mi2: MeshInstance3D = d.mi
		if not mi2.visible:
			continue
		d.t += delta
		if d.t >= d.life:
			mi2.visible = false
			continue
		var c2: Color = d.c
		var m2 := d.mat as ShaderMaterial
		m2.set_shader_parameter("color", Color(c2.r, c2.g, c2.b, d.a * (1.0 - smoothstep(d.life * 0.6, d.life, d.t))))
		var md := int(d.get("mode", 0))
		if md == 2: # a blast scorch cools: its embers die over the first ~2.5 s
			m2.set_shader_parameter("heat", clampf(1.0 - d.t / 2.5, 0.0, 1.0))
		elif md == 3: # a pool spreads out from the body, fast, then creeping
			m2.set_shader_parameter("grow", 1.0 - exp(-d.t / 2.2))


func _burst(preset: String, pos: Vector3, dir: Vector3, c: Color, spread := -1.0, vel := 1.0, flat := 0.0) -> CPUParticles3D:
	if amount_k() <= 0.01:
		return null
	_build_emitters()
	var arr: Array = _emit[preset]
	var p: CPUParticles3D = arr[_emit_next[preset]]
	_emit_next[preset] = (int(_emit_next[preset]) + 1) % arr.size()
	p.global_position = pos
	p.direction = dir.normalized() if dir.length() > 0.01 else Vector3.UP
	p.color = c
	p.flatness = flat
	p.spread = spread if spread >= 0.0 else float(EMIT_SPREAD[preset])
	p.initial_velocity_min = EMIT_VEL[preset][0] * vel
	p.initial_velocity_max = EMIT_VEL[preset][1] * vel
	p.scale_amount_min = EMIT_SCALE[preset][0]
	p.scale_amount_max = EMIT_SCALE[preset][1]
	p.emission_shape = CPUParticles3D.EMISSION_SHAPE_POINT
	p.visible = true
	p.restart()
	p.emitting = true
	_emit_off[p] = _clock_ms + int((p.lifetime + 0.2) * 1000.0 / maxf(Engine.time_scale, 0.05))
	return p


func _light(pos: Vector3, c: Color, energy: float, rng := 5.0, life := 0.14) -> void:
	if int(SettingsScript.quality) <= 0 or _lights.is_empty():
		return # Low: no light pops
	# PERF (lag round): on GL Compatibility each live light is one more pass over everything in its
	# range; on the web one pop at a time (a new hit takes the live one over instead of adding one)
	if _web_lights and _lights[(_light_next + _lights.size() - 1) % _lights.size()].visible:
		_light_next = (_light_next + _lights.size() - 1) % _lights.size()
	var i := _light_next
	_light_next = (_light_next + 1) % _lights.size()
	var l := _lights[i]
	l.global_position = pos
	l.light_color = c
	l.omni_range = rng
	_light_e[i] = energy * _flash_k()
	_light_t[i] = life
	l.light_energy = _light_e[i]
	l.visible = true


static func _ground(p: Vector3) -> float:
	if _kit != null and is_instance_valid(_kit) and _kit.is_inside_tree():
		return _kit._gy(p)
	return preload("res://scripts/map/terrain.gd").height_at(p.x, p.z)


## The floor under `p`: a ray down from just above it (rooftops, interiors, stairs), else the terrain.
func _gy(p: Vector3) -> float:
	var space := get_world_3d().direct_space_state
	var q := PhysicsRayQueryParameters3D.create(p + Vector3(0, 0.6, 0), p + Vector3(0, -4.0, 0))
	var pl = _player(main)
	if pl != null and is_instance_valid(pl) and pl is CollisionObject3D:
		q.exclude = [(pl as CollisionObject3D).get_rid()]
	var hit := space.intersect_ray(q)
	var ty: float = preload("res://scripts/map/terrain.gd").height_at(p.x, p.z)
	if not hit.is_empty() and (hit.normal as Vector3).y > 0.7:
		var hy := float(hit.position.y)
		# the open street has no floor collider over a cellar's: a hit well under the street, from a
		# point standing on it, is the cellar (decals and telegraphs were drawn 3 m underground there)
		if hy < ty - 0.25 and p.y > ty - 0.25:
			return ty
		return hy
	return ty


static func _player(m):
	return m.get("player") if m != null else null


## A directional camera kick on Sol's camera (player.gd `punch`), plus the existing shake.
static func punch(m, amount: float, shake := 0.0) -> void:
	var p = _player(m)
	if p == null:
		return
	if p.get("punch") != null:
		var a := randf_range(-0.6, 0.6)
		p.punch += Vector2(sin(a), -cos(a) * 0.6) * amount
	if shake > 0.0:
		p.shake = maxf(p.shake, shake)


# ---------------------------------------------------------------- per frame
func _process(delta: float) -> void:
	var real_dt := delta / maxf(Engine.time_scale, 0.01)
	_clock_ms += real_dt * 1000.0
	var now := _clock_ms
	for kind in _sprites:
		for s in _sprites[kind]:
			var mi: MeshInstance3D = s.mi
			if not mi.visible:
				continue
			s.t += delta
			var f: float = clampf(s.t / s.life, 0.0, 1.0)
			if f >= 1.0 or (s.follow != null and not is_instance_valid(s.follow)):
				mi.visible = false
				s.follow = null
				continue
			var e := 1.0 - (1.0 - f) * (1.0 - f) # ease out
			var sc: Vector3 = (s.s0 as Vector3).lerp(s.s1, e)
			var b: Basis = s.basis
			if s.spin != 0.0:
				b = Basis(Vector3.UP, s.spin * s.t) * b
			var origin: Vector3 = s.off + (s.follow.global_position if s.follow != null else Vector3.ZERO)
			if s.vel != Vector3.ZERO:
				s.off += s.vel * delta
			mi.global_transform = Transform3D(b.scaled(sc), origin)
			var m: ShaderMaterial = s.mat
			m.set_shader_parameter("progress", -1.0 if s.hold else f)
			var fade := 1.0 - smoothstep(0.35 if not s.hold else 0.6, 1.0, f) if (kind != ARC or s.hold) else 1.0
			var c: Color = s.c
			m.set_shader_parameter("color", Color(c.r, c.g, c.b, s.a0 * fade))
	_tick_decals(_decals, delta)
	_tick_decals(_drips, delta)
	for p in _emit_off.keys():
		if now >= float(_emit_off[p]):
			(p as CPUParticles3D).visible = false
			_emit_off.erase(p)
	for i in _lights.size():
		if _light_t[i] <= 0.0:
			continue
		_light_t[i] -= real_dt
		if _light_t[i] <= 0.0:
			_lights[i].visible = false
		else:
			_lights[i].light_energy = _light_e[i] * clampf(_light_t[i] / 0.14, 0.0, 1.0)
	_tick_body(delta, real_dt)
	_tick_screen(real_dt)


func _tick_body(_delta: float, real_dt: float) -> void:
	var p = _player(main)
	if p == null or not is_instance_valid(p):
		return
	var frenzy: bool = p.get("frenzy_t") != null and float(p.frenzy_t) > 0.0 and not p.dead and amount_k() > 0.01
	if frenzy != _aura.emitting:
		_aura.emitting = frenzy
	_aura.visible = frenzy or _aura.emitting
	if frenzy:
		_aura.global_position = p.global_position + Vector3(0, 1.0, 0)
	_heal_t = maxf(_heal_t - real_dt, 0.0)
	var healing := _heal_t > 0.0 and amount_k() > 0.01
	if healing != _wisp.emitting:
		_wisp.emitting = healing
	_wisp.visible = healing or _wisp.emitting
	if healing:
		_wisp.global_position = p.global_position + Vector3(0, 0.6, 0)
	# the heartbeat: the Frenzy's (fast) and the heal's (soft, slow)
	if frenzy or healing:
		_beat_t -= real_dt
		if _beat_t <= 0.0:
			_beat_t = 0.62 if frenzy else 0.95
			_beat = 1.0
			if not Engine.is_editor_hint():
				Audio.play("heartbeat", -4.0 if frenzy else -10.0, 0.02) # AUDIO HOOK
	_beat = maxf(_beat - real_dt * 3.2, 0.0)


func _tick_screen(real_dt: float) -> void:
	var p = _player(main)
	var frenzy := 0.0
	if p != null and is_instance_valid(p) and p.get("frenzy_t") != null and float(p.frenzy_t) > 0.0 and not p.dead:
		frenzy = clampf(float(p.frenzy_t) * 2.0, 0.0, 1.0)
	hurt = maxf(hurt - real_dt * 2.6, 0.0)
	var hk := _flash_k()
	var hl := heal * (1.0 if _heal_t > 0.0 else 0.0)
	heal = maxf(heal - real_dt * 0.25, 0.0) if _heal_t > 0.0 else maxf(heal - real_dt * 2.0, 0.0)
	var on := hurt > 0.005 or frenzy > 0.005 or heal > 0.005
	_screen_rect.visible = on
	if on:
		_screen_mat.set_shader_parameter("hurt", hurt * hk)
		_screen_mat.set_shader_parameter("frenzy", frenzy * (0.6 if hk < 1.0 else 1.0))
		_screen_mat.set_shader_parameter("heal", maxf(hl, heal) * 0.8)
		_screen_mat.set_shader_parameter("beat", _beat * (0.3 if hk < 1.0 else 1.0))


# ---------------------------------------------------------------- effects: combat
## A parry / sword clash at `pos` (dir: from Sol toward the enemy): a bright spark burst, a radial
## streak flash, a short directional light pop, the metallic ring and a camera punch (the hit-stop is
## the caller's set_slowmo).
static func clash(m, pos: Vector3, dir: Vector3, c := Color(1.0, 0.85, 0.55)) -> void:
	var k := kit(m)
	if k == null:
		return
	_bump("clash")
	var fk := _flash_k()
	var cam_xf := Transform3D(Basis(), pos)
	k._sprite(FLASH, M_STAR, cam_xf, Color(c.r, c.g, c.b, 1.0), 0.16, Vector3.ONE * 0.25, Vector3.ONE * 1.25 * fk, 1.4)
	k._sprite(FLASH, M_GLOW, cam_xf, Color(1.0, 0.6, 0.25, 0.8), 0.22, Vector3.ONE * 0.3, Vector3.ONE * 0.9 * fk, 1.0)
	var side := dir.cross(Vector3.UP).normalized()
	k._burst("sparks", pos, side + Vector3.UP * 0.4, c, 80.0, 1.15)
	k._burst("sparks", pos, -side + Vector3.UP * 0.4, c, 80.0, 1.0)
	k._light(pos - dir * 0.3, Color(1.0, 0.75, 0.45), 6.0, 6.0, 0.14)
	Audio.play_at("metal_ring", pos, -3.0, 0.06) # AUDIO HOOK: the steel rings on
	punch(m, 0.09, 0.3)


## A blade hit on an enemy (enemy.gd / boss_base.gd take_hit): a slash arc on the side it was hit
## from, blood mist and droplets thrown along the cut, a splat on the street. `amount` scales it.
## The enemy's own fresnel rim pulse is in its shader.
static var blunt := false # arsenal.gd sets it around a kick's take_hit: the boot draws its own impact


static func enemy_hit(m, pos: Vector3, dir: Vector3, amount: float, c := Color(1.0, 0.75, 0.6), blood := true) -> void:
	if blunt:
		return
	var k := kit(m)
	if k == null:
		return
	_bump("enemy_hit")
	var d := Vector3(dir.x, 0.0, dir.z)
	d = d.normalized() if d.length() > 0.01 else Vector3.FORWARD
	var heavy := amount >= 25.0
	var at := pos - d * 0.32 # on the near (hit) side of the body
	# the arc lies across the cut: its plane faces back along the blow, rolled to a slash angle
	var side := d.cross(Vector3.UP).normalized()
	var b := Basis(side, d, side.cross(d).normalized())
	b = b * Basis(Vector3.UP, randf_range(-0.6, 0.6) + (PI * 0.5 if randf() < 0.5 else 0.0))
	b = Basis(d, randf_range(-0.9, 0.9)) * b
	var sz := 0.45 if not heavy else 0.62
	k._sprite(ARC, M_ARC, Transform3D(b, at), Color(c.r, c.g * 0.85, c.b * 0.75, 0.8), 0.16, Vector3.ONE * sz * 0.8, Vector3.ONE * sz * 1.2, 1.3)
	k._sprite(FLASH, M_GLOW, Transform3D(Basis(), at), Color(1.0, 0.45, 0.3, 0.55), 0.1, Vector3.ONE * 0.15, Vector3.ONE * (0.45 if heavy else 0.32) * _flash_k(), 1.0)
	if blood:
		k._burst("mist", at + d * 0.25, d + Vector3.UP * 0.25, Color(0.45, 0.0, 0.02, 0.8), 30.0, 1.0 if heavy else 0.7)
		if heavy or randf() < 0.6:
			# the splash lands just past the body, its drops thrown on along the blow
			k._decal(pos + d * randf_range(0.7, 1.1), randf_range(0.6, 0.85) * (1.3 if heavy else 1.0), Color(0.2, 0.0, 0.01, 0.9), 9.0, 0, d)
	else:
		k._burst("sparks", at, d + Vector3.UP * 0.3, Color(1.0, 0.8, 0.5), 60.0, 0.8)


## Sol is hit: a red edge vignette pulse (softened by reduce_flashing), camera shake scaled by the
## damage, and a blood burst from his body.
static func player_hit(m, amount: float, dir := Vector3.ZERO) -> void:
	var k := kit(m)
	if k == null:
		return
	_bump("player_hit")
	var p = _player(m)
	var dmg := clampf(amount / 30.0, 0.15, 1.0)
	k.hurt = clampf(maxf(k.hurt, 0.45 + dmg * 0.55), 0.0, 1.0)
	if p == null:
		return
	p.shake = maxf(p.shake, 0.18 + dmg * 0.55)
	punch(m, 0.05 + dmg * 0.08)
	var d := Vector3(dir.x, 0.0, dir.z)
	if d.length() < 0.01:
		d = -p._forward() if p.has_method("_forward") else Vector3.BACK
	d = d.normalized()
	var at: Vector3 = p.global_position + Vector3(0, 1.25, 0) + d * 0.15
	k._burst("mist", at, d + Vector3.UP * 0.3, Color(0.5, 0.0, 0.03, 0.85), 40.0, 0.6 + dmg * 0.6)
	preload("res://scripts/hunt/hunt_fx.gd").blood_spray(m, at, d, 12 if dmg < 0.5 else 18, 0.8 + dmg * 0.5)
	if dmg >= 0.5:
		k._decal(p.global_position + d * 1.0, 0.7, Color(0.2, 0.0, 0.01, 0.9), 7.0, 0, d)


## A body down: a pool of blood spreading out from under it over a few seconds, lingering
## (enemy.gd _die). `size`: metres across at full spread.
static func blood_pool(m, pos: Vector3, size := 1.6) -> void:
	var k := kit(m)
	if k == null:
		return
	_bump("blood_pool")
	k._decal(pos, size * 0.5, Color(0.2, 0.0, 0.012, 0.95), 18.0, 3)


## A drop of blood off a wounded or bitten enemy (its trail) or a bite.
static func blood_drip(m, pos: Vector3, size := 0.11) -> void:
	var k := kit(m)
	if k == null:
		return
	_bump("blood_drip")
	k._drip(pos + Vector3(randf_range(-0.12, 0.12), 0.0, randf_range(-0.12, 0.12)), size * randf_range(0.7, 1.3))


## A bite (enemy.gd drain): blood off the throat, a spatter thrown away from Sol, drops at the feet.
static func bite_blood(m, neck: Vector3, feet: Vector3, dir: Vector3) -> void:
	var k := kit(m)
	if k == null:
		return
	_bump("bite_blood")
	var d := Vector3(dir.x, 0.0, dir.z)
	d = d.normalized() if d.length() > 0.01 else Vector3.FORWARD
	k._burst("mist", neck, d + Vector3.UP * 0.2, Color(0.45, 0.0, 0.02, 0.8), 35.0, 0.6)
	preload("res://scripts/hunt/hunt_fx.gd").blood_spray(m, neck, d, 14, 0.6)
	k._decal(feet + d * 0.5, 0.65, Color(0.2, 0.0, 0.01, 0.9), 10.0, 0, d)
	for i in 3:
		k._drip(feet + Vector3(randf_range(-0.3, 0.3), 0.0, randf_range(-0.3, 0.3)), randf_range(0.08, 0.14))


## A boot connects: a shockwave ring in the kick's line at the impact, dust kicked up off the street,
## a small camera punch. `big`: the heavy kicks (a bigger ring, a ground ring and debris).
static func kick_hit(m, pos: Vector3, dir: Vector3, big := false) -> void:
	var k := kit(m)
	if k == null:
		return
	_bump("kick")
	var d := dir.normalized() if dir.length() > 0.01 else Vector3.FORWARD
	# the ring stands across the kick (its plane faces along the blow)
	var side := d.cross(Vector3.UP)
	side = side.normalized() if side.length() > 0.01 else Vector3.RIGHT
	var b := Basis(side, side.cross(d).normalized(), d) # quad faces +Z = along the kick
	k._sprite(FLAT, M_RING, Transform3D(b, pos), Color(0.95, 0.9, 0.8, 0.85), 0.22, Vector3.ONE * 0.15, Vector3.ONE * (0.9 if big else 0.6), 1.1, 0.16)
	k._sprite(FLASH, M_GLOW, Transform3D(Basis(), pos), Color(1.0, 0.9, 0.75, 0.5), 0.1, Vector3.ONE * 0.2, Vector3.ONE * 0.5 * _flash_k(), 1.0)
	var gp := Vector3(pos.x, _ground(pos) + 0.06, pos.z)
	k._burst("mist", gp, d + Vector3.UP * 0.6, Color(0.42, 0.38, 0.33, 0.55), 55.0, 1.1)
	if big:
		k._sprite(FLAT, M_RING, Transform3D(Basis(Vector3.RIGHT, -PI / 2.0), gp), Color(0.8, 0.75, 0.65, 0.6), 0.32, Vector3.ONE * 0.3, Vector3.ONE * 1.6, 1.0, 0.1)
		k._burst("debris", gp, Vector3.UP + d * 0.4, Color(0.18, 0.16, 0.15), 40.0, 0.8)
	punch(m, 0.07 if big else 0.045)


# ---------------------------------------------------------------- effects: explosions and ground waves
## A theme colour toned toward natural fire (a boss's crimson, pink or violet keeps a hint of itself
## but burns like fire, not neon). The colour-blind palettes are left alone.
static func natural(c: Color) -> Color:
	if int(preload("res://scripts/hunt/hunt_fx.gd").opt("colorblind", 0)) != 0:
		return c
	return Color(1.0, 0.42, 0.12).lerp(Color(c.r, c.g, c.b), 0.3)


## An explosion on the ground at `pos` (`radius` m of blast): a short white-hot flash and a light pop,
## a fireball whose core burns out and rolls up into smoke, embers, grit and stone chips, a dust ring
## running out along the street, a blast scorch that glows, cools and fades over several seconds, and a
## small camera kick. `kind`: "fire" (a slam, a flare), "blood" (a death, the Rite: blood mist and a
## blood splat in place of most of the fire), "dust" (a landing: no fireball, a crater and a dust
## cloud). `c` tints the fire; `power` (0.3..1.5) scales size, light and kick. All pooled: nothing is
## allocated per explosion, and the scorch takes a slot of the capped decal pool (DECALS).
static func explosion(m, pos: Vector3, radius: float, c := Color(1.0, 0.45, 0.12), kind := "fire", power := 1.0) -> void:
	var k := kit(m)
	if k == null:
		return
	_bump("explosion")
	power = clampf(power, 0.3, 1.5)
	var fc := natural(c)
	var g := Vector3(pos.x, _ground(pos) + 0.1, pos.z) # the street plates sit ~10 cm over the terrain
	var fk := _flash_k()
	var sz := clampf(radius * 0.32, 0.6, 3.0) * (0.75 + 0.25 * power)
	var flat := Basis(Vector3.RIGHT, -PI / 2.0)
	var blood := kind == "blood"
	var dust := kind == "dust"
	# 1. the flash: a white-hot pop, gone in a few frames, and its light on the street around it
	var fl := Color(1.0, 0.86, 0.62, 0.85) if not blood else Color(1.0, 0.45, 0.32, 0.7)
	if dust:
		fl = Color(1.0, 0.9, 0.8, 0.35)
	k._sprite(FLASH, M_GLOW, Transform3D(Basis(), g + Vector3(0, sz * 0.45, 0)), fl, 0.09, Vector3.ONE * sz * 0.7, Vector3.ONE * sz * 1.7 * fk, 1.4)
	var lc := Color(1.0, 0.62, 0.32).lerp(fc, 0.35)
	k._light(g + Vector3(0, 1.2, 0), lc, (2.5 if dust else 5.5) * power, 6.0 + radius, 0.24)
	# 2. the fireball: two lumpy balls, the second rising off the first, burning out to a red shell
	if not dust:
		var a := 0.95 if not blood else 0.6
		var s1: Dictionary = k._sprite(FLASH, M_FIRE, Transform3D(Basis(), g + Vector3(0, sz * 0.5, 0)), Color(fc.r, fc.g, fc.b, a), 0.6, Vector3.ONE * sz * 0.55, Vector3.ONE * sz * 1.35, 0.9)
		s1.vel = Vector3(0, 0.9 * sz, 0)
		var s2: Dictionary = k._sprite(FLASH, M_FIRE, Transform3D(Basis(), g + Vector3(randf_range(-0.2, 0.2) * sz, sz * 0.75, randf_range(-0.2, 0.2) * sz)), Color(fc.r, fc.g * 0.85, fc.b, a * 0.8), 0.75, Vector3.ONE * sz * 0.35, Vector3.ONE * sz * 1.05, 0.8)
		s2.vel = Vector3(0, 1.2 * sz, 0)
	# 3. the smoke it rolls into: born in the fire's light, rising and spreading to ash grey
	var sm: CPUParticles3D = k._burst("smoke", g + Vector3(0, sz * 0.45, 0), Vector3.UP, Color(1, 1, 1) if not dust else Color(0.85, 0.8, 0.75), 55.0, 0.7 + 0.4 * power)
	if sm != null:
		sm.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
		sm.emission_sphere_radius = sz * 0.45
		sm.scale_amount_min = sz * 0.9
		sm.scale_amount_max = sz * 1.7
	# 4. embers and 5. grit: thrown up and out, falling back
	if not dust:
		var ec := Color(1.0, 0.5, 0.16).lerp(fc, 0.3) if not blood else Color(0.9, 0.12, 0.05)
		k._burst("embers", g + Vector3(0, sz * 0.4, 0), Vector3.UP, ec, 75.0, 1.1 + 0.5 * power)
	k._burst("debris", g + Vector3(0, 0.12, 0), Vector3.UP, Color(0.2, 0.17, 0.15), 55.0, 0.8 + 0.35 * power)
	k._burst("sparks", g + Vector3(0, 0.3, 0), Vector3.UP, Color(1.0, 0.7, 0.4) if not blood else Color(0.9, 0.25, 0.15), 70.0, 0.9 * power)
	# 6. the blast front: dust thrown flat along the ground and a faint warm ring under it
	var dr: CPUParticles3D = k._burst("mist", g + Vector3(0, 0.15, 0), Vector3.UP * 0.05, Color(0.22, 0.2, 0.18, 0.7), 180.0, clampf(radius * 0.55, 1.2, 5.0), 0.95)
	if dr != null:
		dr.scale_amount_min = 0.9
		dr.scale_amount_max = 1.8
	k._sprite(FLAT, M_RING, Transform3D(flat, g + Vector3(0, 0.04, 0)), Color(1.0, 0.6, 0.3, 0.28 if not dust else 0.18), 0.4, Vector3.ONE * 0.4, Vector3.ONE * radius, 1.0, 0.05)
	# blood: the spray and the mist that hangs where it burst
	if blood:
		k._burst("mist", g + Vector3(0, sz * 0.5, 0), Vector3.UP, Color(0.42, 0.0, 0.03, 0.5), 75.0, 1.8 * power)
		preload("res://scripts/hunt/hunt_fx.gd").blood_spray(m, g + Vector3(0, 0.6, 0), Vector3.UP, 18, 1.1 + 0.3 * power)
	# 7. what it leaves on the street: a scorch that cools over a few seconds (a crater for a landing,
	# soot over a blood splat for a death), fading out by 8 s
	var dsz := clampf(radius * 0.42, 0.9, 4.5)
	if dust:
		k._decal(g, dsz * 0.8, Color(0.05, 0.045, 0.04, 0.85), 8.0, 1)
	else:
		k._decal(g, dsz, Color(0.035, 0.028, 0.024, 0.92), 8.0, 2)
		if blood:
			k._decal(g + Vector3(randf_range(-0.4, 0.4), 0, randf_range(-0.4, 0.4)), dsz * 0.6, Color(0.2, 0.0, 0.01, 0.85), 8.0, 0)
	# 8. the camera feels it (the callers add their own shake for the hit itself)
	punch(m, 0.04 + 0.05 * power)


## A ground wave (a howl, a phase change, a revive, a small Rite burst): no fire, a dust ring torn
## along the street, grit and a faint warm ring at its front. `seconds` paces the ring.
static func ground_wave(m, pos: Vector3, radius: float, c := Color(1.0, 0.45, 0.2), seconds := 0.45) -> void:
	var k := kit(m)
	if k == null:
		return
	_bump("ground_wave")
	var g := Vector3(pos.x, _ground(pos) + 0.1, pos.z) # the street plates sit ~10 cm over the terrain
	var tc := natural(c)
	k._sprite(FLAT, M_RING, Transform3D(Basis(Vector3.RIGHT, -PI / 2.0), g + Vector3(0, 0.04, 0)), Color(tc.r, tc.g, tc.b, 0.3), maxf(seconds, 0.2), Vector3.ONE * 0.4, Vector3.ONE * radius, 1.0, 0.04)
	var dr: CPUParticles3D = k._burst("mist", g + Vector3(0, 0.15, 0), Vector3.UP * 0.05, Color(0.22, 0.2, 0.18, 0.65), 180.0, clampf(radius * 0.5, 1.0, 5.0), 0.95)
	if dr != null:
		dr.scale_amount_min = 0.8
		dr.scale_amount_max = 1.6
	if radius >= 3.0:
		k._burst("debris", g + Vector3(0, 0.1, 0), Vector3.UP, Color(0.12, 0.1, 0.09), 70.0, 0.6)


## A puff (hunt_fx.gd puff): dust, blood mist or ash, alpha-blended soft billboards. `spread` m
## sets how far it billows; `size` scales the puffs. Bright colours (a boss's blink) leave a few embers.
static func dust(m, pos: Vector3, c: Color, size := 0.18, spread := 2.5) -> void:
	var k := kit(m)
	if k == null:
		return
	_bump("dust")
	var tc := c
	var bright := maxf(c.r, maxf(c.g, c.b)) > 0.7
	if bright: # a glowing colour reads as blood mist and embers, never a neon cloud
		tc = Color(c.r * 0.7, c.g * 0.25 + 0.03, c.b * 0.25 + 0.03)
	var p: CPUParticles3D = k._burst("mist", pos, Vector3.UP, Color(tc.r, tc.g, tc.b, 0.35 if bright else 0.7), 180.0, clampf(spread / (1.8 if bright else 2.5), 0.3, 2.5), 0.4)
	if p != null:
		var s := clampf(size / 0.18, 0.4, 2.2)
		p.scale_amount_min = 0.5 * s
		p.scale_amount_max = 1.2 * s
	if bright:
		k._burst("embers", pos, Vector3.UP, natural(c), 120.0, clampf(spread / 3.0, 0.3, 1.5))


# ---------------------------------------------------------------- effects: the Weapon Arts
## Silver Nova (longsword): a controlled silver ring wave along the ground with a thin shimmering band
## and radial sparks. No disc, no white screen: the ring is thin and the band is faint.
static func art_nova(m, at: Vector3, radius: float) -> void:
	var k := kit(m)
	if k == null:
		return
	_bump("nova")
	var silver := Color(0.72, 0.84, 1.0)
	var g := Vector3(at.x, _ground(at) + 0.08, at.z)
	var flat := Basis(Vector3.RIGHT, -PI / 2.0)
	# round 5: the over-the-shoulder lens sits inside the ring, which then fills the frame: dim the
	# bands with the camera's closeness so the screen-average stays under the cap
	var cam: Camera3D = m.get_viewport().get_camera_3d() if m is Node and m.is_inside_tree() else null
	var nk: float = clampf(cam.global_position.distance_to(at) / 4.0, 0.6, 1.0) if cam != null else 1.0
	# ... and with a narrower lens (the 60-degree default since the scale pass), which also widens the
	# ring's share of the frame
	if cam != null:
		nk *= clampf(tan(deg_to_rad(cam.fov) * 0.5) / tan(deg_to_rad(70.0) * 0.5), 0.75, 1.0)
	k._sprite(FLAT, M_RING, Transform3D(flat, g), Color(silver.r, silver.g, silver.b, 0.95 * nk), 0.55, Vector3.ONE * 0.4, Vector3.ONE * radius, 2.4, 0.05)
	k._sprite(FLAT, M_RING, Transform3D(flat, g + Vector3(0, 0.02, 0)), Color(0.85, 0.9, 1.0, 0.45 * nk), 0.4, Vector3.ONE * 0.3, Vector3.ONE * radius * 0.62, 2.0, 0.06)
	k._sprite(PILLAR, M_PILLAR, Transform3D(Basis(), g + Vector3(0, 0.25, 0)), Color(silver.r, silver.g, silver.b, 0.22 * nk), 0.45, Vector3(0.4, 0.5, 0.4), Vector3(radius, 0.35, radius), 0.8)
	k._sprite(FLASH, M_STAR, Transform3D(Basis(), at), Color(0.85, 0.92, 1.0, 0.9), 0.2, Vector3.ONE * 0.3, Vector3.ONE * 1.1 * _flash_k(), 1.0)
	k._burst("sparks", g + Vector3(0, 0.4, 0), Vector3.UP * 0.15, silver, 180.0, 1.3, 0.92)
	k._burst("embers", g + Vector3(0, 0.3, 0), Vector3.UP, silver, 180.0, 1.6, 0.8)
	k._light(at, silver, 4.0, 7.0, 0.2)
	punch(m, 0.06)


## Blood Wave (katana): a crimson crescent that flies forward, a blood trail streaming behind it.
## Returns the crescent's slot so arsenal.gd can move it (its hit test stays there).
static func art_wave(m, xf: Transform3D, life: float, vel := Vector3.ZERO) -> MeshInstance3D:
	var k := kit(m)
	if k == null:
		return null
	_bump("wave")
	var s: Dictionary = k._sprite(ARC, M_ARC, xf, Color(1.0, 0.06, 0.1, 1.0), life, Vector3.ONE * 1.3, Vector3.ONE * 2.2, 1.3)
	s.hold = true # fully drawn while it flies
	s.vel = vel
	k._trail_emit.global_position = xf.origin
	k._trail_emit.visible = true
	k._trail_emit.emitting = true
	k._emit_off[k._trail_emit] = k._clock_ms + int((life + 0.6) * 1000.0)
	return s.mi


## Called while the wave flies: the trail emitter follows it; `done` stops the trail.
static func wave_follow(m, pos: Vector3, done := false) -> void:
	var k := kit(m)
	if k == null:
		return
	k._trail_emit.global_position = pos
	if done:
		k._trail_emit.emitting = false


## Crimson Flurry (twin stakes): each cut of the flurry leaves a quick gold-and-crimson arc at a
## random angle around the target point, with a spit of sparks.
static func art_flurry_cut(m, at: Vector3, fwd: Vector3) -> void:
	var k := kit(m)
	if k == null:
		return
	_bump("flurry")
	var side := fwd.cross(Vector3.UP).normalized()
	var b := Basis(side, fwd, side.cross(fwd).normalized())
	b = Basis(fwd, randf() * TAU) * b
	var c := Color(1.0, 0.75, 0.35) if randf() < 0.5 else Color(1.0, 0.12, 0.15)
	k._sprite(ARC, M_ARC, Transform3D(b, at), Color(c.r, c.g, c.b, 1.0), 0.14, Vector3.ONE * 0.7, Vector3.ONE * 1.0, 1.3)
	k._burst("sparks", at, fwd + Vector3.UP * 0.2, Color(1.0, 0.8, 0.45), 60.0, 0.8)


## Rising Launcher (greatsword, fire): a vertical arc sweeping up, embers rising, a scorch ring.
static func art_launch(m, at: Vector3, fwd: Vector3) -> void:
	var k := kit(m)
	if k == null:
		return
	_bump("launch")
	var side := fwd.cross(Vector3.UP).normalized()
	# the crescent stands upright in the plane of fwd and up, opening upward
	k._sprite(ARC, M_ARC, Transform3D(Basis(side, -PI / 2.0) * Basis(Vector3.UP, atan2(fwd.x, fwd.z)), at + Vector3(0, 0.9, 0)), Color(1.0, 0.5, 0.12, 1.0), 0.28, Vector3.ONE * 1.4, Vector3.ONE * 1.9, 1.3)
	var g := Vector3(at.x, _ground(at) + 0.06, at.z)
	k._sprite(FLAT, M_RING, Transform3D(Basis(Vector3.RIGHT, -PI / 2.0), g), Color(1.0, 0.45, 0.1, 0.7), 0.35, Vector3.ONE * 0.3, Vector3.ONE * 2.0, 1.1, 0.1)
	k._decal(g, 1.1, Color(0.06, 0.03, 0.02, 0.7), 4.0, 1)
	k._burst("embers", g + Vector3(0, 0.3, 0), Vector3.UP, Color(1.0, 0.45, 0.1), 30.0, 2.2)
	k._burst("sparks", at + Vector3(0, 1.0, 0), Vector3.UP, Color(1.0, 0.6, 0.2), 30.0, 1.2)
	k._light(at + Vector3(0, 1.2, 0), Color(1.0, 0.5, 0.2), 4.0, 6.0, 0.2)
	punch(m, 0.06)


## Impaling Rush (halberd): a silver thrust streak laid along the rush's path.
static func art_rush(m, from: Vector3, fwd: Vector3, length: float) -> void:
	var k := kit(m)
	if k == null:
		return
	_bump("rush")
	var f := Vector3(fwd.x, 0, fwd.z).normalized()
	var side := f.cross(Vector3.UP).normalized()
	# a quad along the path, laid flat at chest height and tilted a little toward the camera side
	var b := Basis(f, Vector3.UP, -side).orthonormalized() # an upright ribbon along the path
	var mid := from + f * length * 0.5 + Vector3(0, 1.1, 0)
	k._sprite(STREAK, M_STREAK, Transform3D(b, mid), Color(0.8, 0.9, 1.0, 0.9), 0.32, Vector3(length * 0.25, 0.25, 1.0), Vector3(length * 0.55, 0.12, 1.0), 1.2)
	k._sprite(STREAK, M_STREAK, Transform3D(Basis(f, side, Vector3.UP).orthonormalized(), mid), Color(0.8, 0.9, 1.0, 0.6), 0.32, Vector3(length * 0.25, 0.2, 1.0), Vector3(length * 0.55, 0.1, 1.0), 1.0)
	k._burst("mist", from + Vector3(0, 0.1, 0), -f + Vector3.UP * 0.4, Color(0.4, 0.37, 0.33, 0.5), 50.0, 1.2)


## A skewer of the rush (or any thrust that lands): a spit of sparks and a small star.
static func pierce(m, at: Vector3, fwd: Vector3) -> void:
	var k := kit(m)
	if k == null:
		return
	k._sprite(FLASH, M_STAR, Transform3D(Basis(), at), Color(0.85, 0.92, 1.0, 0.9), 0.14, Vector3.ONE * 0.2, Vector3.ONE * 0.8 * _flash_k(), 1.2)
	k._burst("sparks", at, fwd, Color(0.85, 0.9, 1.0), 35.0, 1.1)


## Whirlwind (scythe): three crimson arcs swirl around Sol through the spin, mist thrown out.
static func art_whirl(m, p: Node3D, seconds: float) -> void:
	var k := kit(m)
	if k == null or p == null:
		return
	_bump("whirl")
	for i in 3:
		var y := 0.55 + i * 0.4
		var b := Basis(Vector3.UP, TAU * i / 3.0) * Basis(Vector3.FORWARD, deg_to_rad(10.0 - i * 10.0))
		var s: Dictionary = k._sprite(ARC, M_ARC, Transform3D(b, p.global_position + Vector3(0, y, 0)), Color(0.85, 0.05, 0.22, 1.0), seconds, Vector3.ONE * (1.7 + i * 0.15), Vector3.ONE * (2.1 + i * 0.15), 1.25, 0.12, p)
		s.spin = -14.0 - i * 2.0
		s.hold = true
	k._burst("mist", p.global_position + Vector3(0, 0.8, 0), Vector3.UP * 0.2, Color(0.45, 0.0, 0.08, 0.7), 180.0, 1.6, 0.85)


## Leaping Slam (war hammer): a crater (a scorched, cracked splat), a bright ring, debris and dust.
static func art_slam(m, at: Vector3, radius: float) -> void:
	var k := kit(m)
	if k == null:
		return
	_bump("slam")
	var g := Vector3(at.x, _ground(at) + 0.06, at.z)
	var flat := Basis(Vector3.RIGHT, -PI / 2.0)
	k._decal(g, radius * 0.45, Color(0.04, 0.035, 0.03, 0.9), 5.0, 1)
	k._sprite(FLAT, M_RING, Transform3D(flat, g), Color(0.9, 0.92, 1.0, 0.85), 0.4, Vector3.ONE * 0.5, Vector3.ONE * radius * 1.1, 1.2, 0.06)
	k._sprite(FLAT, M_RING, Transform3D(flat, g + Vector3(0, 0.02, 0)), Color(1.0, 0.8, 0.55, 0.5), 0.25, Vector3.ONE * 0.4, Vector3.ONE * radius * 0.5, 1.0, 0.2)
	k._burst("debris", g + Vector3(0, 0.1, 0), Vector3.UP, Color(0.2, 0.18, 0.17), 55.0, 1.2)
	k._burst("debris", g + Vector3(0, 0.1, 0), Vector3.UP, Color(0.32, 0.3, 0.28), 70.0, 0.9)
	k._burst("mist", g + Vector3(0, 0.2, 0), Vector3.UP * 0.3, Color(0.45, 0.42, 0.38, 0.6), 180.0, 2.0, 0.9)
	k._burst("sparks", g + Vector3(0, 0.3, 0), Vector3.UP, Color(0.9, 0.92, 1.0), 75.0, 1.0)
	k._light(g + Vector3(0, 0.8, 0), Color(0.85, 0.9, 1.0), 5.0, 7.0, 0.18)
	punch(m, 0.14, 0.5)


## Chain Lash (chain-whip, fire): a burning streak from Sol to the target and a burst of embers on it.
static func art_lash(m, from: Vector3, to: Vector3) -> void:
	var k := kit(m)
	if k == null:
		return
	_bump("lash")
	var d := to - from
	var len := maxf(d.length(), 0.5)
	var f := d / len
	var side := f.cross(Vector3.UP)
	side = side.normalized() if side.length() > 0.01 else Vector3.RIGHT
	var b := Basis(f, side.cross(f).normalized(), side).orthonormalized()
	k._sprite(STREAK, M_STREAK, Transform3D(b, from + d * 0.5), Color(1.0, 0.55, 0.15, 0.9), 0.25, Vector3(len * 0.5, 0.18, 1.0), Vector3(len * 0.5, 0.08, 1.0), 1.2)
	k._burst("embers", to, Vector3.UP, Color(1.0, 0.5, 0.12), 80.0, 1.3)
	k._burst("sparks", to, -f + Vector3.UP * 0.3, Color(1.0, 0.6, 0.2), 60.0, 0.9)
	k._light(to, Color(1.0, 0.5, 0.15), 3.5, 5.0, 0.15)


## Butcher's Cleave (cleaver): one rupture of the street: a cracked crimson splat, a geyser of blood
## mist and grit, a short ring.
static func art_rupture(m, at: Vector3) -> void:
	var k := kit(m)
	if k == null:
		return
	_bump("rupture")
	var g := Vector3(at.x, _ground(at) + 0.06, at.z)
	k._decal(g, 0.9, Color(0.16, 0.0, 0.01, 0.85), 5.0, 1)
	k._sprite(FLAT, M_RING, Transform3D(Basis(Vector3.RIGHT, -PI / 2.0), g), Color(0.95, 0.08, 0.1, 0.8), 0.3, Vector3.ONE * 0.3, Vector3.ONE * 1.8, 1.2, 0.12)
	k._burst("mist", g + Vector3(0, 0.2, 0), Vector3.UP, Color(0.5, 0.0, 0.03, 0.8), 18.0, 2.4)
	k._burst("debris", g, Vector3.UP, Color(0.2, 0.17, 0.16), 30.0, 1.0)
	preload("res://scripts/hunt/hunt_fx.gd").blood_spray(m, g + Vector3(0, 0.3, 0), Vector3.UP, 18, 1.2)


# ---------------------------------------------------------------- effects: power-ups and pickups
## A rank-up / level-up / Blood Rite pick: the street flares up around Sol. A short flash and light
## pop, a burst of fire at his feet whose heat rises as a faint shimmering column, a column of embers,
## ash and smoke rolling off it, and a scorch ring burnt into the ground that cools and fades.
## `blood` (the Rite): the fire is blood instead, a spray and a splat.
static func pillar_burst(m, pos: Vector3, c := Color(1.0, 0.72, 0.3), blood := false) -> void:
	var k := kit(m)
	if k == null:
		return
	_bump("pillar")
	var g := Vector3(pos.x, _ground(pos) + 0.1, pos.z) # the street plates sit ~10 cm over the terrain
	var tc := natural(c) if not blood else Color(0.75, 0.04, 0.06)
	var fk := _flash_k()
	k._sprite(FLASH, M_GLOW, Transform3D(Basis(), g + Vector3(0, 0.9, 0)), Color(1.0, 0.82, 0.6, 0.55) if not blood else Color(1.0, 0.35, 0.3, 0.45), 0.12, Vector3.ONE * 0.6, Vector3.ONE * 1.8 * fk, 1.2)
	k._sprite(PILLAR, M_PILLAR, Transform3D(Basis(), g + Vector3(0, 1.6, 0)), Color(tc.r, tc.g, tc.b, 0.3), 1.0, Vector3(0.3, 2.6, 0.3), Vector3(0.75, 3.4, 0.75), 0.9)
	if not blood:
		var f: Dictionary = k._sprite(FLASH, M_FIRE, Transform3D(Basis(), g + Vector3(0, 0.45, 0)), Color(tc.r, tc.g, tc.b, 0.75), 0.55, Vector3.ONE * 0.45, Vector3.ONE * 1.3, 0.85)
		f.vel = Vector3(0, 1.4, 0)
	k._burst("embers", g + Vector3(0, 0.2, 0), Vector3.UP, tc, 16.0, 2.0)
	k._burst("embers", g + Vector3(0, 0.1, 0), Vector3.UP, Color(1.0, 0.8, 0.5) if not blood else Color(0.85, 0.1, 0.06), 50.0, 1.1)
	var sm: CPUParticles3D = k._burst("smoke", g + Vector3(0, 0.3, 0), Vector3.UP, Color(0.9, 0.88, 0.86) if not blood else Color(0.6, 0.25, 0.25), 30.0, 0.8)
	if sm != null:
		sm.scale_amount_min = 0.6
		sm.scale_amount_max = 1.1
	k._burst("mist", g + Vector3(0, 0.12, 0), Vector3.UP * 0.05, Color(0.3, 0.27, 0.25, 0.5) if not blood else Color(0.4, 0.0, 0.04, 0.7), 180.0, 1.3, 0.95)
	k._sprite(FLAT, M_RING, Transform3D(Basis(Vector3.RIGHT, -PI / 2.0), g + Vector3(0, 0.03, 0)), Color(tc.r, tc.g, tc.b, 0.3), 0.5, Vector3.ONE * 0.3, Vector3.ONE * 2.4, 1.0, 0.05)
	if blood:
		k._decal(g, 1.2, Color(0.2, 0.0, 0.01, 0.85), 7.0, 0)
		preload("res://scripts/hunt/hunt_fx.gd").blood_spray(m, g + Vector3(0, 0.4, 0), Vector3.UP, 18, 1.2)
	else:
		k._decal(g, 1.1, Color(0.04, 0.032, 0.028, 0.8), 6.0, 2)
	k._light(g + Vector3(0, 1.5, 0), tc.lerp(Color(1.0, 0.7, 0.4), 0.4), 3.0, 6.0, 0.4)
	punch(m, 0.04)


## The Blood Rite pick: the burst in blood (a spray, crimson mist and a splat), no fire.
static func rite_burst(m, pos: Vector3) -> void:
	pillar_burst(m, pos, Color(0.95, 0.06, 0.12), true)
	var k := kit(m)
	if k == null:
		return
	_bump("rite")
	k._burst("mist", pos + Vector3(0, 0.6, 0), Vector3.UP, Color(0.42, 0.0, 0.04, 0.75), 70.0, 1.3)


## A loot pickup: a small sparkle in the item's rarity colour.
static func pickup(m, pos: Vector3, c := Color(1.0, 0.85, 0.5)) -> void:
	var k := kit(m)
	if k == null:
		return
	_bump("pickup")
	k._sprite(FLASH, M_STAR, Transform3D(Basis(), pos + Vector3(0, 0.5, 0)), Color(c.r, c.g, c.b, 0.9), 0.3, Vector3.ONE * 0.1, Vector3.ONE * 0.7 * _flash_k(), 1.0)
	k._burst("embers", pos + Vector3(0, 0.3, 0), Vector3.UP, c, 50.0, 0.8)


## A Blood Tablet / Capsule: the crimson wisp curling up around Sol for `seconds`, a soft heartbeat
## and a crimson edge glow.
static func heal_wisp(m, seconds: float) -> void:
	var k := kit(m)
	if k == null:
		return
	_bump("heal")
	k._heal_t = maxf(k._heal_t, seconds)
	k.heal = maxf(k.heal, 0.7)
	k._beat_t = 0.0


static func heal_stop(m) -> void:
	var k := kit(m)
	if k != null:
		k._heal_t = 0.0


# ---------------------------------------------------------------- the smoke test's read of brightness
## An estimate of the screen-average brightness the kit's additive sprites add right now (0..1): each
## visible sprite's projected screen area x its alpha x energy x luminance, over the viewport. The
## smoke test runs headless (no pixels to read), so this stands in for the frame: Silver Nova must stay
## under 0.12 at its peak. The contact-sheet script measures the real frame too.
func screen_energy(cam: Camera3D) -> float:
	if cam == null:
		return 0.0
	var vp := cam.get_viewport().get_visible_rect().size
	var area := maxf(vp.x * vp.y, 1.0)
	var sum := 0.0
	for kind in _sprites:
		for s in _sprites[kind]:
			var mi: MeshInstance3D = s.mi
			if not mi.visible:
				continue
			var xf := mi.global_transform
			var r := maxf(xf.basis.get_scale().x, maxf(xf.basis.get_scale().y, xf.basis.get_scale().z))
			var c: Color = (s.mat as ShaderMaterial).get_shader_parameter("color")
			var e := float((s.mat as ShaderMaterial).get_shader_parameter("energy"))
			# blend_add adds src.rgb * src.a, and the shader folds color.a into both: alpha counts twice
			var lum := (0.2126 * c.r + 0.7152 * c.g + 0.0722 * c.b) * c.a * c.a * minf(e, 1.5)
			# the share of its bounding disc a sprite lights (mean of a * a over the disc, per shader mode)
			var fill := 0.2
			match int(s.mode):
				M_GLOW: fill = 0.2
				M_STAR: fill = 0.12
				M_RING: fill = minf(2.0 * float(s.thick) + 0.02, 1.0)
				M_ARC: fill = 0.2
				M_PILLAR: fill = 0.3
				M_STREAK: fill = 0.15
			if cam.is_position_behind(xf.origin):
				continue
			var cpos := cam.unproject_position(xf.origin)
			var edge := cam.unproject_position(xf.origin + cam.global_transform.basis.x * r)
			var pr := cpos.distance_to(edge)
			var px: float = minf(PI * pr * pr, area) * fill
			sum += px * lum
	return sum / area


## Visible pooled nodes right now (the draw budget check).
func live_draws() -> int:
	var n := 0
	for kind in _sprites:
		for s in _sprites[kind]:
			if (s.mi as MeshInstance3D).visible:
				n += 1
	for d in _decals + _drips:
		if (d.mi as MeshInstance3D).visible:
			n += 1
	for preset in _emit:
		for p in _emit[preset]:
			if (p as CPUParticles3D).visible:
				n += 1
	return n
