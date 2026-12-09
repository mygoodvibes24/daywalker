extends Node3D
## Shared kit for the spaces under the Velvet Mile (map/vesper_subway.gd, map/velvet_club.gd):
##
##   - geometry: Geo batches with a baked vertex "lightmap" (light pools from `bake`, COLOR drives
##     the albedo), merged per material and per band (one MeshInstance each), UVs projected in metres
##   - materials: library textures (game/assets/textures/library), small procedural textures, glows
##   - colliders: boxes and stair ramps on one StaticBody (layer 1), camera-only blockers (layer 512)
##   - the ground: the terrain's collision is hollowed under the space (its HeightMapShape3D data
##     only) and flat slabs put the street back at y = 0 over it, except at the stair openings
##   - inside: once Sol is down (below ENTER_Y in `zone`), the city, the sky, the sun and the rain are
##     switched off and the camera gets the space's own Environment and a tighter arm; terrain.gd's
##     height_at() answers with the space's floor (loot, motes, telegraphs, the kill plane)
##   - enemies: placed members ({kind, elite, pos, yaw}) that stand idle (speed parked at 0) until
##     Sol comes close or hits one; sheltered from the sun; recalled when Sol leaves
##   - caches: coffins / crates with an [E] prompt (through the Hunt's interaction, or our own in
##     free roam), paid out like the street caches
##   - the Hunt: one POI (map/velvet_under_poi.gd) registered before the micro-POIs are placed

const Terrain = preload("res://scripts/map/terrain.gd")
const EnemyScript = preload("res://scripts/enemy.gd")
const Elite = preload("res://scripts/hunt/elite.gd")
const ItemDB = preload("res://scripts/items/item_db.gd")
const U = preload("res://scripts/util.gd")
const PoiScript = preload("res://scripts/map/velvet_under_poi.gd")
const LightBudget = preload("res://scripts/map/light_budget.gd") # PERF (lag round)
const CAM_LAYER := 512
const ENTER_Y := -1.6 # Sol's feet below this (inside the zone): the street switches off
const EXIT_Y := -1.2

var main
var key := "under"
var zone := Rect2() # XZ footprint of the whole space (also the hollow)
var cam_arm := 3.2 # the follow camera's arm while down here (the street's is 4.8)
var root_near: Node3D # what shows from the street near the entrance (the stair and what's seen down it)
var root_deep: Node3D # everything else
var env: Environment
var inside := false
var lights: Array = [] # [OmniLight3D or SpotLight3D, base energy, kind]
var bake: Array = [] # [pos, Color (rgb * strength), radius]
var ambient := Color(0.2, 0.2, 0.22)
var geo := {} # "mat|band" -> Geo
var mats := {}
var body: StaticBody3D
var cam_body: StaticBody3D
var budget_tris := 0
var budget_meshes := 0
var members: Array = [] # [{spec, e, speed}]
var roused := false
var caches: Array = [] # [{node, lid, pos, opened, coffin}]
var poi: Node3D
var cleared := false
var _hidden := {}
var _arm_saved := -1.0
var _t := 0.0
var _prompt := ""
var rng := RandomNumberGenerator.new()
static var _lib_cache := {}


