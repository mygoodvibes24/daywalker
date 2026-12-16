extends RefCounted
## Cheap shared looks for the Hunt: fresnel auras, ground telegraphs, shockwaves and puffs.
## All unshaded + additive, no lights, shared materials where possible (web-friendly).

const SettingsScript = preload("res://scripts/settings.gd")
const U = preload("res://scripts/util.gd")

const AURA_SHADER := """
shader_type spatial;
render_mode unshaded, blend_add, cull_back, depth_draw_never, shadows_disabled;
uniform vec4 color : source_color = vec4(1.0, 0.1, 0.1, 1.0);
uniform float strength = 1.0;
uniform float power = 2.2;
void fragment() {
	float f = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), power);
	float wave = 0.7 + 0.3 * sin(TIME * 4.0 + UV.y * 24.0 + UV.x * 6.2831);
	ALBEDO = color.rgb * f * strength * wave;
	ALPHA = clamp(f * strength, 0.0, 1.0);
}
"""

## The ground telegraphs (circle_telegraph, line_telegraph): one procedural shader drawn as two
## passes on the same quad, a soot pass (alpha) that darkens the floor and an ember pass (additive)
## for the glowing cracks, the hot front and the rim. Value noise only, no textures. `progress` runs
## 0..1 over the telegraph's `seconds`.
##   circle: a dark stain spreads from the centre to the rim, crazing into cracks that heat up toward
##           the hit; the rim (the safe line) is a thin ember band from the first frames, a sooty lip
##           just inside it, everything flaring in the last beat.
##   line:   a scorched streak burns out from the boss to the end of the lane (by 60% of the time), its
##           leading edge white-hot; cracks and a centre seam split along it and heat up; the lane's
##           sides are dim ember lines so the safe side reads.
const GROUND_SHADER := """
shader_type spatial;
render_mode unshaded, BLEND, cull_disabled, depth_draw_never, shadows_disabled, fog_disabled;
uniform vec4 hot : source_color = vec4(1.0, 0.4, 0.1, 1.0);
uniform float progress = 0.0;
uniform float seed = 0.0;
uniform int mode = 0; // 0 circle, 1 line, 2 a landing shadow (soot pass only)
uniform vec2 size = vec2(2.0, 2.0); // metres: circle diameter twice / line width, length
varying vec3 lp;
// a sin-free hash (Dave Hoskins): the old sine hash (fract of a huge sine) degenerates on phone GPUs (WebGL2 on iOS)
float h(vec2 p) { vec3 p3 = fract(vec3(p.xyx + seed * 0.731) * 0.1031); p3 += dot(p3, p3.yzx + 33.33); return fract((p3.x + p3.y) * p3.z); }
// a square, never pow(x, 2.0): pow of a negative base is undefined in GLSL (NaN on Apple GPUs)
float sq(float x) { return x * x; }
float n2(vec2 p) {
	vec2 i = floor(p); vec2 f = fract(p); f = f * f * (3.0 - 2.0 * f);
	return mix(mix(h(i), h(i + vec2(1, 0)), f.x), mix(h(i + vec2(0, 1)), h(i + vec2(1, 1)), f.x), f.y);
}
float fbm(vec2 p) { return n2(p) * 0.55 + n2(p * 2.03 + 7.1) * 0.3 + n2(p * 4.1 + 3.3) * 0.15; }
vec2 h2(vec2 p) { return vec2(h(p), h(p + vec2(41.3, 17.9))); }
// distance (in cell units) to the nearest edge of a Voronoi cell: the network of a cracked floor
float cell_edge(vec2 x) {
	vec2 n = floor(x); vec2 f = fract(x);
	vec2 mg = vec2(0.0); vec2 mr = vec2(0.0); float md = 8.0;
	for (int j = -1; j <= 1; j++) { for (int i = -1; i <= 1; i++) {
		vec2 g = vec2(float(i), float(j)); vec2 r = g + h2(n + g) - f; float d = dot(r, r);
		if (d < md) { md = d; mr = r; mg = g; }
	} }
	md = 8.0;
	for (int j = -1; j <= 1; j++) { for (int i = -1; i <= 1; i++) {
		vec2 g = mg + vec2(float(i), float(j)); vec2 r = g + h2(n + g) - f;
		if (dot(mr - r, mr - r) > 0.0001) { md = min(md, dot(0.5 * (mr + r), normalize(r - mr))); }
	} }
	return md;
}
// a crack line `w` wide (cell units) with a soft hot halo, kept a pixel wide at a distance
float crack(float e, float w) {
	float aa = fwidth(e);
	return 1.0 - smoothstep(w, w + aa * 1.5, e) + (1.0 - smoothstep(0.0, w * 4.0 + aa * 2.0, e)) * 0.18;
}
void vertex() { lp = VERTEX; }
void fragment() {
	float t = clamp(progress, 0.0, 1.0);
	float soot = 0.0;
	float glow = 0.0;
	float white = 0.0;
	if (mode == 0) {
		vec2 q = lp.xz * 2.0;
		float r = length(q);
		float rad = size.x * 0.5;
		vec2 m = q * rad; // metres from the centre
		float ang = atan(q.y, q.x);
		float n = fbm(m * 0.9);
		float heat = smoothstep(0.3, 1.0, t);
		float rim = 1.0 - 0.09 / rad; // the rim's centre line, ~9 cm inside the edge
		float front = min(t / 0.85, 1.0) * rim;
		float rr = r + (n - 0.5) * 0.2;
		float inside = 1.0 - smoothstep(rim - 0.01, rim + 0.02, r);
		float stain = (1.0 - smoothstep(front - 0.16, front + 0.01, rr)) * inside;
		// cracks: a cell network (~0.8 m slabs, warped so no line is straight), opening wider and
		// hotter behind the stain's front as the hit nears
		vec2 cw = m * 1.25 + (vec2(fbm(m * 1.7), fbm(m * 1.7 + 5.2)) - 0.5) * 0.7;
		float e = cell_edge(cw + seed);
		float cracks = crack(e, 0.008 + 0.009 * heat) * stain * mix(0.35, 1.0, smoothstep(0.35, 0.6, n)) * (1.15 - r * 0.45);
		soot = stain * (0.55 + 0.35 * n);
		soot = max(soot, exp(-sq((r - rim + 0.12 / rad) * rad / 0.14)) * 0.6 * smoothstep(0.0, 0.25, t) * inside);
		float fl = exp(-sq((rr - front) * rad / 0.12)) * (1.0 - smoothstep(0.8, 0.9, t)) * inside * stain;
		glow = cracks * (0.12 + 0.55 * heat) + fl * (0.12 + 0.25 * heat) * n;
		white = cracks * smoothstep(0.8, 1.0, t) * 0.3;
		glow += stain * smoothstep(0.9, 1.0, t) * 0.08 * n;
		float flick = 0.75 + 0.25 * n2(vec2(ang * 7.0 + TIME * 1.5, TIME * 2.5));
		// metres off the rim; the rim wavers a few cm (a scorched line, not a drawn circle)
		float dm = (r - rim + (fbm(q / max(r, 0.001) * 2.6 + seed) - 0.5) * 0.06 / max(rad, 0.5)) * rad;
		float edge = exp(-dm * dm / (0.035 * 0.035)) + exp(-dm * dm / (0.16 * 0.16)) * 0.22;
		glow += edge * smoothstep(0.0, 0.1, t) * (0.7 + 0.5 * heat) * flick;
	} else if (mode == 2) {
		// a landing cue (the wolf's pounce): a scuffed, ragged shadow gathering on the street, grit
		// darkest where it lands, torn streaks round it; no rim, no glow
		vec2 q = lp.xz * 2.0;
		float r = length(q);
		float rad = size.x * 0.5;
		vec2 m = q * rad;
		float ang = atan(q.y, q.x);
		float n = fbm(m * 1.4);
		float edge = 0.62 + 0.2 * fbm(vec2(ang * 1.6, seed)) + 0.18 * (n - 0.5) + 0.25 * t;
		float body = 1.0 - smoothstep(edge - 0.35, edge, r);
		float streak = n2(vec2(ang * 7.0, seed * 3.0)) * n2(vec2(ang * 13.0, seed));
		streak = smoothstep(0.35, 0.8, streak) * smoothstep(0.25, 0.6, r) * (1.0 - smoothstep(0.7, 1.0, r));
		float grit = smoothstep(0.55, 0.9, n2(m * 9.0)) * (1.0 - smoothstep(0.2, 0.9, r));
		soot = (body * (0.45 + 0.4 * n) + streak * 0.35 + grit * 0.25) * smoothstep(0.0, 0.6, t) * 0.85;
	} else {
		float x = lp.x * size.x; // metres across
		float v = lp.z + 0.5; // 0 at the boss .. 1 at the lane's end
		float y = v * size.y;
		float halfw = size.x * 0.5;
		float front = min(t / 0.6, 1.0);
		float heat = smoothstep(0.55, 1.0, t);
		float n = fbm(vec2(x * 1.3, y * 0.4));
		float ax = abs(x) + (n - 0.5) * halfw * 0.45;
		float body = 1.0 - smoothstep(halfw * 0.5, halfw * 0.92, ax);
		float along = 1.0 - smoothstep(front - 0.02, front + 0.005, v + (n - 0.5) * 0.04);
		float sc = body * along;
		vec2 lm = vec2(x, y);
		vec2 cw = vec2(x * 1.6, y * 0.8) + (vec2(fbm(lm * 1.5), fbm(lm * 1.5 + 5.2)) - 0.5) * 0.7;
		float cr = crack(cell_edge(cw + seed), 0.009 + 0.014 * heat) * sc * 0.8;
		float seam = exp(-sq((x + (n - 0.5) * 0.35) / 0.035)) * sc;
		soot = sc * (0.5 + 0.35 * n);
		float dl = (v - front) * size.y;
		float lead = exp(-dl * dl / (0.22 * 0.22)) * (body + 0.3) * (1.0 - smoothstep(0.62, 0.75, t)) * (0.45 + 0.7 * n2(vec2(x * 2.5, TIME * 3.0)));
		float sd = abs(x) - halfw * 0.95;
		float side = exp(-sd * sd / (0.05 * 0.05)) * mix(0.3, 1.0, along) * smoothstep(0.0, 0.1, t) * (0.55 + 0.45 * n) * (1.0 - smoothstep(0.97, 1.0, v));
		glow = cr * (0.12 + 0.75 * heat) + seam * (0.2 + 0.7 * heat) + lead * 1.1 + side * (0.6 + 0.4 * heat);
		white = lead * 0.3 + seam * heat * 0.3;
		glow += sc * smoothstep(0.9, 1.0, t) * 0.08 * n;
	}
	vec3 col = mix(hot.rgb, vec3(1.0, 0.85, 0.6), clamp(white, 0.0, 1.0)) * glow;
	SOOT_OR_GLOW
}
"""
static var _ground_shaders: Array[Shader] = []
static var _tele_dust_mat: StandardMaterial3D
static var _tele_ember_mat: StandardMaterial3D
static var _tele_dust_mesh: QuadMesh
static var _tele_ember_mesh: QuadMesh
static var _tele_dust_ramp: Gradient
static var _tele_ember_ramp: Gradient
static var _vk: GDScript # vfx_kit.gd, loaded at run time (it preloads this script)
static var _aura_shader: Shader
static var _aura_mats := {}
static var _sphere: SphereMesh
static var _disc: CylinderMesh
static var _ring: TorusMesh
static var _box: BoxMesh
static var _flat_mats := {}
## Floor decals made by circle_telegraph / line_telegraph (the smoke test checks that common enemies
## make none: they telegraph with the body instead, see enemy.gd _tell()).
static var decals := 0
static var _glint_mat: StandardMaterial3D
static var _glint_mesh: QuadMesh
static var _blood_mat: StandardMaterial3D
static var _blood_mesh: QuadMesh


