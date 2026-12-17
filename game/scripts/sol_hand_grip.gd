extends RefCounted
## Sol's sword hand (the owner: "the sword... his hand look crazy").
##
## The rig has no finger bones: Sol's hands are rigid sculpted fists (tools/build_sol_modular.gd puts
## sol_mod_hand_src.glb on the RightHand / LeftHand bones), and the fist was sculpted round a thin rod,
## so its finger tunnel is barely a centimetre across. The generated weapons were fitted by their
## bounding boxes (tools/build_gear_assets.gd): their grips came out 4-11 cm thick and, on the curved
## or hooked ones (katana, scythe), off the fist's axis, so the hand sat beside a fat handle (or beside
## nothing at all) and read as a dark lump. Nothing is rebuilt offline; at runtime:
##
##   fit_weapon()  cuts the built weapon into cross-sections along the grip socket's axis (HandR/Blade:
##                 +Z along the handle toward the blade), finds the grip's centre line, its radius, the
##                 guard above it and the pommel below, then
##                   - lines the grip up with the fist's tunnel axis (centred, straightened a little),
##                   - slides it so the guard sits GUARD_GAP above the thumb and index knuckle,
##                   - slims a grip thicker than GRIP_R (a haft: SHAFT_R) down to it (a copy of the
##                     mesh: the scene's own mesh is never touched), easing back out into the guard
##                     and the pommel.
##   fist_mesh()   what a finger rig's curl would do: the fist's tunnel opened to the grip's radius
##                 (vertices near the axis pushed out radially, falling off by TUNNEL_FALLOFF), so the
##                 curled fingers close round the handle's surface instead of through it.
##   closed_left() the left hand as a closed fist on its own tunnel (the right fist mirrored), for the
##                 second hand of a two-handed grip and the left dagger.
##   report()      grip metrics for the smoke test and tests/shots_hand.gd.
## Everything is cached per model (the measure, the slimmed meshes, the fists), so a weapon swap costs
## the cut once per model per session.

## The right fist along its tunnel axis, measured from the hand mesh in the socket's frame (m): how far
## it reaches toward the thumb (the guard side) and toward the little finger (the pommel side).
const FIST_TOP := 0.055
const FIST_BOTTOM := -0.059
const GUARD_GAP := 0.006 # between the thumb / index knuckle and the guard
const GRIP_R := 0.0155 # a sword grip in the fist: ~3 cm across
const SHAFT_R := 0.0175 # a pole or a hammer haft
const TUNNEL_FALLOFF := 0.05 # how far out from the axis the fist eases back to its sculpted shape
const MAX_SHIFT := 0.1 # the furthest a weapon is slid along its grip
const MAX_TILT := 0.14 # the most the grip is straightened (about 8 deg)
const SHAFT_HEAD := 0.032 # a wide stretch this long on a shaft is its head, not a collar
const BIN := 0.004
const ZMIN := -1.1
const ZMAX := 1.1

static var _slim_cache := {}
static var _fist_cache := {}
static var _fit_cache := {}
static var suspended := false # weapon_visual.gd build(fit = false): a blade on the ground, not in the fist