# ================================================================ geometry
class Geo:
	var v := PackedVector3Array()
	var n := PackedVector3Array()
	var t := PackedVector2Array()
	var c := PackedColorArray()
	var i := PackedInt32Array()
	var kit
	var lit_on := true
	var tile := 1.0 # metres per texture repeat (UVs are world metres / tile)

	func _init(k, l: bool) -> void:
		kit = k
		lit_on = l

	func _uv(p: Vector3, nrm: Vector3) -> Vector2:
		var a := nrm.abs()
		if a.y >= a.x and a.y >= a.z:
			return Vector2(p.x, p.z) / tile
		if a.x >= a.z:
			return Vector2(p.z * signf(nrm.x), -p.y) / tile
		return Vector2(-p.x * signf(nrm.z), -p.y) / tile

	func vert(p: Vector3, nrm: Vector3, tint: Color, uvo := Vector2.INF) -> int:
		v.append(p)
		n.append(nrm)
		c.append(kit.lit(p, nrm, tint) if lit_on else tint)
		t.append(_uv(p, nrm) if uvo == Vector2.INF else uvo)
		return v.size() - 1

	func tri_i(a: int, b: int, d: int, nrm: Vector3) -> void:
		if (v[b] - v[a]).cross(v[d] - v[a]).dot(nrm) > 0.0:
			i.append(a); i.append(d); i.append(b)
		else:
			i.append(a); i.append(b); i.append(d)

	## a bottom-left, b top-left, d top-right, e bottom-right (seen from the front); subdivided in
	## cells of about `cell` metres so the baked light has vertices to land on.
	func quad(a: Vector3, b: Vector3, d: Vector3, e: Vector3, nrm: Vector3, tint := Color.WHITE, cell := 1.5, uv0 := Vector2.INF, uv1 := Vector2.INF) -> void:
		var nu := clampi(int(ceil(a.distance_to(e) / cell)), 1, 24) if lit_on and cell > 0.0 else 1
		var nv := clampi(int(ceil(a.distance_to(b) / cell)), 1, 24) if lit_on and cell > 0.0 else 1
		var base := v.size()
		for iv in nv + 1:
			for iu in nu + 1:
				var fu := float(iu) / nu
				var fv := float(iv) / nv
				var p := (a.lerp(e, fu)).lerp(b.lerp(d, fu), fv)
				var uvo := Vector2.INF
				if uv0 != Vector2.INF:
					uvo = Vector2(lerpf(uv0.x, uv1.x, fu), lerpf(uv1.y, uv0.y, fv))
				vert(p, nrm, tint, uvo)
		for iv in nv:
			for iu in nu:
				var k0 := base + iv * (nu + 1) + iu
				tri_i(k0, k0 + nu + 1, k0 + nu + 2, nrm)
				tri_i(k0, k0 + nu + 2, k0 + 1, nrm)

	## skip: 1 +x, 2 -x, 4 +y, 8 -y, 16 +z, 32 -z
	func box(ctr: Vector3, s: Vector3, tint := Color.WHITE, skip := 8, cell := 1.5, basis := Basis.IDENTITY) -> void:
		var h := s * 0.5
		var bx := basis.x
		var by := basis.y
		var bz := basis.z
		var faces := [
			[bx, by, bz, 1], [-bx, by, -bz, 2], [by, -bz, bx, 4], [-by, bz, bx, 8], [bz, by, -bx, 16], [-bz, by, bx, 32]]
		var ext := {bx: h.x, by: h.y, bz: h.z}
		for f in faces:
			if skip & int(f[3]):
				continue
			var nn: Vector3 = f[0]
			var up: Vector3 = f[1]
			var rt: Vector3 = f[2]
			var dn := _ext(nn, basis, h)
			var du := _ext(up, basis, h)
			var dr := _ext(rt, basis, h)
			var o: Vector3 = ctr + nn * dn
			quad(o - rt * dr - up * du, o - rt * dr + up * du, o + rt * dr + up * du, o + rt * dr - up * du, nn, tint, cell)

	func _ext(d: Vector3, basis: Basis, h: Vector3) -> float:
		return absf(d.dot(basis.x)) * h.x + absf(d.dot(basis.y)) * h.y + absf(d.dot(basis.z)) * h.z

	## A square beam from p0 to p1 (w across, h up).
	func beam(p0: Vector3, p1: Vector3, w: float, hh: float, tint := Color.WHITE, up := Vector3.UP) -> void:
		var dir := p1 - p0
		var L := dir.length()
		if L < 0.001:
			return
		var z := dir / L
		var x := up.cross(z)
		if x.length() < 0.01:
			x = Vector3.RIGHT.cross(z)
		x = x.normalized()
		var y := z.cross(x).normalized()
		box((p0 + p1) * 0.5, Vector3(w, hh, L), tint, 0, 2.0, Basis(x, y, z))

	## An upright cylinder / cone (no caps unless asked).
	func cyl(base: Vector3, r0: float, r1: float, h: float, sides := 8, tint := Color.WHITE, caps := false) -> void:
		for s in sides:
			var a0 := TAU * s / sides
			var a1 := TAU * (s + 1) / sides
			var d0 := Vector3(cos(a0), 0, sin(a0))
			var d1 := Vector3(cos(a1), 0, sin(a1))
			var nn := ((d0 + d1) * 0.5).normalized()
			var k0 := vert(base + d0 * r0, d0, tint)
			var k1 := vert(base + d0 * r1 + Vector3(0, h, 0), d0, tint)
			var k2 := vert(base + d1 * r1 + Vector3(0, h, 0), d1, tint)
			var k3 := vert(base + d1 * r0, d1, tint)
			tri_i(k0, k1, k2, nn)
			tri_i(k0, k2, k3, nn)
			if caps:
				var top := base + Vector3(0, h, 0)
				var kc := vert(top, Vector3.UP, tint)
				var ka := vert(top + d0 * r1, Vector3.UP, tint)
				var kb := vert(top + d1 * r1, Vector3.UP, tint)
				tri_i(kc, ka, kb, Vector3.UP)

	func sphere(ctr: Vector3, r: float, rings := 4, sides := 8, tint := Color.WHITE) -> void:
		for ri in rings:
			var b0 := PI * ri / rings - PI * 0.5
			var b1 := PI * (ri + 1) / rings - PI * 0.5
			for s in sides:
				var a0 := TAU * s / sides
				var a1 := TAU * (s + 1) / sides
				var p00 := Vector3(cos(a0) * cos(b0), sin(b0), sin(a0) * cos(b0))
				var p01 := Vector3(cos(a0) * cos(b1), sin(b1), sin(a0) * cos(b1))
				var p11 := Vector3(cos(a1) * cos(b1), sin(b1), sin(a1) * cos(b1))
				var p10 := Vector3(cos(a1) * cos(b0), sin(b0), sin(a1) * cos(b0))
				var k0 := vert(ctr + p00 * r, p00, tint)
				var k1 := vert(ctr + p01 * r, p01, tint)
				var k2 := vert(ctr + p11 * r, p11, tint)
				var k3 := vert(ctr + p10 * r, p10, tint)
				tri_i(k0, k1, k2, (p00 + p11).normalized())
				tri_i(k0, k2, k3, (p00 + p11).normalized())

	func mesh(mat: Material) -> ArrayMesh:
		var a := []
		a.resize(Mesh.ARRAY_MAX)
		a[Mesh.ARRAY_VERTEX] = v
		a[Mesh.ARRAY_NORMAL] = n
		a[Mesh.ARRAY_TEX_UV] = t
		a[Mesh.ARRAY_COLOR] = c
		a[Mesh.ARRAY_INDEX] = i
		var m := ArrayMesh.new()
		m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, a)
		m.surface_set_material(0, mat)
		return m


