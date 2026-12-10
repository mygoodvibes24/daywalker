extends Node3D
## The Vesper Clock Tower (owner backlog #5): a 33 m brick-and-stone clock tower on the Old
## Quarter's south-east block (x 45.5..54.5, z 65.5..74.5), north of St. Roch's gates. You go in
## at the door on its south face and climb to the top:
##
##   storey 0  (0.1 m)  the entrance hall: stone flags, crates, a hanging lantern
##   storey 1  (6 m)    the pendulum room: the 3.4 m pendulum beats through a slot in the ceiling
##   storey 2  (12 m)   the mechanism: the going train's gears turning in a cast-iron frame,
##                      the escape wheel ticking, the workbench
##   storey 3  (18 m)   the top room behind the four translucent clock faces: moonlight through
##                      the glass, the city beyond, the great bell overhead and a strongbox (the
##                      generated chest, a loot cache that remembers its height)
##
## The stair is one masonry square spiral against the walls: two 3 m flights per storey (16
## steps, 34 degrees), 1.8 m wide with corner landings, railings on the open sides and along the
## floor openings. Every flight is a solid wedge (a convex collider under the step noses), so
## the navmesh runs up it and enemies follow. Optional ambush: the first time Sol climbs past
## the pendulum room at night, a vampire drops from the works above.
##
## Budget: the shell (exterior, "M" chunk) and the interior (main chunk) are merged into city.gd's
## batches; the moving parts are a dozen small meshes (gears, pendulum, bell, the dials in one
## mesh, eight hands); four omni lights, none shadowed. The camera arm shortens inside; floors and
## walls stop the lens (layer 1), a camera-only lid (layer 512) under the roof.
##
## Hooks: city.gd builds this in place of block cell CELL; loot.gd keeps the chest's height
## ("fixed" cache spot); the Hunt gets a map POI; ?clocktower / --clocktower drops Sol at the door.

const Kit = preload("res://scripts/map/landmark_kit.gd")
const PoiScript = preload("res://scripts/map/landmark_poi.gd")

const CELL := Vector2i(2, 3) # the Old Quarter block cell it stands on (x 40..60, z 60..80)
const C := Vector3(50.0, 0.0, 70.0)
const OUT := 4.5 # half the outer footprint
const WT := 0.5 # wall thickness
const INNER := Rect2(46.0, 66.0, 8.0, 8.0)
const FLOORS := [0.1, 6.0, 12.0, 18.0]
const WALL_TOP := 23.5
const APEX := 31.5
const SW := 1.8 # stair width (the navmesh keeps a lane up it for 0.6 m agents)
const FACE_Y := 20.7 # clock face centre height
const FACE_R := 1.62
const DOOR_X := Vector2(49.1, 50.9)
const WS = preload("res://scripts/world_scale.gd")
const DOOR_H: float = WS.GRAND_DOOR_H # WORLD SCALE: a landmark's front doors
const DOOR_OUT := Vector3(50.0, 0.0, 76.4) # ?clocktower: Sol here, facing the door
const CHEST_POS := Vector3(52.4, 18.0, 71.9)
const PIVOT := Vector3(50.0, 11.68, 70.0) # the pendulum's suspension, under the mechanism floor
const DIAL_SHADER := """
shader_type spatial;
render_mode unshaded, cull_disabled, blend_mix, depth_draw_opaque;
// A translucent opal clock face: twelve hour bars, minute ticks, a chapter ring; moonlit
// from inside the tower at night (glow), so the city shows through it from the top room.
uniform float glow = 1.0;
void fragment() {
	vec2 d = UV * 2.0 - 1.0;
	float r = length(d);
	if (r > 1.0) { discard; }
	float a = atan(d.y, d.x);
	float hours = step(0.74, r) * step(r, 0.9) * step(0.985, cos(a * 12.0));
	float mins = step(0.84, r) * step(r, 0.9) * step(0.9985, cos(a * 60.0));
	float ring = step(0.92, r) * step(r, 0.965) + step(0.715, r) * step(r, 0.73) + step(r, 0.05);
	float ink = clamp(hours + mins + ring, 0.0, 1.0);
	vec3 opal = vec3(0.93, 0.92, 0.84) * (0.5 + 0.25 * (1.0 - r * r)) * glow;
	ALBEDO = mix(opal, vec3(0.03, 0.028, 0.025), ink);
	ALPHA = mix(0.52, 0.97, ink);
}
"""

var main: Node
var poi: Node3D
var gears: Array = [] # [node, radius, sign]
var pendulum: Node3D
var bell: Node3D
var hands: Array = [] # [pivot, basis, is_minute]
var dial_mat: ShaderMaterial
var lights: Array[OmniLight3D] = []
var light_base: Array[float] = []
var chest # loot.gd cache entry (found lazily)
var ambush_done := false
var ambusher: Node
var top_reached := false # tests and the bell
var _arm := {}
var _flag_done := false
var _t := 0.0


