extends RefCounted
## Shared pieces for the enterable landmarks (map/cemetery_office.gd, map/clock_tower.gd):
## walls with real openings and colliders, floors with holes, masonry stair flights with a ramp
## collider, railings, camera-only blockers, the indoor camera arm and the URL / command-line
## flags that drop Sol at a door. Geometry goes into city.gd's merged chunk batches (a handful of
## draws for a whole building); colliders go on one StaticBody3D per landmark (layer 1, so the
## navmesh bake and the camera spring see them too).

const WS = preload("res://scripts/world_scale.gd")
const INDOOR_ARM := 2.5 # the camera arm while Sol is inside (the street's is 4.8)


## One static body per landmark for its colliders (layer 1, under city.collider_root).
static func body(c, name: String) -> StaticBody3D:
	var b := StaticBody3D.new()
	b.name = name
	b.collision_layer = 1
	b.collision_mask = 0
	c.collider_root.add_child(b)
	return b


static func col_box(b: StaticBody3D, center: Vector3, size: Vector3, basis := Basis()) -> void:
	var cs := CollisionShape3D.new()
	var sh := BoxShape3D.new()
	sh.size = size
	cs.shape = sh
	cs.transform = Transform3D(basis, center)
	b.add_child(cs)


## A box that is drawn and collides.
static func solid(c, b: StaticBody3D, bt, center: Vector3, size: Vector3, col: Color, skip := 0) -> void:
	c.box(bt, center, size, col, Basis.IDENTITY, skip)
	if b != null:
		col_box(b, center, size)


## An axis-aligned wall on the line a -> b (along x or z), thickness t centred on the line,
## from y0 to y1, with openings [[s0, s1, h0, h1, blocked]] (metres along the wall from a).
## A blocked opening (a window) still gets an invisible collider. Returns nothing; the pieces are
## drawn into bt and collide on b.
static func wall(c, b: StaticBody3D, bt, a: Vector3, e: Vector3, y0: float, y1: float, t: float, holes: Array, col: Color) -> void:
	var d := e - a
	d.y = 0.0
	var L := d.length()
	var u := d / L
	var along_x := absf(u.x) > 0.5
	var piece := func(s0: float, s1: float, h0: float, h1: float, draw: bool) -> void:
		if s1 - s0 < 0.001 or h1 - h0 < 0.001:
			return
		var ctr := a + u * (s0 + s1) * 0.5
		ctr.y = (h0 + h1) * 0.5
		var size := Vector3(s1 - s0, h1 - h0, t) if along_x else Vector3(t, h1 - h0, s1 - s0)
		if draw:
			c.box(bt, ctr, size, col)
		if b != null:
			col_box(b, ctr, size)
	# columns between every opening edge; in each, the solid runs between the openings over it
	var cuts := [0.0, L]
	for h in holes:
		cuts.append(clampf(h[0], 0.0, L))
		cuts.append(clampf(h[1], 0.0, L))
	cuts.sort()
	for i in cuts.size() - 1:
		var s0: float = cuts[i]
		var s1: float = cuts[i + 1]
		if s1 - s0 < 0.001:
			continue
		var mid := (s0 + s1) * 0.5
		var spans: Array = []
		for h in holes:
			if mid > h[0] and mid < h[1]:
				spans.append(h)
		spans.sort_custom(func(p, q): return p[2] < q[2])
		var y := y0
		for h in spans:
			piece.call(s0, s1, y, maxf(h[2], y), true)
			if h.size() > 4 and h[4]:
				piece.call(s0, s1, maxf(h[2], y), h[3], false)
			y = maxf(y, h[3])
		piece.call(s0, s1, y, y1, true)


