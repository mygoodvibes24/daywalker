extends Node3D
## Belle Rive (concept art 07): the half-sunk plantation house in the Bayou, now with a real
## two-storey interior behind the generated facade (assets/props/map/plantation_facade.glb).
##
##   ground floor  the flooded grand hall (ankle-deep black water, ground mist, a moon shaft
##                 through the broken roof), the grand staircase (a flight up the west wall to a
##                 half landing, a short flight along the back wall to the gallery), the parlour
##                 (fireplace, a fallen chandelier), the dining room (the long table with a
##                 chandelier crashed onto it) and the pantry under the collapsed bedroom floor
##   upper floor   the landing gallery round the hall, two bedrooms (one with its floor fallen
##                 through), the study, the master bedroom behind a locked door, and the balcony
##                 over the porch through the French door
##   ways in       the front door between the columns, the broken side wall of the dining room
##                 (a rubble ramp up from the lawn), and the balcony
##
## The facade keeps its look: a material swap cuts the doorways (and the two roof holes) out of
## it with world-space discard boxes (map/manor_kit.gd FACADE_SHADER). The rooms sit 25 cm inside
## the model's walls and are built like the Undercroft (undercroft.gd Geo): merged meshes per
## material and storey, lit by a baked vertex "lightmap" (candle pools, lanterns, the moon pools
## under the holes and windows) with a handful of shadowless lights by quality tier, on their own
## render layer that the moon leaves out. Box and convex colliders everywhere (walls, slabs, the
## stair ramps, balustrades, furniture); the stairs are smooth ramps under the visual steps
## (<= 32 degrees), so they walk both ways and the navmesh joins the storeys.
##
## Hooks (small, in other files): wilds.gd _plantation builds this (MANOR HOOK); terrain.gd answers
## height_at() with the floor Sol stands on while he is inside (loot, motes, kill plane);
## player.gd caps the camera arm indoors (arm_cap); enemy.gd treats Sol on another storey as out
## of reach (it paths up the stairs instead of swinging through the floor). The Hunt gets a
## "manor" POI (map/manor_poi.gd via hunt_director.register_poi); free roam ticks it here.
## ?manor / --manor drops Sol on the porch at the front door.

const Kit = preload("res://scripts/map/manor_kit.gd")
const UC = preload("res://scripts/map/undercroft.gd")
const Terrain = preload("res://scripts/map/terrain.gd")
const PoiScript = preload("res://scripts/map/manor_poi.gd")
const WQ = preload("res://scripts/map/world_quality.gd")
const LightBudget = preload("res://scripts/map/light_budget.gd") # PERF (lag round)
const ItemDB = preload("res://scripts/items/item_db.gd")
const HFx = preload("res://scripts/hunt/hunt_fx.gd")

# ---------------------------------------------------------------- layout (house-local metres)
const ORIGIN := Vector3(185, 0.09, -174) # where wilds.gd stands the facade model
const F0 := 1.05 # ground floor
const WATER := 1.17 # the black water over the hall
const C0 := 5.95 # ground floor ceiling (the upper slab's underside)
const F1 := 6.2 # upper floor (the facade's gallery deck is at 6.17)
const C1 := 10.3 # upper ceiling
const LAND := 4.5 # the stair's half landing
const X0 := -6.6
const X1 := 6.6
const ZB := -8.35
const ZF := 2.85
const ROOMS := Rect2(X0, ZB, X1 - X0, ZF - ZB) # XZ, inside the shell
const DOOR := Rect2(-0.95, F0, 1.9, 3.25) # the front door (t = x, y)
const BALCONY := Rect2(-0.7, F1, 1.4, 3.1)
const BREACH := Rect2(-7.0, F0, 2.0, 2.85) # the broken side wall (t = z, y) on the east side
const LOCKED := Rect2(-5.4, F1, 1.8, 2.8) # the master bedroom door (t = z) on the hall's east wall
const HOLE_FLOOR := Rect2(-5.6, -6.6, 1.4, 1.6) # bedroom 2's floor, fallen into the pantry
const HOLE_ROOF_HALL := Rect2(-1.0, -5.0, 1.6, 1.8)
const HOLE_ROOF_BED := Rect2(-5.8, -6.8, 1.8, 2.0)
const MASTER := Rect2(3.4, ZB, 3.2, -2.5 - ZB) # the locked room
## ?manor drops Sol here (on the porch, facing the door), and the smoke test walks from here.
const FRONT := Vector3(0.0, 1.16, 5.0)

# chests: [name, local pos (floor), yaw (front = basis z), reliquary]
const CHESTS := [
	["steamer trunk", Vector3(0.0, F0, -7.75), 0.0, false],
	["sea chest", Vector3(-6.05, F0, 2.2), PI * 0.5, false],
	["hope chest", Vector3(-3.95, F1, -7.6), -PI * 0.5, false],
	["strongbox", Vector3(4.1, F1, -1.75), 0.0, false],
	["reliquary", Vector3(5.75, F1, -4.5), -PI * 0.5, true],
]
const KEY_TABLE := Vector3(5.0, F0 + 0.8, -1.0) # the dining table, if the key never dropped

var city
var main
var facade: Node3D
var interior: Node3D # hidden while the camera is far away
var exterior: Node3D
var mats := {}
var bake: Array = []
var candle_xfs: Array = []
var halo_xfs: Array = []
var _geos := {}
var col_body: StaticBody3D
var cam_body: StaticBody3D
var budget_tris := 0
var budget_meshes := 0
var lights: Array = [] # [OmniLight3D / SpotLight3D, base energy, tier]
var glass_mat: ShaderMaterial
var chests: Array = [] # {name, node, lid, pos (world), front, opened, reliquary}
var door_leaf: Node3D
var door_shape: CollisionShape3D
var locked := true
var has_key := false
var key_node: Node3D
var key_dropped := false
var poi: Node3D
var inside := false # Sol is inside the shell
var cam_inside := false
var _flag_done := false
var _rain_hidden := false
var _t := 0.0
var _sun_done := false
var _rng := RandomNumberGenerator.new()
var _interact_target = null
var last_loot: Array = [] # the entries the last chest dropped (tests)
static var test_night := -1 # tests force the night index


# ================================================================ build
static func build_into(c, at: Vector3, facade_node: Node3D) -> Node3D:
	var m = load("res://scripts/map/manor.gd").new()
	m.name = "BelleRive"
	m.city = c
	m.facade = facade_node
	m.position = at
	c.add_child(m)
	m.build()
	return m


func build() -> void:
	_rng.seed = 1868
	process_physics_priority = 10 # after loot.gd, so the prompt can share its line
	mats = Kit.make_mats(position.y)
	glass_mat = mats["glass"]
	interior = Node3D.new()
	interior.name = "Interior"
	add_child(interior)
	exterior = Node3D.new()
	exterior.name = "Exterior"
	add_child(exterior)
	col_body = StaticBody3D.new()
	col_body.name = "ManorCol"
	add_child(col_body)
	cam_body = StaticBody3D.new()
	cam_body.name = "ManorCamCol"
	cam_body.collision_layer = 512
	cam_body.collision_mask = 0
	add_child(cam_body)
	_plan_lights()
	_cut_facade()
	_build_shell()
	_build_floors()
	_build_stairs()
	_build_exterior()
	_build_rooms()
	_build_candles()
	_flush()
	var shape := ConcavePolygonShape3D.new()
	shape.set_faces(floor_faces)
	var fcs := CollisionShape3D.new()
	fcs.name = "Floors"
	fcs.shape = shape
	col_body.add_child(fcs)
	_build_chests()
	_build_locked_door()
	_build_atmosphere()
	_build_lights()
	for n in interior.find_children("*", "GeometryInstance3D", true, false):
		(n as GeometryInstance3D).layers = Kit.LAYER
	interior.visible = false


## Candle pools, lanterns and moonlight, baked into the vertex colours as the rooms are built.
func _plan_lights() -> void:
	var warm := Color(1.0, 0.56, 0.24)
	var moon := Color(0.38, 0.48, 0.85)
	var clusters := [ # [pos, n, spread, strength]
		[Vector3(2.95, F0 + 0.86, -1.3), 5, 0.22, 1.0], # hall console
		[Vector3(-1.45, F0 + 1.25, 0.85), 3, 0.06, 0.8], # the newel post
		[Vector3(-2.6, LAND, -7.7), 6, 0.3, 0.9], # the half landing
		[Vector3(-6.3, F0 + 1.42, -0.9), 6, 0.45, 1.0], # parlour mantel
		[Vector3(5.0, F0 + 0.8, -0.6), 5, 0.12, 1.0], # dining candelabra
		[Vector3(5.0, F0 + 0.8, -4.9), 5, 0.12, 0.9],
		[Vector3(-2.6, F1 + 0.82, 2.35), 4, 0.15, 0.9], # gallery side table
		[Vector3(-6.2, F1 + 0.62, -1.4), 3, 0.1, 0.8], # bedroom nightstand
		[Vector3(5.1, F1 + 0.8, 1.2), 3, 0.15, 0.7], # study desk
		[Vector3(6.15, F1 + 0.45, -4.5), 9, 0.5, 1.2], # the master bedroom's shrine
		[Vector3(-5.6, F1 + 0.02, -7.3), 3, 0.25, 0.5], # bedroom 2, on the floor
	]
	var rng := RandomNumberGenerator.new()
	rng.seed = 1803
	for c in clusters:
		var p: Vector3 = c[0]
		for i in int(c[1]):
			var off := Vector3(rng.randf_range(-1, 1), 0, rng.randf_range(-1, 1)) * float(c[2])
			var h := rng.randf_range(0.1, 0.36)
			var r := rng.randf_range(0.026, 0.042)
			candle_xfs.append(Transform3D(Basis().scaled(Vector3(r / 0.04, h / 0.3, r / 0.04)), p + off))
		halo_xfs.append(Transform3D(Basis().scaled(Vector3.ONE * (0.8 + 0.1 * int(c[1]))), p + Vector3(0, 0.4, 0)))
		bake.append([p + Vector3(0, 0.4, 0), warm * (0.7 + 0.12 * int(c[1])) * float(c[3]), 2.6 + 0.35 * int(c[1])])
	# lanterns, the fire, the moon through the holes and the windows
	bake.append([Vector3(1.3, F0 + 0.45, 2.2), warm * 1.3, 4.0]) # hall floor lantern
	bake.append([Vector3(3.0, F1 + 2.0, -2.4), warm * 1.4, 5.5]) # gallery wall lantern
	bake.append([Vector3(-6.1, F0 + 0.35, -0.9), Color(1.0, 0.32, 0.08) * 1.6, 3.5]) # embers
	bake.append([Vector3(-0.2, F0 + 0.3, -4.1), moon * 1.5, 4.5]) # hall moon pool
	bake.append([Vector3(-0.2, C1 - 1.0, -4.1), moon * 0.9, 4.0])
	bake.append([Vector3(-4.9, F0 + 0.3, -5.8), moon * 1.6, 4.0]) # pantry moon pool
	bake.append([Vector3(-4.9, F1 + 0.3, -5.9), moon * 1.1, 3.5])
	for w in _windows():
		var n: Vector3 = w[1]
		bake.append([(w[0] as Vector3) + n * 0.8 + Vector3(0, -0.6, 0), moon * 0.45, 2.8])


## [centre on the wall face, inward normal, width, y0, y1]
func _windows() -> Array:
	var out := []
	for y in [[F0 + 1.1, F0 + 3.15], [F1 + 0.75, F1 + 3.1]]:
		for x in [-4.4, 4.5]:
			out.append([Vector3(x, (y[0] + y[1]) * 0.5, ZF), Vector3(0, 0, -1), 1.1, y[0], y[1]])
		for x in [-4.2, 0.0, 4.2]:
			out.append([Vector3(x, (y[0] + y[1]) * 0.5, ZB), Vector3(0, 0, 1), 1.1, y[0], y[1]])
		for z in [-6.0, 1.6]:
			out.append([Vector3(X0, (y[0] + y[1]) * 0.5, z), Vector3(1, 0, 0), 1.1, y[0], y[1]])
		for z in [-6.0, 1.0]:
			if z < -5.0 and y[0] < F1:
				continue # the breach
			out.append([Vector3(X1, (y[0] + y[1]) * 0.5, z), Vector3(-1, 0, 0), 1.1, y[0], y[1]])
	return out


# ---------------------------------------------------------------- mesh plumbing
func G(mat: String, y := 0.0, band := "") -> Object:
	var b := band if band != "" else ("u" if y > F1 - 0.35 else "g")
	var key := b + "|" + mat
	if not _geos.has(key):
		var g = UC.Geo.new(bake)
		g.ambient = Color(0.045, 0.045, 0.055)
		_geos[key] = g
	return _geos[key]


func _flush() -> void:
	for key in _geos.keys():
		var g = _geos[key]
		if g.idx.is_empty():
			continue
		var mat: String = String(key).split("|")[1]
		var mi := MeshInstance3D.new()
		mi.name = "Geo_" + String(key).replace("|", "_")
		mi.mesh = g.mesh(mats[mat])
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		(exterior if String(key).begins_with("x|") else interior).add_child(mi)
		budget_tris += g.idx.size() / 3
		budget_meshes += 1
	_geos.clear()