static func build(c) -> Node3D:
	var node: Node3D = load("res://scripts/map/clock_tower.gd").new()
	node.name = "ClockTower"
	c.add_child(node)
	var b := Kit.body(c, "ClockTowerColliders")
	# the block keeps its sidewalk and joins the street grid's bookkeeping
	var cx := C.x
	var cz := C.z
	var g := 10.0 - 3.75 # half a grid cell less the road (city.gd GRID, ROAD_HALF)
	c.ck = c._chunk_of(cx, cz)
	c._slab(cx - g, cz - g, cx + g, cz + g, "cobble_fan", Color(0.72, 0.66, 0.6), Color(0.62, 0.6, 0.57))
	c.lots.append(Rect2(cx - OUT, cz - OUT, OUT * 2.0, OUT * 2.0))
	node._shell(c, b)
	c.ck = c._chunk_of(cx, cz)
	node._interior(c, b)
	node._moving_parts(c)
	# the strongbox at the top: a loot cache (the generated chest) that keeps its height
	c.cache_spots.append({"pos": CHEST_POS, "yaw": -PI * 0.5, "coffin": false, "fixed": true})
	c.set_meta("clock_tower", node)
	return node


# ================================================================ the shell (always drawn)
func _shell(c, b: StaticBody3D) -> void:
	c.ck = "M"
	var brick = c._b("brick")
	var stone = c._b("stone")
	var trim = c._b("trim")
	var paint = c._b("paint")
	var metal = c._b("metal")
	var bcol := Color(0.58, 0.36, 0.3)
	var scol := Color(0.68, 0.65, 0.6)
	var x0 := C.x - OUT
	var x1 := C.x + OUT
	var z0 := C.z - OUT
	var z1 := C.z + OUT
	var hw := WT * 0.5
	var fh := [FACE_Y - 1.75, FACE_Y + 1.75]
	# walls: the door in the south face, a square opening for each clock face (glass blocks it)
	var face_x := [C.x - 1.75 - x0, C.x + 1.75 - x0, fh[0], fh[1], true]
	var face_z := [C.z - 1.75 - (z0 + WT), C.z + 1.75 - (z0 + WT), fh[0], fh[1], true]
	Kit.wall(c, b, brick, Vector3(x0, 0, z1 - hw), Vector3(x1, 0, z1 - hw), 0.0, WALL_TOP, WT, [[DOOR_X.x - x0, DOOR_X.y - x0, 0.0, DOOR_H, false], face_x], bcol)
	Kit.wall(c, b, brick, Vector3(x0, 0, z0 + hw), Vector3(x1, 0, z0 + hw), 0.0, WALL_TOP, WT, [face_x], bcol)
	Kit.wall(c, b, brick, Vector3(x0 + hw, 0, z0 + WT), Vector3(x0 + hw, 0, z1 - WT), 0.0, WALL_TOP, WT, [face_z], bcol)
	Kit.wall(c, b, brick, Vector3(x1 - hw, 0, z0 + WT), Vector3(x1 - hw, 0, z1 - WT), 0.0, WALL_TOP, WT, [face_z], bcol)
	# round the square clock openings off, with a stone surround outside
	for f in _faces():
		_round_frame(c, brick, stone, f[0], f[1], f[2], bcol, scol)
	# plinth, string courses at each floor, the clock stage band, the cornice
	for y in [[0.45, 0.9, 0.1], [6.0, 0.28, 0.12], [12.0, 0.28, 0.12], [18.0, 0.36, 0.16], [23.35, 0.5, 0.3], [23.75, 0.3, 0.42]]:
		var e: float = y[2]
		var h: float = y[1]
		var yy: float = y[0]
		for s in [[Vector3(C.x, yy, z0 - e * 0.5), Vector3(OUT * 2.0 + e * 2.0, h, e)], [Vector3(C.x, yy, z1 + e * 0.5), Vector3(OUT * 2.0 + e * 2.0, h, e)],
				[Vector3(x0 - e * 0.5, yy, C.z), Vector3(e, h, OUT * 2.0)], [Vector3(x1 + e * 0.5, yy, C.z), Vector3(e, h, OUT * 2.0)]]:
			var pos: Vector3 = s[0]
			var size: Vector3 = s[1]
			if yy < 1.0 and pos.z > z1:
				# the plinth breaks for the door
				for seg in [[x0 - e, DOOR_X.x - 0.3], [DOOR_X.y + 0.3, x1 + e]]:
					c.box(stone, Vector3((seg[0] + seg[1]) * 0.5, yy, pos.z), Vector3(seg[1] - seg[0], h, e), scol * Color(0.85, 0.85, 0.85))
				continue
			c.box(stone, pos, size, scol * (Color(0.85, 0.85, 0.85) if yy < 1.0 else Color.WHITE))
	# quoins up the corners
	var k := 0
	var qy := 0.9
	while qy < WALL_TOP - 0.3:
		var long := k % 2 == 0
		for sx in [-1.0, 1.0]:
			for sz in [-1.0, 1.0]:
				var corner := Vector3(C.x + sx * OUT, qy + 0.3, C.z + sz * OUT)
				var ax := 0.9 if long else 0.55
				var az := 0.55 if long else 0.9
				c.box(stone, corner - Vector3(sx * ax * 0.5, 0, sz * az * 0.5) + Vector3(sx * 0.03, 0, sz * 0.03), Vector3(ax, 0.56, az), scol)
		qy += 0.62
		k += 1
	# slit windows (dark recesses with stone sills and heads), three storeys a face
	for f in _faces():
		var n: Vector3 = f[1]
		var along: Vector3 = f[2]
		var face_c: Vector3 = f[0] + n * (WT * 0.5 + 0.005)
		for yy in [3.4, 9.2, 15.0]:
			if n.z > 0.5 and yy < 5.0:
				continue # the door is under this one
			for off: float in [-2.4, 2.4]:
				var wc := Vector3(face_c.x, yy, face_c.z) + along * off
				c.box(trim, wc, along * 0.36 + Vector3(0, 1.5, 0) + n * 0.02, Color(0.04, 0.04, 0.05))
				c.box(stone, wc + Vector3(0, -0.8, 0) + n * 0.06, along * 0.6 + Vector3(0, 0.1, 0) + n * 0.12, scol)
				c.box(stone, wc + Vector3(0, 0.82, 0) + n * 0.05, along * 0.56 + Vector3(0, 0.14, 0) + n * 0.1, scol)
	# the door's stone surround, the lintel and its plaque
	var dz := z1 + 0.02
	for x in [DOOR_X.x - 0.17, DOOR_X.y + 0.17]:
		c.box(stone, Vector3(x, DOOR_H * 0.5, dz + 0.06), Vector3(0.34, DOOR_H, 0.12), scol)
	c.box(stone, Vector3(C.x, DOOR_H + 0.22, dz + 0.08), Vector3(DOOR_X.y - DOOR_X.x + 0.9, 0.44, 0.16), scol)
	c.box(stone, Vector3(C.x, DOOR_H + 0.75, dz + 0.05), Vector3(1.5, 0.5, 0.1), scol * Color(0.9, 0.9, 0.9))
	c.box(stone, Vector3(C.x, 0.04, dz + 0.4), Vector3(DOOR_X.y - DOOR_X.x + 0.8, 0.08, 0.8), scol * Color(0.8, 0.8, 0.8))
	var plaque := Label3D.new()
	plaque.text = "VESPER CLOCK  ·  1859"
	plaque.font_size = 36
	plaque.pixel_size = 0.0038
	plaque.modulate = Color(0.2, 0.17, 0.14)
	plaque.outline_size = 0
	plaque.position = Vector3(C.x, DOOR_H + 0.75, dz + 0.11)
	plaque.visibility_range_end = 35.0
	add_child(plaque)
	# the pyramid roof in weathered copper, corner pinnacles and the finial
	var rb := WALL_TOP + 0.4
	var ov := 0.25
	var apex := Vector3(C.x, APEX, C.z)
	var cu := Color(0.32, 0.5, 0.44)
	var corners := [Vector3(x0 - ov, rb, z0 - ov), Vector3(x1 + ov, rb, z0 - ov), Vector3(x1 + ov, rb, z1 + ov), Vector3(x0 - ov, rb, z1 + ov)]
	for i in 4:
		var a: Vector3 = corners[i]
		var e: Vector3 = corners[(i + 1) % 4]
		var nrm := (e - a).cross(apex - a).normalized()
		if nrm.dot((a + e) * 0.5 - Vector3(C.x, rb, C.z)) < 0.0:
			nrm = -nrm
		paint.tri(a, e, apex, nrm, cu)
		# copper seams down each face
		for s in range(1, 6):
			var p0: Vector3 = a.lerp(e, s / 6.0)
			c.beam(paint, p0 + nrm * 0.02, apex.lerp(p0, 0.04) + nrm * 0.02, 0.05, 0.04, cu * Color(0.75, 0.8, 0.78))
		c.cyl(stone, Vector3(a.x + signf(C.x - a.x) * 0.3, rb, a.z + signf(C.z - a.z) * 0.3), 0.32, 0.0, 2.2, 6, scol)
	c.box(paint, Vector3(C.x, rb - 0.05, C.z), Vector3(OUT * 2.0 + ov * 2.0, 0.1, OUT * 2.0 + ov * 2.0), cu * Color(0.5, 0.5, 0.5), Basis.IDENTITY, 4)
	c.cyl(metal, apex - Vector3(0, 0.3, 0), 0.12, 0.03, 2.6, 6, Color(0.15, 0.17, 0.16))
	c.cyl(metal, apex + Vector3(0, 0.9, 0), 0.16, 0.16, 0.3, 8, Color(0.6, 0.5, 0.25))
	c.box(metal, apex + Vector3(0, 1.9, 0), Vector3(0.9, 0.04, 0.04), Color(0.15, 0.17, 0.16))
	c.box(metal, apex + Vector3(0, 1.9, 0), Vector3(0.04, 0.04, 0.9), Color(0.15, 0.17, 0.16))
	Kit.col_box(b, Vector3(C.x, WALL_TOP + 0.2, C.z), Vector3(OUT * 2.0, 0.4, OUT * 2.0)) # the lid
	c.cam_blocker(Vector3(C.x, WALL_TOP - 0.2, C.z), Vector3(OUT * 2.0 - 0.2, 0.4, OUT * 2.0 - 0.2))
	c.cam_blocker(Vector3(C.x, (WALL_TOP + APEX) * 0.5, C.z), Vector3(OUT * 1.4, APEX - WALL_TOP, OUT * 1.4))