## r minus the holes, as a few rectangles (grid split on every hole edge, merged along x).
static func rects_minus(r: Rect2, holes: Array) -> Array:
	var xs := [r.position.x, r.end.x]
	var zs := [r.position.y, r.end.y]
	for h: Rect2 in holes:
		var k := h.intersection(r)
		if not k.has_area():
			continue
		xs.append_array([k.position.x, k.end.x])
		zs.append_array([k.position.y, k.end.y])
	xs.sort()
	zs.sort()
	var out: Array = []
	for j in zs.size() - 1:
		if zs[j + 1] - zs[j] < 0.001:
			continue
		var run_x0 := INF
		var run_x1 := INF
		for i in xs.size() - 1:
			if xs[i + 1] - xs[i] < 0.001:
				continue
			var mid := Vector2((xs[i] + xs[i + 1]) * 0.5, (zs[j] + zs[j + 1]) * 0.5)
			var open := false
			for h: Rect2 in holes:
				if h.has_point(mid):
					open = true
			if open:
				if run_x0 != INF:
					out.append(Rect2(run_x0, zs[j], run_x1 - run_x0, zs[j + 1] - zs[j]))
					run_x0 = INF
			else:
				if run_x0 == INF:
					run_x0 = xs[i]
				run_x1 = xs[i + 1]
		if run_x0 != INF:
			out.append(Rect2(run_x0, zs[j], run_x1 - run_x0, zs[j + 1] - zs[j]))
	return out


## A floor slab (top at y, thickness th) over r minus the holes; drawn and colliding.
static func floor_slab(c, b: StaticBody3D, bt, under, r: Rect2, holes: Array, y: float, th: float, col: Color, under_col: Color) -> void:
	for q: Rect2 in rects_minus(r, holes):
		var ctr := Vector3(q.get_center().x, y - th * 0.5, q.get_center().y)
		c.box(bt, ctr, Vector3(q.size.x, th, q.size.y), col, Basis.IDENTITY, 8)
		if under != null:
			c.box(under, ctr, Vector3(q.size.x, th, q.size.y), under_col, Basis.IDENTITY, 1 | 2 | 4 | 16 | 32)
		if b != null:
			col_box(b, ctr, Vector3(q.size.x, th, q.size.y))


## A masonry stair flight against a wall: from p0 (the middle of its bottom edge, at floor y0)
## along `dir` (unit, flat) for `run` metres, up to y1, `w` wide. Solid down to base_y (no gap
## to get stuck under). Steps are drawn; the collider is a smooth wedge under the step noses.
static func flight(c, b: StaticBody3D, step_bt, side_bt, p0: Vector3, dir: Vector3, run: float, y0: float, y1: float, w: float, base_y: float, col: Color, side_col: Color) -> void:
	var n := maxi(int(round((y1 - y0) / WS.STAIR_RISE)), 1) # WORLD SCALE: ~0.175 m risers
	var rise := (y1 - y0) / n
	var tread := run / n
	var side := Vector3(-dir.z, 0, dir.x) # left of the walking direction
	for k in n:
		var top := y0 + rise * (k + 1)
		var mid := p0 + dir * tread * (k + 0.5)
		var size := Vector3(absf(dir.x) * tread + absf(side.x) * w, top - base_y, absf(dir.z) * tread + absf(side.z) * w)
		var ctr := Vector3(mid.x, (top + base_y) * 0.5, mid.z)
		# treads lighter, the solid body below in the side colour
		c.box(side_bt, ctr - Vector3(0, 0.03, 0), size - Vector3(0, 0.06, 0), side_col, Basis.IDENTITY, 4)
		c.box(step_bt, Vector3(mid.x, top - 0.03, mid.z) - dir * 0.015, Vector3(absf(dir.x) * (tread + 0.03) + absf(side.x) * w, 0.06, absf(dir.z) * (tread + 0.03) + absf(side.z) * w), col, Basis.IDENTITY, 8)
	if b == null:
		return
	var hw := side * w * 0.5
	var p1 := p0 + dir * run
	var pts := PackedVector3Array()
	for q in [p0 - hw, p0 + hw]:
		pts.append(Vector3(q.x, base_y, q.z))
		pts.append(Vector3(q.x, y0 + 0.02, q.z))
	for q in [p1 - hw, p1 + hw]:
		pts.append(Vector3(q.x, base_y, q.z))
		pts.append(Vector3(q.x, y1, q.z))
	var cs := CollisionShape3D.new()
	var sh := ConvexPolygonShape3D.new()
	sh.points = pts
	cs.shape = sh
	b.add_child(cs)
	# a thin box along the walking surface too: the navmesh parser reads boxes the same way in
	# every orientation (a convex hull's top face can come out facing down for some directions)
	var s0 := Vector3(p0.x, y0 + 0.02, p0.z)
	var s1 := Vector3(p1.x, y1, p1.z)
	var z := (s1 - s0).normalized()
	var x := Vector3.UP.cross(z).normalized()
	var y := z.cross(x)
	col_box(b, (s0 + s1) * 0.5 - y * 0.06 + Vector3(0, 0.005, 0), Vector3(w, 0.12, s0.distance_to(s1)), Basis(x, y, z))