func _col_box(c: Vector3, s: Vector3, body: StaticBody3D = null, basis := Basis()) -> CollisionShape3D:
	var cs := CollisionShape3D.new()
	var b := BoxShape3D.new()
	b.size = s.abs()
	cs.shape = b
	cs.transform = Transform3D(basis, c)
	(body if body != null else col_body).add_child(cs)
	return cs


func _col_aabb(mn: Vector3, mx: Vector3) -> void:
	_col_box((mn + mx) * 0.5, mx - mn)


func _col_convex(pts: Array) -> void:
	var shape := ConvexPolygonShape3D.new()
	shape.points = PackedVector3Array(pts)
	var cs := CollisionShape3D.new()
	cs.shape = shape
	col_body.add_child(cs)


func _cyl_col(c: Vector3, r: float, h: float) -> void:
	var cs := CollisionShape3D.new()
	var s := CylinderShape3D.new()
	s.radius = r
	s.height = h
	cs.shape = s
	cs.position = c + Vector3(0, h * 0.5, 0)
	col_body.add_child(cs)


## Rect r minus the holes, as a list of rects (recursive split around the first overlap).
static func sub_rects(r: Rect2, holes: Array, out: Array, from := 0) -> void:
	for i in range(from, holes.size()):
		var h: Rect2 = holes[i]
		if not r.intersects(h):
			continue
		var it := r.intersection(h)
		if not it.has_area():
			continue
		var pieces := [
			Rect2(r.position.x, r.position.y, it.position.x - r.position.x, r.size.y),
			Rect2(it.end.x, r.position.y, r.end.x - it.end.x, r.size.y),
			Rect2(it.position.x, r.position.y, it.size.x, it.position.y - r.position.y),
			Rect2(it.position.x, it.end.y, it.size.x, r.end.y - it.end.y),
		]
		for p: Rect2 in pieces:
			if p.size.x > 0.005 and p.size.y > 0.005:
				sub_rects(p, holes, out, i + 1)
		return
	out.append(r)


# ---------------------------------------------------------------- the facade
## Swap the model's material for the cutting one: the doorways, the breach and the roof holes.
func _cut_facade() -> void:
	if facade == null:
		return
	var cuts := [
		[Vector3(DOOR.position.x, DOOR.position.y - 0.05, 2.4), Vector3(DOOR.end.x, DOOR.end.y, 3.7), 0.0],
		[Vector3(BALCONY.position.x, BALCONY.position.y - 0.05, 2.4), Vector3(BALCONY.end.x, BALCONY.end.y, 3.7), 0.0],
		[Vector3(6.3, BREACH.position.y - 0.1, BREACH.position.x + 0.15), Vector3(7.8, BREACH.end.y - 0.15, BREACH.end.x - 0.15), 0.35],
		[Vector3(HOLE_ROOF_HALL.position.x + 0.2, C1 + 0.2, HOLE_ROOF_HALL.position.y + 0.2), Vector3(HOLE_ROOF_HALL.end.x - 0.2, 14.0, HOLE_ROOF_HALL.end.y - 0.2), 0.4],
		[Vector3(HOLE_ROOF_BED.position.x + 0.2, C1 + 0.2, HOLE_ROOF_BED.position.y + 0.2), Vector3(HOLE_ROOF_BED.end.x - 0.2, 14.0, HOLE_ROOF_BED.end.y - 0.2), 0.45],
	]
	var mins := PackedVector3Array()
	var maxs := PackedVector3Array()
	var rags := PackedFloat32Array()
	for k in 6:
		var c: Array = cuts[k] if k < cuts.size() else [Vector3.ZERO, Vector3.ZERO, 0.0]
		mins.append(c[0])
		maxs.append(c[1])
		rags.append(c[2])
	var sh := Shader.new()
	sh.code = Kit.FACADE_SHADER
	for mi in facade.find_children("*", "MeshInstance3D", true, false):
		var m := mi as MeshInstance3D
		for s in m.mesh.get_surface_count():
			var src = m.get_active_material(s)
			var mat := ShaderMaterial.new()
			mat.shader = sh
			if src is BaseMaterial3D:
				var b := src as BaseMaterial3D
				mat.set_shader_parameter("albedo_tex", b.albedo_texture)
				mat.set_shader_parameter("albedo_col", b.albedo_color)
				if b.normal_enabled and b.normal_texture != null:
					mat.set_shader_parameter("normal_tex", b.normal_texture)
					mat.set_shader_parameter("has_normal", 1.0)
				if b is ORMMaterial3D and (b as ORMMaterial3D).orm_texture != null:
					mat.set_shader_parameter("orm_tex", (b as ORMMaterial3D).orm_texture)
					mat.set_shader_parameter("has_orm", 1.0)
				else:
					mat.set_shader_parameter("rough", b.roughness)
			mat.set_shader_parameter("to_local", Projection(Transform3D(Basis(), -position)))
			mat.set_shader_parameter("cut_min", mins)
			mat.set_shader_parameter("cut_max", maxs)
			mat.set_shader_parameter("cut_rag", rags)
			mat.set_shader_parameter("cuts", cuts.size())
			m.set_surface_override_material(s, mat)


# ---------------------------------------------------------------- walls
## (t, y) on a wall -> house-local point. axis "x": the wall runs along x at z = c; "z": along z at x = c.
static func wp(axis: String, t: float, y: float, c: float) -> Vector3:
	return Vector3(t, y, c) if axis == "x" else Vector3(c, y, t)


const BANDS := [[F0, F0 + 1.0, "panel"], [F0 + 1.0, C0, "paper"], [C0, F1, "plaster"], [F1, F1 + 1.0, "panel"], [F1 + 1.0, C1, "paper_u"]]
const STRIPS := [[F0 + 0.97, F0 + 1.07, 0.05, "wood"], [C0 - 0.2, C0, 0.1, "plaster"], [F1 + 0.97, F1 + 1.07, 0.05, "wood"], [C1 - 0.24, C1, 0.13, "plaster"], [F0, F0 + 0.16, 0.03, "wood"], [F1, F1 + 0.16, 0.03, "wood"]]


## A wall slab from t0 to t1, thickness th about the plane c, y0..y1, with openings (Rect2 in
## t, y). sides: which faces are dressed (+1 / -1 along the axis normal). ext: the shell (only
## its inner face, plaster reveals out to the facade, no casings round the breach).
func _wall(axis: String, t0: float, t1: float, c: float, th: float, y0: float, y1: float, holes: Array, sides: Array, ext := false, cased := true) -> void:
	var pieces := []
	var cut := []
	for h: Rect2 in holes:
		cut.append(Rect2(h.position.x, h.position.y - 0.04, h.size.x, h.size.y + 0.04))
	sub_rects(Rect2(t0, y0 - 0.5, t1 - t0, y1 - y0 + 0.5), cut, pieces)
	for r: Rect2 in pieces:
		var ctr := wp(axis, r.get_center().x, r.get_center().y, c)
		_col_box(ctr, Vector3(r.size.x, r.size.y, th) if axis == "x" else Vector3(th, r.size.y, r.size.x))
	for s in sides:
		var fc: float = c + s * th * 0.5
		var n := Vector3(0, 0, s) if axis == "x" else Vector3(s, 0, 0)
		for b in BANDS:
			var ya := maxf(b[0], y0)
			var yb := minf(b[1], y1)
			if yb - ya < 0.01:
				continue
			var rs := []
			sub_rects(Rect2(t0, ya, t1 - t0, yb - ya), holes, rs)
			for r: Rect2 in rs:
				G(b[2], (ya + yb) * 0.5).quad(wp(axis, r.position.x, r.position.y, fc), wp(axis, r.end.x, r.position.y, fc),
					wp(axis, r.end.x, r.end.y, fc), wp(axis, r.position.x, r.end.y, fc), n, Color.WHITE, 1.2)
		for st in STRIPS:
			var ya := maxf(st[0], y0)
			var yb := minf(st[1], y1)
			if yb - ya < 0.01:
				continue
			var rs := []
			sub_rects(Rect2(t0, ya, t1 - t0, yb - ya), holes, rs)
			for r: Rect2 in rs:
				var a := wp(axis, r.position.x, r.position.y, fc)
				var bb := wp(axis, r.end.x, r.end.y, fc + s * float(st[2]))
				Kit.abox(G(st[3], ya), a, bb, Color.WHITE, 0)
		if cased and not ext:
			for h: Rect2 in holes:
				if h.position.x < t0 - 0.01 or h.end.x > t1 + 0.01:
					continue
				var g = G("panel", h.position.y + 0.5)
				var d: float = fc + s * 0.05
				Kit.abox(g, wp(axis, h.position.x - 0.13, h.position.y, fc), wp(axis, h.position.x, h.end.y + 0.14, d))
				Kit.abox(g, wp(axis, h.end.x, h.position.y, fc), wp(axis, h.end.x + 0.13, h.end.y + 0.14, d))
				Kit.abox(g, wp(axis, h.position.x - 0.13, h.end.y, fc), wp(axis, h.end.x + 0.13, h.end.y + 0.16, d + s * 0.02))
	# reveals: jambs, head, sill
	var rmat := "plaster" if ext else "panel"
	for h: Rect2 in holes:
		if h.position.x < t0 - 0.01 or h.end.x > t1 + 0.01:
			continue
		var ca := c - th * 0.5
		var cb := c + th * 0.5
		var g = G(rmat, h.position.y + 0.5)
		var tn := Vector3(1, 0, 0) if axis == "x" else Vector3(0, 0, 1)
		g.quad(wp(axis, h.position.x, h.position.y, ca), wp(axis, h.position.x, h.position.y, cb), wp(axis, h.position.x, h.end.y, cb), wp(axis, h.position.x, h.end.y, ca), tn, Color.WHITE, 1.2)
		g.quad(wp(axis, h.end.x, h.position.y, ca), wp(axis, h.end.x, h.position.y, cb), wp(axis, h.end.x, h.end.y, cb), wp(axis, h.end.x, h.end.y, ca), -tn, Color.WHITE, 1.2)
		g.quad(wp(axis, h.position.x, h.end.y, ca), wp(axis, h.end.x, h.end.y, ca), wp(axis, h.end.x, h.end.y, cb), wp(axis, h.position.x, h.end.y, cb), Vector3.DOWN, Color.WHITE, 1.2)
		if h.position.y > y0 + 0.02:
			g.quad(wp(axis, h.position.x, h.position.y, ca), wp(axis, h.end.x, h.position.y, ca), wp(axis, h.end.x, h.position.y, cb), wp(axis, h.position.x, h.position.y, cb), Vector3.UP, Color.WHITE, 1.2)


func _build_shell() -> void:
	# the shell, 25 cm inside the facade (whose walls are at x +-6.87, z -8.6 and 3.1)
	_wall("z", ZB, ZF, -6.74, 0.28, F0, C1, [], [1], true)
	_wall("z", ZB, ZF, 6.74, 0.28, F0, C1, [BREACH], [-1], true, false)
	_wall("x", X0 - 0.3, X1 + 0.3, -8.485, 0.27, F0, C1, [], [1], true)
	_wall("x", X0 - 0.3, X1 + 0.3, 2.985, 0.27, F0, C1, [DOOR, BALCONY], [-1], true)
	# the hall's side walls (both storeys), the cross walls between the side rooms
	_wall("z", ZB, ZF, -3.3, 0.2, F0, C1, [Rect2(1.0, F0, 1.7, 2.8), Rect2(0.4, F1, 1.8, 2.8)], [1, -1])
	_wall("z", ZB, ZF, 3.3, 0.2, F0, C1, [Rect2(0.4, F0, 1.8, 2.8), Rect2(-5.0, F0, 1.8, 2.8), Rect2(0.4, F1, 1.8, 2.8), LOCKED], [1, -1])
	_wall("x", X0, -3.4, -2.4, 0.2, F0, C1, [Rect2(-5.9, F0, 1.8, 2.8), Rect2(-5.9, F1, 1.8, 2.8)], [1, -1])
	_wall("x", 3.4, X1, -2.4, 0.2, C0, C1, [], [1, -1])
	# the breach: broken studs, splintered boards and brick round the hole
	var g = G("wood", F0)
	var rng := RandomNumberGenerator.new()
	rng.seed = 77
	for k in 9:
		var z := rng.randf_range(BREACH.position.x, BREACH.end.x)
		var top := rng.randf_range(BREACH.end.y - 0.6, BREACH.end.y + 0.1)
		Kit.obox(g, Transform3D(Basis(Vector3.RIGHT, rng.randf_range(-0.5, 0.5)) * Basis(Vector3.FORWARD, rng.randf_range(-0.2, 0.2)),
			Vector3(6.62 + rng.randf_range(0, 0.2), top, z)), Vector3(0.06, rng.randf_range(0.3, 0.8), 0.09))
	for k in 14:
		var p := Vector3(6.6 + rng.randf_range(-0.6, 0.4), F0 + 0.05, rng.randf_range(BREACH.position.x - 0.3, BREACH.end.x + 0.3))
		Kit.obox(G("stone", F0), Transform3D(Basis(Vector3.UP, rng.randf() * TAU) * Basis(Vector3.RIGHT, rng.randf_range(-0.4, 0.4)), p), Vector3(0.24, 0.1, 0.12) * rng.randf_range(0.8, 1.6))


# ---------------------------------------------------------------- floors and ceilings
## Walkable tops that meet other walkable tops go into one trimesh (floor_faces) so the capsule
## never snags on a seam between boxes; their boxes sit 3 cm lower, for thickness only.
var floor_faces := PackedVector3Array()