## The baked light at a vertex: ambient plus every pool in reach (soft wrap on the normal).
func lit(p: Vector3, nrm: Vector3, tint: Color) -> Color:
	var acc := ambient
	for b in bake:
		var d: Vector3 = b[0] - p
		var dist := d.length()
		var r: float = b[2]
		if dist >= r:
			continue
		var f := 1.0 - dist / r
		var wrap := 0.45 + 0.55 * maxf(nrm.dot(d / maxf(dist, 0.001)), 0.0)
		acc += (b[1] as Color) * (f * f * wrap)
	return Color(minf(tint.r * acc.r, 1.0), minf(tint.g * acc.g, 1.0), minf(tint.b * acc.b, 1.0), tint.a)


## The batch for a material in a band ("near": shows from the street near the entrance; "deep").
func G(mat: String, band := "deep") -> Geo:
	var k := mat + "|" + band
	if not geo.has(k):
		var m: Material = mats[mat]
		var g := Geo.new(self, not (m is StandardMaterial3D and (m as StandardMaterial3D).shading_mode == BaseMaterial3D.SHADING_MODE_UNSHADED) and not m.has_meta("unlit"))
		g.tile = float(m.get_meta("tile", 1.0))
		geo[k] = g
	return geo[k]


func flush_geo() -> void:
	for k in geo:
		var g: Geo = geo[k]
		if g.i.is_empty():
			continue
		var parts: PackedStringArray = (k as String).split("|")
		var mi := MeshInstance3D.new()
		mi.name = "%s_%s" % [parts[1], parts[0]]
		mi.mesh = g.mesh(mats[parts[0]])
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		(root_near if parts[1] == "near" else root_deep).add_child(mi)
		budget_tris += g.i.size() / 3
		budget_meshes += 1
	geo.clear()


# ================================================================ materials
static func lib(name: String) -> Array:
	if _lib_cache.has(name):
		return _lib_cache[name]
	var out := []
	for k in ["albedo", "normal", "roughness"]:
		var p := "res://assets/textures/library/%s_%s.jpg" % [name, k]
		out.append(load(p) if ResourceLoader.exists(p) else null)
	_lib_cache[name] = out
	return out


## A lit surface: vertex colour (the baked light) times a library texture.
func surf(name: String, tex: String, tile: float, tint := Color.WHITE, rough := 0.8, metal := 0.0, normal_k := 0.8) -> Material:
	var t := lib(tex) if tex != "" else [null, null, null]
	if tint.a < 0.999:
		var m := StandardMaterial3D.new() # see-through (glass, puddles): plain, lit by the room
		m.vertex_color_use_as_albedo = true
		m.albedo_color = tint
		m.roughness = rough
		m.metallic = metal
		if t[0] != null:
			m.albedo_texture = t[0]
		m.set_meta("tile", tile)
		mats[name] = m
		return m
	return baked(name, t[0], t[1] if normal_k > 0.0 else null, tile, tint, rough, metal, normal_k)