static func aura_mat(c: Color, strength := 1.0) -> ShaderMaterial:
	var key := "%s_%.2f" % [c.to_html(), strength]
	if _aura_mats.has(key):
		return _aura_mats[key]
	if _aura_shader == null:
		_aura_shader = Shader.new()
		_aura_shader.code = AURA_SHADER
	var m := ShaderMaterial.new()
	m.shader = _aura_shader
	m.set_shader_parameter("color", c)
	m.set_shader_parameter("strength", strength)
	_aura_mats[key] = m
	return m


## A fresnel shell around a body: `height` metres tall, `width` across.
static func aura(parent: Node3D, c: Color, width: float, height: float, strength := 1.0) -> MeshInstance3D:
	if _sphere == null:
		_sphere = SphereMesh.new()
		_sphere.radius = 0.5
		_sphere.height = 1.0
		_sphere.radial_segments = 16
		_sphere.rings = 8
	var mi := MeshInstance3D.new()
	mi.mesh = _sphere
	mi.material_override = aura_mat(c, strength)
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.scale = Vector3(width, height, width)
	mi.position.y = height * 0.5
	parent.add_child(mi)
	return mi


## Unshaded additive colour (shared per colour).
static func flat(c: Color) -> StandardMaterial3D:
	var key := c.to_html()
	if _flat_mats.has(key):
		return _flat_mats[key]
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	m.no_depth_test = false
	m.albedo_color = c
	_flat_mats[key] = m
	return m