## Fit a built weapon (weapon_visual.gd / weapon_forge.gd: a Node3D whose parent is the grip socket)
## to the fist. Returns the fit (also stored as the node's "grip_fit" meta). `shaft`: a pole or haft.
static func fit_weapon(node: Node3D, shaft := false) -> Dictionary:
	if node == null or suspended:
		return {}
	if node.has_meta("grip_fit"):
		return node.get_meta("grip_fit")
	var meshes := _meshes(node)
	if meshes.is_empty():
		return {}
	# the measure is the same for every copy of a model: cached by its meshes and their placement
	var mkey := "%s|%s" % [str(shaft), str(node.transform)]
	for e in meshes:
		mkey += "|%d %s" % [e[0].mesh.get_rid().get_id(), str(e[1])]
	var fit: Dictionary
	if _fit_cache.has(mkey):
		fit = (_fit_cache[mkey] as Dictionary).duplicate()
	else:
		var bins := _empty_bins()
		for e in meshes:
			_slice_into(bins, e[0].mesh, node.transform * e[1])
		fit = measure(bins, shaft)
		_fit_cache[mkey] = fit.duplicate()
	if fit.is_empty():
		return {}
	# line the grip up with the tunnel axis, then slide it so the guard clears the knuckles
	var dz := 0.0
	if float(fit.guard) < 1.0 and not shaft:
		dz = clampf(FIST_TOP + GUARD_GAP - float(fit.guard), -MAX_SHIFT, MAX_SHIFT)
	node.transform = Transform3D(Basis(), Vector3(0, 0, dz)) * _line_xf(fit) * node.transform
	fit.shift = dz
	if float(fit.guard) < 1.0:
		fit.guard = float(fit.guard) + dz
	fit.pommel = float(fit.pommel) + dz
	fit.top = float(fit.top) + dz
	# slim a thick grip (mesh copies; the fit is in the socket's frame, so each mesh goes there and back)
	var want := SHAFT_R if shaft else GRIP_R
	fit.r = float(fit.r_h)
	if float(fit.r_h) > want * 1.12:
		var k := want / float(fit.r_h)
		for e in meshes:
			var mi: MeshInstance3D = e[0]
			var to_s: Transform3D = node.transform * e[1]
			var key := "%d|%s|%.4f|%.4f|%.4f" % [mi.mesh.get_rid().get_id(), str(to_s), float(fit.pommel), float(fit.top), k]
			if not _slim_cache.has(key):
				_slim_cache[key] = _slim(mi.mesh, to_s, fit, k)
			if _slim_cache[key] != null:
				mi.mesh = _slim_cache[key]
		fit.r = want
	node.set_meta("grip_fit", fit)
	return fit


## The grip of a weapon from its cross-sections in the socket's frame (`bins`: _slice_into): the
## centre line through the fist (c0 at z = 0, slope per metre of z), the grip radius r_h, the guard's
## underside (9 = none), the top of the pommel (or the butt end) and `top`, where the slimming stops
## (the guard, or a shaft's head). Empty if nothing runs through the fist.
static func measure(bins: Array, shaft := false, guard_reach := 0.4) -> Dictionary:
	# first pass: the cross-sections inside the fist, each the cluster nearest the axis
	var line := _fit_line(bins, -0.04, 0.04, Vector2.ZERO, Vector2.ZERO, 0.3)
	if line.is_empty():
		return {}
	var c0: Vector2 = line.c0
	var s: Vector2 = line.s
	var r_h := _grip_radius(bins, c0, s, -0.04, 0.04)
	if r_h <= 0.002:
		return {}
	var ends := _ends(bins, c0, s, r_h, shaft, guard_reach)
	# second pass: the line over the whole grip between them (a longer baseline, a steadier tilt)
	var lo := maxf(float(ends.pommel) + 0.01, -0.16)
	var hi := minf(float(ends.top) - 0.01, 0.16)
	if hi - lo > 0.06:
		var l2 := _fit_line(bins, lo, hi, c0, s, maxf(r_h * 2.0, 0.03))
		if not l2.is_empty():
			c0 = l2.c0
			s = l2.s
			r_h = _grip_radius(bins, c0, s, lo, hi)
			ends = _ends(bins, c0, s, r_h, shaft, guard_reach)
	return {"c0": c0, "slope": s, "r_h": r_h, "guard": ends.guard, "pommel": ends.pommel, "top": ends.top, "shift": 0.0}


## A least-squares centre line c(z) = c0 + s z through the cross-sections between z0 and z1, each the
## centroid of the section's points within `rad` of the line guessed so far (c, sl).
static func _fit_line(bins: Array, z0: float, z1: float, c: Vector2, sl: Vector2, rad: float) -> Dictionary:
	var zs := PackedFloat32Array()
	var cs := PackedVector2Array()
	var z := z0
	while z <= z1 + 1e-6:
		var g := _cluster(bins, z, c + sl * z, rad)
		if g.x < 1e8:
			var g2 := _cluster(bins, z, g, minf(rad, 0.07)) # the part nearest the guess (not a blade beside it)
			if g2.x < 1e8:
				g = g2
			zs.append(z)
			cs.append(g)
		z += BIN
	if zs.size() < 4:
		return {}
	var mz := 0.0
	var mc := Vector2.ZERO
	for i in zs.size():
		mz += zs[i]
		mc += cs[i]
	mz /= zs.size()
	mc /= zs.size()
	var szz := 0.0
	var szc := Vector2.ZERO
	for i in zs.size():
		szz += (zs[i] - mz) * (zs[i] - mz)
		szc += (cs[i] - mc) * (zs[i] - mz)
	var s := szc / maxf(szz, 1e-9)
	if s.length() > MAX_TILT:
		s = s.normalized() * MAX_TILT # a wild fit: keep the tilt sane
	return {"c0": mc - s * mz, "s": s}