## A lit surface on a procedural texture (standard: a plain StandardMaterial3D, e.g. for decals).
func surf_tex(name: String, tex: Texture2D, tile: float, tint := Color.WHITE, rough := 0.6, metal := 0.0, standard := false) -> Material:
	if not standard:
		return baked(name, tex, null, tile, tint, rough, metal, 0.0)
	var m := StandardMaterial3D.new()
	m.vertex_color_use_as_albedo = true
	m.albedo_color = tint
	m.albedo_texture = tex
	m.roughness = rough
	m.metallic = metal
	m.emission_enabled = true
	m.emission_texture = tex
	m.emission = Color(0.35, 0.35, 0.35)
	m.set_meta("tile", tile)
	mats[name] = m
	return m


## The baked-light surface: the vertex colour (the baked pools times the tint) lights the albedo as
## emission, so the room reads lit with only a handful of real lights; the real lights and the
## ambient add on a dimmer direct albedo (specular highlights on the wet floors and the tile).
const BAKE_SHADER := """
shader_type spatial;
uniform sampler2D albedo_tex : source_color, filter_linear_mipmap, repeat_enable;
uniform bool use_tex = false;
uniform sampler2D normal_tex : hint_normal, filter_linear_mipmap, repeat_enable;
uniform bool use_normal = false;
uniform float normal_k = 0.8;
uniform vec4 tint : source_color = vec4(1.0);
uniform float rough = 0.8;
uniform float metal = 0.0;
uniform float bake_k = 0.9;
uniform float direct_k = 0.45;
void fragment() {
	vec3 a = tint.rgb;
	if (use_tex) {
		a *= texture(albedo_tex, UV).rgb;
	}
	ALBEDO = a * direct_k;
	EMISSION = a * COLOR.rgb * bake_k;
	ROUGHNESS = rough;
	METALLIC = metal;
	if (use_normal) {
		NORMAL_MAP = texture(normal_tex, UV).rgb;
		NORMAL_MAP_DEPTH = normal_k;
	}
}
"""
static var _bake_shader: Shader


func baked(name: String, tex: Texture2D, ntex: Texture2D, tile: float, tint: Color, rough: float, metal: float, normal_k: float) -> ShaderMaterial:
	if _bake_shader == null:
		_bake_shader = Shader.new()
		_bake_shader.code = BAKE_SHADER
	var m := ShaderMaterial.new()
	m.shader = _bake_shader
	m.set_shader_parameter("tint", tint)
	m.set_shader_parameter("rough", rough)
	m.set_shader_parameter("metal", metal)
	if tex != null:
		m.set_shader_parameter("albedo_tex", tex)
		m.set_shader_parameter("use_tex", true)
	if ntex != null:
		m.set_shader_parameter("normal_tex", ntex)
		m.set_shader_parameter("use_normal", true)
		m.set_shader_parameter("normal_k", normal_k)
	m.set_meta("tile", tile)
	mats[name] = m
	return m


## A glow (unshaded emission): neon, tubes, bulbs, screens.
func glow(name: String, c: Color, energy := 3.0, tex: Texture2D = null) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.albedo_color = c * energy if tex == null else Color(energy, energy, energy)
	m.vertex_color_use_as_albedo = true
	if tex != null:
		m.albedo_texture = tex
	m.set_meta("tile", 1.0)
	mats[name] = m
	return m


## Soft additive light: beams, haze, halos (vertex alpha fades them).
func additive(name: String, c: Color, tex: Texture2D = null) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	m.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
	m.vertex_color_use_as_albedo = true
	m.albedo_color = c
	if tex != null:
		m.albedo_texture = tex
	m.set_meta("tile", 1.0)
	m.set_meta("unlit", true)
	mats[name] = m
	return m


## A soft round spot (white centre, transparent rim) for halos and haze.
static func soft_tex(size := 64, noise := false) -> ImageTexture:
	var img := Image.create(size, size, false, Image.FORMAT_RGBA8)
	var r := RandomNumberGenerator.new()
	r.seed = 77
	var nz := FastNoiseLite.new()
	nz.frequency = 0.06
	for y in size:
		for x in size:
			var d := Vector2(x - size * 0.5 + 0.5, y - size * 0.5 + 0.5).length() / (size * 0.5)
			var a := clampf(1.0 - d, 0.0, 1.0)
			a = a * a
			if noise:
				a *= 0.55 + 0.45 * (nz.get_noise_2d(x, y) * 0.5 + 0.5)
			img.set_pixel(x, y, Color(1, 1, 1, a))
	return ImageTexture.create_from_image(img)


# ================================================================ colliders
func col_box(ctr: Vector3, s: Vector3, basis := Basis.IDENTITY) -> void:
	if body == null:
		body = StaticBody3D.new()
		body.name = "Colliders"
		add_child(body)
	var cs := CollisionShape3D.new()
	var sh := BoxShape3D.new()
	sh.size = s
	cs.shape = sh
	cs.transform = Transform3D(basis, ctr)
	body.add_child(cs)


