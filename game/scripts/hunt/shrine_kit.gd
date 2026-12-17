extends RefCounted
## The Moon Shrine (micro_poi.gd "shrine"): a weathered limestone street shrine with a little
## gabled niche, a painted icon of the Virgin under a crescent moon, an iron crescent on the
## gable, pillar candles in their own wax, red-glass grave lights, a jar of roses, a few coins and
## a wrapped bouquet left on the step. Built from city.gd's Batch helpers into five meshes: stone,
## props (vertex colour), candles (the flame shader), the icon panel and the one unlit candle's
## flame, which the player lights ([E]). Everything stands on y = 0 and faces +z; nothing floats.

const City = preload("res://scripts/city.gd")
const Kit = preload("res://scripts/map/cemetery_kit.gd")
const U = preload("res://scripts/util.gd")

const TOP := 0.86 # the altar slab's top
const NEW_CANDLE := Vector3(0.02, TOP, 0.2) # the candle the player lights

## Candles: COLOR.a < 0.5 is flame (UV.x its phase, UV.y height up the flame, 0 base .. 1 tip);
## 0.5..0.7 is red glass lit from inside, 0.7..0.9 wax lit through near the flame; 1 is plain wax. Sin only, no pow
## (Apple GPUs give NaN for pow of a negative base).
const CANDLE_SHADER := """
shader_type spatial;
render_mode cull_disabled;
uniform float energy = 4.0;
varying float fl;
varying float lit;
void vertex() {
	fl = 1.0 - step(0.5, COLOR.a);
	lit = step(0.5, COLOR.a) * (1.0 - step(0.9, COLOR.a)) * (0.35 + 1.4 * (1.0 - step(0.7, COLOR.a)));
	float ph = UV.x * 6.2831;
	float t = UV.y * fl;
	VERTEX.x += t * 0.005 * sin(TIME * 8.0 + ph);
	VERTEX.z += t * 0.005 * sin(TIME * 6.3 + ph * 1.7);
	VERTEX.y += t * 0.006 * sin(TIME * 13.0 + ph * 2.3);
}
void fragment() {
	float flick = 0.85 + 0.1 * sin(TIME * 17.0 + UV.x * 6.2831) + 0.05 * sin(TIME * 29.0 + UV.x * 11.0);
	ALBEDO = COLOR.rgb * (1.0 - fl * 0.6);
	ROUGHNESS = mix(0.5, 1.0, fl);
	SPECULAR = 0.35;
	EMISSION = COLOR.rgb * (fl * energy + lit) * flick;
}
"""

static var _icon_tex: ImageTexture


## Builds the set under `parent`. Returns {"flame": the unlit candle's flame (hidden), "light"}.
static func build(parent: Node3D, stone: Material, seed_: int) -> Dictionary:
	var r := RandomNumberGenerator.new()
	r.seed = seed_
	var st := City.Batch.new()
	var pr := City.Batch.new()
	var cd := City.Batch.new()
	var fl := City.Batch.new()
	_stone(st)
	_niche_trim(pr)
	_candles(cd, pr, fl, r)
	_offerings(pr, cd, r)
	var stone_mi := _mesh(parent, "Stone", st, stone)
	stone_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	_mesh(parent, "Props", pr, Kit.flat_material(0.8, 0.0))
	var cmat := Kit.shader_mat(CANDLE_SHADER)
	_mesh(parent, "Candles", cd, cmat)
	var flame := _mesh(parent, "NewFlame", fl, cmat)
	flame.visible = false
	_icon(parent)
	var l := OmniLight3D.new()
	l.name = "CandleLight"
	l.position = Vector3(0, TOP + 0.3, 0.25)
	l.light_color = Color(1.0, 0.6, 0.28)
	l.light_energy = 0.55
	l.omni_range = 2.8
	l.omni_attenuation = 1.4
	l.shadow_enabled = false
	l.distance_fade_enabled = true
	l.distance_fade_begin = 30.0
	l.distance_fade_length = 8.0
	parent.add_child(l)
	return {"flame": flame, "light": l}