## [wall centre at the face height, outward normal, the face's right as seen from outside]
static func _faces() -> Array:
	var out := []
	for n: Vector3 in [Vector3(0, 0, 1), Vector3(0, 0, -1), Vector3(1, 0, 0), Vector3(-1, 0, 0)]:
		var ctr := C + n * (OUT - WT * 0.5) + Vector3(0, FACE_Y, 0)
		out.append([ctr, n, Vector3.UP.cross(n)])
	return out


## Fill a square wall opening (half 1.75) down to the round clock opening; stone ring outside.
func _round_frame(c, wall_bt, ring_bt, ctr: Vector3, n: Vector3, right: Vector3, col: Color, scol: Color) -> void:
	var half := 1.75
	var segs := 32
	var dir := func(a: float) -> Vector3: return right * cos(a) + Vector3.UP * sin(a)
	for s in segs:
		var a0 := TAU * s / segs
		var a1 := TAU * (s + 1) / segs
		var d0: Vector3 = dir.call(a0)
		var d1: Vector3 = dir.call(a1)
		var q0 := d0 * half / maxf(absf(cos(a0)), absf(sin(a0)))
		var q1 := d1 * half / maxf(absf(cos(a1)), absf(sin(a1)))
		for side: float in [1.0, -1.0]:
			var o := ctr + n * (WT * 0.5 * side)
			wall_bt.quad(o + d0 * FACE_R, o + q0, o + q1, o + d1 * FACE_R, n * side, col)
		var oo := ctr + n * WT * 0.5
		var oi := ctr - n * WT * 0.5
		var rn := -(d0 + d1).normalized()
		wall_bt.quad(oo + d0 * FACE_R, oi + d0 * FACE_R, oi + d1 * FACE_R, oo + d1 * FACE_R, rn, col * Color(0.8, 0.8, 0.8))
		# the stone surround: a ring standing 0.1 proud of the wall, with its outer edge
		var ro := ctr + n * (WT * 0.5 + 0.1)
		ring_bt.quad(ro + d0 * FACE_R, ro + d0 * (FACE_R + 0.32), ro + d1 * (FACE_R + 0.32), ro + d1 * FACE_R, n, scol)
		ring_bt.quad(ro + d0 * (FACE_R + 0.32), oo + d0 * (FACE_R + 0.32), oo + d1 * (FACE_R + 0.32), ro + d1 * (FACE_R + 0.32), -rn, scol * Color(0.85, 0.85, 0.85))
		ring_bt.quad(ro + d0 * FACE_R, oo + d0 * FACE_R, oo + d1 * FACE_R, ro + d1 * FACE_R, rn, scol * Color(0.8, 0.8, 0.8))