static func disc_mesh() -> CylinderMesh:
	if _disc == null:
		_disc = CylinderMesh.new()
		_disc.top_radius = 1.0
		_disc.bottom_radius = 1.0
		_disc.height = 0.02
		_disc.radial_segments = 32
		_disc.rings = 1
	return _disc


static func ring_mesh() -> TorusMesh:
	if _ring == null:
		_ring = TorusMesh.new()
		_ring.inner_radius = 0.92
		_ring.outer_radius = 1.0
		_ring.rings = 40
		_ring.ring_segments = 4
	return _ring


static func box_mesh() -> BoxMesh:
	if _box == null:
		_box = BoxMesh.new()
		_box.size = Vector3.ONE
	return _box


static func _mi(parent: Node, mesh: Mesh, mat: Material) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(mi)
	return mi


## A ground circle telegraph: outline + a fill that grows over `seconds`. Frees itself after.
## TERRAIN HOOK: ground height (map/terrain.gd; 0 on the city plates).
static func _gy(p: Vector3) -> float:
	return preload("res://scripts/map/terrain.gd").height_at(p.x, p.z)


## The telegraph's fire colour: the attack's colour toned toward embers (crimson, orange and gold
## stay apart, nothing neon). The colour-blind palettes are used as they are.
static func _ember_tone(c: Color) -> Color:
	var t := tell_color(c)
	if t != c:
		return t # a colour-blind palette: keep its hue
	return Color(1.0, 0.36, 0.08).lerp(c, 0.35)