func _floor_quad(r: Rect2, y: float) -> void:
	var a := Vector3(r.position.x, y, r.position.y)
	var b := Vector3(r.end.x, y, r.position.y)
	var c := Vector3(r.end.x, y, r.end.y)
	var d := Vector3(r.position.x, y, r.end.y)
	floor_faces.append_array([a, b, c, a, c, d])


func _slab(r: Rect2, top: float, th: float, top_mat: String, bot_mat: String, holes: Array, col := true, smooth := false) -> void:
	var pieces := []
	sub_rects(r, holes, pieces)
	for q: Rect2 in pieces:
		var a := Vector3(q.position.x, top, q.position.y)
		var b := Vector3(q.end.x, top, q.position.y)
		var c := Vector3(q.end.x, top, q.end.y)
		var d := Vector3(q.position.x, top, q.end.y)
		if top_mat != "":
			G(top_mat, top).quad(a, b, c, d, Vector3.UP, Color.WHITE, 1.2)
		if bot_mat != "":
			var dn := Vector3(0, -th, 0)
			G(bot_mat, top - th).quad(a + dn, b + dn, c + dn, d + dn, Vector3.DOWN, Color.WHITE, 1.2)
		if col and smooth:
			_floor_quad(q, top)
			_col_box(Vector3(q.get_center().x, top - 0.03 - th * 0.5, q.get_center().y), Vector3(q.size.x, th, q.size.y))
		elif col:
			_col_box(Vector3(q.get_center().x, top - th * 0.5, q.get_center().y), Vector3(q.size.x, th, q.size.y))
	# hole rims: joists and floorboards snapped off
	var rng := RandomNumberGenerator.new()
	rng.seed = int(top * 100.0)
	for h: Rect2 in holes:
		if not r.intersects(h):
			continue
		var g = G("wood", top - 0.1)
		var y0 := top - th
		g.quad(Vector3(h.position.x, y0, h.position.y), Vector3(h.end.x, y0, h.position.y), Vector3(h.end.x, top, h.position.y), Vector3(h.position.x, top, h.position.y), Vector3(0, 0, 1), Color(0.6, 0.6, 0.6), 2.0)
		g.quad(Vector3(h.position.x, y0, h.end.y), Vector3(h.end.x, y0, h.end.y), Vector3(h.end.x, top, h.end.y), Vector3(h.position.x, top, h.end.y), Vector3(0, 0, -1), Color(0.6, 0.6, 0.6), 2.0)
		g.quad(Vector3(h.position.x, y0, h.position.y), Vector3(h.position.x, y0, h.end.y), Vector3(h.position.x, top, h.end.y), Vector3(h.position.x, top, h.position.y), Vector3(1, 0, 0), Color(0.6, 0.6, 0.6), 2.0)
		g.quad(Vector3(h.end.x, y0, h.position.y), Vector3(h.end.x, y0, h.end.y), Vector3(h.end.x, top, h.end.y), Vector3(h.end.x, top, h.position.y), Vector3(-1, 0, 0), Color(0.6, 0.6, 0.6), 2.0)
		for k in 7: # boards jutting into the hole, some hanging down
			var side := k % 4
			var len := rng.randf_range(0.25, 0.7)
			var droop := rng.randf_range(0.0, 0.9) if k % 3 == 0 else rng.randf_range(0.0, 0.15)
			var p: Vector3
			var dir: Vector3
			match side:
				0:
					p = Vector3(rng.randf_range(h.position.x + 0.1, h.end.x - 0.1), top - 0.03, h.position.y)
					dir = Vector3(0, -droop, 1)
				1:
					p = Vector3(rng.randf_range(h.position.x + 0.1, h.end.x - 0.1), top - 0.03, h.end.y)
					dir = Vector3(0, -droop, -1)
				2:
					p = Vector3(h.position.x, top - 0.03, rng.randf_range(h.position.y + 0.1, h.end.y - 0.1))
					dir = Vector3(1, -droop, 0)
				_:
					p = Vector3(h.end.x, top - 0.03, rng.randf_range(h.position.y + 0.1, h.end.y - 0.1))
					dir = Vector3(-1, -droop, 0)
			Kit.beam(G("floor_u" if top > F1 - 1.0 else "wood", top), p, p + dir.normalized() * len, 0.16, 0.035)


func _build_floors() -> void:
	# ground floor: one slab under everything (rotting boards; the hall and the pantry under water)
	_slab(ROOMS.grow(0.3), F0, 0.6, "floor", "", [])
	var w = G("water", F0)
	for r: Rect2 in [Rect2(-3.2, ZB, 6.4, ZF - ZB), Rect2(X0, ZB, 3.2, 5.95)]:
		w.quad(Vector3(r.position.x, WATER, r.position.y), Vector3(r.end.x, WATER, r.position.y), Vector3(r.end.x, WATER, r.end.y), Vector3(r.position.x, WATER, r.end.y), Vector3.UP, Color.WHITE, 0.8)
	# the upper slabs (their undersides are the ground floor's ceilings)
	_slab(Rect2(X0, ZB, 3.2, ZF - ZB), F1, F1 - C0, "floor_u", "plaster", [HOLE_FLOOR], true, true)
	_slab(Rect2(3.4, ZB, 3.2, ZF - ZB), F1, F1 - C0, "floor_u", "plaster", [], true, true)
	_slab(Rect2(-3.2, -1.3, 6.4, ZF + 1.3), F1, F1 - C0, "floor_u", "plaster", [], true, true)
	_slab(Rect2(1.4, ZB, 1.8, -1.3 - ZB), F1, F1 - C0, "floor_u", "plaster", [], true, true)
	# the doorways' thresholds join the trimesh too (the wall pieces under them sit lower)
	for d in [Rect2(-3.45, 0.3, 0.3, 2.0), Rect2(3.15, 0.3, 0.3, 2.0), Rect2(3.15, -5.5, 0.3, 2.0), Rect2(-6.0, -2.55, 2.0, 0.3), Rect2(-0.8, 2.75, 1.6, 0.5)]:
		_floor_quad(d, F1)
	# the upper ceiling, with the two holes the roof fell through (its top is the attic floor)
	_slab(ROOMS, C1 + 0.25, 0.25, "panel", "plaster", [HOLE_ROOF_HALL, HOLE_ROOF_BED], false)
	var pieces := []
	sub_rects(ROOMS.grow(0.3), [HOLE_ROOF_HALL, HOLE_ROOF_BED], pieces)
	for q: Rect2 in pieces:
		_col_box(Vector3(q.get_center().x, C1 + 0.4, q.get_center().y), Vector3(q.size.x, 0.6, q.size.y), cam_body)
	# broken rafters across the roof holes
	for h: Rect2 in [HOLE_ROOF_HALL, HOLE_ROOF_BED]:
		var g = G("panel", C1)
		Kit.beam(g, Vector3(h.position.x - 0.2, C1 + 0.6, h.position.y + 0.5), Vector3(h.end.x + 0.3, C1 + 1.1, h.position.y + 0.6), 0.14, 0.2)
		Kit.beam(g, Vector3(h.position.x + 0.4, C1 + 0.3, h.end.y + 0.2), Vector3(h.position.x + 0.9, C1 - 0.6, h.end.y - 0.7), 0.12, 0.16)
	# camera blockers under the gallery edges (the arm never swings up through a slab edge)
	_col_box(Vector3(0, F1 + 0.6, ZF + 0.15), Vector3(13.6, 0.4, 0.05), cam_body)


# ---------------------------------------------------------------- the grand staircase
func _build_stairs() -> void:
	var tw := Color(0.8, 0.78, 0.74)
	# flight 1: up the west wall of the hall, from the front (z 0.8) to the landing (z -6)
	var n1 := 19
	var za := 0.8
	var zb := -6.0
	for k in n1:
		var z0 := za + (zb - za) * k / n1
		var z1 := za + (zb - za) * (k + 1) / n1
		var y := F0 + (LAND - F0) * (k + 1) / n1
		var yp := F0 + (LAND - F0) * k / n1
		Kit.abox(G("wood", y), Vector3(-3.2, y - 0.05, z1), Vector3(-1.4, y, z0 + 0.03), tw * (0.92 + 0.08 * float(k % 2)), 0)
		G("panel", y).quad(Vector3(-3.2, yp, z0), Vector3(-1.4, yp, z0), Vector3(-1.4, y - 0.05, z0), Vector3(-3.2, y - 0.05, z0), Vector3(0, 0, 1), Color.WHITE, 4.0)
	# its open side: a panelled face down to the floor (the flight is solid under it)
	var g = G("panel", F0)
	var a: int = g.vert(Vector3(-1.4, F0, za), Vector3.RIGHT, Color.WHITE)
	var b: int = g.vert(Vector3(-1.4, F0, zb), Vector3.RIGHT, Color.WHITE)
	var c: int = g.vert(Vector3(-1.4, LAND, zb), Vector3.RIGHT, Color.WHITE)
	g.tri_i(a, b, c, Vector3.RIGHT)
	Kit.beam(G("wood", F0 + 2.0), Vector3(-1.38, F0 - 0.1, za + 0.1), Vector3(-1.38, LAND - 0.1, zb), 0.06, 0.28)
	# the landing (solid), its open face toward the hall
	Kit.abox(G("floor_u", LAND), Vector3(-3.2, LAND - 0.06, ZB), Vector3(-1.4, LAND, zb), Color.WHITE, 8)
	G("panel", LAND - 1.0).quad(Vector3(-1.4, F0, ZB), Vector3(-1.4, F0, zb), Vector3(-1.4, LAND, zb), Vector3(-1.4, LAND, ZB), Vector3.RIGHT, Color.WHITE, 1.2)
	_col_convex([Vector3(-3.2, F0 - 0.05, za + 0.1), Vector3(-1.4, F0 - 0.05, za + 0.1), Vector3(-3.2, LAND, zb), Vector3(-1.4, LAND, zb),
		Vector3(-3.2, F0 - 0.1, zb), Vector3(-1.4, F0 - 0.1, zb)])
	_col_aabb(Vector3(-3.2, F0 - 0.1, ZB), Vector3(-1.4, LAND, zb + 0.02))
	# flight 2: along the back wall, from the landing (x -1.4) up to the east gallery (x 1.4)
	var n2 := 9
	var z2a := ZB
	var z2b := -6.6
	for k in n2:
		var x0 := -1.4 + 2.8 * k / n2
		var x1 := -1.4 + 2.8 * (k + 1) / n2
		var y := LAND + (F1 - LAND) * (k + 1) / n2
		var yp := LAND + (F1 - LAND) * k / n2
		Kit.abox(G("wood", y), Vector3(x0 - 0.03, y - 0.05, z2a), Vector3(x1, y, z2b), tw * (0.92 + 0.08 * float(k % 2)), 0)
		G("panel", y).quad(Vector3(x0, yp, z2a), Vector3(x0, yp, z2b), Vector3(x0, y - 0.05, z2b), Vector3(x0, y - 0.05, z2a), Vector3(-1, 0, 0), Color.WHITE, 4.0)
	var u = G("plaster", LAND)
	u.quad(Vector3(-1.4, LAND - 0.35, z2a), Vector3(-1.4, LAND - 0.35, z2b), Vector3(1.4, F1 - 0.35, z2b), Vector3(1.4, F1 - 0.35, z2a), Vector3(0.52, -0.85, 0).normalized(), Color.WHITE, 1.2)
	G("panel", LAND).quad(Vector3(-1.4, LAND - 0.35, z2b), Vector3(1.4, F1 - 0.35, z2b), Vector3(1.4, F1, z2b), Vector3(-1.4, LAND, z2b), Vector3(0, 0, 1), Color.WHITE, 2.0)
	# (the ramp reaches the gallery's height a little early and runs on flat over its edge: no lip)
	_col_convex([Vector3(-1.5, LAND, z2a), Vector3(-1.5, LAND, z2b), Vector3(1.3, F1, z2a), Vector3(1.3, F1, z2b), Vector3(1.75, F1, z2a), Vector3(1.75, F1, z2b),
		Vector3(-1.5, LAND - 0.35, z2a), Vector3(-1.5, LAND - 0.35, z2b), Vector3(1.75, F1 - 0.35, z2a), Vector3(1.75, F1 - 0.35, z2b)])
	# balustrades (rail, balusters with gaps, newels) and their colliders
	_balustrade(Vector3(-1.42, F0, za), Vector3(-1.42, LAND, zb), true)
	_balustrade(Vector3(-1.42, LAND, zb), Vector3(-1.42, LAND, z2b), false)
	_balustrade(Vector3(-1.4, LAND, z2b + 0.06), Vector3(1.4, F1, z2b + 0.06), true)
	_balustrade(Vector3(1.42, F1, -6.6), Vector3(1.42, F1, -1.3), false)
	_balustrade(Vector3(-3.2, F1, -1.3), Vector3(1.42, F1, -1.3), false)
	_col_convex([Vector3(-1.48, F0 - 0.1, za + 0.1), Vector3(-1.36, F0 - 0.1, za + 0.1), Vector3(-1.48, F0 + 1.0, za + 0.1), Vector3(-1.36, F0 + 1.0, za + 0.1),
		Vector3(-1.48, LAND + 1.0, zb), Vector3(-1.36, LAND + 1.0, zb), Vector3(-1.48, F0 - 0.1, zb), Vector3(-1.36, F0 - 0.1, zb)])
	_col_aabb(Vector3(-1.48, LAND, z2b), Vector3(-1.36, LAND + 1.0, zb))
	_col_convex([Vector3(-1.4, LAND - 0.35, z2b), Vector3(-1.4, LAND - 0.35, z2b + 0.12), Vector3(-1.4, LAND + 1.0, z2b), Vector3(-1.4, LAND + 1.0, z2b + 0.12),
		Vector3(1.4, F1 + 1.0, z2b), Vector3(1.4, F1 + 1.0, z2b + 0.12), Vector3(1.4, F1 - 0.35, z2b), Vector3(1.4, F1 - 0.35, z2b + 0.12)])
	_col_aabb(Vector3(1.36, F1, -6.6), Vector3(1.48, F1 + 1.0, -1.3))
	_col_aabb(Vector3(-3.2, F1, -1.36), Vector3(1.48, F1 + 1.0, -1.24))