# ================================================================ inside
func _interior(c, b: StaticBody3D) -> void:
	var stone = c._b("stone")
	var wood = c._b("wood")
	var metal = c._b("metal")
	var paint = c._b("paint")
	var brick = c._b("brick")
	var tread := Color(0.62, 0.6, 0.56)
	var body_col := Color(0.5, 0.36, 0.3)
	var plank := Color(0.48, 0.36, 0.25)
	var iron := Color(0.1, 0.1, 0.1)
	var ix0 := INNER.position.x
	var ix1 := INNER.end.x
	var iz0 := INNER.position.y
	var iz1 := INNER.end.y
	var run := 8.0 - 2.0 * SW
	var mid := SW * 0.5
	# ground floor: stone flags; upper floors: oak boards on beams, with the stair openings
	Kit.floor_slab(c, b, stone, null, INNER, [], FLOORS[0], 0.1, Color(0.45, 0.43, 0.4), Color.WHITE)
	var north := Rect2(ix0 + SW, iz0, 8.0 - SW, SW)
	var south := Rect2(ix0, iz1 - SW, 8.0 - SW, SW)
	var slot := Rect2(PIVOT.x - 0.3, PIVOT.z - 0.3, 0.6, 0.6)
	Kit.floor_slab(c, b, wood, wood, INNER, [north], FLOORS[1], 0.3, plank, plank * Color(0.6, 0.6, 0.6))
	Kit.floor_slab(c, b, wood, wood, INNER, [south, slot], FLOORS[2], 0.3, plank, plank * Color(0.6, 0.6, 0.6))
	Kit.floor_slab(c, b, wood, wood, INNER, [north], FLOORS[3], 0.3, plank, plank * Color(0.6, 0.6, 0.6))
	for fy in [FLOORS[1], FLOORS[2], FLOORS[3]]:
		for k in 3:
			c.box(wood, Vector3(C.x, fy - 0.42, iz0 + 2.0 + k * 2.0), Vector3(8.0, 0.24, 0.22), plank * Color(0.5, 0.5, 0.5))
	# the curb round the pendulum slot (nobody steps in it)
	for s in [[Vector3(PIVOT.x, FLOORS[2] + 0.12, slot.position.y - 0.06), Vector3(0.72, 0.24, 0.12)], [Vector3(PIVOT.x, FLOORS[2] + 0.12, slot.end.y + 0.06), Vector3(0.72, 0.24, 0.12)],
			[Vector3(slot.position.x - 0.06, FLOORS[2] + 0.12, PIVOT.z), Vector3(0.12, 0.24, 0.6)], [Vector3(slot.end.x + 0.06, FLOORS[2] + 0.12, PIVOT.z), Vector3(0.12, 0.24, 0.6)]]:
		Kit.solid(c, b, metal, s[0], s[1], iron)
	# the stair: six flights, two per storey, and the corner landings between them
	var fl := [
		[Vector3(ix1 - mid, 0, iz1 - SW), Vector3(0, 0, -1), FLOORS[0], 3.0, FLOORS[0]],
		[Vector3(ix1 - SW, 0, iz0 + mid), Vector3(-1, 0, 0), 3.0, FLOORS[1], FLOORS[0]],
		[Vector3(ix0 + mid, 0, iz0 + SW), Vector3(0, 0, 1), FLOORS[1], 9.0, FLOORS[1]],
		[Vector3(ix0 + SW, 0, iz1 - mid), Vector3(1, 0, 0), 9.0, FLOORS[2], FLOORS[1]],
		[Vector3(ix1 - mid, 0, iz1 - SW), Vector3(0, 0, -1), FLOORS[2], 15.0, FLOORS[2]],
		[Vector3(ix1 - SW, 0, iz0 + mid), Vector3(-1, 0, 0), 15.0, FLOORS[3], FLOORS[2]],
	]
	for f in fl:
		Kit.flight(c, b, stone, brick, f[0], f[1], run, f[2], f[3], SW, f[4], tread, body_col)
	for l in [[Vector2(ix1 - mid, iz0 + mid), 3.0, FLOORS[0]], [Vector2(ix0 + mid, iz1 - mid), 9.0, FLOORS[1]], [Vector2(ix1 - mid, iz0 + mid), 15.0, FLOORS[2]]]:
		var lc: Vector2 = l[0]
		var top: float = l[1]
		var base: float = l[2]
		Kit.solid(c, b, brick, Vector3(lc.x, (top + base) * 0.5 - 0.03, lc.y), Vector3(SW, top - base - 0.06, SW), body_col, 4)
		c.box(stone, Vector3(lc.x, top - 0.03, lc.y), Vector3(SW, 0.06, SW), tread, Basis.IDENTITY, 8)
	# railings on the open sides of the flights and along the floor openings
	var px := Vector3(0.1, 0, 0)
	var pz := Vector3(0, 0, 0.1)
	var rise := 3.0 / run # metres up per metre along a flight
	var rl := [
		[Vector3(ix1 - SW, FLOORS[0] + 0.9 * rise, iz1 - SW - 0.9), Vector3(ix1 - SW, 3.0, iz0 + SW), -px],
		[Vector3(ix1 - SW, 3.0, iz0 + SW), Vector3(ix0 + SW, FLOORS[1], iz0 + SW), pz],
		[Vector3(ix0 + SW, FLOORS[1], iz0 + SW), Vector3(ix1, FLOORS[1], iz0 + SW), -pz],
		[Vector3(ix0 + SW, FLOORS[1] + 0.9 * rise, iz0 + SW + 0.9), Vector3(ix0 + SW, 9.0, iz1 - SW), px],
		[Vector3(ix0 + SW, 9.0, iz1 - SW), Vector3(ix1 - SW, FLOORS[2], iz1 - SW), -pz],
		[Vector3(ix0, FLOORS[2], iz1 - SW), Vector3(ix1 - SW, FLOORS[2], iz1 - SW), pz],
		[Vector3(ix1 - SW, FLOORS[2] + 0.9 * rise, iz1 - SW - 0.9), Vector3(ix1 - SW, 15.0, iz0 + SW), -px],
		[Vector3(ix1 - SW, 15.0, iz0 + SW), Vector3(ix0 + SW, FLOORS[3], iz0 + SW), pz],
		[Vector3(ix0 + SW, FLOORS[3], iz0 + SW), Vector3(ix1, FLOORS[3], iz0 + SW), -pz],
	]
	var rail_base := [FLOORS[0], FLOORS[0], NAN, FLOORS[1], FLOORS[1], NAN, FLOORS[2], FLOORS[2], NAN] # flights: solid balustrades down to the storey's floor
	for i in rl.size():
		Kit.railing(c, b, metal, rl[i][0], rl[i][1], iron, rl[i][2], rail_base[i])
	# dressing: crates and a rope coil below, clock parts and a workbench in the works
	for cr in [[Vector3(47.0, FLOORS[0], 70.0), 0.9, 0.2], [Vector3(47.1, FLOORS[0] + 0.9, 70.1), 0.7, 0.6], [Vector3(47.2, FLOORS[0], 71.2), 0.8, -0.3],
			[Vector3(53.2, FLOORS[1], 73.0), 0.85, 0.4], [Vector3(53.1, FLOORS[1], 71.7), 0.7, -0.2]]:
		var cp: Vector3 = cr[0]
		var s: float = cr[1]
		c.box(wood, cp + Vector3(0, s * 0.5, 0), Vector3(s, s, s), Color(0.5, 0.4, 0.28), Basis(Vector3.UP, cr[2]))
		Kit.col_box(b, cp + Vector3(0, s * 0.5, 0), Vector3(s, s, s), Basis(Vector3.UP, cr[2]))
	c.cyl(paint, Vector3(48.4, FLOORS[0], 72.9), 0.4, 0.4, 0.18, 10, Color(0.55, 0.47, 0.34))
	var wb := Vector3(47.0, FLOORS[2], 69.0) # the workbench in the works, against the west wall
	c.box(wood, wb + Vector3(0, 0.88, 0), Vector3(0.8, 0.08, 2.0), plank * Color(0.8, 0.8, 0.8))
	for sz in [-0.9, 0.9]:
		c.box(wood, wb + Vector3(0, 0.42, sz), Vector3(0.7, 0.84, 0.08), plank * Color(0.6, 0.6, 0.6))
	Kit.col_box(b, wb + Vector3(0, 0.46, 0), Vector3(0.8, 0.92, 2.0))
	for k in 4:
		c.cyl(metal, wb + Vector3(0.1, 0.92, -0.7 + k * 0.42), 0.14 - k * 0.02, 0.14 - k * 0.02, 0.04, 10, Color(0.55, 0.45, 0.2))
	# the cast-iron frame of the going train (the gears turn between its plates)
	var gf := Vector3(49.85, FLOORS[2], 70.2)
	for z in [-0.42, 0.42]:
		c.box(metal, gf + Vector3(0, 1.3, z), Vector3(2.9, 0.08, 0.06), iron)
		c.box(metal, gf + Vector3(0, 2.55, z), Vector3(2.9, 0.08, 0.06), iron)
		for x in [-1.42, 1.42]:
			c.box(metal, gf + Vector3(x, 1.3, z), Vector3(0.1, 2.6, 0.08), iron)
	c.box(metal, gf + Vector3(0, 0.05, 0), Vector3(3.0, 0.1, 1.1), iron)
	Kit.col_box(b, gf + Vector3(0, 1.3, 0), Vector3(3.0, 2.6, 1.0))
	# the drive shaft up to the dials' motion works, a rod and a little gearbox behind each face
	c.cyl(metal, gf + Vector3(-0.85, 2.55, 0), 0.035, 0.035, FLOORS[3] - FLOORS[2] - 2.55, 6, iron)
	for f in _faces():
		var n: Vector3 = f[1]
		var inner: Vector3 = f[0] - n * (WT * 0.5 + 0.35)
		c.box(metal, inner, Vector3(0.36, 0.36, 0.36), iron)
		c.cyl(metal, Vector3(inner.x, FLOORS[3], inner.z), 0.03, 0.03, FACE_Y - FLOORS[3], 6, iron)
		c.beam(metal, inner, inner + n * 0.3, 0.05, 0.05, iron)
	# the bell's oak headstock beam across the top room
	c.box(wood, Vector3(C.x, WALL_TOP - 0.45, C.z), Vector3(8.0, 0.4, 0.4), plank * Color(0.55, 0.55, 0.55))
	for x in [46.4, 53.6]:
		c.box(wood, Vector3(x, (FLOORS[3] + WALL_TOP) * 0.5 - 0.2, C.z), Vector3(0.3, WALL_TOP - FLOORS[3] - 0.4, 0.3), plank * Color(0.55, 0.55, 0.55))
		Kit.col_box(b, Vector3(x, (FLOORS[3] + WALL_TOP) * 0.5, C.z), Vector3(0.3, WALL_TOP - FLOORS[3], 0.3))
	# the plaster underside of the roof
	c.box(c._b("stucco"), Vector3(C.x, WALL_TOP - 0.05, C.z), Vector3(8.0, 0.1, 8.0), Color(0.55, 0.53, 0.5), Basis.IDENTITY, 4)
	# lanterns hung from each storey's ceiling on a chain (the lights sit in them), cold glow at the top
	for lt in [[Vector3(50.6, 4.4, 70.8), FLOORS[1] - 0.3, Color(1.0, 0.7, 0.4), 2.4, 9.0], [Vector3(51.6, 10.4, 70.2), FLOORS[2] - 0.3, Color(1.0, 0.68, 0.38), 2.0, 8.5],
			[Vector3(48.6, 16.6, 71.4), FLOORS[3] - 0.3, Color(1.0, 0.7, 0.4), 2.2, 9.0]]:
		var lp: Vector3 = lt[0]
		c.box(c._b("lamp"), lp, Vector3(0.2, 0.3, 0.2), Color.WHITE)
		c.box(metal, lp + Vector3(0, 0.17, 0), Vector3(0.26, 0.04, 0.26), iron)
		c.box(metal, lp - Vector3(0, 0.17, 0), Vector3(0.22, 0.03, 0.22), iron)
		c.beam(metal, lp + Vector3(0, 0.19, 0), Vector3(lp.x, lt[1], lp.z), 0.02, 0.02, iron)
		c.halo_xfs.append(Transform3D(Basis().scaled(Vector3(0.5, 0.5, 0.5)), lp))
		_light(lp - Vector3(0, 0.3, 0), lt[2], lt[3], lt[4])
	_light(Vector3(C.x, 21.0, C.z), Color(0.62, 0.72, 1.0), 1.4, 9.0) # moonlight through the faces