static func _ground_mats(c: Color, mode: int, size: Vector2) -> Array:
	if _ground_shaders.is_empty():
		for blend in ["blend_mix", "blend_add"]:
			var sh := Shader.new()
			var body := "ALBEDO = vec3(0.022, 0.014, 0.011); ALPHA = clamp(soot, 0.0, 0.9);" if blend == "blend_mix" else "ALBEDO = min(col, vec3(1.6)); ALPHA = 1.0;"
			sh.code = GROUND_SHADER.replace("BLEND", blend).replace("SOOT_OR_GLOW", body)
			_ground_shaders.append(sh)
	var out := []
	var sd := randf() * 50.0
	for i in 2:
		var m := ShaderMaterial.new()
		m.shader = _ground_shaders[i]
		m.render_priority = i # the embers over the soot
		m.set_shader_parameter("hot", c)
		m.set_shader_parameter("mode", mode)
		m.set_shader_parameter("size", size)
		m.set_shader_parameter("seed", sd)
		m.set_shader_parameter("progress", 0.0)
		out.append(m)
	return out


static func _ground_quad(root: Node3D, mats: Array) -> Array:
	var q := _ground_plane()
	var out := []
	for m in mats:
		var mi := MeshInstance3D.new()
		mi.mesh = q
		mi.material_override = m
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		root.add_child(mi)
		out.append(mi)
	return out


static var _plane: PlaneMesh
static func _ground_plane() -> PlaneMesh:
	if _plane == null:
		_plane = PlaneMesh.new()
		_plane.size = Vector2.ONE
	return _plane


## The dust and embers a telegraph lifts off the floor: two small CPU emitters (shared meshes,
## materials and ramps), started part-way through the wind-up and denser toward the hit.
static func _tele_emitters(root: Node3D, c: Color, ring: float, box: Vector3, count: int) -> Array:
	if _tele_dust_mat == null:
		_tele_dust_mat = StandardMaterial3D.new()
		_tele_dust_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		_tele_dust_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		_tele_dust_mat.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
		_tele_dust_mat.vertex_color_use_as_albedo = true
		_tele_dust_mat.albedo_texture = _drop_texture()
		_tele_ember_mat = _tele_dust_mat.duplicate() as StandardMaterial3D
		_tele_ember_mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
		_tele_dust_mesh = QuadMesh.new()
		_tele_dust_mesh.size = Vector2(0.3, 0.3)
		_tele_dust_mesh.material = _tele_dust_mat
		_tele_ember_mesh = QuadMesh.new()
		_tele_ember_mesh.size = Vector2(0.06, 0.06)
		_tele_ember_mesh.material = _tele_ember_mat
		_tele_dust_ramp = Gradient.new()
		_tele_dust_ramp.set_color(0, Color(0.3, 0.27, 0.25, 0.0))
		_tele_dust_ramp.add_point(0.25, Color(0.3, 0.27, 0.25, 0.28))
		_tele_dust_ramp.set_color(2, Color(0.25, 0.23, 0.22, 0.0))
		_tele_ember_ramp = Gradient.new()
		_tele_ember_ramp.set_color(0, Color(1.0, 0.9, 0.7, 1.0))
		_tele_ember_ramp.add_point(0.4, Color(1, 1, 1, 0.9))
		_tele_ember_ramp.set_color(2, Color(0.5, 0.1, 0.05, 0.0))
	var out := []
	for i in 2:
		var p := CPUParticles3D.new()
		var ember := i == 1
		p.mesh = _tele_ember_mesh if ember else _tele_dust_mesh
		p.amount = maxi(2, SettingsScript.vfx_count(count if ember else maxi(count / 2, 3)))
		p.lifetime = 0.8 if ember else 1.1
		p.local_coords = false
		p.emitting = false
		p.direction = Vector3.UP
		p.spread = 25.0 if ember else 40.0
		p.gravity = Vector3(0, 1.6, 0) if ember else Vector3(0, 0.25, 0)
		p.initial_velocity_min = 0.4 if ember else 0.2
		p.initial_velocity_max = 1.6 if ember else 0.6
		p.damping_min = 0.5
		p.damping_max = 1.5
		p.scale_amount_min = 0.6
		p.scale_amount_max = 1.4
		p.color_ramp = _tele_ember_ramp if ember else _tele_dust_ramp
		p.color = c if ember else Color.WHITE
		p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		if ring > 0.0:
			p.emission_shape = CPUParticles3D.EMISSION_SHAPE_RING
			p.emission_ring_axis = Vector3.UP
			p.emission_ring_radius = ring
			p.emission_ring_inner_radius = ring * 0.97
			p.emission_ring_height = 0.02
		else:
			p.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
			p.emission_box_extents = box
		root.add_child(p)
		out.append(p)
	return out