## A balustrade from a to b (floor level at each end): newel posts, a rail 0.95 up, balusters.
func _balustrade(a: Vector3, b: Vector3, newels: bool) -> void:
	var g = G("wood", a.y + 0.5)
	var gp = G("panel", a.y + 0.5)
	var h := Vector3(0, 0.95, 0)
	Kit.beam(g, a + h, b + h, 0.09, 0.07)
	Kit.beam(gp, a + Vector3(0, 0.08, 0), b + Vector3(0, 0.08, 0), 0.07, 0.05)
	var len := Vector2(b.x - a.x, b.z - a.z).length()
	var n := int(len / 0.22)
	for k in range(1, n):
		var t := float(k) / n
		var p := a.lerp(b, t)
		if _rng.randf() < 0.12:
			if _rng.randf() < 0.5: # a snapped baluster lying on the stair
				Kit.obox(gp, Transform3D(Basis(Vector3.UP, _rng.randf() * TAU) * Basis(Vector3.RIGHT, PI * 0.5), p + Vector3(0, 0.12, 0.2)), Vector3(0.04, 0.85, 0.04))
			continue
		Kit.obox(gp, Transform3D(Basis(), p + Vector3(0, 0.5, 0)), Vector3(0.04, 0.86, 0.04))
	if newels:
		for p in [a, b]:
			Kit.obox(g, Transform3D(Basis(), p + Vector3(0, 0.6, 0)), Vector3(0.16, 1.2, 0.16))
			Kit.obox(g, Transform3D(Basis(), p + Vector3(0, 1.24, 0)), Vector3(0.22, 0.08, 0.22))


# ---------------------------------------------------------------- the porch, steps, breach ramp
func _build_exterior() -> void:
	var y0 := -0.4
	# the porch deck (the facade's floor is at ~1.12-1.22) and the front steps
	_col_aabb(Vector3(-6.95, y0, 3.0), Vector3(6.95, 1.15, 7.75))
	_col_convex([Vector3(-2.55, 1.15, 7.7), Vector3(0.55, 1.15, 7.7), Vector3(-2.55, -0.12, 9.8), Vector3(0.55, -0.12, 9.8),
		Vector3(-2.55, y0, 7.7), Vector3(0.55, y0, 7.7), Vector3(-2.55, y0, 9.8), Vector3(0.55, y0, 9.8)])
	# the columns (one of the six fell long ago), the gallery deck above, its balustrade
	for x in [-6.35, -3.8, 1.35, 3.95, 6.55]:
		_cyl_col(Vector3(x, 1.1, 7.25), 0.36, 4.4)
		if x != 1.35:
			_cyl_col(Vector3(x, F1, 7.25), 0.33, 1.2)
	_col_aabb(Vector3(-6.95, 5.48, 3.0), Vector3(6.95, F1 - 0.03, 7.55))
	_floor_quad(Rect2(-6.95, 3.0, 13.9, 4.55), F1)
	_col_aabb(Vector3(-6.95, F1, 7.15), Vector3(6.95, F1 + 1.05, 7.5))
	for sx in [-1.0, 1.0]:
		_col_aabb(Vector3(sx * 6.95 - 0.15, F1, 3.0), Vector3(sx * 6.95 + 0.15, F1 + 1.05, 7.5))
	# the shell's plinth below the floor (outside the walls), so nothing slips under the house
	_col_aabb(Vector3(-6.95, y0, -8.65), Vector3(6.95, F0 - 0.5, 3.1))
	# the breach: a rubble ramp from the lawn up to the dining room's floor
	_col_convex([Vector3(6.3, F0, -7.0), Vector3(6.3, F0, -5.0), Vector3(7.05, F0, -7.0), Vector3(7.05, F0, -5.0), Vector3(9.8, -0.12, -7.3), Vector3(9.8, -0.12, -4.7),
		Vector3(6.3, y0, -7.0), Vector3(6.3, y0, -5.0), Vector3(9.8, y0, -7.3), Vector3(9.8, y0, -4.7)])
	var rng := RandomNumberGenerator.new()
	rng.seed = 404
	for k in 26:
		var t := rng.randf()
		var x := lerpf(6.7, 9.5, t)
		var y := lerpf(F0, -0.1, t) - 0.08
		var p := Vector3(x, y, rng.randf_range(-7.2, -4.8))
		var mat := "stone" if k % 3 != 0 else "wood"
		var s := Vector3(0.35, 0.16, 0.22) * rng.randf_range(0.8, 1.9) if mat == "stone" else Vector3(0.12, 0.05, rng.randf_range(0.8, 1.6))
		Kit.obox(G(mat, 0.0, "x"), Transform3D(Basis(Vector3.UP, rng.randf() * TAU) * Basis(Vector3.RIGHT, rng.randf_range(-0.35, 0.35)), p), s)
	# the front door: one leaf swung in against the wall, the other hanging off its top hinge
	var gd = G("panel", 0.0, "x")
	Kit.obox(gd, Transform3D(Basis(Vector3.UP, -1.75), Vector3(-0.95, F0 + 1.6, 2.85) + Basis(Vector3.UP, -1.75) * Vector3(0.47, 0, 0)), Vector3(0.94, 3.15, 0.07))
	Kit.obox(gd, Transform3D(Basis(Vector3.UP, 1.2) * Basis(Vector3.FORWARD, 0.35), Vector3(0.95, F0 + 1.5, 2.85) + Basis(Vector3.UP, 1.2) * Vector3(-0.5, 0, 0)), Vector3(0.94, 3.15, 0.07))
	# a lantern on the porch by the door
	_lantern(Vector3(1.4, 1.16, 3.6), "x")


# ---------------------------------------------------------------- the rooms
func _build_rooms() -> void:
	_build_windows()
	_hall()
	_parlour()
	_dining()
	_pantry()
	_upstairs()


func _build_windows() -> void:
	for w in _windows():
		var c: Vector3 = w[0]
		var n: Vector3 = w[1]
		var hw: float = w[2] * 0.5
		var y0: float = w[3]
		var y1: float = w[4]
		var side := Vector3.UP.cross(n).normalized()
		var f := c + n * 0.012
		var g = G("glass", c.y)
		Kit.uv_quad(g, Vector3(f.x, y0, f.z) - side * hw, Vector3(f.x, y0, f.z) + side * hw, Vector3(f.x, y1, f.z) + side * hw, Vector3(f.x, y1, f.z) - side * hw, n, Rect2(0, 0, 1, 1))
		var fr = G("wood", c.y)
		var base := Vector3(c.x, 0, c.z) + n * 0.04
		for s in [-1.0, 1.0]:
			Kit.obox(fr, Transform3D(Basis(side, Vector3.UP, n), base + side * s * (hw + 0.05) + Vector3(0, (y0 + y1) * 0.5, 0)), Vector3(0.1, y1 - y0 + 0.2, 0.08))
		Kit.obox(fr, Transform3D(Basis(side, Vector3.UP, n), base + Vector3(0, y1 + 0.06, 0)), Vector3(w[2] + 0.3, 0.12, 0.1))
		Kit.obox(fr, Transform3D(Basis(side, Vector3.UP, n), base + n * 0.06 + Vector3(0, y0 - 0.04, 0)), Vector3(w[2] + 0.35, 0.07, 0.22))
		Kit.obox(fr, Transform3D(Basis(side, Vector3.UP, n), base + Vector3(0, (y0 + y1) * 0.5, 0)), Vector3(0.05, y1 - y0, 0.05))
		# interior shutters, one half-closed, one hanging askew
		var sh = G("panel", c.y)
		var hinge := base + side * (hw + 0.05) + Vector3(0, (y0 + y1) * 0.5, 0)
		var a := 0.5 + _rng.randf() * 0.9
		Kit.obox(sh, Transform3D(Basis(Vector3.UP, a) * Basis(side, Vector3.UP, n), hinge + (Basis(Vector3.UP, a) * -side) * 0.0 + n * 0.25 * sin(a) - side * 0.28 * cos(a)), Vector3(0.55, y1 - y0, 0.04))


func _lantern(p: Vector3, band := "", halo := true) -> void:
	var gi = G("iron", p.y, band)
	Kit.abox(gi, p + Vector3(-0.13, 0, -0.13), p + Vector3(0.13, 0.04, 0.13))
	for s in [Vector3(-0.11, 0, -0.11), Vector3(0.11, 0, -0.11), Vector3(0.11, 0, 0.11), Vector3(-0.11, 0, 0.11)]:
		Kit.abox(gi, p + s + Vector3(-0.012, 0.04, -0.012), p + s + Vector3(0.012, 0.36, 0.012))
	Kit.cyl(gi, p + Vector3(0, 0.36, 0), 0.16, 0.02, 0.14, 4)
	Kit.beam(gi, p + Vector3(0, 0.5, 0), p + Vector3(0, 0.62, 0), 0.02, 0.02)
	Kit.abox(G("lamp", p.y, band), p + Vector3(-0.07, 0.06, -0.07), p + Vector3(0.07, 0.3, 0.07))
	if halo:
		halo_xfs.append(Transform3D(Basis().scaled(Vector3.ONE * 1.3), p + Vector3(0, 0.2, 0)))


## A gilt-framed portrait on a wall face (k: which of the four), size w x h, tilted by `lean`.
func _portrait(c: Vector3, n: Vector3, w: float, h: float, k: int, lean := 0.0) -> void:
	var side := Vector3.UP.cross(n).normalized()
	var up := Vector3.UP.rotated(n, lean)
	side = side.rotated(n, lean)
	var f := c + n * 0.05
	Kit.uv_quad(G("portrait", c.y), f - side * w * 0.5 - up * h * 0.5, f + side * w * 0.5 - up * h * 0.5, f + side * w * 0.5 + up * h * 0.5, f - side * w * 0.5 + up * h * 0.5, n, Rect2(k * 0.25, 0, 0.25, 1))
	Kit.obox(G("brass", c.y), Transform3D(Basis(side, up, n), c + n * 0.02), Vector3(w + 0.1, h + 0.1, 0.05), Color.WHITE, 16)


## A chandelier: brass ring, arms with candle cups, crystal drops. xf: its centre and tilt.
func _chandelier(xf: Transform3D, r: float) -> void:
	var gb = G("brass", xf.origin.y)
	var gc = G("crystal", xf.origin.y)
	var segs := 10
	for k in segs:
		var a0 := TAU * k / segs
		var a1 := TAU * (k + 1) / segs
		Kit.beam(gb, xf * Vector3(cos(a0) * r, 0, sin(a0) * r), xf * Vector3(cos(a1) * r, 0, sin(a1) * r), 0.05, 0.05)
		if k % 2 == 0:
			var tip := Vector3(cos(a0) * r * 1.35, 0.25, sin(a0) * r * 1.35)
			Kit.beam(gb, xf * Vector3(cos(a0) * r, 0, sin(a0) * r), xf * tip, 0.03, 0.03)
			Kit.cyl(gb, xf * tip, 0.05, 0.06, 0.05, 6, Color.WHITE, xf.basis)
		Kit.obox(gc, Transform3D(xf.basis, xf * Vector3(cos(a0) * r, -0.12, sin(a0) * r)), Vector3(0.04, 0.16, 0.04))
	Kit.cyl(gb, xf * Vector3(0, -0.25, 0), 0.08, 0.14, 0.5, 8, Color.WHITE, xf.basis)
	for k in 4:
		var a := TAU * k / 4.0 + 0.4
		Kit.beam(gb, xf * Vector3(0, 0.25, 0), xf * Vector3(cos(a) * r, 0, sin(a) * r), 0.025, 0.025)


func _chair(p: Vector3, yaw: float, topple := 0.0, roll := 0.0) -> void:
	var b := Basis(Vector3.UP, yaw) * Basis(Vector3.RIGHT, topple) * Basis(Vector3.FORWARD, roll)
	var o := p
	if topple != 0.0 or roll != 0.0:
		o += Vector3(0, 0.22, 0)
	var g = G("panel", p.y)
	var xf := Transform3D(b, o)
	Kit.obox(g, xf * Transform3D(Basis(), Vector3(0, 0.46, 0)), Vector3(0.46, 0.06, 0.46))
	Kit.obox(G("velvet", p.y), xf * Transform3D(Basis(), Vector3(0, 0.5, 0)), Vector3(0.4, 0.04, 0.4))
	for s in [Vector3(-0.2, 0.22, -0.2), Vector3(0.2, 0.22, -0.2), Vector3(0.2, 0.22, 0.2), Vector3(-0.2, 0.22, 0.2)]:
		Kit.obox(g, xf * Transform3D(Basis(), s), Vector3(0.05, 0.44, 0.05))
	Kit.obox(g, xf * Transform3D(Basis(), Vector3(0, 0.95, -0.21)), Vector3(0.44, 0.9, 0.05))