func _light(p: Vector3, col: Color, e: float, r: float) -> void:
	var l := OmniLight3D.new()
	l.position = p
	l.light_color = col
	l.light_energy = e
	l.omni_range = r
	l.omni_attenuation = 1.25
	l.shadow_enabled = false
	add_child(l)
	lights.append(l)
	light_base.append(e)


# ================================================================ the moving parts
func _moving_parts(c) -> void:
	var iron := StandardMaterial3D.new()
	iron.albedo_color = Color(0.16, 0.16, 0.17)
	iron.metallic = 0.7
	iron.roughness = 0.45
	var brass := StandardMaterial3D.new()
	brass.albedo_color = Color(0.72, 0.55, 0.24)
	brass.metallic = 0.85
	brass.roughness = 0.35
	var bronze := StandardMaterial3D.new()
	bronze.albedo_color = Color(0.42, 0.3, 0.16)
	bronze.metallic = 0.8
	bronze.roughness = 0.42
	# the going train: four gears on axles across the frame (radius, teeth, centre x/y, brass?)
	var gf := Vector3(49.85, FLOORS[2], 70.2)
	var defs := [[0.78, 40, Vector2(-0.85, 1.25), false], [0.34, 16, Vector2(0.24, 1.25), true], [0.55, 28, Vector2(0.24, 2.12), false], [0.27, 15, Vector2(0.95, 1.72), true]]
	var sgn := 1.0
	for d in defs:
		var mi := MeshInstance3D.new()
		mi.mesh = _gear_mesh(c, d[0], d[1])
		mi.material_override = brass if d[3] else iron
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mi.visibility_range_end = 45.0
		var pv := Node3D.new()
		pv.position = gf + Vector3(d[2].x, d[2].y, 0)
		add_child(pv)
		pv.add_child(mi)
		mi.rotation.x = PI * 0.5 # the gear's axis along z
		gears.append([pv, d[0], sgn])
		sgn = -sgn
	# the pendulum: crutch up through the slot, rod and bob below
	pendulum = Node3D.new()
	pendulum.name = "Pendulum"
	pendulum.position = PIVOT
	add_child(pendulum)
	var pb = c.new_batch()
	c.box(pb, Vector3(0, -1.65, 0), Vector3(0.035, 3.3, 0.035), Color.WHITE)
	c.box(pb, Vector3(0, 0.75, 0), Vector3(0.03, 1.5, 0.03), Color.WHITE)
	c.cyl(pb, Vector3(0, -3.45, -0.06), 0.34, 0.34, 0.12, 16, Color.WHITE, true, Basis(Vector3.RIGHT, PI * 0.5))
	pendulum.add_child(_mi(pb, brass, 45.0))
	# the great bell on its headstock, swinging gently
	bell = Node3D.new()
	bell.name = "Bell"
	bell.position = Vector3(C.x, WALL_TOP - 0.65, C.z)
	add_child(bell)
	var bb = c.new_batch()
	var prof := [[0.0, 0.18], [-0.08, 0.36], [-0.3, 0.42], [-0.62, 0.48], [-0.9, 0.6], [-1.08, 0.76], [-1.18, 0.8], [-1.22, 0.74]]
	for i in prof.size() - 1:
		var y0: float = prof[i][0]
		var y1: float = prof[i + 1][0]
		c.cyl(bb, Vector3(0, y1, 0), prof[i + 1][1], prof[i][1], y0 - y1, 16, Color.WHITE, false)
	c.cyl(bb, Vector3(0, -1.22, 0), 0.7, 0.62, 0.9, 16, Color(0.4, 0.4, 0.4), false) # the dark inside
	c.box(bb, Vector3(0, 0.08, 0), Vector3(0.3, 0.16, 0.3), Color.WHITE)
	c.box(bb, Vector3(0, -0.95, 0), Vector3(0.05, 0.8, 0.05), Color(0.5, 0.5, 0.5))
	c.cyl(bb, Vector3(0, -1.4, 0), 0.1, 0.1, 0.12, 8, Color(0.5, 0.5, 0.5))
	bell.add_child(_mi(bb, bronze, 45.0))
	# the four dials (one translucent mesh) and their hands
	var sh := Shader.new()
	sh.code = DIAL_SHADER
	dial_mat = ShaderMaterial.new()
	dial_mat.shader = sh
	var db = c.new_batch()
	var hand_mesh := BoxMesh.new()
	hand_mesh.size = Vector3(1, 1, 1)
	for f in _faces():
		var n: Vector3 = f[1]
		var r: Vector3 = f[2]
		var dc: Vector3 = f[0] + n * 0.12
		var R := FACE_R + 0.01
		db.quad(dc - r * R - Vector3.UP * R, dc - r * R + Vector3.UP * R, dc + r * R + Vector3.UP * R, dc + r * R - Vector3.UP * R, n, Color.WHITE)
		for minute in [false, true]:
			var pv := Node3D.new()
			pv.position = dc + n * (0.06 if minute else 0.04)
			var base := Basis(r, Vector3.UP, n)
			pv.basis = base
			add_child(pv)
			var h := MeshInstance3D.new()
			h.mesh = hand_mesh
			h.material_override = iron
			var L := 1.3 if minute else 0.85
			h.scale = Vector3(0.07 if minute else 0.1, L, 0.025)
			h.position = Vector3(0, L * 0.5 - 0.12, 0)
			h.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			h.visibility_range_end = 220.0
			pv.add_child(h)
			hands.append([pv, base, minute])
	var dials := _mi(db, dial_mat, 0.0)
	dials.name = "ClockFaces"
	add_child(dials)