## A walkable ramp under a flight of steps: from the bottom edge's centre `a` (the floor at the
## foot) to the top edge's centre `b`, `w` wide, as a thin tilted slab whose top face is the slope.
func col_ramp(a: Vector3, b: Vector3, w: float) -> void:
	var d := b - a
	var z := d.normalized()
	var x := Vector3.UP.cross(z).normalized()
	var y := z.cross(x).normalized()
	var t := 0.3
	# runs on 0.3 m past the foot (under the floor there) and ends a hair above the landing at the
	# top (a lip of even 2 cm below it stops the walk up)
	col_box((a + b) * 0.5 - z * 0.15 - y * (t * 0.5) + Vector3(0, 0.03, 0), Vector3(w, t, d.length() + 0.3), Basis(x, y, z))


func cam_box(ctr: Vector3, s: Vector3) -> void:
	if cam_body == null:
		cam_body = StaticBody3D.new()
		cam_body.name = "CameraBlockers"
		cam_body.collision_layer = CAM_LAYER
		cam_body.collision_mask = 0
		add_child(cam_body)
	var cs := CollisionShape3D.new()
	var sh := BoxShape3D.new()
	sh.size = s
	cs.shape = sh
	cs.position = ctr
	cam_body.add_child(cs)


## Hollow the terrain's collision over `r` (its HeightMapShape3D samples inside drop to -14) and
## lay the street back over it (grown one terrain cell) as slabs, top at y = 0, except `holes`.
func hollow(r: Rect2, holes: Array) -> void:
	var tb: Node = main.city.find_child("Terrain", true, false) if main != null and main.city != null else null
	if tb != null:
		for cs in tb.get_children():
			if not cs is CollisionShape3D or not (cs as CollisionShape3D).shape is HeightMapShape3D:
				continue
			var shape := (cs as CollisionShape3D).shape as HeightMapShape3D
			var w := shape.map_width
			var data := shape.map_data
			var i0 := ceili((r.position.x - Terrain.ORIGIN) / Terrain.STEP)
			var i1 := floori((r.end.x - Terrain.ORIGIN) / Terrain.STEP)
			var j0 := ceili((r.position.y - Terrain.ORIGIN) / Terrain.STEP)
			var j1 := floori((r.end.y - Terrain.ORIGIN) / Terrain.STEP)
			for j in range(j0, j1 + 1):
				for i in range(i0, i1 + 1):
					data[j * w + i] = -14.0 / Terrain.STEP
			shape.map_data = data
	var CityScript = load("res://scripts/city.gd")
	for s in CityScript.rect_minus(r.grow(Terrain.STEP), holes):
		col_box(Vector3((s[0] + s[2]) * 0.5, -0.25, (s[1] + s[3]) * 0.5), Vector3(s[2] - s[0], 0.5, s[3] - s[1]))


# ================================================================ lights and the room's look
func add_light(parent: Node3D, pos: Vector3, c: Color, energy: float, rng_: float, kind := "steady") -> OmniLight3D:
	var l := OmniLight3D.new()
	l.position = pos
	l.light_color = c
	l.light_energy = energy
	l.omni_range = rng_
	l.omni_attenuation = 1.3
	l.shadow_enabled = false
	l.light_specular = 0.3
	parent.add_child(l)
	lights.append([l, energy, kind])
	return l


func make_env(fog_c: Color, fog_d: float, amb: Color, amb_e: float, exposure := 1.5) -> void:
	env = Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0, 0, 0)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = amb
	env.ambient_light_energy = amb_e
	env.reflected_light_source = Environment.REFLECTION_SOURCE_DISABLED
	env.tonemap_mode = Environment.TONE_MAPPER_ACES
	env.tonemap_white = 6.0
	env.tonemap_exposure = exposure
	env.glow_enabled = true
	env.glow_normalized = false
	env.glow_intensity = 0.9
	env.glow_strength = 1.0
	env.glow_bloom = 0.08
	env.glow_hdr_threshold = 0.85
	env.glow_blend_mode = Environment.GLOW_BLEND_MODE_SCREEN
	env.fog_enabled = true
	env.fog_light_color = fog_c
	env.fog_light_energy = 1.0
	env.fog_density = fog_d
	env.fog_sky_affect = 1.0
	env.adjustment_enabled = true
	env.adjustment_saturation = 0.95
	env.adjustment_contrast = 1.06
	set_meta("exposure", exposure)


# ================================================================ runtime
func _ready() -> void:
	name = key.capitalize().replace(" ", "")
	rng.seed = hash(key)
	root_near = Node3D.new()
	root_near.name = "Near"
	add_child(root_near)
	root_deep = Node3D.new()
	root_deep.name = "Deep"
	add_child(root_deep)
	build()
	flush_geo()
	root_deep.visible = false