func _table(mn: Vector3, mx: Vector3, mat := "panel", col := true) -> void:
	var g = G(mat, mn.y)
	Kit.abox(g, Vector3(mn.x, mx.y - 0.05, mn.z), mx)
	for p in [Vector3(mn.x + 0.06, 0, mn.z + 0.06), Vector3(mx.x - 0.06, 0, mn.z + 0.06), Vector3(mx.x - 0.06, 0, mx.z - 0.06), Vector3(mn.x + 0.06, 0, mx.z - 0.06)]:
		Kit.abox(g, Vector3(p.x - 0.04, mn.y, p.z - 0.04), Vector3(p.x + 0.04, mx.y - 0.05, p.z + 0.04))
	if col:
		_col_aabb(mn, mx)


func _hall() -> void:
	var y := F0
	# the console table, the grandfather clock, the floor lantern, a sodden runner
	_table(Vector3(2.75, y, -2.6), Vector3(3.2, y + 0.84, -0.0))
	var g = G("panel", y)
	Kit.abox(g, Vector3(2.1, y, 2.38), Vector3(2.7, y + 2.25, 2.85))
	Kit.abox(G("brass", y), Vector3(2.25, y + 1.55, 2.36), Vector3(2.55, y + 1.85, 2.38))
	_col_aabb(Vector3(2.1, y, 2.38), Vector3(2.7, y + 2.25, 2.85))
	_lantern(Vector3(1.3, y + 0.02, 2.2), "", false)
	Kit.abox(G("velvet", y), Vector3(-0.8, y + 0.005, -6.2), Vector3(0.8, y + 0.02, 2.4), Color(0.6, 0.5, 0.5), 8)
	# the hall chandelier, high in the stairwell, hanging crooked in the moon shaft
	_chandelier(Transform3D(Basis(Vector3.FORWARD, 0.12), Vector3(-0.1, C1 - 2.6, -4.2)), 0.7)
	Kit.beam(G("iron", C1), Vector3(-0.1, C1, -4.2), Vector3(-0.1, C1 - 2.35, -4.2), 0.03, 0.03)
	# portraits: the old master above the landing, two along the hall, one fallen in the water
	_portrait(Vector3(-2.3, F1 + 1.6, ZB), Vector3(0, 0, 1), 1.1, 1.9, 0, 0.03)
	_portrait(Vector3(3.2, F0 + 2.3, -1.3), Vector3(-1, 0, 0), 0.8, 1.35, 2, -0.06)
	_portrait(Vector3(3.2, F1 + 1.8, -6.9), Vector3(-1, 0, 0), 0.8, 1.35, 3, 0.0)
	var fp := Transform3D(Basis(Vector3.UP, 0.3) * Basis(Vector3.RIGHT, -1.25), Vector3(1.6, y + 0.35, -6.4))
	Kit.uv_quad(G("portrait", y), fp * Vector3(-0.4, -0.65, 0.03), fp * Vector3(0.4, -0.65, 0.03), fp * Vector3(0.4, 0.65, 0.03), fp * Vector3(-0.4, 0.65, 0.03), fp.basis.z, Rect2(0.5, 0, 0.25, 1))
	Kit.obox(G("brass", y), fp, Vector3(0.9, 1.4, 0.05))
	# debris floating in the water
	var rng := RandomNumberGenerator.new()
	rng.seed = 12
	for k in 10:
		var p := Vector3(rng.randf_range(-1.2, 3.0), WATER + 0.01, rng.randf_range(-8.0, 2.4))
		Kit.obox(G("wood", y), Transform3D(Basis(Vector3.UP, rng.randf() * TAU), p), Vector3(rng.randf_range(0.4, 1.4), 0.04, 0.14))


func _parlour() -> void:
	var y := F0
	# the fireplace on the west wall: limestone surround, black firebox, embers, the mantel
	var s = G("stone", y)
	Kit.abox(s, Vector3(-6.6, y, -1.9), Vector3(-6.15, y + 1.3, -1.45))
	Kit.abox(s, Vector3(-6.6, y, -0.35), Vector3(-6.15, y + 1.3, 0.1))
	Kit.abox(s, Vector3(-6.6, y + 1.0, -1.45), Vector3(-6.15, y + 1.3, -0.35))
	Kit.abox(s, Vector3(-6.62, y + 1.3, -2.05), Vector3(-6.0, y + 1.4, 0.25))
	Kit.abox(s, Vector3(-6.6, y, -2.0), Vector3(-5.6, y + 0.04, 0.2), Color(0.6, 0.6, 0.6), 8)
	G("void", y).quad(Vector3(-6.55, y, -1.45), Vector3(-6.55, y, -0.35), Vector3(-6.55, y + 1.0, -0.35), Vector3(-6.55, y + 1.0, -1.45), Vector3.RIGHT)
	for k in 6:
		Kit.obox(G("ember", y), Transform3D(Basis(Vector3.UP, k * 1.1), Vector3(-6.35 + (k % 3) * 0.06, y + 0.06, -1.15 + k * 0.1)), Vector3(0.3, 0.06, 0.07))
	_col_aabb(Vector3(-6.6, y, -2.05), Vector3(-6.0, y + 1.4, 0.25))
	_portrait(Vector3(X0, y + 2.4, -0.9), Vector3(1, 0, 0), 0.8, 1.35, 3, 0.04)
	# chairs, a sofa, the fallen chandelier
	var v = G("velvet", y)
	Kit.abox(v, Vector3(-4.0, y + 0.1, -2.0), Vector3(-3.42, y + 0.55, 0.5))
	Kit.abox(v, Vector3(-3.62, y + 0.55, -2.0), Vector3(-3.42, y + 1.1, 0.5))
	Kit.abox(G("panel", y), Vector3(-4.02, y, -2.02), Vector3(-3.4, y + 0.12, 0.52))
	_col_aabb(Vector3(-4.0, y, -2.0), Vector3(-3.4, y + 0.6, 0.5))
	for c in [[Vector3(-5.2, y, -0.2), 1.2, 0.0], [Vector3(-4.5, y, 1.5), 2.6, 1.45]]:
		var p: Vector3 = c[0]
		var b := Basis(Vector3.UP, c[1]) * Basis(Vector3.RIGHT, c[2])
		var off := Vector3(0, 0.3 if c[2] != 0.0 else 0.0, 0)
		Kit.obox(v, Transform3D(b, p + off + b * Vector3(0, 0.3, 0)), Vector3(0.75, 0.4, 0.7))
		Kit.obox(v, Transform3D(b, p + off + b * Vector3(0, 0.75, -0.3)), Vector3(0.75, 0.6, 0.15))
	_chandelier(Transform3D(Basis(Vector3.FORWARD, 0.45) * Basis(Vector3.RIGHT, 0.2), Vector3(-5.0, y + 0.3, 0.7)), 0.55)
	Kit.beam(G("iron", C0), Vector3(-5.0, C0, 0.7), Vector3(-5.05, C0 - 1.1, 0.75), 0.03, 0.03)
	Kit.abox(G("velvet", y), Vector3(-6.0, y + 0.005, -1.8), Vector3(-4.0, y + 0.02, 2.0), Color(0.55, 0.45, 0.45), 8)


func _dining() -> void:
	var y := F0
	# the long table, the chandelier crashed through its middle
	_table(Vector3(4.55, y, -6.2), Vector3(5.45, y + 0.78, 0.4))
	_chandelier(Transform3D(Basis(Vector3.RIGHT, 0.3) * Basis(Vector3.FORWARD, -0.2), Vector3(5.0, y + 0.9, -2.8)), 0.6)
	Kit.beam(G("iron", C0), Vector3(5.0, C0, -2.8), Vector3(5.1, y + 2.6, -2.7), 0.03, 0.03)
	var g = G("linen", y)
	Kit.abox(g, Vector3(4.5, y + 0.78, -6.25), Vector3(5.5, y + 0.8, 0.45), Color(0.7, 0.68, 0.6), 0)
	for k in 6: # plates, a few goblets
		var p := Vector3(4.78 + (k % 2) * 0.44, y + 0.81, -5.4 + k * 0.95)
		Kit.cyl(G("crystal", y), p, 0.12, 0.13, 0.015, 8)
		if k % 2 == 0:
			Kit.cyl(G("brass", y), p + Vector3(0.18, 0, 0.1), 0.03, 0.035, 0.16, 6)
	for z in [-0.6, -4.9]: # candelabras
		var cp := Vector3(5.0, y + 0.8, z)
		Kit.cyl(G("brass", y), cp, 0.09, 0.03, 0.4, 6, Color.WHITE, Basis(), false)
		Kit.beam(G("brass", y), cp + Vector3(-0.2, 0.35, 0), cp + Vector3(0.2, 0.35, 0), 0.025, 0.025)
	# chairs: four a side, three knocked over
	for k in 4:
		var z := -5.4 + k * 1.55
		_chair(Vector3(4.18, y, z), PI * 0.5, 1.4 if k == 1 else 0.0)
		_chair(Vector3(5.82, y, z), -PI * 0.5, 0.0, 1.5 if k == 2 else 0.0)
	_chair(Vector3(5.0, y, 0.95), PI, 0.0)
	_chair(Vector3(4.6, y, -6.85), 0.4, 0.0, -1.5)
	# the sideboard and the matriarch above it (her eyes gouged out)
	Kit.abox(G("panel", y), Vector3(4.15, y, ZB), Vector3(5.85, y + 0.95, ZB + 0.5))
	_col_aabb(Vector3(4.15, y, ZB), Vector3(5.85, y + 0.95, ZB + 0.5))
	_portrait(Vector3(5.0, y + 2.6, ZB), Vector3(0, 0, 1), 1.2, 2.0, 1, 0.0)
	_portrait(Vector3(X1, y + 2.4, -2.4), Vector3(-1, 0, 0), 0.7, 1.2, 0, 0.08)


func _pantry() -> void:
	var y := F0
	var g = G("wood", y)
	for k in 4: # shelves along the west wall, jars
		var sy := y + 0.4 + k * 0.5
		Kit.abox(g, Vector3(-6.6, sy, -8.2), Vector3(-6.2, sy + 0.04, -3.0))
		for j in 8:
			if (j + k) % 3 == 0:
				continue
			Kit.cyl(G("crystal", y), Vector3(-6.4, sy + 0.04, -7.9 + j * 0.62), 0.07, 0.06, 0.18 + 0.05 * (j % 2), 6)
	for z in [-8.2, -3.0]:
		Kit.abox(g, Vector3(-6.6, y, z - 0.03), Vector3(-6.2, y + 2.3, z + 0.03))
	_col_aabb(Vector3(-6.6, y, -8.2), Vector3(-6.2, y + 2.3, -3.0))
	# what came down through the hole: boards, plaster, a broken bed frame
	var rng := RandomNumberGenerator.new()
	rng.seed = 31
	for k in 12:
		var p := Vector3(rng.randf_range(-5.8, -4.0), y + 0.1, rng.randf_range(-6.9, -4.7))
		Kit.obox(G("floor_u" if k % 2 == 0 else "plaster", y), Transform3D(Basis(Vector3.UP, rng.randf() * TAU) * Basis(Vector3.RIGHT, rng.randf_range(-0.7, 0.7)), p), Vector3(rng.randf_range(0.5, 1.4), 0.04, 0.16))
	Kit.abox(G("panel", y), Vector3(-4.2, y, -8.2), Vector3(-3.6, y + 0.7, -7.5))
	_col_aabb(Vector3(-4.2, y, -8.2), Vector3(-3.6, y + 0.7, -7.5))


func _bed(mn: Vector3, mx: Vector3, posts := true, broken := false) -> void:
	var y := mn.y
	var g = G("panel", y)
	Kit.abox(g, Vector3(mn.x, y + 0.25, mn.z), Vector3(mx.x, y + 0.5, mx.z))
	Kit.abox(G("linen", y), Vector3(mn.x + 0.05, y + 0.5, mn.z + 0.05), Vector3(mx.x - 0.05, y + 0.68, mx.z - 0.05), Color(0.7, 0.66, 0.58), 8)
	if posts:
		for p in [Vector3(mn.x, 0, mn.z), Vector3(mx.x, 0, mn.z), Vector3(mx.x, 0, mx.z), Vector3(mn.x, 0, mx.z)]:
			var h := 2.4 if not broken else 1.2
			Kit.abox(g, Vector3(p.x - 0.05, y, p.z - 0.05), Vector3(p.x + 0.05, y + h, p.z + 0.05))
		if not broken: # the canopy, rotted through and sagging
			var c = G("linen", y + 2.4)
			var cy := y + 2.38
			Kit.beam(c, Vector3(mn.x, cy, mn.z), Vector3(mx.x, cy - 0.25, mn.z + (mx.z - mn.z) * 0.4), 0.9, 0.02)
			Kit.beam(c, Vector3(mn.x, cy - 0.1, mx.z), Vector3(mn.x + 0.1, y + 1.2, mx.z + 0.05), 0.5, 0.02)
	_col_aabb(Vector3(mn.x, y, mn.z), Vector3(mx.x, y + 0.65, mx.z))