func _mi(bt, mat: Material, range_end: float) -> MeshInstance3D:
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, bt.arrays())
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	if range_end > 0.0:
		mi.visibility_range_end = range_end
	return mi


## A spur gear (axis +y): rim, teeth, four spokes and a hub, about 0.08 m thick.
static func _gear_mesh(c, r: float, teeth: int) -> ArrayMesh:
	var bt = c.new_batch()
	var th := 0.08
	var w := Color.WHITE
	c.cyl(bt, Vector3(0, -th * 0.5, 0), r, r, th, teeth, w, false)
	c.cyl(bt, Vector3(0, -th * 0.5, 0), r * 0.8, r * 0.8, th, teeth, w * Color(0.7, 0.7, 0.7), false)
	for s in teeth:
		var a := TAU * s / teeth
		var d := Vector3(cos(a), 0, sin(a))
		var b := Basis(Vector3.UP.cross(d), Vector3.UP, d)
		c.box(bt, d * (r + 0.045), Vector3(TAU * r / teeth * 0.5, th, 0.1), w, b)
	# the rim's faces (an annulus each side)
	for side in [1.0, -1.0]:
		for s in teeth:
			var a0 := TAU * s / teeth
			var a1 := TAU * (s + 1) / teeth
			var d0 := Vector3(cos(a0), 0, sin(a0))
			var d1 := Vector3(cos(a1), 0, sin(a1))
			var y := Vector3(0, th * 0.5 * side, 0)
			bt.quad(y + d0 * r * 0.8, y + d0 * r, y + d1 * r, y + d1 * r * 0.8, Vector3(0, side, 0), w)
	for k in 4:
		var a := TAU * k / 4.0 + 0.4
		c.beam(bt, Vector3.ZERO, Vector3(cos(a), 0, sin(a)) * r * 0.82, 0.06 + r * 0.04, th * 0.8, w)
	c.cyl(bt, Vector3(0, -th * 0.9, 0), r * 0.16, r * 0.16, th * 1.8, 10, w)
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, bt.arrays())
	return mesh