## Subclasses build their rooms here.
func build() -> void:
	pass


## The walking floor at (x, z) (stairs included), for terrain.gd's height_at while Sol is down.
func floor_at(_x: float, _z: float) -> float:
	return 0.0


## Is this point down in the space? (for other systems and the tests)
func contains(p: Vector3) -> bool:
	return p.y < ENTER_Y + 0.6 and zone.has_point(Vector2(p.x, p.z))


## Is Sol near enough to the entrance that the stair and the first room should draw?
func near_entrance(_pp: Vector3) -> bool:
	return false


func _process(delta: float) -> void:
	_t += delta
	if main == null or main.player == null or not main.player.is_inside_tree():
		return
	var p = main.player
	var pp: Vector3 = p.global_position
	var in_zone := zone.has_point(Vector2(pp.x, pp.z))
	# the street switches off once Sol is down and the lens has followed him below the street
	var cy: float = p.camera.global_position.y if p.camera != null else pp.y
	var want := inside
	if not inside and in_zone and pp.y < ENTER_Y and cy < -0.4:
		want = true
	elif inside and (not in_zone or pp.y > EXIT_Y or cy > 0.05):
		want = false
	if want != inside:
		_set_inside(want)
	var near := inside or near_entrance(pp)
	root_near.visible = near
	root_deep.visible = inside or (in_zone and pp.y < 0.0)
	if in_zone and pp.y < -0.3:
		Terrain.unders[key] = [zone, floor_at]
	else:
		Terrain.unders.erase(key)
	if near:
		tick_room(delta, pp)
	_members_tick(p)
	_cache_prompt(p)


## Per-frame life of the room while it shows (flicker, moving lights...). Subclasses extend.
func tick_room(_delta: float, _pp: Vector3) -> void:
	# PERF (lag round): only the few real lights that matter from where the lens is
	_light_pick_t -= _delta
	if _light_pick_t <= 0.0:
		_light_pick_t = 0.3
		pick_lights()
	for L in lights:
		var l: Light3D = L[0]
		if not l.is_visible_in_tree():
			continue
		match String(L[2]):
			"flicker":
				var k := hash(l.get_instance_id()) % 97
				var f := 1.0
				var s := sin(_t * 23.0 + k) + sin(_t * 7.3 + k * 0.7)
				if s > 1.75:
					f = 0.15
				l.light_energy = float(L[1]) * f
			"breathe":
				l.light_energy = float(L[1]) * (0.85 + 0.15 * sin(_t * 1.7 + float(hash(l.get_instance_id()) % 13)))


var _light_pick_t := 0.0

## PERF (lag round): the real-light budget (map/light_budget.gd); lights[i] = [light, energy, kind,
## (weight)]. Subclasses may weigh their key lights up with a 4th entry.
func pick_lights() -> int:
	var cam: Camera3D = main.player.camera if main != null and main.player != null else null
	if cam == null:
		return 0
	var entries: Array = []
	for L in lights:
		entries.append([L[0], L[1], float(L[3]) if L.size() > 3 else 1.0])
	return LightBudget.pick(entries, cam.global_position)


func _set_inside(on: bool) -> void:
	inside = on
	_light_pick_t = 0.0
	var p = main.player
	var au := get_node_or_null("/root/Audio")
	if on:
		_hidden.clear()
		for ch in main.get_children():
			if ch is Node3D and ch != self and ch != p and ch != main.enemies_root and ch != main.get("loot") and ch.name != "Fx":
				_hidden[ch] = (ch as Node3D).visible
				(ch as Node3D).visible = false
		if main.atmo != null:
			for n in [main.atmo.sun, main.atmo.rain]:
				if n != null:
					_hidden[n] = n.visible
					n.visible = false
		var street: Environment = main.env
		if street != null:
			env.tonemap_exposure = street.tonemap_exposure
		p.camera.environment = env
		var low: bool = Settings.quality <= 0
		env.glow_enabled = not low
		var tw := create_tween()
		tw.tween_property(env, "tonemap_exposure", float(get_meta("exposure", 1.5)) * Settings.brightness, 0.8)
		_arm_saved = p.cam_arm
		p.cam_arm = cam_arm
		_on_enter(au)
	else:
		for n in _hidden:
			if is_instance_valid(n):
				(n as Node3D).visible = _hidden[n]
		_hidden.clear()
		p.camera.environment = null
		if _arm_saved > 0.0:
			p.cam_arm = _arm_saved
		_arm_saved = -1.0
		Terrain.unders.erase(key)
		_on_exit(au)


func _on_enter(_au) -> void:
	pass


