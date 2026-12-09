extends Node3D
## St. Roch's night-watch office: a small brick gatehouse just inside the cemetery's north gate,
## east of the centre avenue. A real room you walk into (owner backlog #4):
##
##   door      west wall, onto the centre avenue by the gate (a porch lamp and a NIGHT WATCH sign)
##   inside    the watch desk against the east wall with five CRT monitors showing grainy camera
##             feeds of the graves (one shader on one mesh), the open logbook, a mug and the desk
##             phone; a wall key cabinet; a filing cabinet with the coffee maker; the cot with its
##             army blanket; a space heater glowing orange; a cork board; a wall clock; windows
##             onto the gate (west) and over the graves (south)
##   who       Lionel, the night watchman (world/watchman.gd): friendly, talks on [E] / [Y]
##
## Geometry goes into city.gd's merged chunk batches (no extra draws for the shell and the
## furniture); the screens, the window glass and the heater coils are three small meshes; three
## lights (ceiling, heater, porch) plus the watchman's flashlight, none shadowed. Colliders: the
## walls (door gap, windows blocked), the desk, the cot, the cabinets; a camera-only lid under the
## ceiling (layer 512) keeps the lens indoors. The camera arm shortens while Sol is inside.
##
## Hooks: cemetery.gd calls build() after the groundskeeper's yard and keeps graves out of
## KEEP_OUT; the Hunt gets a map POI (landmark_poi.gd); ?office / --office drops Sol at the door.

const Kit = preload("res://scripts/map/landmark_kit.gd")
const PoiScript = preload("res://scripts/map/landmark_poi.gd")
const Watchman = preload("res://scripts/world/watchman.gd")

const X0 := 5.0
const X1 := 12.0
const Z0 := 100.3
const Z1 := 106.3
const T := 0.25 # wall thickness
const FLOOR := 0.08
const CEIL := 3.0
const TOP := 3.3 # roof slab top
const KEEP_OUT := Rect2(4.0, 99.5, 9.6, 9.0) # no graves or grass here
const INNER := Rect2(X0 + T, Z0 + T, X1 - X0 - 2.0 * T, Z1 - Z0 - 2.0 * T)
const DOOR_Z := Vector2(101.05, 102.1) # the door in the west wall (z range)
const DOOR_OUT := Vector3(3.6, 0.0, 101.6) # ?office: Sol stands here, facing the door
const WATCH_POS := Vector3(10.15, FLOOR, 102.75)
const SCREEN_SHADER := """
shader_type spatial;
render_mode unshaded, cull_back;
// Grainy CCTV feeds: COLOR.r picks the camera; night-vision green, a dark horizon of graves,
// rolling bar, scanlines, film grain and a timestamp strip.
float h(vec2 p) { return fract(sin(dot(p, vec2(12.9898, 78.233))) * 43758.5453); }
void fragment() {
	float id = floor(COLOR.r * 8.0 + 0.5);
	vec2 uv = UV;
	float t = TIME;
	float grain = h(floor(uv * vec2(150.0, 110.0)) + floor(t * 14.0) * 1.37 + id);
	float sky = smoothstep(0.42, 0.48, uv.y + 0.04 * sin(id * 2.3 + uv.x * 3.0));
	float stones = 0.0;
	float gx = uv.x * (5.0 + id) + id * 0.37;
	float row = step(0.5, uv.y) * step(uv.y, 0.62 + 0.06 * h(vec2(floor(gx), id)));
	stones = step(fract(gx), 0.42) * row;
	float tree = step(abs(uv.x - 0.25 - 0.1 * id), 0.02) * step(uv.y, 0.5) * step(0.12, uv.y);
	float base = mix(0.07, 0.2, sky) + stones * 0.16 - tree * 0.05;
	// a figure crossing camera 3 now and then
	float fx = fract(t * 0.05 + id * 0.21) * 1.6 - 0.3;
	base += step(abs(uv.x - fx), 0.015) * step(0.42, uv.y) * step(uv.y, 0.62) * step(2.5, id) * step(id, 3.5) * 0.25;
	float scan = 0.82 + 0.18 * sin(uv.y * 260.0);
	float roll = 1.0 - 0.25 * (1.0 - smoothstep(0.0, 0.05, abs(fract(uv.y - t * 0.11 - id * 0.3) - 0.5)));
	float v = (base + grain * 0.11) * scan * roll;
	float stamp = step(0.88, uv.y) * step(uv.y, 0.95) * step(0.06, uv.x) * step(uv.x, 0.5) * step(0.45, fract(uv.x * 38.0));
	v += stamp * 0.3;
	vec2 d = uv - 0.5;
	v *= 1.0 - dot(d, d) * 1.6;
	ALBEDO = vec3(0.62, 0.95, 0.68) * v * 1.9;
}
"""