## The median of the sections' 85th-percentile distance from the line, between z0 and z1.
static func _grip_radius(bins: Array, c0: Vector2, s: Vector2, z0: float, z1: float) -> float:
	var radii := []
	var z := z0
	while z <= z1 + 1e-6:
		var r := _bin_radius(bins, z, c0, s, 0.06)
		if r > 0.0:
			radii.append(r)
		z += BIN
	radii.sort()
	return radii[radii.size() / 2] if not radii.is_empty() else 0.0


## Where the grip ends: up from the fist, the guard (a section much wider than the grip; on a shaft,
## its head: a wide stretch at least SHAFT_HEAD long, so a collar does not count) and down, the
## pommel (or the butt end).
static func _ends(bins: Array, c0: Vector2, s: Vector2, r_h: float, shaft: bool, guard_reach := 0.4) -> Dictionary:
	# a shaft's head sits on its line; a blade hanging beside it (the scythe's) is not its end
	var reach := 0.07 if shaft else guard_reach
	var guard := 9.0
	var top := _scan(bins, c0, s, r_h, 0.0, BIN, reach, shaft)
	if not shaft and top < 0.22 - BIN:
		guard = top
	var pommel := _scan(bins, c0, s, r_h, -0.02, -BIN, 0.07 if shaft else 0.12, shaft)
	return {"guard": guard, "top": top, "pommel": pommel}


## From z0 in steps of `step`: where the grip ends, either nothing on the line any more or a section
## much wider than the grip (on a shaft, a wide stretch at least SHAFT_HEAD long, so a collar does not
## count, nor a seam a slice or two wide where the model's shaft has a gap). Blades stop looking 0.22 m
## up (the guard is never further).
static func _scan(bins: Array, c0: Vector2, s: Vector2, r_h: float, z0: float, step: float, reach: float, shaft: bool) -> float:
	var z := z0
	var run := 0
	var gap := 0
	while z > ZMIN + BIN and z < ZMAX - BIN:
		if _bin_count(bins, z, c0, s, 0.06) == 0:
			gap += 1
			if not shaft or gap * BIN >= 0.04:
				return z - step * (gap - 0.5)
			z += step
			continue
		gap = 0
		var r := _bin_radius(bins, z, c0, s, reach, 0.97)
		var wide := r > r_h * 1.6 and r > r_h + 0.008
		run = run + 1 if wide else 0
		if run * BIN >= (SHAFT_HEAD if shaft else BIN * 0.5):
			return z - step * (run - 0.5)
		if not shaft and step > 0.0 and z > 0.22:
			return 0.22
		z += step
	return z


## The correction that puts the measured centre line on the socket's Z axis (about its point at z = 0).
static func _line_xf(fit: Dictionary) -> Transform3D:
	var c0: Vector2 = fit.c0
	var s: Vector2 = fit.slope
	var dir := Vector3(s.x, s.y, 1.0).normalized()
	var b := Basis(Quaternion(dir, Vector3.BACK)) if dir.dot(Vector3.BACK) < 0.999999 else Basis()
	return Transform3D(b, -(b * Vector3(c0.x, c0.y, 0.0)))