func _on_exit(_au) -> void:
	pass


# ================================================================ members (enemies)
## specs: [{kind 0 vampire, pos, yaw, elite: "" | "courtier", ename}]
var specs: Array = []
var aggro := 9.0


func _members_tick(p) -> void:
	if cleared:
		return
	var pp: Vector3 = p.global_position
	var down := contains(pp) or inside
	if down and members.is_empty() and not specs.is_empty():
		_spawn_all()
	elif not down and not members.is_empty():
		# Sol left: whoever is still down here goes back to waiting (a member chasing him up the
		# stair stays on the street with him)
		for i in range(members.size() - 1, -1, -1):
			var m: Dictionary = members[i]
			var e = m.e
			if not is_instance_valid(e) or e.dead:
				continue
			if e.global_position.y < -2.0 and Vector2(e.global_position.x - pp.x, e.global_position.z - pp.z).length() > 6.0:
				main.release_attack_token(e)
				e.queue_free()
				members.remove_at(i)
		var any := false
		for m in members:
			if is_instance_valid(m.e) and not m.e.dead:
				any = true
		if not any:
			members.clear()
			roused = false
			groups_roused.clear()
		return
	var near_k: float = aggro * (p.detect_mult() if p.has_method("detect_mult") else 1.0)
	for m in members:
		var e = m.e
		if not is_instance_valid(e) or e.dead:
			if not m.get("counted", false):
				m["counted"] = true
				specs.erase(m.spec)
				rouse_group(String(m.spec.get("group", "")))
			continue
		e.sheltered = e.global_position.y < -0.5 and zone.has_point(Vector2(e.global_position.x, e.global_position.z))
		var g := String(m.spec.get("group", ""))
		if not m.get("roused", false):
			if groups_roused.has(g) or e.global_position.distance_to(pp) < near_k or e.hp < e.max_hp - 0.01 or e.staggered:
				rouse_group(g)
				m["roused"] = true
		if not m.get("roused", false):
			if e.speed > 0.0:
				m["speed"] = e.speed
				e.speed = 0.0
		elif m.has("speed"):
			if e.speed <= 0.0:
				e.speed = m.speed
			m.erase("speed")
	if specs.is_empty() and not members.is_empty():
		cleared = true
		on_cleared()


var groups_roused := {}


func _spawn_one(s: Dictionary) -> CharacterBody3D:
	var e: CharacterBody3D = EnemyScript.new()
	e.main = main
	e.kind = int(s.get("kind", 0))
	e.position = s.pos + Vector3(0, 0.08, 0)
	e.sheltered = true
	main.enemies_root.add_child(e)
	e.visual.rotation.y = float(s.get("yaw", 0.0))
	if String(s.get("elite", "")) != "":
		var Cfg = load("res://scripts/hunt/hunt_config.gd")
		Elite.apply(e, Cfg.ELITES[s.elite], s.get("ename", "Courtier"))
	return e


func _spawn_all() -> void:
	for s in specs:
		var e := _spawn_one(s)
		var m := {"spec": s, "e": e}
		if groups_roused.has(String(s.get("group", ""))):
			m["roused"] = true
		members.append(m)


## Wake one group of members (all of them for ""), the rest stay at their posts.
func rouse_group(g: String) -> void:
	groups_roused[g] = true
	for m in members:
		if String(m.spec.get("group", "")) == g:
			m["roused"] = true
	if not roused:
		roused = true
		on_roused()


func rouse() -> void:
	rouse_group("")


func on_roused() -> void:
	pass


func on_cleared() -> void:
	if main.hud != null:
		main.hud.popup(String(get_meta("title", "THE NEST")) + " IS CLEARED")
	if poi != null:
		poi.cleared = true
		if poi.has_signal("cleared_now"):
			poi.cleared_now.emit(poi)


func alive_members() -> int:
	if cleared:
		return 0
	return specs.size()