## An iron railing from a to b (points on the walking surface): posts, a handrail, a mid rail,
## and a collider 1.05 m tall so nobody walks off the edge. `push` moves the collider off the
## walkway (toward the drop), so a 1.8 m stair keeps a lane on the navmesh for 0.6 m agents.
## With base_y the collider is a solid balustrade down to that floor, so nothing (nor the navmesh's
## ledge filter) sees the drop under the handrail.
static func railing(c, b: StaticBody3D, bt, a: Vector3, e: Vector3, col: Color, push := Vector3.ZERO, base_y := NAN) -> void:
	var h := 0.95
	c.beam(bt, a + Vector3(0, h, 0), e + Vector3(0, h, 0), 0.05, 0.05, col)
	c.beam(bt, a + Vector3(0, h * 0.5, 0), e + Vector3(0, h * 0.5, 0), 0.025, 0.025, col)
	var L := a.distance_to(e)
	var n := maxi(int(ceilf(L / 1.0)), 1)
	for k in n + 1:
		var p := a.lerp(e, float(k) / n)
		c.box(bt, p + Vector3(0, h * 0.5, 0), Vector3(0.04, h, 0.04), col)
	if b != null:
		var d := e - a
		var z := d.normalized()
		var x := Vector3.UP.cross(z).normalized()
		var y := z.cross(x)
		if is_nan(base_y):
			col_box(b, (a + e) * 0.5 + Vector3(0, 0.55, 0) + push, Vector3(0.12, 1.1, L), Basis(x, y, z))
		else:
			var side := Vector3(-z.z, 0, z.x).normalized() * 0.06
			var pts := PackedVector3Array()
			for q in [a + push, e + push]:
				for sd in [side, -side]:
					pts.append(Vector3(q.x, base_y, q.z) + sd)
					pts.append(q + Vector3(0, 1.1, 0) + sd)
			var cs := CollisionShape3D.new()
			var sh := ConvexPolygonShape3D.new()
			sh.points = pts
			cs.shape = sh
			b.add_child(cs)


# ---------------------------------------------------------------- runtime helpers
## Walk up from n to the node that owns the player (main.gd).
static func find_main(n: Node) -> Node:
	var m: Node = n.get_parent()
	while m != null and m.get("player") == null:
		m = m.get_parent()
	return m


## Tighter camera arm while Sol is inside, and no rain falling through the ceiling (state: a
## Dictionary the landmark keeps).
static func indoor_arm(state: Dictionary, m, inside: bool) -> void:
	if inside == bool(state.get("inside", false)):
		return
	state.inside = inside
	var p = m.player
	var atmo = m.get("atmo")
	var rain = atmo.get("rain") if atmo != null else null
	if inside:
		state.arm0 = p.cam_arm
		p.cam_arm = INDOOR_ARM
		if rain != null:
			state.rain = rain.visible
			rain.visible = false
	else:
		if is_equal_approx(p.cam_arm, INDOOR_ARM):
			p.cam_arm = float(state.get("arm0", 4.8))
		if rain != null and state.has("rain"):
			rain.visible = bool(state.rain)


## ?name in the web build, --name on the command line.
static func wanted_flag(m, name: String) -> bool:
	return ("--" + name) in OS.get_cmdline_user_args() or (m != null and m.has_method("_url_flag") and m._url_flag(name))


## A flag drop waits for the game to start and the Hunt's Descent to finish.
static func can_drop(m) -> bool:
	if m == null or not m.started or m.player == null:
		return false
	if m.get("hunt") != null and String(m.hunt.state) in ["idle", "deploy"]:
		return false
	return true


## Put Sol at pos facing `face` (flat), the camera behind him.
static func drop_sol(m, pos: Vector3, face: Vector3) -> void:
	var p = m.player
	p.global_position = pos + Vector3(0, 0.15, 0)
	p.velocity = Vector3.ZERO
	var yaw := atan2(face.x, face.z)
	p.facing = yaw
	p.cam_yaw = atan2(-face.x, -face.z)
	if p.visual != null:
		p.visual.rotation.y = yaw
	p.has_safe = false