## A ground circle telegraph (bosses only; the body is the tell for common enemies): a dark stain
## spreading across the floor to the rim, cracking and heating up toward the hit, with dust and then
## embers lifting at its edge. The rim (where it is safe) is drawn from the first frames. Frees
## itself after `seconds`.
## The floor a telegraph lies on: on the world, the VFX kit's ray down (street plates, rooftops and
## interiors sit above the terrain), else the terrain height.
static func _floor_y(parent: Node, p: Vector3) -> float:
	var m = _main_of(parent)
	if m != null and _kit_script().kit(m) != null:
		return _kit_script()._ground(p)
	return _gy(p)


static func circle_telegraph(parent: Node, pos: Vector3, radius: float, seconds: float, c := Color(1.0, 0.1, 0.05)) -> Node3D:
	decals += 1
	var hc := _ember_tone(c)
	seconds = maxf(seconds, 0.05)
	var root := Node3D.new()
	root.name = "CircleTelegraph"
	parent.add_child(root)
	root.global_position = Vector3(pos.x, _floor_y(parent, pos) + 0.12, pos.z) # TERRAIN HOOK
	var mats := _ground_mats(hc, 0, Vector2(radius * 2.0, radius * 2.0))
	for mi in _ground_quad(root, mats):
		(mi as MeshInstance3D).scale = Vector3(radius * 2.0, 1.0, radius * 2.0)
		(mi as MeshInstance3D).position.y = 0.01 * (mi as MeshInstance3D).get_index()
	var em := _tele_emitters(root, hc, radius * 0.98, Vector3.ZERO, clampi(roundi(radius * 5.0), 10, 32))
	var tw := root.create_tween()
	tw.set_parallel(true)
	for m in mats:
		tw.tween_property(m, "shader_parameter/progress", 1.0, seconds)
	tw.tween_callback(func(): (em[0] as CPUParticles3D).emitting = true).set_delay(seconds * 0.3)
	tw.tween_callback(func(): (em[1] as CPUParticles3D).emitting = true).set_delay(seconds * 0.55)
	tw.chain().tween_callback(root.queue_free)
	return root


## A line telegraph from `from` along `dir` for `length` m, `width` wide: a scorched streak that burns
## out along the lane by 60% of `seconds` behind a white-hot leading edge throwing embers, then cracks
## and heats up until the hit. Frees itself after `seconds`.
static func line_telegraph(parent: Node, from: Vector3, dir: Vector3, length: float, width: float, seconds: float, c := Color(1.0, 0.1, 0.1)) -> Node3D:
	decals += 1
	var hc := _ember_tone(c)
	seconds = maxf(seconds, 0.05)
	var root := Node3D.new()
	root.name = "LineTelegraph"
	parent.add_child(root)
	root.global_position = Vector3(from.x, _floor_y(parent, from) + 0.12, from.z) # TERRAIN HOOK
	root.rotation.y = atan2(dir.x, dir.z)
	var mats := _ground_mats(hc, 1, Vector2(width, length))
	for mi in _ground_quad(root, mats):
		(mi as MeshInstance3D).scale = Vector3(width, 1.0, length)
		(mi as MeshInstance3D).position = Vector3(0, 0.01 * (mi as MeshInstance3D).get_index(), length * 0.5)
	# the leading edge's embers and dust ride along with it
	var em := _tele_emitters(root, hc, 0.0, Vector3(width * 0.4, 0.02, 0.15), clampi(roundi(width * 8.0), 10, 24))
	var tw := root.create_tween()
	tw.set_parallel(true)
	for m in mats:
		tw.tween_property(m, "shader_parameter/progress", 1.0, seconds)
	for p in em:
		(p as CPUParticles3D).emitting = true
		tw.tween_property(p, "position:z", length, seconds * 0.6)
	tw.chain().tween_callback(root.queue_free)
	return root


## vfx_kit.gd (loaded once at run time: it preloads this script).
static func _kit_script() -> GDScript:
	if _vk == null:
		_vk = load("res://scripts/vfx_kit.gd")
	return _vk


## The world (main.gd) a node belongs to, or null (a prewarm holder off the world).
static func _main_of(n: Node):
	while n != null:
		if "enemies_root" in n and "player" in n:
			return n
		n = n.get_parent()
	return null


## An explosion (vfx_kit.gd explosion): flash and light pop, a fireball rolling into smoke, embers,
## grit, a dust ring and a scorch that fades over several seconds. `kind`: "fire", "blood" or "dust".
static func explosion(parent: Node, pos: Vector3, radius: float, c := Color(1.0, 0.45, 0.12), kind := "fire", power := 1.0) -> void:
	var m = _main_of(parent)
	if m == null:
		return
	_kit_script().explosion(m, pos, radius, c, kind, power)