# ================================================================ runtime
func inside(p: Vector3) -> bool:
	return INNER.grow(0.1).has_point(Vector2(p.x, p.z)) and p.y > -0.5 and p.y < WALL_TOP


func _process(delta: float) -> void:
	_t += delta
	if main == null:
		main = Kit.find_main(self)
	if main == null or main.player == null:
		return
	var p = main.player
	var pp: Vector3 = p.global_position
	if poi == null and main.get("hunt") != null and main.hunt.get("poi_root") != null:
		_register_poi()
	var in_now := inside(pp)
	Kit.indoor_arm(_arm, main, in_now)
	if not _flag_done and Kit.can_drop(main):
		_flag_done = true
		if Kit.wanted_flag(main, "clocktower"):
			drop_sol_at_door()
	if in_now and pp.y > FLOORS[3] - 0.5 and not top_reached:
		top_reached = true
		var au := get_node_or_null("/root/Audio")
		if au != null and au.has_method("play_at"):
			au.play_at("manhole_clank", bell.global_position, -14.0) # AUDIO HOOK: the bell stirs
	if in_now and pp.y > FLOORS[1] + 1.0:
		_ambush()
	# the works: the escape wheel ticks once a second, the train follows; the pendulum beats
	var beat := floorf(_t) + smoothstep(0.0, 0.12, fmod(_t, 1.0))
	var w1 := 0.035
	for g in gears:
		var pv: Node3D = g[0]
		pv.rotation.z = beat * w1 * 0.78 / float(g[1]) * float(g[2])
	pendulum.rotation.z = 0.11 * sin(_t * PI)
	bell.rotation.x = 0.02 * sin(_t * 0.7) + (0.06 * sin(_t * 3.0) * exp(-fmod(_t, 30.0)) if top_reached else 0.0)
	# the hands tell the game's own time
	var hours: float = float(main.get("time_of_day")) * 24.0 if main.get("time_of_day") != null else 0.0
	for h in hands:
		var a: float = (fmod(hours, 1.0) * TAU) if h[2] else (fmod(hours, 12.0) / 12.0 * TAU)
		(h[0] as Node3D).basis = (h[1] as Basis) * Basis(Vector3.BACK, -a)
	# the faces glow from inside at night
	var night := 1.0
	var lm = main.get("lamp_mat")
	if lm != null:
		night = clampf((float(lm.emission_energy_multiplier) - 0.2) / 3.0, 0.0, 1.0)
	dial_mat.set_shader_parameter("glow", lerpf(0.75, 1.45, night))
	for i in lights.size() - 1:
		lights[i].light_energy = light_base[i] * (0.9 + 0.08 * sin(_t * (6.0 + i) + i) + 0.03 * sin(_t * 17.0 + i * 2.0))