static func _mesh(parent: Node3D, name: String, bt, mat: Material) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.name = name
	mi.mesh = Kit.mesh_of(bt)
	mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(mi)
	return mi


# ---------------------------------------------------------------- stone
static func _stone(st) -> void:
	var w := Color.WHITE
	City.box(st, Vector3(0, 0.035, 0.02), Vector3(1.12, 0.17, 0.86), w) # the foot step, sunk 5 cm into the ground
	City.box(st, Vector3(0, 0.15, 0), Vector3(0.94, 0.06, 0.66), w) # a plinth course
	City.box(st, Vector3(0, 0.48, 0), Vector3(0.86, 0.6, 0.58), w) # the body
	City.box(st, Vector3(0, 0.8, 0), Vector3(0.92, 0.04, 0.64), w) # cornice under the slab
	City.box(st, Vector3(0, 0.84, 0.01), Vector3(1.0, 0.04, 0.7), w) # the altar slab (top at TOP)
	# the niche: back wall, two jambs, a lintel and a gable
	City.box(st, Vector3(0, TOP + 0.37, -0.25), Vector3(0.64, 0.74, 0.1), w)
	for sx in [-1.0, 1.0]:
		City.box(st, Vector3(sx * 0.27, TOP + 0.37, -0.12), Vector3(0.1, 0.74, 0.18), w)
	City.box(st, Vector3(0, TOP + 0.78, -0.15), Vector3(0.7, 0.08, 0.3), w)
	var gable := PackedVector2Array([Vector2(-0.4, 0), Vector2(0.4, 0), Vector2(0, 0.22)])
	Kit.extrude(st, gable, 0.32, w, Transform3D(Basis.IDENTITY, Vector3(0, TOP + 0.82, -0.15)))
	# a coping over the gable's two slopes
	for sx in [-1.0, 1.0]:
		var a := Vector3(sx * 0.43, TOP + 0.81, -0.15)
		var b := Vector3(0, TOP + 1.05, -0.15)
		City.beam(st, a, b, 0.36, 0.035, w, Vector3(0, 0, 1).cross(b - a).normalized() * -sx)


static func _niche_trim(pr) -> void:
	# the icon's dark wooden frame, fixed to the niche's back wall
	var wood := Color(0.16, 0.09, 0.05)
	var z := -0.192
	var c := Vector3(0, TOP + 0.38, z)
	City.box(pr, c + Vector3(0, 0, -0.005), Vector3(0.36, 0.48, 0.014), wood * 0.7) # backing board
	City.box(pr, c + Vector3(0, 0.225, 0.006), Vector3(0.36, 0.03, 0.022), wood)
	City.box(pr, c + Vector3(0, -0.225, 0.006), Vector3(0.36, 0.03, 0.022), wood)
	City.box(pr, c + Vector3(-0.165, 0, 0.006), Vector3(0.03, 0.42, 0.022), wood)
	City.box(pr, c + Vector3(0.165, 0, 0.006), Vector3(0.03, 0.42, 0.022), wood)
	# the iron crescent on the gable, on a short rod set into the stone
	var iron := Color(0.07, 0.065, 0.06)
	var gy := TOP + 1.04
	City.cyl(pr, Vector3(0, gy - 0.02, -0.15), 0.008, 0.008, 0.14, 5, iron)
	var moon := PackedVector2Array()
	for k in 13: # outer arc
		var a := lerpf(-2.2, 2.2, k / 12.0)
		moon.append(Vector2(sin(a), -cos(a)) * 0.085)
	for k in 13: # inner arc, back the other way: horns up
		var a := lerpf(1.9, -1.9, k / 12.0)
		moon.append(Vector2(sin(a) * 0.072, -cos(a) * 0.072 + 0.025))
	Kit.extrude(pr, moon, 0.012, iron, Transform3D(Basis.IDENTITY, Vector3(0, gy + 0.2, -0.15)))