## A ground wave (a slam landing, a howl, a deployment slam): dust torn along the street with a faint
## warm ring at its front (vfx_kit.gd ground_wave). Off the world (a prewarm holder) it draws the
## old flat ring.
static func shockwave(parent: Node, pos: Vector3, radius: float, c := Color(1.0, 0.25, 0.1), seconds := 0.45) -> void:
	var mw = _main_of(parent)
	if mw != null:
		_kit_script().ground_wave(mw, pos, radius, c, seconds)
		return
	var root := Node3D.new()
	parent.add_child(root)
	root.global_position = Vector3(pos.x, _gy(pos) + 0.15, pos.z) # TERRAIN HOOK
	var r := _mi(root, ring_mesh(), flat(Color(c.r, c.g, c.b, 0.9)))
	r.scale = Vector3(0.3, 1.0, 0.3)
	var tw := root.create_tween()
	tw.tween_property(r, "scale", Vector3(radius, 3.0, radius), seconds).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_QUAD)
	tw.parallel().tween_property(root, "position:y", 0.4, seconds)
	tw.tween_callback(root.queue_free)


## A burst of glowing blood droplets / mist (blink, death, deploy dust).
static func puff(parent: Node, pos: Vector3, c := Color(0.8, 0.02, 0.05), count := 10, size := 0.18, spread := 2.5) -> void:
	var mw = _main_of(parent)
	if mw != null: # dust / blood mist / ash from the kit's pooled emitters (alpha, not glowing beads)
		_kit_script().dust(mw, pos, c, size, spread)
		return
	count = SettingsScript.vfx_count(count) # SETTINGS HOOK: effects amount
	var root := Node3D.new()
	parent.add_child(root)
	root.global_position = pos
	var m := flat(Color(c.r, c.g, c.b, 0.8))
	var tw := root.create_tween().set_parallel(true)
	for i in count:
		var s := _mi(root, U.sphere(size), m)
		var a := TAU * i / float(count) + randf() * 0.5
		var to := Vector3(cos(a) * spread, randf_range(0.2, 1.8), sin(a) * spread) * randf_range(0.5, 1.0)
		tw.tween_property(s, "position", to, 0.5).set_ease(Tween.EASE_OUT)
		tw.tween_property(s, "scale", Vector3.ZERO, 0.6)
	tw.chain().tween_callback(root.queue_free)


# ---------------------------------------------------------------- body-language tells and impacts
## A soft, dark ground cue (a shadow, not a raid marker): only the big area attacks use it (the
## wolf's pounce landing, a boss slam). A ragged, scuffed shadow gathering on the street where it
## lands (GROUND_SHADER mode 2, the soot pass only): no disc, no rim. `rim` is kept for callers.
static func soft_ground_cue(parent: Node, pos: Vector3, radius: float, seconds: float, rim := Color(0.55, 0.06, 0.04)) -> Node3D:
	var root := Node3D.new()
	root.name = "GroundCue"
	parent.add_child(root)
	root.global_position = Vector3(pos.x, _floor_y(parent, pos) + 0.1, pos.z) # TERRAIN HOOK
	var mats := _ground_mats(rim, 2, Vector2(radius * 2.0, radius * 2.0))
	var m: ShaderMaterial = mats[0] # the soot pass: a shadow does not glow
	var mi := MeshInstance3D.new()
	mi.mesh = _ground_plane()
	mi.material_override = m
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.scale = Vector3(radius * 2.0, 1.0, radius * 2.0)
	root.add_child(mi)
	var tw := root.create_tween()
	tw.tween_property(m, "shader_parameter/progress", 1.0, maxf(seconds, 0.05)).set_ease(Tween.EASE_IN)
	tw.tween_callback(root.queue_free)
	return root


# ---------------------------------------------------------------- accessibility hooks
## An optional setting from scripts/settings.gd (static vars), or `def` while that setting doesn't
## exist yet. Combat reads these (the Performance agent's settings page adds them):
##   reduce_shake (bool) / camera_shake (0..1)   scale on camera shake
##   reduce_flashing (bool)                       softer hit rim, smaller glints
##   colorblind (int: 0 off, 1 deuteranopia/protanopia, 2 tritanopia)   tell colours
##   toggle_sprint (bool)                         tap sprint to toggle instead of holding it
static func opt(key: String, def):
	var sc = load("res://scripts/settings.gd")
	if sc == null:
		return def
	var v = sc.get(key)
	return def if v == null else v


## The shake multiplier the settings ask for.
static func shake_scale() -> float:
	if bool(opt("reduce_motion", false)):
		return 0.0 # settings.gd Accessibility: reduced motion
	return clampf(float(opt("camera_shake", 1.0)), 0.0, 1.0) * (0.3 if bool(opt("reduce_shake", false)) else 1.0)