func _upstairs() -> void:
	var y := F1
	# the gallery: a side table with candles, a bench, portraits, the lantern on the east wall
	_table(Vector3(-2.95, y, 2.1), Vector3(-2.25, y + 0.8, 2.6))
	Kit.abox(G("velvet", y), Vector3(1.6, y + 0.35, 2.4), Vector3(2.9, y + 0.48, 2.8))
	Kit.abox(G("panel", y), Vector3(1.6, y, 2.4), Vector3(2.9, y + 0.35, 2.8))
	_portrait(Vector3(-3.2, y + 1.9, -0.45), Vector3(1, 0, 0), 0.6, 1.0, 2, -0.1)
	_lantern(Vector3(3.0, y + 1.8, -2.4))
	Kit.abox(G("iron", y), Vector3(3.05, y + 2.4, -2.45), Vector3(3.2, y + 2.45, -2.35))
	# bedroom 1: the four-poster, a nightstand, the wardrobe, the vanity mirror
	_bed(Vector3(-6.55, y, -0.6), Vector3(-4.75, y, 1.6))
	_table(Vector3(-6.5, y, -1.7), Vector3(-6.0, y + 0.6, -1.1))
	Kit.abox(G("panel", y), Vector3(-6.4, y, 2.3), Vector3(-5.2, y + 2.3, 2.85))
	_col_aabb(Vector3(-6.4, y, 2.3), Vector3(-5.2, y + 2.3, 2.85))
	_table(Vector3(-3.9, y, -1.9), Vector3(-3.4, y + 0.75, -0.9))
	G("mirror", y + 1.3).quad(Vector3(-3.41, y + 0.95, -1.8), Vector3(-3.41, y + 0.95, -1.0), Vector3(-3.41, y + 1.9, -1.0), Vector3(-3.41, y + 1.9, -1.8), Vector3(-1, 0, 0))
	# bedroom 2: the broken bed by the hole
	_bed(Vector3(-6.55, y, -8.3), Vector3(-5.0, y, -7.0), true, true)
	_portrait(Vector3(X0, y + 1.9, -3.6), Vector3(1, 0, 0), 0.6, 1.0, 1, 0.5)
	# the study: desk, chair, bookshelves, a globe
	_table(Vector3(4.4, y, 0.8), Vector3(5.8, y + 0.78, 1.6))
	Kit.abox(G("linen", y), Vector3(4.6, y + 0.78, 0.9), Vector3(5.2, y + 0.79, 1.3), Color(0.8, 0.75, 0.6), 8)
	_chair(Vector3(5.1, y, 0.35), 0.0)
	for sh in [[Vector3(6.2, y, -2.2), Vector3(6.6, y, 0.4), Vector3(-1, 0, 0)], [Vector3(3.5, y, -2.3), Vector3(5.6, y, -2.0), Vector3(0, 0, 1)]]:
		var mn: Vector3 = sh[0]
		var mx: Vector3 = sh[1]
		var n: Vector3 = sh[2]
		Kit.abox(G("panel", y), mn, mx + Vector3(0, 2.4, 0))
		_col_aabb(mn, mx + Vector3(0, 2.4, 0))
		for k in 4:
			var ry := y + 0.2 + k * 0.55
			if n.x != 0.0:
				Kit.uv_quad(G("books", y), Vector3(mn.x - 0.005, ry, mx.z), Vector3(mn.x - 0.005, ry, mn.z), Vector3(mn.x - 0.005, ry + 0.48, mn.z), Vector3(mn.x - 0.005, ry + 0.48, mx.z), n, Rect2(0, 0.5 * (k % 2), 1, 0.5))
			else:
				Kit.uv_quad(G("books", y), Vector3(mn.x, ry, mx.z + 0.005), Vector3(mx.x, ry, mx.z + 0.005), Vector3(mx.x, ry + 0.48, mx.z + 0.005), Vector3(mn.x, ry + 0.48, mx.z + 0.005), n, Rect2(0, 0.5 * (k % 2), 1, 0.5))
	Kit.cyl(G("brass", y), Vector3(3.9, y, 1.9), 0.05, 0.05, 0.8, 6)
	Kit.cyl(G("wood", y), Vector3(3.9, y + 0.8, 1.9), 0.28, 0.28, 0.5, 10)
	_portrait(Vector3(4.8, y + 2.0, ZF), Vector3(0, 0, -1), 0.6, 1.0, 3, 0.0)
	# the master bedroom: the bed under a dust sheet, the shrine of candles round her portrait
	_bed(Vector3(4.5, y, -8.3), Vector3(6.5, y, -6.4))
	Kit.abox(G("linen", y), Vector3(4.4, y + 0.3, -8.35), Vector3(6.6, y + 1.0, -6.3), Color(0.85, 0.82, 0.75), 8)
	_portrait(Vector3(X1, y + 1.5, -4.5), Vector3(-1, 0, 0), 0.9, 1.5, 1, 0.0)
	Kit.abox(G("panel", y), Vector3(6.0, y, -5.3), Vector3(6.6, y + 0.4, -3.7))
	_col_aabb(Vector3(6.0, y, -5.3), Vector3(6.6, y + 0.4, -3.7))
	# a word written on the wall in old blood above the shrine
	Kit.abox(G("velvet", y), Vector3(6.58, y + 2.5, -5.4), Vector3(6.59, y + 2.56, -3.6), Color(0.3, 0.02, 0.02), 0)


# ---------------------------------------------------------------- candles
func _build_candles() -> void:
	var body := CylinderMesh.new()
	body.top_radius = 0.04
	body.bottom_radius = 0.043
	body.height = 0.3
	body.radial_segments = 6
	body.rings = 1
	var q := QuadMesh.new()
	q.size = Vector2(1, 1)
	var shifted: Array = []
	for xf: Transform3D in candle_xfs:
		shifted.append(Transform3D(xf.basis, xf.origin + xf.basis * Vector3(0, 0.15, 0)))
	_mm("Candles", body, mats["wax"], shifted)
	_mm("Flames", q, mats["flame"], candle_xfs)
	_mm("Halos", q, mats["halo"], halo_xfs)


func _mm(nm: String, mesh: Mesh, mat: Material, xfs: Array) -> void:
	if xfs.is_empty():
		return
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = mesh
	mm.instance_count = xfs.size()
	var aabb := AABB()
	for k in xfs.size():
		mm.set_instance_transform(k, xfs[k])
		var o: Vector3 = (xfs[k] as Transform3D).origin
		aabb = AABB(o, Vector3.ZERO) if k == 0 else aabb.expand(o)
	mm.custom_aabb = aabb.grow(1.0)
	var mmi := MultiMeshInstance3D.new()
	mmi.name = nm
	mmi.multimesh = mm
	mmi.material_override = mat
	mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	interior.add_child(mmi)
	budget_meshes += 1


# ---------------------------------------------------------------- chests, the key, the locked door
func _chest_mesh(xf: Transform3D, size: Vector3, lid: bool, reliquary: bool) -> Array:
	# built in the chest's own frame, with the baked light moved into that frame
	var local_bake := []
	var inv := xf.affine_inverse()
	for L in bake:
		local_bake.append([inv * (L[0] as Vector3), L[1], L[2]])
	var gw = UC.Geo.new(local_bake)
	var gi = UC.Geo.new(local_bake)
	gw.ambient = Color(0.05, 0.05, 0.06)
	gi.ambient = gw.ambient
	var wood := Color(0.55, 0.4, 0.35) if not reliquary else Color(0.35, 0.12, 0.1)
	if not lid:
		Kit.abox(gw, Vector3(-size.x * 0.5, 0, -size.z * 0.5), Vector3(size.x * 0.5, size.y, size.z * 0.5), wood, 0)
		for x in [-size.x * 0.32, size.x * 0.32]:
			Kit.abox(gi, Vector3(x - 0.04, -0.005, -size.z * 0.5 - 0.01), Vector3(x + 0.04, size.y, size.z * 0.5 + 0.01))
		Kit.abox(gi, Vector3(-0.07, size.y - 0.16, size.z * 0.5), Vector3(0.07, size.y - 0.02, size.z * 0.5 + 0.03))
	else: # lid: hinged at its back edge (origin), extends along +z
		Kit.abox(gw, Vector3(-size.x * 0.5 - 0.02, 0, 0), Vector3(size.x * 0.5 + 0.02, 0.12, size.z + 0.03), wood, 0)
		Kit.cyl(gw, Vector3(-size.x * 0.5 - 0.02, 0.12, size.z * 0.5), size.z * 0.5, size.z * 0.5, size.x + 0.04, 8, wood, Basis(Vector3.FORWARD, PI * 0.5), false)
		for x in [-size.x * 0.32, size.x * 0.32]:
			Kit.abox(gi, Vector3(x - 0.045, -0.005, -0.01), Vector3(x + 0.045, 0.13 + size.z * 0.5, size.z + 0.045))
	var out := []
	for pair in [[gw, mats["panel"] if not reliquary else mats["velvet"]], [gi, mats["brass"] if reliquary else mats["iron"]]]:
		var g = pair[0]
		if g.idx.is_empty():
			continue
		var mi := MeshInstance3D.new()
		mi.mesh = g.mesh(pair[1])
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		budget_tris += g.idx.size() / 3
		budget_meshes += 1
		out.append(mi)
	return out


func _build_chests() -> void:
	for c in CHESTS:
		var pos: Vector3 = c[1]
		var yaw: float = c[2]
		var rel: bool = c[3]
		var size := Vector3(1.0, 0.5, 0.6) if not rel else Vector3(1.1, 0.55, 0.65)
		var node := Node3D.new()
		node.name = "Chest_" + String(c[0]).replace(" ", "_")
		node.position = pos
		node.rotation.y = yaw
		interior.add_child(node)
		var xf := Transform3D(Basis(Vector3.UP, yaw), pos)
		for mi in _chest_mesh(xf, size, false, rel):
			node.add_child(mi)
		var lid := Node3D.new()
		lid.name = "Lid"
		lid.position = Vector3(0, size.y, -size.z * 0.5)
		node.add_child(lid)
		for mi in _chest_mesh(xf * Transform3D(Basis(), lid.position), size, true, rel):
			lid.add_child(mi)
		_col_box(pos + Vector3(0, size.y * 0.5, 0), Vector3(size.x, size.y, size.z), null, Basis(Vector3.UP, yaw))
		var front := Basis(Vector3.UP, yaw) * Vector3(0, 0, 1)
		chests.append({"name": c[0], "node": node, "lid": lid, "pos": to_global(pos), "front": front, "opened": false, "reliquary": rel})


func _build_locked_door() -> void:
	door_leaf = Node3D.new()
	door_leaf.name = "LockedDoor"
	door_leaf.position = Vector3(3.3, F1, LOCKED.end.x)
	interior.add_child(door_leaf)
	var bk := []
	var xf := Transform3D(Basis(), door_leaf.position)
	for L in bake:
		bk.append([xf.affine_inverse() * (L[0] as Vector3), L[1], L[2]])
	var g = UC.Geo.new(bk)
	var gb = UC.Geo.new(bk)
	var w := LOCKED.size.x
	Kit.abox(g, Vector3(-0.045, 0, -w), Vector3(0.045, LOCKED.size.y - 0.02, 0), Color(0.7, 0.6, 0.55), 0)
	for k in 3: # raised panels
		Kit.abox(g, Vector3(-0.07, 0.3 + k * 0.85, -w + 0.2), Vector3(0.07, 0.95 + k * 0.85, -0.2), Color(0.55, 0.45, 0.4), 0)
	Kit.abox(gb, Vector3(-0.1, 1.2, -w + 0.12), Vector3(0.1, 1.32, -w + 0.2))
	Kit.abox(gb, Vector3(-0.08, 1.0, -w + 0.1), Vector3(0.08, 1.15, -w + 0.22))
	for pair in [[g, mats["panel"]], [gb, mats["brass"]]]:
		var mi := MeshInstance3D.new()
		mi.mesh = pair[0].mesh(pair[1])
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		door_leaf.add_child(mi)
		budget_meshes += 1
	var body := StaticBody3D.new()
	body.name = "LockedDoorCol"
	door_leaf.add_child(body)
	door_shape = CollisionShape3D.new()
	var bs := BoxShape3D.new()
	bs.size = Vector3(0.2, LOCKED.size.y, w)
	door_shape.shape = bs
	door_shape.position = Vector3(0, LOCKED.size.y * 0.5, -w * 0.5)
	body.add_child(door_shape)