# ---------------------------------------------------------------- candles
static func _candles(cd, pr, fl, r: RandomNumberGenerator) -> void:
	var spots := [ # x, z, radius, height
		[-0.36, 0.12, 0.034, 0.22], [-0.27, 0.22, 0.028, 0.13], [-0.4, 0.27, 0.024, 0.09],
		[-0.2, 0.06, 0.03, 0.3], [0.21, 0.05, 0.032, 0.26], [0.33, 0.15, 0.036, 0.17],
		[0.26, 0.26, 0.025, 0.1], [0.41, 0.27, 0.022, 0.07], [-0.13, 0.17, 0.02, 0.06],
	]
	for s in spots:
		_candle(cd, Vector3(s[0], TOP, s[1]), s[2], s[3], true, r, cd)
	# the fresh one the player lights: tall, clean, unlit (its flame and glow are their own mesh)
	_candle(cd, NEW_CANDLE, 0.03, 0.24, false, r, fl)
	# red-glass grave lights: two on the slab, three at the foot of the shrine
	for p in [Vector3(-0.08, TOP, -0.06), Vector3(0.1, TOP, -0.07), Vector3(-0.42, 0.12, 0.38), Vector3(-0.28, 0.12, 0.4), Vector3(0.36, 0.12, 0.39)]:
		_grave_light(cd, p, r)
	# old wax run over the slab's front edge
	var wax := Color(0.66, 0.6, 0.47)
	for x in [-0.31, 0.29]:
		var len := r.randf_range(0.03, 0.06)
		City.cyl(cd, Vector3(x, TOP - len, 0.362), 0.002, 0.006, len + 0.002, 6, wax)
		City.cyl(cd, Vector3(x, TOP - len - 0.004, 0.362), 0.0, 0.004, 0.004, 6, wax, false) # the bead at its end


## A pillar candle on its own wax pool; lit ones glow at the dished top and carry a flame
## (into `flame_bt`: the shared candle batch, or the new candle's own).
static func _candle(cd, p: Vector3, rad: float, h: float, lit: bool, r: RandomNumberGenerator, flame_bt) -> void:
	var wax := Color(0.68, 0.62, 0.48).darkened(r.randf_range(0.0, 0.15))
	City.cyl(cd, p + Vector3(0, 0.001, 0), rad * 1.7, rad * 1.25, 0.004, 9, wax) # the spilt pool
	City.cyl(cd, p, rad, rad * 0.985, h - 0.012, 9, wax, false)
	var top := p + Vector3(0, h - 0.012, 0)
	var rim := Color(wax.r, wax.g * 0.9, wax.b * 0.7, 0.8)
	if lit:
		City.cyl(cd, top, rad * 0.985, rad * 0.97, 0.012, 9, rim) # the softened top, lit through
	else:
		City.cyl(cd, top, rad * 0.985, rad * 0.97, 0.012, 9, wax) # a clean flat top
		City.cyl(flame_bt, top + Vector3(0, 0.0005, 0), rad * 0.99, rad * 0.98, 0.0125, 9, rim, false) # the glow once lit
	# drips down the side
	for k in (r.randi_range(1, 3) if lit else 0):
		var a := r.randf() * TAU
		var d := Vector3(cos(a), 0, sin(a))
		var len := r.randf_range(0.02, minf(h * 0.6, 0.09))
		City.beam(cd, top + d * rad * 1.0 + Vector3(0, 0.01, 0), top + d * rad * 1.02 - Vector3(0, len, 0), 0.008, 0.006, wax.lightened(0.04), d)
	var tip := top + Vector3(0, 0.012, 0)
	City.beam(cd, tip - Vector3(0, 0.006, 0), tip + Vector3(0, 0.01, 0), 0.0028, 0.0028, Color(0.05, 0.04, 0.03), Vector3.FORWARD) # the wick
	_flame(flame_bt, tip + Vector3(0, 0.004, 0), 0.8 + rad * 6.0, r.randf())