## A copy of `mesh` with the grip slimmed by `k` (the fit and `to_s` in the socket's frame, after the
## line-up and the slide). Only the grip's own surface moves: vertices within 1.6 grip radii of the
## line between the pommel and the guard (or a haft's head), easing back to full width over 5 mm (the knuckles stay clear of the flare) at
## either end. Null if no vertex moves.
static func _slim(mesh: Mesh, to_s: Transform3D, fit: Dictionary, k: float) -> Mesh:
	var lo: float = fit.pommel
	var hi: float = fit.top
	var r_h: float = fit.r_h
	var inv := to_s.affine_inverse()
	var out := ArrayMesh.new()
	var moved := 0
	for si in mesh.get_surface_count():
		var arr := mesh.surface_get_arrays(si)
		var v: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
		for i in v.size():
			var p := to_s * v[i]
			if p.z < lo - 0.002 or p.z > hi + 0.002:
				continue
			if Vector2(p.x, p.y).length() > r_h * 1.6:
				continue
			var ease := minf(smoothstep(lo - 0.001, lo + 0.005, p.z), 1.0 - smoothstep(hi - 0.004, hi + 0.001, p.z))
			var kk := lerpf(1.0, k, ease)
			v[i] = inv * Vector3(p.x * kk, p.y * kk, p.z)
			moved += 1
		arr[Mesh.ARRAY_VERTEX] = v
		out.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr) # a rigid mesh: stored uncompressed
		out.surface_set_material(si, mesh.surface_get_material(si))
	if moved == 0:
		return null
	out.resource_name = mesh.resource_name
	return out


## The fist with its finger tunnel opened to radius `r`: `sock` is the grip socket (Blade) in the hand
## mesh's own space (the MeshInstance3D's transform inverse times the socket's). Each vertex within TUNNEL_FALLOFF
## of the tunnel's axis (and within the fist's length) is pushed out radially, d -> r + d (F - r) / F,
## so the innermost finger surfaces land on the handle and the back of the hand stays where it was.
static func fist_mesh(src: Mesh, sock: Transform3D, r: float) -> Mesh:
	if src == null:
		return null
	var key := "%d|%.4f|%s" % [src.get_rid().get_id(), r, str(sock)]
	if _fist_cache.has(key):
		return _fist_cache[key]
	var inv := sock.affine_inverse()
	var out := ArrayMesh.new()
	var f := TUNNEL_FALLOFF
	for si in src.get_surface_count():
		var arr := src.surface_get_arrays(si)
		var v: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
		for i in v.size():
			var p := inv * v[i]
			var q := Vector2(p.x, p.y)
			var d := q.length()
			if d >= f:
				continue
			# fade the push out past the fist's ends (nothing to open beyond the thumb / little finger)
			var along := 1.0 - smoothstep(FIST_TOP - 0.004, FIST_TOP + 0.01, p.z) - smoothstep(-FIST_BOTTOM - 0.004, -FIST_BOTTOM + 0.01, -p.z)
			if along <= 0.0:
				continue
			var nd := r + d * (f - r) / f
			var dir := q / d if d > 1e-5 else Vector2(0, 1)
			var nq := q.lerp(dir * nd, along)
			v[i] = sock * Vector3(nq.x, nq.y, p.z)
		arr[Mesh.ARRAY_VERTEX] = v
		out.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
		out.surface_set_material(si, src.surface_get_material(si))
	out.resource_name = "FistGrip"
	_fist_cache[key] = out
	return out