## A tell's colour under the colour-blind setting: reds and oranges move to hues that stay apart
## from the night palette (1: red-green blindness -> blue/white; 2: blue-yellow -> magenta/white).
static func tell_color(c: Color) -> Color:
	match int(opt("colorblind", 0)): # settings.gd: 1 deuteranopia, 2 protanopia, 3 tritanopia
		1, 2:
			return Color(0.35, 0.65, 1.0).lerp(Color.WHITE, clampf(c.g, 0.0, 1.0) * 0.5)
		3:
			return Color(1.0, 0.3, 0.75).lerp(Color.WHITE, clampf(c.g, 0.0, 1.0) * 0.5)
	return c


## A brief star glint (an eye or a blade catching the light): an additive billboard that pops up
## and fades out over `seconds`, parented to `parent` (a bone attachment, so it follows the head).
## Pooled (GLINT_POOL quads, reused oldest-first): no allocation per tell.
const GLINT_POOL := 8
static var _glints: Array[MeshInstance3D] = []
static var _glint_next := 0


static func glint(parent: Node3D, local_pos: Vector3, c := Color(1.0, 0.25, 0.15), size := 0.22, seconds := 0.22) -> MeshInstance3D:
	if parent == null or not parent.is_inside_tree():
		return null
	if _glint_mesh == null:
		_glint_mesh = QuadMesh.new()
		_glint_mesh.size = Vector2.ONE
		_glint_mat = StandardMaterial3D.new()
		_glint_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		_glint_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		_glint_mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
		_glint_mat.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
		_glint_mat.no_depth_test = true
		_glint_mat.albedo_texture = _star_texture()
		_glint_mat.render_priority = 3
	var mi: MeshInstance3D = null
	if _glints.size() < GLINT_POOL:
		mi = MeshInstance3D.new()
		mi.mesh = _glint_mesh
		mi.material_override = _glint_mat.duplicate()
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_glints.append(mi)
	else:
		for i in GLINT_POOL: # the next live one (a freed parent takes its glint with it)
			var k := (_glint_next + i) % GLINT_POOL
			if not is_instance_valid(_glints[k]):
				_glints[k] = MeshInstance3D.new()
				_glints[k].mesh = _glint_mesh
				_glints[k].material_override = _glint_mat.duplicate()
				_glints[k].cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			mi = _glints[k]
			_glint_next = (k + 1) % GLINT_POOL
			break
	if mi.has_meta("tw"):
		var old = mi.get_meta("tw")
		if old is Tween and (old as Tween).is_valid():
			(old as Tween).kill()
	if mi.get_parent() != parent:
		if mi.get_parent() != null:
			mi.get_parent().remove_child(mi)
		parent.add_child(mi)
	var m := mi.material_override as StandardMaterial3D
	c = tell_color(c)
	if bool(opt("reduce_flashing", false)):
		size *= 0.6
	m.albedo_color = Color(c.r, c.g, c.b, 1.0)
	mi.visible = true
	mi.position = local_pos
	# undo the parent's scale (a 1.35x boss, a centimetre skeleton) so the glint keeps its size
	var gs := parent.global_transform.basis.get_scale()
	var inv := 1.0 / maxf(gs.x, 0.001)
	mi.scale = Vector3.ONE * size * 0.2 * inv
	mi.rotation = Vector3(0, 0, randf() * 0.6)
	var tw := mi.create_tween()
	mi.set_meta("tw", tw)
	tw.tween_property(mi, "scale", Vector3.ONE * size * inv, seconds * 0.3).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_BACK)
	tw.parallel().tween_property(mi, "rotation:z", mi.rotation.z + 0.5, seconds)
	tw.tween_property(m, "albedo_color:a", 0.0, seconds * 0.7)
	tw.tween_callback(mi.hide)
	return mi


static func _star_texture() -> ImageTexture:
	var n := 64
	var img := Image.create(n, n, false, Image.FORMAT_RGBA8)
	for y in n:
		for x in n:
			var u := (x + 0.5) / n * 2.0 - 1.0
			var v := (y + 0.5) / n * 2.0 - 1.0
			var r := sqrt(u * u + v * v)
			var core := exp(-r * r * 40.0)
			var rays := exp(-absf(u) * 26.0) * maxf(1.0 - absf(v), 0.0) + exp(-absf(v) * 26.0) * maxf(1.0 - absf(u), 0.0)
			var halo := exp(-r * r * 6.0) * 0.25
			var a := clampf(core + rays * 0.8 + halo, 0.0, 1.0)
			img.set_pixel(x, y, Color(1.0, 1.0, 1.0, a))
	return ImageTexture.create_from_image(img)