## A teardrop flame, revolved: a blue root, a white-yellow body, an orange tip.
static func _flame(bt, base: Vector3, s: float, phase: float) -> void:
	var prof := [[0.0, 0.0035], [0.008, 0.0065], [0.02, 0.0075], [0.034, 0.006], [0.048, 0.0032], [0.062, 0.0]]
	var cols := [Color(0.45, 0.5, 1.0, 0.0), Color(1.0, 0.9, 0.62, 0.0), Color(1.0, 0.8, 0.45, 0.0), Color(1.0, 0.62, 0.25, 0.0), Color(1.0, 0.45, 0.12, 0.0)]
	var segs := 6
	var hmax: float = prof[prof.size() - 1][0]
	for i in prof.size() - 1:
		var y0: float = prof[i][0] * s
		var y1: float = prof[i + 1][0] * s
		var r0: float = prof[i][1] * s
		var r1: float = prof[i + 1][1] * s
		for k in segs:
			var a0 := TAU * k / segs
			var a1 := TAU * (k + 1) / segs
			var d0 := Vector3(cos(a0), 0, sin(a0))
			var d1 := Vector3(cos(a1), 0, sin(a1))
			var n0 := (d0 + Vector3(0, 0.3, 0)).normalized()
			var n1 := (d1 + Vector3(0, 0.3, 0)).normalized()
			var uv0 := Vector2(phase, prof[i + 1][0] / hmax)
			var uv1 := Vector2(phase, prof[i][0] / hmax)
			bt.quad_sm(base + d0 * r0 + Vector3(0, y0, 0), base + d0 * r1 + Vector3(0, y1, 0), base + d1 * r1 + Vector3(0, y1, 0), base + d1 * r0 + Vector3(0, y0, 0),
				n0, n0, n1, n1, cols[i], uv0, uv1)


## A red-glass grave light with its tin lid, standing on p.
static func _grave_light(cd, p: Vector3, r: RandomNumberGenerator) -> void:
	var glass := Color(0.32, 0.03, 0.02, 0.6)
	City.cyl(cd, p, 0.034, 0.04, 0.012, 10, Color(0.16, 0.02, 0.01, 0.6)) # the thick glass foot
	City.cyl(cd, p + Vector3(0, 0.012, 0), 0.04, 0.042, 0.068, 10, glass, false)
	City.cyl(cd, p + Vector3(0, 0.08, 0), 0.042, 0.036, 0.01, 10, Color(0.2, 0.19, 0.16)) # the pressed tin cap
	for k in 6: # its vent holes, dark
		var a := TAU * k / 6.0 + 0.3
		City.box(cd, p + Vector3(cos(a) * 0.022, 0.0905, sin(a) * 0.022), Vector3(0.008, 0.001, 0.008), Color(0.02, 0.015, 0.01))