func _make_key(at: Vector3) -> void:
	if key_node != null:
		return
	key_node = Node3D.new()
	key_node.name = "BrassKey"
	add_child(key_node)
	key_node.global_position = at
	var spin := Node3D.new()
	spin.name = "Spin"
	spin.position.y = 0.7
	key_node.add_child(spin)
	var glow := Kit.std(Color(1.0, 0.75, 0.3), 0.3, 0.8, 2.2)
	var ring := TorusMesh.new()
	ring.inner_radius = 0.05
	ring.outer_radius = 0.08
	var p1 := MeshInstance3D.new()
	p1.mesh = ring
	p1.material_override = glow
	p1.position = Vector3(0, 0.14, 0)
	p1.rotation.x = PI * 0.5
	spin.add_child(p1)
	var shaft := BoxMesh.new()
	shaft.size = Vector3(0.025, 0.24, 0.025)
	var p2 := MeshInstance3D.new()
	p2.mesh = shaft
	p2.material_override = glow
	spin.add_child(p2)
	var bit := BoxMesh.new()
	bit.size = Vector3(0.07, 0.05, 0.02)
	var p3 := MeshInstance3D.new()
	p3.mesh = bit
	p3.material_override = glow
	p3.position = Vector3(0.04, -0.09, 0)
	spin.add_child(p3)
	var h := MeshInstance3D.new()
	var q := QuadMesh.new()
	q.size = Vector2(1, 1)
	h.mesh = q
	h.material_override = mats["halo"]
	h.scale = Vector3.ONE * 1.4
	spin.add_child(h)
	for n in key_node.find_children("*", "GeometryInstance3D", true, false):
		(n as GeometryInstance3D).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF


## The mistress fell: her key lands where she did (on whichever floor that was).
func drop_key(world_pos: Vector3) -> void:
	if key_dropped or has_key:
		return
	key_dropped = true
	var lp := to_local(world_pos)
	var fy := F1 if lp.y > F1 - 1.0 else (LAND if lp.y > LAND - 0.6 and lp.x < -1.4 else F0)
	_make_key(to_global(Vector3(lp.x, fy, lp.z)))
	if main != null and main.hud != null:
		main.hud.popup("SHE DROPPED A BRASS KEY")
	Audio.play_at("loot_pickup", world_pos, -6.0) # AUDIO HOOK


## The guard is gone and nothing dropped (she slept and the house was cleared another way): the
## key waits on the dining table.
func key_fallback() -> void:
	if key_dropped or has_key:
		return
	key_dropped = true
	_make_key(to_global(KEY_TABLE))


func take_key() -> void:
	if key_node == null or has_key:
		return
	has_key = true
	key_node.queue_free()
	key_node = null
	if main != null and main.hud != null:
		main.hud.popup("THE BRASS KEY  ·  the master bedroom upstairs")
	Audio.play("loot_pickup", -4.0) # AUDIO HOOK


func unlock() -> bool:
	if not locked or not has_key:
		return false
	locked = false
	door_shape.set_deferred("disabled", true)
	var tw := create_tween()
	tw.tween_property(door_leaf, "rotation:y", -1.85, 1.6).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
	_creak(door_leaf.global_position + Vector3(0, 1.4, 0), 0.75, -2.0)
	if main != null and main.hud != null:
		main.hud.popup("THE LOCK GIVES")
	return true


## Night index for the loot: the Hunt's day (0, 1, the Final Night 2), else free roam's nights.
func night_index() -> int:
	if test_night >= 0:
		return test_night
	if main != null and main.hunt != null:
		return clampi(int(main.hunt.day), 0, 2)
	return clampi(int(main.night_count) / 2 if main != null else 0, 0, 2)


func _roll(min_r: int, kind := "") -> Dictionary:
	if main.hunt != null:
		return main.hunt.random_item(min_r, kind)
	var luck: float = main.progression.stat("loot_luck") if main.progression != null else 0.0
	var inst := {}
	for i in 40:
		inst = ItemDB.random_item(_rng, true, false, luck)
		if kind == "" or ItemDB.kind_of(inst) == kind:
			break
	if min_r >= ItemDB.LEGENDARY and kind == "blade" and ItemDB.kind_of(inst) != "blade":
		inst = ItemDB.make("dawnbreaker")
	return ItemDB.make(inst.id, maxi(int(inst.r), min_r), int(inst.get("n", 1)))


## What a chest holds, scaled to the night (see the loot table in the report / tests).
func chest_loot(reliquary: bool) -> Dictionary:
	var ni := night_index()
	var items := []
	var tithe := 0
	if reliquary:
		tithe = 90 + 30 * ni + _rng.randi_range(0, 20)
		var r := ItemDB.RARE
		if ni >= 2 or (ni == 1 and _rng.randf() < 0.35):
			r = ItemDB.LEGENDARY
		items.append(_roll(r, "blade"))
		items.append(_roll(ItemDB.RARE, "charm"))
	else:
		tithe = 30 + 12 * ni + _rng.randi_range(0, 15)
		var r := ItemDB.UNCOMMON
		if ni >= 2 or (ni == 1 and _rng.randf() < 0.4):
			r = ItemDB.RARE
		items.append(_roll(r))
		if _rng.randf() < 0.4:
			items.append(ItemDB.make("blood_vial", ItemDB.COMMON, 1 + int(_rng.randf() < 0.35)))
	return {"tithe": tithe, "items": items}


func open_chest(ch: Dictionary) -> void:
	if ch.opened:
		return
	ch.opened = true
	var tw := create_tween()
	tw.tween_property(ch.lid, "rotation:x", -1.95, 0.55).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	var pos: Vector3 = ch.pos
	var front: Vector3 = ch.front
	_creak(pos + Vector3(0, 0.5, 0), 1.4, -6.0)
	var loot := chest_loot(ch.reliquary)
	last_loot.clear()
	if main == null or main.loot == null:
		return
	var mult: float = 1.0 + (main.progression.stat("tithe_mult") if main.progression != null else 0.0)
	main.loot.spawn_motes(pos + Vector3(0, 0.9, 0), int(round(loot.tithe * mult)))
	var k := 0
	for inst in loot.items:
		var side := front.cross(Vector3.UP).normalized()
		var at: Vector3 = pos + front * 0.75 + side * (k - 0.5 * (loot.items.size() - 1)) * 0.7
		var e: Dictionary = main.loot.spawn_item(inst, at)
		if e.has("node") and is_instance_valid(e.node):
			e.node.global_position.y = pos.y + 0.05
		last_loot.append(e)
		k += 1
	HFx.puff(main, pos + Vector3(0, 0.6, 0), Color(0.45, 0.42, 0.38), 10, 0.14, 1.6)
	main.hud.popup(("THE RELIQUARY OPENS" if ch.reliquary else "THE %s" % String(ch.name).to_upper()))


# ---------------------------------------------------------------- atmosphere
var drips: Array = [] # AudioStreamPlayer3D
var _drip_t: Array = []
var wind: AudioStreamPlayer
var creaker: AudioStreamPlayer3D
var _sounds := {}
var _audio_ready := false
var _creak_walk := 0.0
var _groan_t := 12.0
var _flash_t := 25.0
var _flash := 0.0
var motes_nodes: Array = []


func _build_atmosphere() -> void:
	# ground mist over the flooded hall, the dining room and the pantry
	for r: Rect2 in [Rect2(-3.2, ZB, 6.4, ZF - ZB), Rect2(3.4, ZB, 3.2, ZF - ZB), Rect2(X0, ZB, 3.2, 5.9)]:
		for k in 2:
			var mi := MeshInstance3D.new()
			var pm := PlaneMesh.new()
			pm.size = r.size
			mi.mesh = pm
			mi.material_override = mats["mist"]
			mi.position = Vector3(r.get_center().x, F0 + 0.28 + k * 0.32, r.get_center().y)
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			interior.add_child(mi)
			budget_meshes += 1
	# the moon shafts through the roof holes
	_shaft(HOLE_ROOF_HALL, C1 + 0.3, F0, Vector3(0.6, 0, 0.3))
	_shaft(HOLE_ROOF_BED, C1 + 0.3, F0, Vector3(0.25, 0, 0.35))
	# dust motes drifting in them
	for c in [Vector3(-0.0, (F0 + C1) * 0.5, -4.0), Vector3(-4.8, (F0 + C1) * 0.5, -5.7)]:
		var ps := CPUParticles3D.new()
		ps.position = c
		ps.amount = int(36 * float(_setting("vfx_amount", 1.0)))
		ps.lifetime = 9.0
		ps.preprocess = 9.0
		ps.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
		ps.emission_box_extents = Vector3(1.0, (C1 - F0) * 0.5, 1.0)
		ps.gravity = Vector3(0, -0.02, 0)
		ps.initial_velocity_min = 0.02
		ps.initial_velocity_max = 0.08
		ps.spread = 180.0
		var q := QuadMesh.new()
		q.size = Vector2(0.025, 0.025)
		var m := StandardMaterial3D.new()
		m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		m.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
		m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		m.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
		m.albedo_color = Color(0.7, 0.75, 0.9, 0.6)
		q.material = m
		ps.mesh = q
		ps.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		interior.add_child(ps)
		motes_nodes.append(ps)
		budget_meshes += 1


func _shaft(hole: Rect2, top: float, bottom: float, lean: Vector3) -> void:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var c0 := Vector3(hole.get_center().x, top, hole.get_center().y)
	var hx := hole.size.x * 0.45
	var hz := hole.size.y * 0.45
	var corners := [Vector3(-hx, 0, -hz), Vector3(hx, 0, -hz), Vector3(hx, 0, hz), Vector3(-hx, 0, hz)]
	var h := top - bottom
	for k in 4:
		var a: Vector3 = corners[k]
		var b: Vector3 = corners[(k + 1) % 4]
		var ta := c0 + a
		var tb := c0 + b
		var ba := c0 + a * 1.25 + lean + Vector3(0, -h, 0)
		var bb := c0 + b * 1.25 + lean + Vector3(0, -h, 0)
		var n := ((a + b) * 0.5).normalized()
		for v in [[ta, Vector2(0, 0)], [tb, Vector2(1, 0)], [bb, Vector2(1, 1)], [ta, Vector2(0, 0)], [bb, Vector2(1, 1)], [ba, Vector2(0, 1)]]:
			st.set_normal(n)
			st.set_uv(v[1])
			st.add_vertex(v[0])
	var mi := MeshInstance3D.new()
	mi.mesh = st.commit()
	mi.material_override = mats["shaft"]
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	interior.add_child(mi)
	budget_meshes += 1


static func _setting(key: String, fallback):
	var src: Object = load("res://scripts/settings.gd")
	var v = src.get(key) if key in src else null
	return fallback if v == null else v


## The real lights: few, shadowless, by quality tier (web: up to four; desktop: all, and the
## moon spot casts shadows on the high shadow setting). The rest is baked.
func _build_lights() -> void:
	var warm := Color(1.0, 0.6, 0.3)
	var defs := [ # [pos, colour, energy, range, tier]
		[Vector3(0.8, F0 + 2.2, 0.6), warm, 1.5, 8.5, 0],
		[Vector3(2.4, F1 + 1.9, -2.8), warm, 1.4, 8.0, 0],
		[Vector3(5.0, F0 + 2.0, -2.8), warm, 1.3, 7.5, 1],
		[Vector3(5.3, F1 + 1.4, -4.6), Color(1.0, 0.42, 0.25), 1.4, 6.0, 1],
		[Vector3(-5.6, F0 + 0.8, -0.9), Color(1.0, 0.42, 0.15), 1.3, 6.0, 2],
		[Vector3(5.0, F1 + 1.5, 1.0), warm, 1.0, 5.5, 2],
		[Vector3(-4.9, F1 + 1.6, -1.0), warm, 0.9, 5.5, 2],
	]
	for d in defs:
		var l := OmniLight3D.new()
		l.position = d[0]
		l.light_color = d[1]
		l.light_energy = d[2]
		l.omni_range = d[3]
		l.omni_attenuation = 1.4
		l.shadow_enabled = false
		l.light_specular = 0.5
		interior.add_child(l)
		lights.append([l, float(d[2]), int(d[4])])
	var moon := SpotLight3D.new()
	moon.position = Vector3(HOLE_ROOF_HALL.get_center().x, C1 + 1.5, HOLE_ROOF_HALL.get_center().y)
	moon.rotation = Vector3(-PI * 0.5 + 0.08, 0, 0.0)
	moon.light_color = Color(0.55, 0.65, 1.0)
	moon.light_energy = 2.2
	moon.spot_range = 12.0
	moon.spot_angle = 16.0
	moon.shadow_enabled = false
	interior.add_child(moon)
	lights.append([moon, 2.2, 2])
	apply_quality()


func apply_quality() -> void:
	var lq := int(_setting("light_quality", 2))
	var web := WQ.is_web()
	var cap := 1 if web and lq >= 1 else lq # web: tiers 0-1 at most (four lights)
	_light_tier_cap = cap
	for L in lights:
		(L[0] as Light3D).visible = int(L[2]) <= cap
	_pick_lights()
	if lights.size() > 0:
		var moon: Light3D = lights[-1][0]
		moon.shadow_enabled = not web and int(_setting("shadow_quality", 2)) >= 2


var _light_tier_cap := 2
var _light_pick_t := 0.0

## PERF (lag round): of the lights this tier allows, only LightBudget.cap() at once: the ones that
## matter from where the lens is (map/light_budget.gd).
func _pick_lights() -> void:
	var m = _main()
	var cam: Camera3D = m.player.camera if m != null and m.get("player") != null and m.player.camera != null else null
	if cam == null or lights.is_empty():
		return
	var tc := _light_tier_cap
	LightBudget.pick(lights.map(func(L): return [L[0], L[1], 1.0]), cam.global_position, -1, func(l): return _light_tier(l) <= tc)


func _light_tier(l: Light3D) -> int:
	for L in lights:
		if L[0] == l:
			return int(L[2])
	return 9