var main: Node
var watchman: Node3D
var poi: Node3D
var lights: Array[OmniLight3D] = []
var light_base: Array[float] = []
var _arm := {}
var _flag_done := false
var _t := 0.0


## Called by cemetery.gd while the map is built.
static func build(c) -> Node3D:
	var node: Node3D = load("res://scripts/map/cemetery_office.gd").new()
	node.name = "CemeteryOffice"
	c.add_child(node)
	c.ck = c._chunk_of(X0, Z0)
	var b := Kit.body(c, "CemeteryOfficeColliders")
	var brick = c._b("brick")
	var stone = c._b("stone")
	var plaster = c._b("stucco")
	var metal = c._b("metal")
	var paint = c._b("paint")
	var wood = c._b("wood")
	var conc = c._b("concrete")
	var lamp = c._b("lamp")
	var bcol := Color(0.62, 0.42, 0.36)
	var pale := Color(0.62, 0.66, 0.58) # institutional green-grey
	var hm := T * 0.5
	# ---- shell: brick walls with the door and two windows (windows still block)
	var west := [[DOOR_Z.x - Z0, DOOR_Z.y - Z0, 0.0, 2.15, false], [103.7 - Z0, 105.2 - Z0, 1.0, 2.1, true]]
	var south := [[8.3 - (X0 + T), 10.4 - (X0 + T), 0.95, 2.1, true]]
	Kit.wall(c, b, brick, Vector3(X0 + hm, 0, Z0), Vector3(X0 + hm, 0, Z1), 0.0, TOP, T, west, bcol)
	Kit.wall(c, b, brick, Vector3(X1 - hm, 0, Z0), Vector3(X1 - hm, 0, Z1), 0.0, TOP, T, [], bcol)
	Kit.wall(c, b, brick, Vector3(X0 + T, 0, Z0 + hm), Vector3(X1 - T, 0, Z0 + hm), 0.0, TOP, T, [], bcol)
	Kit.wall(c, b, brick, Vector3(X0 + T, 0, Z1 - hm), Vector3(X1 - T, 0, Z1 - hm), 0.0, TOP, T, south, bcol)
	# plaster lining inside (pale green over a darker dado), with the same openings
	var li := 0.012
	for band in [[FLOOR, 1.05, pale * Color(0.62, 0.66, 0.62)], [1.05, CEIL, pale]]:
		var y0: float = band[0]
		var y1: float = band[1]
		var col: Color = band[2]
		var cl := func(holes: Array) -> Array:
			var out := []
			for h in holes:
				if h[3] > y0 and h[2] < y1:
					out.append([h[0], h[1], clampf(h[2], y0, y1), clampf(h[3], y0, y1), false])
			return out
		Kit.wall(c, null, plaster, Vector3(X0 + T + li, 0, Z0 + T), Vector3(X0 + T + li, 0, Z1 - T), y0, y1, 0.02, cl.call(_shift(west, -T)), col)
		Kit.wall(c, null, plaster, Vector3(X1 - T - li, 0, Z0 + T), Vector3(X1 - T - li, 0, Z1 - T), y0, y1, 0.02, [], col)
		Kit.wall(c, null, plaster, Vector3(X0 + T, 0, Z0 + T + li), Vector3(X1 - T, 0, Z0 + T + li), y0, y1, 0.02, [], col)
		Kit.wall(c, null, plaster, Vector3(X0 + T, 0, Z1 - T - li), Vector3(X1 - T, 0, Z1 - T - li), y0, y1, 0.02, cl.call(south), col)
	# stone plinth and lintels outside
	for s in [[Vector3((X0 + X1) * 0.5, 0.2, Z0 - 0.03), Vector3(X1 - X0 + 0.1, 0.4, 0.06)], [Vector3((X0 + X1) * 0.5, 0.2, Z1 + 0.03), Vector3(X1 - X0 + 0.1, 0.4, 0.06)],
			[Vector3(X1 + 0.03, 0.2, (Z0 + Z1) * 0.5), Vector3(0.06, 0.4, Z1 - Z0)]]:
		c.box(stone, s[0], s[1], Color(0.55, 0.53, 0.5))
	for zz in [[Z0, DOOR_Z.x], [DOOR_Z.y, Z1]]:
		c.box(stone, Vector3(X0 - 0.03, 0.2, (zz[0] + zz[1]) * 0.5), Vector3(0.06, 0.4, zz[1] - zz[0]), Color(0.55, 0.53, 0.5))
	c.box(stone, Vector3(X0 - 0.05, 2.25, (DOOR_Z.x + DOOR_Z.y) * 0.5), Vector3(0.1, 0.2, DOOR_Z.y - DOOR_Z.x + 0.4), Color(0.6, 0.58, 0.55))
	c.box(stone, Vector3(X0 - 0.05, 2.2, 104.45), Vector3(0.1, 0.18, 1.8), Color(0.6, 0.58, 0.55))
	c.box(stone, Vector3(X0 - 0.07, 0.95, 104.45), Vector3(0.14, 0.07, 1.7), Color(0.6, 0.58, 0.55))
	c.box(stone, Vector3(9.35, 2.2, Z1 + 0.05), Vector3(2.5, 0.18, 0.1), Color(0.6, 0.58, 0.55))
	c.box(stone, Vector3(9.35, 0.9, Z1 + 0.07), Vector3(2.4, 0.07, 0.14), Color(0.6, 0.58, 0.55))
	# flat roof: slab with a plaster ceiling under it, brick parapet with stone coping
	Kit.floor_slab(c, b, conc, plaster, Rect2(X0, Z0, X1 - X0, Z1 - Z0), [], TOP, TOP - CEIL, Color(0.25, 0.25, 0.26), Color(0.78, 0.78, 0.72))
	for pr in [[Vector3((X0 + X1) * 0.5, TOP + 0.2, Z0 + 0.1), Vector3(X1 - X0, 0.4, 0.2)], [Vector3((X0 + X1) * 0.5, TOP + 0.2, Z1 - 0.1), Vector3(X1 - X0, 0.4, 0.2)],
			[Vector3(X0 + 0.1, TOP + 0.2, (Z0 + Z1) * 0.5), Vector3(0.2, 0.4, Z1 - Z0 - 0.4)], [Vector3(X1 - 0.1, TOP + 0.2, (Z0 + Z1) * 0.5), Vector3(0.2, 0.4, Z1 - Z0 - 0.4)]]:
		c.box(brick, pr[0], pr[1], bcol)
		c.box(stone, pr[0] + Vector3(0, 0.23, 0), pr[1] * Vector3(1, 0, 1) + Vector3(0.12, 0.06, 0.12), Color(0.6, 0.58, 0.55))
	c.cam_blocker(Vector3((X0 + X1) * 0.5, CEIL - 0.05, (Z0 + Z1) * 0.5), Vector3(X1 - X0, 0.1, Z1 - Z0)) # the lens stays under the ceiling
	# floor (worn linoleum) and the step at the door
	Kit.floor_slab(c, b, conc, null, INNER, [], FLOOR, FLOOR, Color(0.36, 0.33, 0.3), Color.WHITE)
	c.box(stone, Vector3(X0 - 0.35, 0.04, (DOOR_Z.x + DOOR_Z.y) * 0.5), Vector3(0.7, 0.08, DOOR_Z.y - DOOR_Z.x + 0.5), Color(0.5, 0.48, 0.45))
	c.box(conc, Vector3(X0 + hm, 0.04, (DOOR_Z.x + DOOR_Z.y) * 0.5), Vector3(T + 0.02, 0.08, DOOR_Z.y - DOOR_Z.x), Color(0.4, 0.38, 0.36))
	# the door, standing open into the room
	var hinge := Vector3(X0 + T, 0, DOOR_Z.x + 0.02)
	var db := Basis(Vector3.UP, 0.35) # swung back toward the north wall, clear of the doorway
	c.box(paint, hinge + db * Vector3(0.48, 1.05, 0.03), Vector3(0.96, 2.08, 0.05), Color(0.16, 0.2, 0.17), db)
	c.box(metal, hinge + db * Vector3(0.82, 1.0, 0.07), Vector3(0.1, 0.03, 0.04), Color(0.7, 0.68, 0.6), db)
	Kit.col_box(b, hinge + db * Vector3(0.48, 1.05, 0.03), Vector3(0.96, 2.08, 0.06), db)
	# window frames and muntins (painted wood)
	var fr := Color(0.85, 0.84, 0.78)
	for w in [[Vector3(X0 + hm, 1.55, 104.45), Vector3(0, 0, 1), Vector3(1, 0, 0), 1.5, 1.1], [Vector3(9.35, 1.525, Z1 - hm), Vector3(1, 0, 0), Vector3(0, 0, 1), 2.1, 1.15]]:
		var cpos: Vector3 = w[0]
		var along: Vector3 = w[1]
		var nrm: Vector3 = w[2]
		var wl: float = w[3]
		var wh: float = w[4]
		var dep := nrm * 0.1
		c.box(wood, cpos, along * 0.045 + Vector3(0, wh, 0) + dep * 0.6, fr) # the mullion
		c.box(wood, cpos, along * wl + Vector3(0, 0.045, 0) + dep * 0.6, fr) # the transom
		for e in [-0.5, 0.5]:
			c.box(wood, cpos + along * wl * e, along * 0.07 + Vector3(0, wh, 0) + dep, fr)
			c.box(wood, cpos + Vector3(0, wh * e, 0), along * wl + Vector3(0, 0.07, 0) + dep, fr)
	_furniture(c, b, node)
	# porch lamp and the sign by the door
	var lp := Vector3(X0 - 0.16, 2.45, DOOR_Z.y + 0.35)
	c.box(metal, lp + Vector3(0.1, 0.2, 0), Vector3(0.2, 0.03, 0.03), Color(0.08, 0.08, 0.08))
	c.box(lamp, lp, Vector3(0.16, 0.26, 0.16), Color.WHITE)
	c.box(metal, lp + Vector3(0, 0.15, 0), Vector3(0.2, 0.04, 0.2), Color(0.08, 0.08, 0.08))
	c.halo_xfs.append(Transform3D(Basis().scaled(Vector3(0.5, 0.5, 0.5)), lp))
	c.box(paint, Vector3(X0 - 0.03, 2.62, (DOOR_Z.x + DOOR_Z.y) * 0.5), Vector3(0.04, 0.3, 1.25), Color(0.12, 0.16, 0.25))
	var sign := Label3D.new()
	sign.name = "OfficeSign"
	sign.text = "NIGHT WATCH"
	sign.font_size = 40
	sign.pixel_size = 0.0045
	sign.outline_size = 0
	sign.modulate = Color(0.92, 0.88, 0.74)
	sign.position = Vector3(X0 - 0.06, 2.62, (DOOR_Z.x + DOOR_Z.y) * 0.5)
	sign.rotation.y = -PI * 0.5
	sign.visibility_range_end = 40.0
	node.add_child(sign)
	# footprint, grass and graves keep out, the far stand-in
	c.lots.append(Rect2(X0, Z0, X1 - X0, Z1 - Z0))
	c.hlod_box(Rect2(X0, Z0, X1 - X0, Z1 - Z0), TOP + 0.4, bcol)
	# lights: the ceiling tube, the heater, the porch (no shadows)
	node._light(Vector3(8.6, 2.75, 103.4), Color(0.92, 0.95, 0.86), 1.35, 6.5)
	node._light(Vector3(7.05, 0.55, 105.25), Color(1.0, 0.45, 0.16), 1.6, 3.0)
	node._light(Vector3(X0 - 0.7, 2.2, DOOR_Z.y), Color(1.0, 0.72, 0.42), 1.5, 6.0)
	# Lionel, at the monitors
	var w: Node3D = Watchman.new()
	w.name = "Watchman"
	w.position = WATCH_POS
	w.rotation.y = PI * 0.5
	node.add_child(w)
	node.watchman = w
	c.set_meta("cemetery_office", node)
	return node