# ---------------------------------------------------------------- offerings
static func _offerings(pr, cd, r: RandomNumberGenerator) -> void:
	# a jam jar of roses at the right front corner of the slab
	var jp := Vector3(0.37, TOP, -0.02)
	var tin := Color(0.26, 0.25, 0.22)
	City.cyl(pr, jp, 0.045, 0.045, 0.11, 10, tin, false)
	City.cyl(pr, jp + Vector3(0, 0.1, 0), 0.047, 0.047, 0.012, 10, tin.lightened(0.1), false)
	City.cyl(pr, jp + Vector3(0, 0.09, 0), 0.044, 0.044, 0.0, 10, Color(0.04, 0.05, 0.03)) # the water's surface
	var stem := Color(0.12, 0.2, 0.08)
	var heads := [Color(0.36, 0.02, 0.04), Color(0.3, 0.01, 0.03), Color(0.42, 0.05, 0.06), Color(0.25, 0.01, 0.03)]
	for k in 5:
		var a := TAU * k / 5.0 + r.randf() * 0.5
		var lean := Vector3(cos(a), 0, sin(a)) * r.randf_range(0.03, 0.08)
		var top := jp + Vector3(0, r.randf_range(0.24, 0.32), 0) + lean
		City.beam(pr, jp + Vector3(0, 0.02, 0), top, 0.007, 0.007, stem)
		_rose(pr, top, (top - jp).normalized(), heads[k % heads.size()], r)
		var lf := jp + Vector3(0, 0.15, 0) + lean * 0.6
		City.box(pr, lf, Vector3(0.035, 0.004, 0.018), Color(0.1, 0.17, 0.07), Basis(Vector3(0, 1, 0), a) * Basis(Vector3(0, 0, 1), 0.5))
	# a wrapped bouquet laid on the foot step, stems to the left
	# (a paper cone lying on its side: its underside flat on the step, the blooms out of the mouth)
	var yaw := Basis(Vector3.UP, 0.25)
	var tail := Vector3(-0.02, 0.12 + 0.012, 0.395)
	var mouth := tail + yaw * Vector3(0.26, 0.043, 0)
	var ay := (mouth - tail).normalized()
	var ax := ay.cross(Vector3.UP).normalized()
	City.cyl(pr, tail, 0.012, 0.055, (mouth - tail).length(), 8, Color(0.62, 0.58, 0.5), false, Basis(ax, ay, ax.cross(ay)))
	City.beam(pr, tail - ay * 0.06 + Vector3(0, -0.004, 0), tail, 0.012, 0.012, stem) # the cut stems
	for k in 4:
		var hp := mouth + ay * 0.03 + yaw * Vector3(0, -0.018 + (k % 2) * 0.03, -0.03 + k * 0.02)
		_rose(pr, hp, ay, heads[k % heads.size()], r)
	# coins left on the slab
	for k in 6:
		var cp := Vector3(r.randf_range(-0.12, 0.12), TOP, r.randf_range(0.26, 0.33))
		var cc := Color(0.55, 0.4, 0.22) if k % 3 == 0 else Color(0.5, 0.5, 0.48)
		City.cyl(pr, cp + Vector3(0, 0.0005 + k * 0.0002, 0), 0.011, 0.011, 0.0018, 8, cc)


## A rose head: a cupped bloom facing `dir`, petals closed over the top.
static func _rose(pr, p: Vector3, dir: Vector3, col: Color, r: RandomNumberGenerator) -> void:
	var y := dir.normalized()
	var x := y.cross(Vector3(0.3, 0.1, 1.0).normalized()).normalized()
	var z := x.cross(y)
	var b := Basis(x, y, z).rotated(y, r.randf() * TAU)
	City.cyl(pr, p - y * 0.008, 0.008, 0.02, 0.022, 7, col.darkened(0.2), false, b)
	City.cyl(pr, p + y * 0.014, 0.02, 0.008, 0.014, 7, col, true, b)
	City.cyl(pr, p - y * 0.014, 0.005, 0.009, 0.008, 5, Color(0.1, 0.16, 0.06), true, b) # the calyx


# ---------------------------------------------------------------- icon
static func _icon(parent: Node3D) -> void:
	var bt := City.Batch.new()
	var c := Vector3(0, TOP + 0.38, -0.185)
	bt.quad(c + Vector3(-0.15, -0.21, 0), c + Vector3(-0.15, 0.21, 0), c + Vector3(0.15, 0.21, 0), c + Vector3(0.15, -0.21, 0), Vector3(0, 0, 1), Color.WHITE, Vector2(0, 0), Vector2(1, 1))
	var m := StandardMaterial3D.new()
	m.albedo_texture = icon_texture()
	m.roughness = 0.45 # old varnish
	m.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	_mesh(parent, "Icon", bt, m)