## A short, directional spurt of dark blood at a blade contact: droplets thrown along `dir` (and up),
## falling under gravity, shrinking out. CPU particles (web-safe), one shot, from a pool of
## BLOOD_POOL emitters reused oldest-first (no node, curve or gradient allocated per hit).
## `amount` scales the burst: 12 is a light cut, 18+ a heavy one (it picks the emitter size).
const BLOOD_POOL := 6
static var _sprays: Array[CPUParticles3D] = []
static var _spray_next := 0
static var _blood_curve: Curve
static var _blood_ramp: Gradient
static var sprays := 0 # bursts fired (smoke test)


static func blood_spray(parent: Node, pos: Vector3, dir: Vector3, amount := 12, force := 1.0) -> void:
	if parent == null or not parent.is_inside_tree():
		return
	if _blood_mesh == null:
		_blood_mesh = QuadMesh.new()
		_blood_mesh.size = Vector2(0.07, 0.07)
		_blood_mat = StandardMaterial3D.new()
		_blood_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		_blood_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		_blood_mat.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
		_blood_mat.vertex_color_use_as_albedo = true
		_blood_mat.albedo_texture = _drop_texture()
		_blood_mesh.material = _blood_mat
		_blood_curve = Curve.new()
		_blood_curve.add_point(Vector2(0.0, 1.0))
		_blood_curve.add_point(Vector2(1.0, 0.2))
		_blood_ramp = Gradient.new()
		_blood_ramp.set_color(0, Color(0.55, 0.0, 0.02, 1.0))
		_blood_ramp.set_color(1, Color(0.22, 0.0, 0.01, 0.0))
	var p: CPUParticles3D = null
	for i in _sprays.size(): # drop emitters whose parent left the tree (a new Hunt, a district swap)
		if not is_instance_valid(_sprays[i]) or not _sprays[i].is_inside_tree():
			if is_instance_valid(_sprays[i]):
				_sprays[i].queue_free()
			_sprays.remove_at(i)
			_spray_next = 0
			break
	if _sprays.size() < BLOOD_POOL:
		p = CPUParticles3D.new()
		p.mesh = _blood_mesh
		p.amount = preload("res://scripts/mobile_mode.gd").blood_drops(18) # MOBILE MODE
		p.one_shot = true
		p.explosiveness = 0.92
		p.lifetime = 0.55
		p.local_coords = false
		p.spread = 24.0
		p.gravity = Vector3(0, -14.0, 0)
		p.damping_min = 1.0
		p.damping_max = 3.0
		p.scale_amount_min = 0.6
		p.scale_amount_max = 1.6
		p.scale_amount_curve = _blood_curve
		p.color_ramp = _blood_ramp
		p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		p.emitting = false
		parent.add_child(p)
		_sprays.append(p)
	else:
		p = _sprays[_spray_next % _sprays.size()]
		_spray_next = (_spray_next + 1) % _sprays.size()
	sprays += 1
	var d := Vector3(dir.x, 0.0, dir.z)
	d = d.normalized() if d.length() > 0.01 else Vector3.FORWARD
	p.direction = (d + Vector3.UP * 0.55).normalized()
	p.initial_velocity_min = 3.0 * force
	p.initial_velocity_max = 6.5 * force
	# a light cut throws fewer, smaller drops; the emitter keeps its size (no reallocation)
	var k := clampf(float(amount) / 18.0, 0.4, 1.0)
	p.scale_amount_min = 0.6 * k
	p.scale_amount_max = 1.6 * k
	p.global_position = pos
	p.restart()
	p.emitting = true


static func _drop_texture() -> ImageTexture:
	var n := 16
	var img := Image.create(n, n, false, Image.FORMAT_RGBA8)
	for y in n:
		for x in n:
			var u := (x + 0.5) / n * 2.0 - 1.0
			var v := (y + 0.5) / n * 2.0 - 1.0
			var a := clampf(1.0 - sqrt(u * u + v * v), 0.0, 1.0)
			img.set_pixel(x, y, Color(1, 1, 1, smoothstep(0.0, 0.5, a)))
	return ImageTexture.create_from_image(img)


## The wind-up curve every body tell shares (enemies and bosses): how far through the clip's
## wind-up (0 = `from`, 1 = the strike frame) the body is at fraction `k` of the wind-up time.
## Slow in: a quick rise into the cocked pose, a held, creeping anticipation, then the snap.
## `cock` is where the cocked pose sits on that 0..1 span (just before the strike).
static func tell_curve(k: float, cock := 0.75) -> float:
	k = clampf(k, 0.0, 1.0)
	if k < 0.42:
		var a := k / 0.42
		return cock * 0.9 * (1.0 - (1.0 - a) * (1.0 - a)) # ease out into the pose
	if k < 0.8:
		return cock * (0.9 + 0.1 * (k - 0.42) / 0.38) # held: a creeping coil
	var b := (k - 0.8) / 0.2
	return cock + (1.0 - cock) * b * b # the snap, accelerating into the strike