## The left hand closed round its tunnel (BladeL): the right fist (`right_src` in HandR space, its
## socket `right_sock`, in its mesh's space) opened to `r` and mirrored onto the left socket
## `left_sock` (BladeL, in the left hand mesh's space).
## BladeL is the mirrored tunnel with its flat axis flipped back, so in the sockets' own frames the
## left fist is the right one with x negated; the triangles' winding is reversed to match.
static func closed_left(right_src: Mesh, right_sock: Transform3D, left_sock: Transform3D, r: float) -> Mesh:
	if right_src == null:
		return null
	var key := "L|%d|%.4f|%s|%s" % [right_src.get_rid().get_id(), r, str(right_sock), str(left_sock)]
	if _fist_cache.has(key):
		return _fist_cache[key]
	var opened := fist_mesh(right_src, right_sock, r)
	var m := Basis(Vector3(-1, 0, 0), Vector3(0, 1, 0), Vector3(0, 0, 1))
	var to_l := left_sock * Transform3D(m, Vector3.ZERO) * right_sock.affine_inverse()
	var nb := to_l.basis.inverse().transposed()
	var out := ArrayMesh.new()
	for si in opened.get_surface_count():
		var arr := opened.surface_get_arrays(si)
		var v: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
		var n: PackedVector3Array = arr[Mesh.ARRAY_NORMAL]
		for i in v.size():
			v[i] = to_l * v[i]
			n[i] = (nb * n[i]).normalized()
		arr[Mesh.ARRAY_VERTEX] = v
		arr[Mesh.ARRAY_NORMAL] = n
		var tg = arr[Mesh.ARRAY_TANGENT]
		if tg is PackedFloat32Array and (tg as PackedFloat32Array).size() == v.size() * 4:
			var t4: PackedFloat32Array = tg
			for i in v.size():
				var tv := (to_l.basis * Vector3(t4[i * 4], t4[i * 4 + 1], t4[i * 4 + 2])).normalized()
				t4[i * 4] = tv.x
				t4[i * 4 + 1] = tv.y
				t4[i * 4 + 2] = tv.z
				t4[i * 4 + 3] = -t4[i * 4 + 3] # the mirror flips the bitangent's handedness
			arr[Mesh.ARRAY_TANGENT] = t4
		var idx = arr[Mesh.ARRAY_INDEX]
		if idx is PackedInt32Array and (idx as PackedInt32Array).size() > 0:
			var ix: PackedInt32Array = idx
			for t in range(0, ix.size() - 2, 3):
				var a := ix[t + 1]
				ix[t + 1] = ix[t + 2]
				ix[t + 2] = a
			arr[Mesh.ARRAY_INDEX] = ix
		out.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
		out.surface_set_material(si, opened.surface_get_material(si))
	out.resource_name = "FistGripL"
	_fist_cache[key] = out
	return out


## Grip metrics of the fitted weapon `node` held in `socket` (the socket the fist's tunnel runs
## along), from the live transforms: how far the grip's centre line passes from the fist's centre
## (m), its tilt off the tunnel (deg), the guard's height above the knuckles (-1: no guard) and the
## pommel's below the little finger. Empty if the weapon was not fitted.
static func report(node: Node3D, socket: Node3D) -> Dictionary:
	if node == null or socket == null or not node.has_meta("grip_fit") or not node.is_inside_tree():
		return {}
	var fit: Dictionary = node.get_meta("grip_fit")
	var par := node.get_parent() as Node3D
	if par == null:
		return {}
	# the fitted line is the Z axis of the node's parent (the socket, or the carrier riding it)
	var to_sock := socket.global_transform.affine_inverse() * par.global_transform
	var a := to_sock * Vector3.ZERO
	var dir := (to_sock * Vector3(0, 0, 0.05) - a).normalized()
	var off := -a - dir * (-a).dot(dir)
	return {"centre_off": off.length(), "tilt_deg": rad_to_deg(dir.angle_to(Vector3.BACK)),
		"guard_above": float(fit.guard) - FIST_TOP if float(fit.guard) < 1.0 else -1.0,
		"pommel_below": FIST_BOTTOM - float(fit.pommel), "r": float(fit.r), "r_h": float(fit.r_h), "shift": float(fit.shift)}


## The weapon as it is now, measured afresh in `socket`'s frame from its live meshes (the smoke test's
## independent look at the fit): {centre_off (m), tilt_deg, guard_above (m, -1 none), pommel_below,
## r (the grip's radius now)}. Empty if no grip runs through the fist.
static func measure_live(node: Node3D, socket: Node3D, shaft := false) -> Dictionary:
	if node == null or socket == null or not node.is_inside_tree():
		return {}
	var bins := _empty_bins()
	var inv := socket.global_transform.affine_inverse()
	for e in _meshes(node):
		_slice_into(bins, e[0].mesh, inv * (e[0] as MeshInstance3D).global_transform)
	var f := measure(bins, shaft, 0.07) # the guard where it could meet the fist (not a drooping quillon tip off to the side)
	if f.is_empty():
		return {}
	var c0: Vector2 = f.c0
	var sl: Vector2 = f.slope
	return {"centre_off": c0.length(), "tilt_deg": rad_to_deg(atan(sl.length())),
		"guard_above": float(f.guard) - FIST_TOP if float(f.guard) < 1.0 else -1.0,
		"pommel_below": FIST_BOTTOM - float(f.pommel), "r": float(f.r_h)}