static func _shift(holes: Array, ds: float) -> Array:
	var out := []
	for h in holes:
		out.append([h[0] + ds, h[1] + ds, h[2], h[3], h[4]])
	return out


func _light(p: Vector3, col: Color, e: float, r: float) -> void:
	var l := OmniLight3D.new()
	l.position = p
	l.light_color = col
	l.light_energy = e
	l.omni_range = r
	l.omni_attenuation = 1.3
	l.shadow_enabled = false
	add_child(l)
	lights.append(l)
	light_base.append(e)


## Desk and monitors, logbook, key cabinet, coffee, cot, heater, board, clock, chair.
static func _furniture(c, b: StaticBody3D, node: Node3D) -> void:
	var metal = c._b("metal")
	var paint = c._b("paint")
	var wood = c._b("wood")
	var plaster = c._b("stucco")
	var steel := Color(0.4, 0.43, 0.4)
	var dark := Color(0.09, 0.09, 0.1)
	var ex := X1 - T # the east wall's inner face
	# the watch desk against the east wall
	var dz0 := 102.2
	var dz1 := 104.55
	var dx0 := ex - 1.0
	c.box(wood, Vector3((dx0 + ex) * 0.5, 0.755, (dz0 + dz1) * 0.5), Vector3(ex - dx0, 0.05, dz1 - dz0), Color(0.42, 0.3, 0.2))
	for z in [dz0 + 0.24, dz1 - 0.24]:
		c.box(paint, Vector3((dx0 + ex) * 0.5 + 0.02, 0.365, z), Vector3(ex - dx0 - 0.04, 0.73, 0.46), steel)
		for k in 3:
			c.box(metal, Vector3(dx0 + 0.01, 0.17 + k * 0.22, z), Vector3(0.02, 0.02, 0.18), Color(0.7, 0.7, 0.65))
	c.box(paint, Vector3(ex - 0.05, 0.45, (dz0 + dz1) * 0.5), Vector3(0.04, 0.55, dz1 - dz0 - 0.9), steel * Color(0.8, 0.8, 0.8))
	Kit.col_box(b, Vector3((dx0 + ex) * 0.5, 0.4, (dz0 + dz1) * 0.5), Vector3(ex - dx0, 0.8, dz1 - dz0))
	# a shelf over the desk for two more monitors
	c.box(wood, Vector3(ex - 0.2, 1.45, 103.4), Vector3(0.4, 0.04, 1.8), Color(0.42, 0.3, 0.2))
	for z in [102.6, 104.2]:
		c.box(metal, Vector3(ex - 0.12, 1.33, z), Vector3(0.24, 0.2, 0.03), dark)
	# CRT monitors (bodies here; the screens are one shader mesh)
	var screens = c.new_batch()
	var mons := [[Vector3(ex - 0.5, 0.78, 102.72), 0.42], [Vector3(ex - 0.5, 0.78, 103.4), 0.46], [Vector3(ex - 0.5, 0.78, 104.08), 0.42],
		[Vector3(ex - 0.22, 1.47, 103.0), 0.34], [Vector3(ex - 0.22, 1.47, 103.8), 0.34]]
	for i in mons.size():
		var base: Vector3 = mons[i][0]
		var s: float = mons[i][1]
		var hgt := s * 0.86
		var ctr := base + Vector3(0, hgt * 0.5, 0)
		c.box(paint, ctr, Vector3(s * 0.75, hgt, s), Color(0.2, 0.2, 0.19))
		c.box(paint, ctr + Vector3(s * 0.5, -hgt * 0.05, 0), Vector3(s * 0.4, hgt * 0.7, s * 0.7), Color(0.17, 0.17, 0.16))
		c.box(paint, ctr + Vector3(-s * 0.375 - 0.005, 0, 0), Vector3(0.01, hgt * 0.84, s * 0.88), dark)
		var fx := ctr.x - s * 0.375 - 0.012
		var hw := s * 0.36
		var hh := hgt * 0.34
		var id := Color(float(i) / 8.0, 0, 0)
		screens.quad(Vector3(fx, ctr.y - hh, ctr.z + hw), Vector3(fx, ctr.y + hh, ctr.z + hw), Vector3(fx, ctr.y + hh, ctr.z - hw), Vector3(fx, ctr.y - hh, ctr.z - hw), Vector3(-1, 0, 0), id)
		c.box(c._b("lamp"), ctr + Vector3(-s * 0.38, -hgt * 0.42, s * 0.36), Vector3(0.01, 0.015, 0.015), Color.WHITE) # power LED
	node._mesh("Monitors", screens, _screen_mat())
	# the logbook (open), a pen, the mug, the desk phone
	var lb := Vector3(dx0 + 0.24, 0.785, 103.35)
	c.box(paint, lb, Vector3(0.26, 0.02, 0.4), Color(0.15, 0.2, 0.32))
	for sz in [-1.0, 1.0]:
		c.box(plaster, lb + Vector3(0, 0.014 + 0.004, sz * 0.095), Vector3(0.24, 0.008, 0.18), Color(0.86, 0.83, 0.74), Basis(Vector3.RIGHT, -sz * 0.05))
		for k in 5:
			c.box(paint, lb + Vector3(-0.08 + k * 0.035, 0.024, sz * 0.095), Vector3(0.004, 0.002, 0.14), Color(0.3, 0.3, 0.38))
	c.beam(paint, lb + Vector3(-0.05, 0.03, 0.22), lb + Vector3(0.07, 0.03, 0.3), 0.012, 0.012, Color(0.1, 0.1, 0.2))
	c.cyl(paint, Vector3(dx0 + 0.18, 0.78, 104.3), 0.045, 0.045, 0.1, 8, Color(0.75, 0.72, 0.65))
	c.cyl(paint, Vector3(dx0 + 0.18, 0.86, 104.3), 0.037, 0.037, 0.005, 8, Color(0.14, 0.08, 0.04))
	c.box(paint, Vector3(dx0 + 0.22, 0.81, 102.4), Vector3(0.2, 0.06, 0.22), Color(0.08, 0.08, 0.08))
	c.box(paint, Vector3(dx0 + 0.22, 0.86, 102.4), Vector3(0.06, 0.04, 0.22), Color(0.08, 0.08, 0.08))
	# the office chair
	var ch := Vector3(10.05, 0, 103.55)
	c.cyl(metal, ch, 0.28, 0.05, 0.08, 5, dark, false)
	c.cyl(metal, ch, 0.03, 0.03, 0.45, 6, dark)
	c.box(paint, ch + Vector3(0, 0.48, 0), Vector3(0.48, 0.08, 0.46), Color(0.14, 0.15, 0.17))
	c.box(paint, ch + Vector3(-0.24, 0.8, 0), Vector3(0.07, 0.55, 0.44), Color(0.14, 0.15, 0.17))
	Kit.col_box(b, ch + Vector3(0, 0.4, 0), Vector3(0.5, 0.8, 0.5))
	# the key cabinet on the north wall, its door open, keys on hooks
	var nz := Z0 + T
	var kc := Vector3(9.5, 1.6, nz + 0.05)
	c.box(paint, kc, Vector3(0.62, 0.72, 0.1), Color(0.3, 0.34, 0.3))
	c.box(paint, kc + Vector3(0, 0, 0.051), Vector3(0.56, 0.66, 0.005), Color(0.18, 0.2, 0.18))
	var kd := Basis(Vector3.UP, -1.9)
	c.box(paint, kc + Vector3(0.31, 0, 0.05) + kd * Vector3(0.3, 0, 0), Vector3(0.6, 0.7, 0.02), Color(0.3, 0.34, 0.3), kd)
	for r in 4:
		for k in 6:
			var kp := kc + Vector3(-0.22 + k * 0.088, 0.24 - r * 0.15, 0.06)
			c.box(metal, kp, Vector3(0.008, 0.008, 0.03), Color(0.6, 0.6, 0.55))
			if (r * 6 + k) % 5 != 3:
				c.box(metal, kp + Vector3(0, -0.04, 0.012), Vector3(0.022, 0.06, 0.004), Color(0.8, 0.65, 0.3))
				c.box(plaster, kp + Vector3(0, -0.085, 0.012), Vector3(0.02, 0.025, 0.004), Color(0.9, 0.85, 0.6) if k % 2 == 0 else Color(0.85, 0.3, 0.25))
	# filing cabinet in the north-east corner with the coffee maker on top
	var fc := Vector3(ex - 0.28, 0, nz + 0.32)
	c.box(paint, fc + Vector3(0, 0.5, 0), Vector3(0.5, 1.0, 0.6), steel * Color(0.9, 0.9, 0.9))
	for k in 3:
		c.box(metal, fc + Vector3(-0.255, 0.22 + k * 0.3, 0), Vector3(0.012, 0.02, 0.14), Color(0.7, 0.7, 0.65))
		c.box(paint, fc + Vector3(-0.252, 0.35 + k * 0.3, 0), Vector3(0.006, 0.005, 0.56), dark)
	Kit.col_box(b, fc + Vector3(0, 0.5, 0), Vector3(0.5, 1.0, 0.6))
	var cm := fc + Vector3(0.02, 1.0, 0.05)
	c.box(paint, cm + Vector3(0.06, 0.17, 0), Vector3(0.14, 0.34, 0.2), dark)
	c.box(paint, cm + Vector3(-0.04, 0.32, 0), Vector3(0.22, 0.05, 0.2), dark)
	c.box(paint, cm + Vector3(-0.04, 0.01, 0), Vector3(0.22, 0.02, 0.2), dark)
	c.cyl(c._b("lamp"), cm + Vector3(-0.06, 0.02, 0), 0.075, 0.07, 0.09, 8, Color(0.2, 0.09, 0.04)) # the coffee, warm on the plate
	c.cyl(metal, cm + Vector3(-0.06, 0.11, 0), 0.07, 0.065, 0.1, 8, Color(0.55, 0.6, 0.6))
	c.box(c._b("lamp"), cm + Vector3(-0.01, 0.05, 0.101), Vector3(0.02, 0.012, 0.004), Color(1.0, 0.2, 0.1))
	c.cyl(paint, cm + Vector3(-0.07, 0.0, -0.17) + Vector3(0, 0.0, 0), 0.04, 0.04, 0.09, 8, Color(0.85, 0.82, 0.75))
	# the cot along the south-west corner, an army blanket and a pillow
	var cot := Vector3(X0 + T + 0.45, 0, 105.05)
	c.box(paint, cot + Vector3(0, 0.46, 0), Vector3(0.78, 0.12, 1.85), Color(0.3, 0.33, 0.22))
	c.box(paint, cot + Vector3(0.03, 0.54, 0.25), Vector3(0.74, 0.06, 1.2), Color(0.28, 0.28, 0.27))
	c.box(plaster, cot + Vector3(0, 0.56, -0.72), Vector3(0.55, 0.1, 0.32), Color(0.82, 0.8, 0.74))
	for sx in [-0.37, 0.37]:
		c.box(metal, cot + Vector3(sx, 0.38, 0), Vector3(0.03, 0.03, 1.85), Color(0.35, 0.37, 0.3))
		for sz in [-0.88, 0.88]:
			c.box(metal, cot + Vector3(sx, 0.2, sz), Vector3(0.03, 0.4, 0.03), Color(0.35, 0.37, 0.3))
	Kit.col_box(b, cot + Vector3(0, 0.3, 0), Vector3(0.8, 0.6, 1.9))
	# boots by the cot, a thermos
	for k in 2:
		c.box(paint, cot + Vector3(0.6 + k * 0.13, 0.11, 0.55), Vector3(0.1, 0.22, 0.26), Color(0.07, 0.06, 0.05))
	# the space heater, coils glowing
	var hp := Vector3(7.05, 0, Z1 - T - 0.2)
	c.box(paint, hp + Vector3(0, 0.3, 0), Vector3(0.52, 0.58, 0.22), Color(0.72, 0.68, 0.58))
	c.box(paint, hp + Vector3(0, 0.3, -0.112), Vector3(0.44, 0.42, 0.004), Color(0.05, 0.04, 0.04))
	var coils = c.new_batch()
	for k in 3:
		c.box(metal, hp + Vector3(0, 0.17 + k * 0.13, -0.118), Vector3(0.42, 0.015, 0.01), Color(0.3, 0.3, 0.3))
		coils.quad(hp + Vector3(-0.19, 0.155 + k * 0.13, -0.117), hp + Vector3(-0.19, 0.205 + k * 0.13, -0.117), hp + Vector3(0.19, 0.205 + k * 0.13, -0.117), hp + Vector3(0.19, 0.155 + k * 0.13, -0.117), Vector3(0, 0, -1), Color.WHITE)
	var hot := StandardMaterial3D.new()
	hot.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	hot.albedo_color = Color(1.0, 0.42, 0.1)
	node._mesh("HeaterCoils", coils, hot)
	Kit.col_box(b, hp + Vector3(0, 0.3, 0), Vector3(0.52, 0.6, 0.24))
	# glass in both windows (one translucent mesh)
	var glass = c.new_batch()
	var gy0 := 1.0
	glass.quad(Vector3(X0 + 0.12, gy0, 105.2), Vector3(X0 + 0.12, 2.1, 105.2), Vector3(X0 + 0.12, 2.1, 103.7), Vector3(X0 + 0.12, gy0, 103.7), Vector3(-1, 0, 0), Color.WHITE)
	glass.quad(Vector3(8.3, 0.95, Z1 - 0.12), Vector3(8.3, 2.1, Z1 - 0.12), Vector3(10.4, 2.1, Z1 - 0.12), Vector3(10.4, 0.95, Z1 - 0.12), Vector3(0, 0, 1), Color.WHITE)
	var gm := StandardMaterial3D.new()
	gm.albedo_color = Color(0.5, 0.58, 0.62, 0.22)
	gm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	gm.cull_mode = BaseMaterial3D.CULL_DISABLED
	gm.roughness = 0.1
	gm.metallic_specular = 0.9
	node._mesh("WindowGlass", glass, gm)
	# cork board with notices and the cemetery plan, the wall clock, a calendar
	var wx := X0 + T + 0.02
	c.box(wood, Vector3(wx + 0.01, 1.62, 102.95), Vector3(0.03, 0.75, 1.05), Color(0.55, 0.4, 0.26))
	for n in [[102.65, 1.75, 0.22, 0.28, Color(0.9, 0.88, 0.8)], [102.95, 1.55, 0.3, 0.22, Color(0.85, 0.8, 0.6)], [103.25, 1.75, 0.25, 0.3, Color(0.92, 0.9, 0.86)], [103.2, 1.42, 0.2, 0.15, Color(0.95, 0.75, 0.7)], [102.7, 1.42, 0.24, 0.18, Color(0.8, 0.85, 0.9)]]:
		c.box(plaster, Vector3(wx + 0.03, n[1], n[0]), Vector3(0.004, n[3], n[2]), n[4])
	var clk := Vector3(7.3, 2.35, nz + 0.03)
	c.cyl(paint, clk, 0.17, 0.17, 0.04, 14, Color(0.1, 0.1, 0.1), true, Basis(Vector3.RIGHT, PI * 0.5))
	c.cyl(plaster, clk + Vector3(0, 0, 0.005), 0.15, 0.15, 0.04, 14, Color(0.9, 0.88, 0.82), true, Basis(Vector3.RIGHT, PI * 0.5))
	c.box(paint, clk + Vector3(0.03, 0.04, 0.05), Vector3(0.012, 0.1, 0.004), dark, Basis(Vector3.BACK, -0.6))
	c.box(paint, clk + Vector3(-0.04, 0.0, 0.05), Vector3(0.1, 0.01, 0.004), dark)
	c.box(plaster, Vector3(6.3, 1.7, nz + 0.01), Vector3(0.4, 0.55, 0.004), Color(0.92, 0.9, 0.85))
	c.box(paint, Vector3(6.3, 1.88, nz + 0.012), Vector3(0.36, 0.14, 0.004), Color(0.6, 0.15, 0.12))
	# the ceiling light: a tube in a steel housing
	c.box(metal, Vector3(8.6, CEIL - 0.05, 103.4), Vector3(1.25, 0.08, 0.28), steel)
	c.box(c._b("lamp"), Vector3(8.6, CEIL - 0.095, 103.4), Vector3(1.15, 0.01, 0.16), Color.WHITE)
	# a radiator under the west window, a waste bin
	c.box(metal, Vector3(X0 + T + 0.08, 0.45, 104.45), Vector3(0.12, 0.6, 1.2), Color(0.7, 0.7, 0.66))
	c.cyl(metal, Vector3(dx0 - 0.25, 0, 104.85), 0.15, 0.17, 0.35, 8, Color(0.25, 0.27, 0.25), false)