# ================================================================ caches
## A coffin or a crate at `pos` (on the floor), facing `yaw`.
func add_cache(pos: Vector3, yaw: float, coffin: bool, parent: Node3D) -> void:
	var r := Node3D.new()
	r.name = "UnderCache_%d" % caches.size()
	parent.add_child(r)
	r.position = pos
	r.rotation.y = yaw
	var wood := mats.get("cache_wood") as StandardMaterial3D
	if wood == null:
		wood = StandardMaterial3D.new()
		wood.albedo_color = Color(0.22, 0.12, 0.07)
		wood.roughness = 0.7
		mats["cache_wood"] = wood
		var dk := StandardMaterial3D.new()
		dk.albedo_color = Color(0.1, 0.05, 0.03)
		dk.roughness = 0.6
		mats["cache_dark"] = dk
		var sv := StandardMaterial3D.new()
		sv.albedo_color = Color(0.8, 0.78, 0.72)
		sv.metallic = 0.9
		sv.roughness = 0.3
		mats["cache_silver"] = sv
		var gm := StandardMaterial3D.new()
		gm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		gm.albedo_color = Color(1.0, 0.75, 0.35)
		gm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		gm.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
		mats["cache_glow"] = gm
	var lid := Node3D.new()
	r.add_child(lid)
	if coffin:
		U.part(r, U.box(Vector3(0.62, 0.42, 1.85)), wood, Vector3(0, 0.21, 0))
		lid.position = Vector3(0.31, 0.44, 0)
		U.part(lid, U.box(Vector3(0.7, 0.08, 1.95)), mats.cache_dark, Vector3(-0.31, 0, 0))
		U.part(lid, U.box(Vector3(0.08, 0.02, 0.9)), mats.cache_silver, Vector3(-0.31, 0.05, 0.25))
		U.part(lid, U.box(Vector3(0.42, 0.02, 0.08)), mats.cache_silver, Vector3(-0.31, 0.05, 0.45))
	else:
		U.part(r, U.box(Vector3(0.9, 0.7, 0.9)), wood, Vector3(0, 0.35, 0))
		for y in [0.12, 0.58]:
			U.part(r, U.box(Vector3(0.94, 0.07, 0.94)), mats.cache_dark, Vector3(0, y, 0))
		lid.position = Vector3(0.45, 0.72, 0)
		U.part(lid, U.box(Vector3(0.94, 0.06, 0.94)), mats.cache_dark, Vector3(-0.45, 0, 0))
	var g := U.part(r, U.sphere(0.12), mats.cache_glow, Vector3(0, 1.1, 0))
	for mi in r.find_children("*", "MeshInstance3D", true, false):
		(mi as MeshInstance3D).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	col_box(pos + Vector3(0, 0.3, 0), Vector3(0.7, 0.6, 1.9) if coffin else Vector3(0.9, 0.7, 0.9), Basis(Vector3.UP, yaw))
	caches.append({"node": r, "lid": lid, "glow": g, "pos": pos, "opened": false, "coffin": coffin})


func nearest_cache(pp: Vector3, reach := 2.3):
	var best = null
	var bd := reach
	for c in caches:
		if c.opened:
			continue
		var d: float = (c.pos as Vector3).distance_to(pp)
		if d < bd and absf(c.pos.y - pp.y) < 1.5:
			bd = d
			best = c
	return best


func open_cache(c: Dictionary) -> void:
	if c.opened:
		return
	c.opened = true
	c.glow.visible = false
	var tw := create_tween()
	tw.tween_property(c.lid, "rotation:z", -1.9, 0.45).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	var lt = main.loot
	var luck: float = (main.progression.stat("loot_luck") if main.progression != null else 0.0) + 0.35
	lt.spawn_motes(c.pos + Vector3(0, 0.8, 0), rng.randi_range(25, 45))
	var n := 1 + (1 if rng.randf() < 0.45 + luck * 0.4 else 0)
	for k in n:
		var side: Vector3 = c.node.global_transform.basis.x * (1.0 if k == 0 else -1.0)
		var inst: Dictionary = ItemDB.random_item(rng, true, main.is_full_moon(), luck)
		inst["r"] = maxi(int(inst.get("r", 0)), 1)
		var entry: Dictionary = lt.spawn_item(inst, c.pos + side * 1.1)
		if entry.has("node") and is_instance_valid(entry.node):
			entry.node.global_position.y = c.pos.y + 0.1
	main.hud.popup("THE " + ("COFFIN" if c.coffin else "CRATE") + " GIVES UP ITS SECRETS")
	var au := get_node_or_null("/root/Audio")
	if au != null:
		au.play("loot_pickup", 0.0, 0.0)


## [E] on a cache: through the Hunt's interaction list when a Hunt runs (the POI answers), our
## own prompt in free roam.
func _cache_prompt(p) -> void:
	if main.hunt != null or caches.is_empty() or not root_deep.visible:
		return
	var c = nearest_cache(p.global_position)
	if c == null:
		if _prompt != "":
			_prompt = ""
		return
	_prompt = "PRY OPEN THE " + ("COFFIN" if c.coffin else "CRATE")
	if main.hud != null and main.hud.has_method("popup") and Input.is_action_just_pressed("interact") and not p.bite_ready:
		open_cache(c)


# ================================================================ the Hunt
func register_poi_with(director) -> void:
	if poi != null and is_instance_valid(poi):
		return
	poi = PoiScript.new()
	poi.space = self
	setup_poi(poi)
	director.register_poi(poi)


func setup_poi(_p) -> void:
	pass