## The chest's loot.gd cache entry (the "fixed" spot at CHEST_POS), once loot exists.
func chest_cache():
	if chest == null and main != null and main.get("loot") != null:
		for cc in main.loot.caches:
			if Vector3(cc.pos).distance_to(CHEST_POS) < 0.5:
				chest = cc
	return chest


func _register_poi() -> void:
	poi = PoiScript.new()
	poi.type = "clocktower"
	poi.display_name = "Vesper Clock Tower"
	poi.def = {"label": "Clock Tower", "color": Color(0.95, 0.82, 0.45), "blurb": "Climb the clock tower. Something is kept at the top.",
		"tithe": 0, "reward": -1, "day": [], "night": []}
	poi.is_cleared = func() -> bool:
		var cc = chest_cache()
		return cc != null and bool(cc.opened)
	poi.position = C
	main.hunt.register_poi(poi)


## Night, once per Hunt (or session): a vampire drops from the works onto the pendulum floor.
func _ambush() -> void:
	if ambush_done:
		return
	ambush_done = true
	if main.is_day() or main.get("enemies_root") == null:
		return
	var e: CharacterBody3D = load("res://scripts/enemy.gd").new()
	e.main = main
	e.kind = 0
	e.position = Vector3(52.5, FLOORS[2] + 0.4, 69.5)
	main.enemies_root.add_child(e)
	ambusher = e
	if main.get("hud") != null:
		main.hud.popup("SOMETHING STIRS IN THE WORKS")


## ?clocktower: Sol at the tower door, facing it.
func drop_sol_at_door() -> void:
	Kit.drop_sol(main, DOOR_OUT, Vector3(0, 0, -1))