# ---------------------------------------------------------------- helpers
## [MeshInstance3D, its transform relative to `node`] for the weapon's rigid meshes (the whip's chain
## links swing on their own and are left out).
static func _meshes(node: Node3D) -> Array:
	var out := []
	for mi in node.find_children("*", "MeshInstance3D", true, false):
		var m := mi as MeshInstance3D
		if m.mesh == null or m.get_parent().name == "Chain":
			continue
		var xf := Transform3D()
		var n: Node = m
		while n != node and n != null:
			xf = (n as Node3D).transform * xf
			n = n.get_parent()
		out.append([m, xf])
	return out


static func _empty_bins() -> Array:
	var out := []
	out.resize(int((ZMAX - ZMIN) / BIN) + 1)
	for i in out.size():
		out[i] = []
	return out


## Cut the mesh (placed by `xf`) at every bin's z: each triangle edge crossing a bin's plane adds its
## crossing point's xy to the bin, so a long low-poly shaft still has a full cross-section everywhere.
static func _slice_into(bins: Array, mesh: Mesh, xf: Transform3D) -> void:
	for si in mesh.get_surface_count():
		if mesh.surface_get_primitive_type(si) != Mesh.PRIMITIVE_TRIANGLES:
			continue
		var arr := mesh.surface_get_arrays(si)
		var v: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
		var w := PackedVector3Array()
		w.resize(v.size())
		for i in v.size():
			w[i] = xf * v[i]
		var idx = arr[Mesh.ARRAY_INDEX]
		var ix := PackedInt32Array()
		if idx is PackedInt32Array and (idx as PackedInt32Array).size() > 0:
			ix = idx
		else:
			ix.resize(v.size())
			for i in v.size():
				ix[i] = i
		for t in range(0, ix.size() - 2, 3):
			for e in 3:
				var a := w[ix[t + e]]
				var b := w[ix[t + (e + 1) % 3]]
				if a.z > b.z:
					var tmp := a
					a = b
					b = tmp
				var dzz := b.z - a.z
				if dzz < 1e-7:
					continue
				var b0 := maxi(int(ceil((a.z - ZMIN) / BIN)), 0)
				var b1 := mini(int(floor((b.z - ZMIN) / BIN)), bins.size() - 1)
				for k in range(b0, b1 + 1):
					var tt := (ZMIN + k * BIN - a.z) / dzz
					bins[k].append(Vector2(a.x + (b.x - a.x) * tt, a.y + (b.y - a.y) * tt))


static func _bin(bins: Array, z: float) -> Array:
	var b := int(round((z - ZMIN) / BIN))
	return bins[b] if b >= 0 and b < bins.size() else []


## The centroid (xy) of the section at `z` within `rad` of `near`; x = 1e9 if none.
static func _cluster(bins: Array, z: float, near: Vector2, rad: float) -> Vector2:
	var c := Vector2.ZERO
	var n := 0
	for q: Vector2 in _bin(bins, z):
		if q.distance_to(near) <= rad:
			c += q
			n += 1
	return c / n if n > 0 else Vector2(1e9, 0)


static func _bin_radius(bins: Array, z: float, c0: Vector2, s: Vector2, within: float, pct := 0.85) -> float:
	var c := c0 + s * z
	var ds := PackedFloat32Array()
	for q: Vector2 in _bin(bins, z):
		var d := q.distance_to(c)
		if d <= within:
			ds.append(d)
	if ds.size() < 3:
		return 0.0
	ds.sort()
	return ds[mini(int(ds.size() * pct), ds.size() - 1)]


static func _bin_count(bins: Array, z: float, c0: Vector2, s: Vector2, within: float) -> int:
	var c := c0 + s * z
	var n := 0
	for q: Vector2 in _bin(bins, z):
		if q.distance_to(c) <= within:
			n += 1
	return n