static func _screen_mat() -> ShaderMaterial:
	var sh := Shader.new()
	sh.code = SCREEN_SHADER
	var m := ShaderMaterial.new()
	m.shader = sh
	return m


func _mesh(nm: String, bt, mat: Material) -> MeshInstance3D:
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, bt.arrays())
	mesh.surface_set_material(0, mat)
	var mi := MeshInstance3D.new()
	mi.name = nm
	mi.mesh = mesh
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.visibility_range_end = 45.0
	add_child(mi)
	return mi


func contains(p: Vector3) -> bool:
	return INNER.has_point(Vector2(p.x, p.z)) and p.y > -0.5 and p.y < CEIL


# ---------------------------------------------------------------- runtime
func _process(delta: float) -> void:
	_t += delta
	if main == null:
		main = Kit.find_main(self)
	if main == null or main.player == null:
		return
	var p = main.player
	if poi == null and main.get("hunt") != null and main.hunt.get("poi_root") != null:
		_register_poi()
	Kit.indoor_arm(_arm, main, contains(p.global_position))
	p.look_hint = watchman if contains(p.global_position) else (null if p.look_hint == watchman else p.look_hint) # QA4 #3: keep Lionel in frame
	if not _flag_done and Kit.can_drop(main):
		_flag_done = true
		if Kit.wanted_flag(main, "office"):
			drop_sol_at_door()
	# the tube hums and stutters now and then; the heater breathes
	if lights.size() >= 2:
		var stutter := 0.35 if fmod(_t, 9.3) < 0.12 or (fmod(_t, 9.3) > 0.2 and fmod(_t, 9.3) < 0.26) else 1.0
		lights[0].light_energy = light_base[0] * stutter
		lights[1].light_energy = light_base[1] * (0.9 + 0.1 * sin(_t * 2.1) + 0.04 * sin(_t * 9.0))


func _register_poi() -> void:
	poi = PoiScript.new()
	poi.type = "watchman"
	poi.display_name = "Cemetery Night Watch"
	poi.def = {"label": "Night Watch", "color": Color(0.62, 0.75, 1.0), "blurb": "The cemetery's security office. The watchman is friendly.",
		"tithe": 0, "reward": -1, "day": [], "night": []}
	poi.talk_target = watchman
	poi.talk_text = "TALK TO THE WATCHMAN"
	poi.on_use = watchman.talk
	poi.position = Vector3((X0 + X1) * 0.5, 0, (Z0 + Z1) * 0.5)
	main.hunt.register_poi(poi)


## ?office: Sol at the office door, facing it.
func drop_sol_at_door() -> void:
	Kit.drop_sol(main, DOOR_OUT, Vector3(1, 0, 0))