func light_count() -> int:
	var n := 0
	for L in lights:
		if (L[0] as Light3D).visible and (L[0] as Light3D).light_cull_mask != 0: # PERF: LightBudget turns lights off by cull mask
			n += 1
	return n


# ---------------------------------------------------------------- sound
func _init_audio() -> void:
	if _audio_ready:
		return
	_audio_ready = true
	_sounds["creak"] = [Kit.creak_sound(1), Kit.creak_sound(2), Kit.creak_sound(3)]
	_sounds["drip"] = [Kit.drip_sound(4), Kit.drip_sound(5), Kit.drip_sound(6)]
	wind = AudioStreamPlayer.new()
	wind.name = "ManorWind"
	wind.bus = "SFX" if AudioServer.get_bus_index("SFX") >= 0 else "Master"
	wind.stream = Kit.wind_sound()
	wind.volume_db = -60.0
	add_child(wind)
	for p in [Vector3(-0.3, F0 + 3.0, -4.0), Vector3(-4.9, F0 + 2.0, -5.8), Vector3(5.5, F0 + 2.5, -6.2)]:
		var d := AudioStreamPlayer3D.new()
		d.bus = wind.bus
		d.position = p
		d.unit_size = 4.0
		d.max_distance = 22.0
		add_child(d)
		drips.append(d)
		_drip_t.append(randf_range(0.5, 3.0))
	creaker = AudioStreamPlayer3D.new()
	creaker.bus = wind.bus
	creaker.unit_size = 5.0
	creaker.max_distance = 30.0
	add_child(creaker)


func _audio_on() -> bool:
	var a = get_node_or_null("/root/Audio")
	return _audio_ready and a != null and bool(a.unlocked)


func _creak(at: Vector3, pitch := 1.0, db := -10.0) -> void:
	if not _audio_on():
		return
	creaker.stream = (_sounds["creak"] as Array).pick_random()
	creaker.pitch_scale = pitch * randf_range(0.85, 1.15)
	creaker.volume_db = db
	creaker.global_position = at
	creaker.play()


func _audio_tick(delta: float, p) -> void:
	if not _audio_on():
		return
	var want := -13.0 if inside else (-24.0 if interior.visible else -60.0)
	wind.volume_db = move_toward(wind.volume_db, want, delta * 12.0)
	if wind.volume_db > -59.0 and not wind.playing:
		wind.play()
	elif wind.volume_db <= -59.5 and wind.playing:
		wind.stop()
	if not interior.visible:
		return
	for i in drips.size():
		_drip_t[i] -= delta
		if _drip_t[i] <= 0.0:
			_drip_t[i] = randf_range(1.4, 4.8)
			var d: AudioStreamPlayer3D = drips[i]
			d.stream = (_sounds["drip"] as Array).pick_random()
			d.pitch_scale = randf_range(0.8, 1.25)
			d.volume_db = randf_range(-14.0, -8.0)
			d.play()
	if inside:
		# the boards answer his weight; the house groans on its own
		if p.is_on_floor():
			_creak_walk += Vector2(p.velocity.x, p.velocity.z).length() * delta
			if _creak_walk > 1.7:
				_creak_walk = 0.0
				if randf() < 0.4:
					_creak(p.global_position, randf_range(0.8, 1.3), -15.0)
		_groan_t -= delta
		if _groan_t <= 0.0:
			_groan_t = randf_range(9.0, 22.0)
			_creak(to_global(Vector3(randf_range(-5, 5), F1 + 1.0, randf_range(-7, 2))), 0.55, -9.0)


# ================================================================ runtime
func _ready() -> void:
	set_physics_process(true)


func _main():
	if main == null and city != null and city.get_parent() != null:
		main = city.get_parent()
	return main


## Flat distance from p (world) to the house's walls (0 inside).
func rect_distance(p: Vector3) -> float:
	var lp := p - global_position
	var r := ROOMS.grow(0.3)
	var dx := maxf(maxf(r.position.x - lp.x, lp.x - r.end.x), 0.0)
	var dz := maxf(maxf(r.position.y - lp.z, lp.z - r.end.y), 0.0)
	return Vector2(dx, dz).length()


## Is this world point inside the house (between its floor and its ceiling)?
func contains(p: Vector3) -> bool:
	var lp := p - global_position
	return ROOMS.has_point(Vector2(lp.x, lp.z)) and lp.y > F0 - 0.8 and lp.y < C1 + 0.5


func _process(delta: float) -> void:
	_t += delta
	if interior == null or _main() == null or main.get("player") == null or not main.player.is_inside_tree():
		return
	var p = main.player
	var cam: Camera3D = p.camera
	if cam == null:
		return
	if not _sun_done and main.get("sun") != null:
		_sun_done = true
		main.sun.light_cull_mask &= ~Kit.LAYER
	if poi == null:
		_register_poi()
	_flag_drop()
	var vcam := get_viewport().get_camera_3d()
	if vcam != null:
		cam = vcam # a cutscene or talk camera counts as the eye too
	var cp := cam.global_position
	var pp: Vector3 = p.global_position
	inside = contains(pp)
	cam_inside = contains(cp)
	var near := rect_distance(cp) < 30.0 or rect_distance(pp) < 30.0
	interior.visible = near
	_cull_world(inside and cam_inside and not _looking_out(cam))
	if near and not _audio_ready and rect_distance(pp) < 40.0:
		_init_audio()
	# Sol's ground for loot, motes and the kill plane (terrain.gd MANOR HOOK)
	if inside:
		var r := ROOMS.grow(0.3)
		Terrain.manor_rect = Rect2(global_position.x + r.position.x, global_position.z + r.position.y, r.size.x, r.size.y)
		if p.is_on_floor():
			Terrain.manor_y = pp.y
	elif Terrain.manor_rect.has_area():
		Terrain.manor_rect = Rect2()
	# no rain indoors (atmosphere.gd's rain follows the camera)
	var rain = main.atmo.get("rain") if main.get("atmo") != null else null
	if rain is Node3D:
		if cam_inside and (rain as Node3D).visible:
			(rain as Node3D).visible = false
			_rain_hidden = true
		elif not cam_inside and _rain_hidden:
			(rain as Node3D).visible = true
			_rain_hidden = false
	if "arm_cap" in p:
		p.arm_cap = 3.0 if inside else 0.0
	if near:
		_animate(delta)
		_light_pick_t -= delta
		if _light_pick_t <= 0.0:
			_light_pick_t = 0.3
			_pick_lights()
	_audio_tick(delta, p)


## QA4 #4: inside the house the city, the wilds, the trees and the terrain are walled off, but
## they still drew (and cast sun shadows): 656k primitives in the hall on Medium, 700k in the
## dining room on High. Like the Vesper Line and Sanguine, hide the world while Sol and the
## camera are both inside: every Node3D beside the house's ancestors, up to main, except the house
## facade, Sol, the enemies, the loot and the effects. Back on as he steps out (or looks out of
## the open front door from the hall).
var world_culled := false
var _culled := {}


func _cull_world(on: bool) -> void:
	if on == world_culled or _main() == null:
		return
	world_culled = on
	if on:
		_culled.clear()
		var keep := [facade, main.get("player"), main.get("enemies_root"), main.get("loot")]
		var n: Node = self
		while n != null and n != main and n.get_parent() != null:
			var par := n.get_parent()
			for ch in par.get_children():
				if ch == n or not ch is Node3D or ch in keep or ch.name == "Fx" or ch is Light3D or ch is Camera3D:
					continue
				if (ch as Node3D).visible:
					_culled[ch] = true
					(ch as Node3D).visible = false
			n = par
	else:
		for ch in _culled:
			if is_instance_valid(ch):
				(ch as Node3D).visible = true
		_culled.clear()


## The camera, in the hall's front half, looks out through the front door: keep the world.
func _looking_out(cam: Camera3D) -> bool:
	var lp := cam.global_position - global_position
	var fwd := -cam.global_transform.basis.z
	return lp.z > ZF - 4.5 and lp.y < C0 and fwd.z > 0.45 and absf(lp.x) < 3.0


func _exit_tree() -> void:
	_cull_world(false)


func _animate(delta: float) -> void:
	for i in lights.size():
		var l: Light3D = lights[i][0]
		if l is OmniLight3D:
			var f := 0.86 + 0.09 * sin(_t * (7.0 + i) + i * 2.1) + 0.05 * sin(_t * 17.0 + i * 1.3)
			l.light_energy = float(lights[i][1]) * f
	# a storm flash now and then through the windows (inside only), thunder a beat later
	if inside:
		_flash_t -= delta
		if _flash_t <= 0.0:
			_flash_t = randf_range(18.0, 42.0)
			_flash = 1.0
			var a = get_node_or_null("/root/Audio")
			if a != null:
				get_tree().create_timer(1.3).timeout.connect(func(): a.play("thunder", -7.0, 0.1))
	_flash = maxf(_flash - delta * 2.4, 0.0)
	var fl := _flash * (0.6 + 0.4 * sin(_t * 40.0))
	glass_mat.set_shader_parameter("flash", fl)
	if lights.size() > 0:
		var moon: Light3D = lights[-1][0]
		moon.light_energy = float(lights[-1][1]) * (1.0 + fl * 3.0)
	if key_node != null:
		var sp: Node3D = key_node.get_node("Spin")
		sp.rotation.y += delta * 1.8
		sp.position.y = 0.7 + sin(_t * 2.2) * 0.08


func _physics_process(delta: float) -> void:
	if interior == null or _main() == null or main.get("player") == null:
		return
	var p = main.player
	# free roam has no director: the house runs its own guard
	if main.get("hunt") == null and poi != null and is_instance_valid(poi):
		var budget := maxi(1, 8 - int(main.living_enemies()))
		poi.tick(delta, p.global_position, budget)
	_interact(p)


func _interact(p) -> void:
	_interact_target = null
	if p == null or p.dead or not main.started or p.get("bite_ready") or main.menu_open() or main.loot == null:
		return
	if main.loot.prompt_text != "":
		return
	var pp: Vector3 = p.global_position
	if rect_distance(pp) > 4.0:
		return
	var best = null
	var bd := 2.0
	var text := ""
	for ch in chests:
		if ch.opened:
			continue
		var at: Vector3 = ch.pos + ch.front * 0.7
		var d := Vector2(at.x - pp.x, at.z - pp.z).length()
		if d < bd and absf(pp.y - ch.pos.y) < 1.4:
			bd = d
			best = ch
			text = "OPEN THE RELIQUARY" if ch.reliquary else "OPEN THE %s" % String(ch.name).to_upper()
	if key_node != null:
		var kp := key_node.global_position
		var d := Vector2(kp.x - pp.x, kp.z - pp.z).length()
		if d < 1.6 and absf(pp.y - kp.y) < 1.4:
			best = "key"
			text = "TAKE THE BRASS KEY"
	if locked:
		var dc := to_global(Vector3(3.3, F1, LOCKED.get_center().x))
		var d := Vector2(dc.x - pp.x, dc.z - pp.z).length()
		if d < 1.7 and absf(pp.y - dc.y) < 1.4 and (best == null or d < bd):
			best = "door"
			text = "UNLOCK THE MASTER BEDROOM" if has_key else "LOCKED  ·  the mistress of the house keeps the key"
	if best == null:
		return
	_interact_target = best
	var key: String = "[Y]" if main.hud.using_pad else "[E]"
	main.loot.prompt_text = "%s  %s" % [key, text]
	if Input.is_action_just_pressed("interact"):
		use_target(best)


func use_target(t) -> void:
	if t is Dictionary:
		open_chest(t)
	elif t == "key":
		take_key()
	elif t == "door":
		if has_key:
			unlock()
		else:
			Audio.play_at("manhole_clank", door_leaf.global_position + Vector3(0, 1.2, 0), -14.0) # AUDIO HOOK: the lock rattles


# ---------------------------------------------------------------- the POI and the flag
func _register_poi() -> void:
	poi = PoiScript.new()
	poi.init_manor(self, main.get("hunt"), main)
	poi.position = global_position
	if main.get("hunt") != null and main.hunt.has_method("register_poi"):
		main.hunt.register_poi(poi)
	else:
		poi.name = "ManorPOI"
		main.add_child(poi)
		poi.global_position = global_position
		poi.cleared_now.connect(_free_roam_cleared)


func _free_roam_cleared(_p) -> void:
	if main.loot != null:
		main.loot.spawn_motes(to_global(Vector3(0, F0 + 1.0, 0)), int(PoiScript.DEF.tithe))
	main.hud.popup("BELLE RIVE CLEARED")


func _flag_drop() -> void:
	if _flag_done:
		return
	if not wanted_flag(main):
		_flag_done = true
		return
	if not main.started:
		return
	if main.get("hunt") != null and String(main.hunt.state) in ["idle", "deploy"]:
		return
	_flag_done = true
	drop_sol_at_door()


static func wanted_flag(m) -> bool:
	return "--manor" in OS.get_cmdline_user_args() or (m != null and m.has_method("_url_flag") and m._url_flag("manor"))


## Put Sol on the porch in front of the door, facing in.
func drop_sol_at_door() -> void:
	var p = main.player
	p.global_position = to_global(FRONT) + Vector3(0, 0.1, 0)
	p.velocity = Vector3.ZERO
	p.facing = PI
	p.cam_yaw = 0.0
	p.visual.rotation.y = PI
	p.has_safe = false