## A small painted icon, made once: the Virgin in a blue veil under a pale crescent moon, on a
## dark ground inside a worn gilt arch, the varnish gone brown and crazed.
static func icon_texture() -> ImageTexture:
	if _icon_tex != null:
		return _icon_tex
	var W := 144
	var H := 200
	var img := Image.create(W, H, false, Image.FORMAT_RGB8)
	for y in H:
		for x in W:
			var u := float(x) / W
			var v := float(y) / H
			var n := _hash(x, y)
			var n2 := _hash(x / 4, y / 4)
			var col := Color(0.2, 0.13, 0.07) # the bare board
			var ax := (u - 0.5) / 0.4
			var ay := (v - 0.3) / 0.25
			var inside := u > 0.1 and u < 0.9 and v > 0.06 and v < 0.94 and (v > 0.3 or ax * ax + ay * ay < 1.0)
			var inner := u > 0.14 and u < 0.86 and v > 0.09 and v < 0.91 and (v > 0.3 or ax * ax * 1.12 + ay * ay * 1.12 < 1.0)
			if inside and not inner:
				col = Color(0.62, 0.47, 0.2).lerp(Color(0.3, 0.2, 0.1), step_f(0.62, n2)) # gilt, rubbed through
			elif inner:
				col = Color(0.06, 0.08, 0.15).lerp(Color(0.1, 0.12, 0.2), v) # night ground
				# the crescent moon
				var mx := u - 0.5
				var my := (v - 0.25) * 1.4
				var mx2 := u - 0.545
				var my2 := (v - 0.225) * 1.4
				if mx * mx + my * my < 0.022 and mx2 * mx2 + my2 * my2 > 0.018:
					col = Color(0.86, 0.82, 0.66)
				# the veil and robe
				var hx := (u - 0.5) / 0.06
				var hy := (v - 0.47) / 0.05
				var robe_w := 0.13 + (v - 0.5) * 0.55
				if v > 0.5 and v < 0.91 and absf(u - 0.5) < robe_w:
					col = Color(0.16, 0.24, 0.45).lerp(Color(0.22, 0.32, 0.55), 0.5 + 0.5 * sin(u * 60.0 + v * 8.0))
					if absf(u - 0.5) < 0.035 + (v - 0.5) * 0.12:
						col = Color(0.42, 0.14, 0.12) # the red under-dress
				var vx := (u - 0.5) / 0.1
				var vy := (v - 0.49) / 0.09
				if vx * vx + vy * vy < 1.0 and v < 0.56:
					col = Color(0.15, 0.22, 0.42) # the veil over the head
				if hx * hx + hy * hy < 1.0:
					col = Color(0.42, 0.3, 0.22).lerp(Color(0.3, 0.2, 0.15), clampf((u - 0.48) * 14.0, 0.0, 1.0)) # the face, bowed in shadow
			# brown varnish, grime and crazing
			col = col.lerp(Color(0.25, 0.17, 0.08), 0.18 + n2 * 0.12)
			col = col.darkened(n * 0.12 + (0.15 if _hash(x + y * 3, y / 2) > 0.985 else 0.0))
			var e := minf(minf(u, 1.0 - u), minf(v, 1.0 - v))
			col = col.darkened(clampf(0.25 - e * 2.0, 0.0, 0.25))
			img.set_pixel(x, y, col)
	img.generate_mipmaps()
	_icon_tex = ImageTexture.create_from_image(img)
	return _icon_tex


static func step_f(edge: float, x: float) -> float:
	return 0.0 if x < edge else 1.0


static func _hash(x: int, y: int) -> float:
	var h := (x * 374761393 + y * 668265263) & 0x7fffffff
	h = ((h ^ (h >> 13)) * 1274126177) & 0x7fffffff
	return float(h % 10007) / 10007.0
