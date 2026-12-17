extends RefCounted
## Sol's sword on his back (round 3, the owner's playtest: "his sword on his back while he's walking
## and running, and when he fights he pulls the sword").
##
## The modular model's hand socket ("HandR/Blade") gets a SwordCarrier node holding whatever sword is
## equipped (the build's Sword, or weapon_visual.gd's WeaponVisual). The carrier lives either under
## the hand socket (drawn) or under a BackSocket riding the Spine02 bone (sheathed), in a dark leather
## scabbard angled from behind the right shoulder down toward the left hip, outside the coat (the
## coat's spring bones only start at the waist, so the cloth never meets it).
##
##   draw():    REACH s  the right arm swings up over the shoulder to the hilt (sol_draw_ik.gd)
##              PULL s   the blade travels out of the scabbard into the fist while the arm eases back to
##                       the clip; the first swing may already be playing (player.gd buffers it)
##   sheathe(): STOW s   the hand carries the blade back over the shoulder into the scabbard
##              LET_GO s the arm eases back down to the clip, hand empty
## The empty right hand swaps the fist mesh for HandMeshOpen (built by tools/build_sol_modular.gd) and
## the SwordWrist modifier rests (sol_modular_anim.gd `armed`). Nothing runs per frame when idle.

const DrawIK = preload("res://scripts/sol_draw_ik.gd")
const ItemDB = preload("res://scripts/items/item_db.gd")
const STOW := 0.24
const LET_GO := 0.2
const SPINE_BONE := "Spine02"
## WEAPON MOUNTS (the per-weapon field the Arsenal sets). Where a sheathed weapon rides, in Sol's
## skeleton space at rest (+X is his left, +Y up, +Z forward). The carried weapon's own frame is the
## hand's grip frame: blade along +Z from the grip, flat facing +-X.
##   bone      the bone it rides (Spine02 for the back, Hips for a belt)
##   grip      where the grip sits; with "surface": "back" its z is BACK_GAP out from the coat's back
##   dir       where the blade points (normalised for you)
##   flat      the direction the blade's flat faces (made perpendicular to dir)
##   pole      the elbow direction of the reach (sol_draw_ik.gd), from the shoulder
##   reach / pull   seconds: the hand to the grip, then the weapon out into the fist (~0.3 s total)
##   scabbard  false: no sheath drawn (an axe or a hammer hangs bare)
## An item picks one with `"mount": "<preset>"` in its item_db.gd def, or tunes one with a Dictionary
## (`{"preset": "back", "grip": Vector3(...)}`: missing keys come from the preset). Without one, the
## family default (FAMILY_MOUNT), else "back".
const MOUNTS := {
	# over the right shoulder, the blade down across the back toward the left hip
	"back": {"bone": "Spine02", "grip": Vector3(-0.16, 1.72, 0.0), "surface": "back", "dir": Vector3(0.45, -0.89, 0.0),
		"flat": Vector3(0, 0, -1), "pole": Vector3(-0.55, 0.75, -0.25), "reach": 0.15, "pull": 0.14, "scabbard": true},
	# a long or great blade: steeper, the grip higher behind the shoulder so the tip clears the calves
	"back_great": {"bone": "Spine02", "grip": Vector3(-0.13, 1.8, 0.0), "surface": "back", "dir": Vector3(0.28, -0.96, 0.0),
		"flat": Vector3(0, 0, -1), "pole": Vector3(-0.5, 0.85, -0.25), "reach": 0.17, "pull": 0.17, "scabbard": true},
	# a short blade on the left hip, worn for the cross-draw: grip forward, blade back and down
	"hip": {"bone": "Hips", "grip": Vector3(0.25, 1.0, 0.12), "dir": Vector3(0.08, -0.4, -0.91),
		"flat": Vector3(1, 0, 0), "pole": Vector3(-0.6, -0.1, 0.45), "reach": 0.13, "pull": 0.12, "scabbard": true},
	# a knife or a dagger at the right hip, blade down (a quick back-hand draw)
	"hip_right": {"bone": "Hips", "grip": Vector3(-0.25, 1.02, -0.02), "dir": Vector3(-0.08, -0.97, -0.22),
		"flat": Vector3(1, 0, 0), "pole": Vector3(-0.7, -0.2, -0.2), "reach": 0.1, "pull": 0.1, "scabbard": true},
}
const FAMILY_MOUNT := {"kukri": "hip", "longblade": "back_great",
	# the Arsenal's families (items/arsenal_data.gd TYPES carry the same preset as "mount")
	"katana": "hip", "daggers": "hip_right", "greatsword": "back_great", "halberd": "back_great",
	"scythe": "back_great", "hammer": "back", "whip": "hip_right"}
const BACK_GAP := 0.043
static var _back_z := 0.0 # the coat's back surface (measured once from the coat mesh)

var skel: Skeleton3D
var hand_socket: Node3D # HandR/Blade
var back_socket: Node3D
var carrier: Node3D
var scabbard: Node3D
var ik: Node
var fist: Node3D
var open_hand: Node3D
var mount_att: BoneAttachment3D
var mount: Dictionary = MOUNTS.back
var mount_name := "back"
var reach_t := 0.15 # the current mount's reach / pull times
var pull_t := 0.14
var drawn := true # the sword is in the hand (or on its way there)
var phase := "" # "" | reach | pull | stow | let_go
var t := 0.0
var _from := Transform3D()


func setup(model: Node3D) -> bool:
	skel = model.get_node_or_null("Skeleton3D") as Skeleton3D
	hand_socket = model.find_child("Blade", true, false) as Node3D
	if skel == null or hand_socket == null or hand_socket is MeshInstance3D or skel.find_bone(SPINE_BONE) < 0:
		return false
	var hr := hand_socket.get_parent()
	fist = hr.get_node_or_null("HandMesh") as Node3D
	open_hand = hr.get_node_or_null("HandMeshOpen") as Node3D
	# the carrier takes over the socket's contents (the build's Sword)
	carrier = Node3D.new()
	carrier.name = "SwordCarrier"
	hand_socket.add_child(carrier)
	for c in hand_socket.get_children():
		if c != carrier:
			c.reparent(carrier, false)
	# the mount (back or belt; set_mount moves it per weapon)
	mount_att = BoneAttachment3D.new()
	mount_att.name = "BackMount"
	mount_att.bone_name = SPINE_BONE
	skel.add_child(mount_att)
	back_socket = Node3D.new()
	back_socket.name = "BackSocket"
	mount_att.add_child(back_socket)
	if _back_z == 0.0:
		_back_z = _measure_back(model)
	scabbard = Node3D.new()
	scabbard.name = "Scabbard"
	back_socket.add_child(scabbard)
	# the reach
	ik = DrawIK.new()
	ik.name = "DrawIK"
	skel.add_child(ik)
	var wrist := skel.get_node_or_null("SwordWrist")
	if wrist != null:
		skel.move_child(ik, wrist.get_index()) # reach first, then the wrist (resting while it reaches)
	set_mount(MOUNTS.back, "back")
	fit_scabbard()
	return true


## The mount an item's weapon rides on when sheathed (see MOUNTS).
static func mount_for(item: Dictionary) -> Dictionary:
	var m = _mount_field(item)
	if m is Dictionary:
		var base: Dictionary = MOUNTS.get(m.get("preset", "back"), MOUNTS.back).duplicate()
		base.merge(m, true)
		return base
	return MOUNTS.get(m, MOUNTS.back)


## The preset name an item mounts on ("back", "hip", ...; a tuned Dictionary reports its preset).
static func mount_name_for(item: Dictionary) -> String:
	var m = _mount_field(item)
	if m is Dictionary:
		m = m.get("preset", "back")
	return str(m) if MOUNTS.has(m) else "back"


static func _mount_field(item: Dictionary):
	if item.is_empty():
		return "back"
	if item.has("mount"):
		return item.mount # an instance may carry its own (a test, a one-off)
	var d: Dictionary = ItemDB.get_def(item.get("id", "marrow_silver"))
	return d.get("mount", FAMILY_MOUNT.get(d.get("family", ""), "back"))


## Move the sheath to mount `m` (a MOUNTS entry, or an item's tuned one). A sheathed weapon follows.
func set_mount(m: Dictionary, mname := "") -> void:
	mount = m
	mount_name = mname
	var bone: String = m.get("bone", SPINE_BONE)
	if skel.find_bone(bone) < 0:
		bone = SPINE_BONE
	mount_att.bone_name = bone
	var z: Vector3 = Vector3(m.get("dir", Vector3(0, -1, 0))).normalized()
	var x: Vector3 = m.get("flat", Vector3(0, 0, -1))
	x = x - z * x.dot(z)
	if x.length() < 0.01:
		x = Vector3(1, 0, 0) - z * z.x
	x = x.normalized()
	var g: Vector3 = m.get("grip", Vector3(-0.16, 1.72, 0.0))
	if m.get("surface", "") == "back":
		g.z = _back_z - BACK_GAP
	var want := Transform3D(Basis(x, z.cross(x), z), g)
	back_socket.transform = skel.get_bone_global_rest(skel.find_bone(bone)).affine_inverse() * want
	reach_t = float(m.get("reach", 0.15))
	pull_t = float(m.get("pull", 0.14))
	if ik != null:
		ik.pole = m.get("pole", Vector3(-0.55, 0.75, -0.25))
	scabbard.visible = bool(m.get("scabbard", true))


## A new weapon is in the carrier: move to its mount and refit the scabbard around it.
func use_item(item: Dictionary) -> void:
	set_mount(mount_for(item), mount_name_for(item))
	if not item.is_empty() and not item.has("mount"):
		var fam: String = String(ItemDB.get_def(item.get("id", "marrow_silver")).get("family", ""))
		if fam in BARE_FAMILIES:
			scabbard.visible = false # a polearm, the hammer or the whip hangs bare on its strap
	fit_scabbard()


## The coat's back at shoulder-blade height (skeleton space z), from the coat's rest mesh.
static func _measure_back(model: Node3D) -> float:
	var coat := model.find_child("Coat", true, false) as MeshInstance3D
	var best := -0.16
	if coat == null or coat.mesh == null:
		return best
	var v: PackedVector3Array = coat.mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
	var found := false
	for p in v:
		if p.y > 1.3 and p.y < 1.56 and absf(p.x) < 0.15:
			if not found or p.z < best:
				best = p.z
				found = true
	return best


## Rebuild the scabbard around the carried sword (a weapon swap changes its length and width).
## ROUND 5 (V5): no more box. The blade is measured at FIT_STATIONS stations along its length and the
## sheath is a lofted leather body that follows it (a lens cross-section, tapering to a rounded tip),
## with a metal throat at the mouth, two locket bands where a baldric would hang it, and a chape
## over the tip. scabbard_fit() reports the fit (smoke test).
const FIT_STATIONS := 10
const RING_SIDES := 12
const BARE_FAMILIES := ["halberd", "scythe", "hammer", "whip"] # polearms, the hammer, the whip: carried bare
var _fit := {}
var _st_z: Array[float] = []
var _st_c: Array[Vector2] = []
var _st_h: Array[Vector2] = []
var _tip_z := 1.0


func fit_scabbard() -> void:
	if scabbard == null:
		return
	for c in scabbard.get_children():
		c.queue_free()
	var blade_len := 0.0
	var guard_z := 0.05
	var guard_w := 0.0
	var pts: Array[Vector3] = []
	var inv := carrier.global_transform.affine_inverse() if carrier.is_inside_tree() else Transform3D()
	for mi in carrier.find_children("*", "MeshInstance3D", true, false):
		var m := mi as MeshInstance3D
		if not m.is_visible_in_tree() or m.mesh == null:
			continue
		var rel: Transform3D = inv * m.global_transform if carrier.is_inside_tree() else _rel(m)
		var v: PackedVector3Array = m.mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
		for p in v:
			var q := rel * p
			pts.append(q)
			blade_len = maxf(blade_len, q.z)
	for q in pts:
		if q.z > -0.02 and q.z < blade_len * 0.25 and absf(q.y) > guard_w:
			guard_w = absf(q.y)
			guard_z = q.z
	if blade_len <= 0.1:
		blade_len = 1.0
	var mouth := guard_z + 0.015
	# the blade's cross-section at each station (x: thickness, y: width; centre and half-extents)
	_st_z.clear()
	_st_c.clear()
	_st_h.clear()
	var band := maxf((blade_len - mouth) / float(FIT_STATIONS) * 0.6, 0.02)
	for i in FIT_STATIONS:
		var z: float = lerpf(mouth + 0.02, blade_len - 0.02, float(i) / float(FIT_STATIONS - 1))
		var lo := Vector2(INF, INF)
		var hi := Vector2(-INF, -INF)
		for q in pts:
			if absf(q.z - z) < band and q.z > mouth:
				lo = Vector2(minf(lo.x, q.x), minf(lo.y, q.y))
				hi = Vector2(maxf(hi.x, q.x), maxf(hi.y, q.y))
		if lo.x == INF:
			if _st_h.is_empty():
				lo = Vector2(-0.01, -0.025)
				hi = Vector2(0.01, 0.025)
			else:
				lo = _st_c[-1] - _st_h[-1]
				hi = _st_c[-1] + _st_h[-1]
		_st_z.append(z)
		_st_c.append((lo + hi) * 0.5)
		_st_h.append((hi - lo) * 0.5)
	# leather over the steel: a small allowance; never wider toward the tip than at the mouth
	for i in FIT_STATIONS:
		var h: Vector2 = _st_h[i] + Vector2(0.007, 0.01)
		if i > 0:
			h = Vector2(minf(h.x, _st_h[i - 1].x), minf(h.y, _st_h[i - 1].y))
		_st_h[i] = h
	_tip_z = blade_len + 0.035
	var leather := StandardMaterial3D.new()
	leather.albedo_color = Color(0.13, 0.065, 0.045) # oxblood leather (reads brown, not a black plank)
	leather.roughness = 0.52
	leather.metallic_specular = 0.45
	leather.rim_enabled = true
	leather.rim = 0.25
	leather.rim_tint = 0.6
	var iron := StandardMaterial3D.new()
	iron.albedo_color = Color(0.46, 0.41, 0.34) # aged steel and brass fittings
	iron.metallic = 0.85
	iron.roughness = 0.3
	var body_len := _tip_z - mouth
	var zs: Array = []
	for i in 21:
		var k: float = float(i) / 20.0
		zs.append(mouth + body_len * (1.0 - pow(1.0 - k, 1.6))) # denser toward the tip
	_part(_loft(zs, 1.0, true, true), leather, Vector3.ZERO)
	# the throat (a deep metal collar), two locket bands, the chape over the last fifth
	_part(_loft([mouth - 0.004, mouth + 0.03, mouth + 0.07], 1.16, true, false), iron, Vector3.ZERO)
	for f in [0.2, 0.42]:
		var zc: float = mouth + body_len * f
		_part(_loft([zc - 0.014, zc, zc + 0.014], 1.1, false, false), iron, Vector3.ZERO)
	var chape_z: Array = []
	for i in 9:
		chape_z.append(lerpf(mouth + body_len * 0.82, _tip_z + 0.004, float(i) / 8.0))
	_part(_loft(chape_z, 1.07, false, true), iron, Vector3.ZERO)
	var zm := mouth + body_len * 0.5
	var bw_lo := INF
	var bw_hi := -INF
	for q in pts:
		if absf(q.z - zm) < band and q.z > mouth:
			bw_lo = minf(bw_lo, q.y)
			bw_hi = maxf(bw_hi, q.y)
	_fit = {"length": body_len, "blade_len": blade_len, "mouth": mouth, "width": _prof(zm)[1].y * 2.0,
		"blade_width": (bw_hi - bw_lo) if bw_hi > bw_lo else 0.0, "tip_width": _prof(mouth + body_len * 0.95)[1].y * 2.0,
		"parts": scabbard.get_child_count() - 0}
	load("res://scripts/mobile_mode.gd").merge_meshes(scabbard) # MOBILE MODE: one draw per material


## How the scabbard fits its blade (metres): body length from the mouth, the blade's length, the
## mouth's z, the sheath's and the blade's width at mid-length, the width near the tip, the parts.
func scabbard_fit() -> Dictionary:
	var f := _fit.duplicate()
	f.parts = 0
	for c in scabbard.get_children():
		if not c.is_queued_for_deletion():
			f.parts += 1
	return f


## [centre, half-extent] of the sheath at z (the tip rounds off past the last station).
func _prof(z: float) -> Array:
	if z <= _st_z[0]:
		return [_st_c[0], _st_h[0]]
	for i in range(1, _st_z.size()):
		if z <= _st_z[i]:
			var k: float = (z - _st_z[i - 1]) / maxf(_st_z[i] - _st_z[i - 1], 0.0001)
			return [_st_c[i - 1].lerp(_st_c[i], k), _st_h[i - 1].lerp(_st_h[i], k)]
	var k2: float = clampf((z - _st_z[-1]) / maxf(_tip_z - _st_z[-1], 0.0001), 0.0, 1.0)
	var round_k := sqrt(maxf(1.0 - k2 * k2, 0.0)) # a rounded end
	return [_st_c[-1], _st_h[-1] * Vector2(lerpf(1.0, 0.55, k2), maxf(round_k, 0.08))]


## A lofted ring tube along z through _prof, scaled by `grow`; caps at either end. The cross-section
## is a lens: full over the flats, narrowing to the edges.
func _loft(zs: Array, grow: float, cap0: bool, cap1: bool) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	st.set_smooth_group(0)
	var rings: Array = []
	for z in zs:
		var pr: Array = _prof(float(z))
		var c: Vector2 = pr[0]
		var h: Vector2 = pr[1] * grow
		var ring: Array = []
		for j in RING_SIDES:
			var a := TAU * float(j) / float(RING_SIDES)
			var ca := cos(a)
			var sa := sin(a)
			var x := signf(ca) * pow(absf(ca), 0.7) * h.x
			var y := signf(sa) * pow(absf(sa), 1.3) * h.y
			ring.append(Vector3(c.x + x, c.y + y, float(z)))
		rings.append(ring)
	for r in rings.size() - 1:
		var a0: Array = rings[r]
		var a1: Array = rings[r + 1]
		for j in RING_SIDES:
			var j1 := (j + 1) % RING_SIDES
			st.add_vertex(a0[j])
			st.add_vertex(a1[j])
			st.add_vertex(a1[j1])
			st.add_vertex(a0[j])
			st.add_vertex(a1[j1])
			st.add_vertex(a0[j1])
	for end in [0, 1]:
		if (end == 0 and not cap0) or (end == 1 and not cap1):
			continue
		var ring: Array = rings[0] if end == 0 else rings[-1]
		var ctr := Vector3.ZERO
		for v in ring:
			ctr += v
		ctr /= float(RING_SIDES)
		for j in RING_SIDES:
			var j1 := (j + 1) % RING_SIDES
			st.add_vertex(ctr)
			if end == 0:
				st.add_vertex(ring[j1])
				st.add_vertex(ring[j])
			else:
				st.add_vertex(ring[j])
				st.add_vertex(ring[j1])
	st.generate_normals()
	return st.commit()


func _rel(n: Node3D) -> Transform3D:
	var xf := Transform3D()
	var cur: Node = n
	while cur != null and cur != carrier:
		xf = (cur as Node3D).transform * xf
		cur = cur.get_parent()
	return xf


func _part(mesh: Mesh, mat: Material, pos: Vector3) -> void:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = mat
	mi.position = pos
	scabbard.add_child(mi)


func is_drawn() -> bool:
	return drawn and phase != "reach"


## Busy moving the sword (no swing may start until the grab).
func busy() -> bool:
	return phase == "reach" or phase == "stow"


## Pull the sword. Returns the seconds until it is in the hand (0 = already there).
func draw(instant := false) -> float:
	if drawn and phase != "stow" and phase != "let_go":
		return maxf(reach_t - t, 0.0) if phase == "reach" else 0.0
	if instant:
		_to_hand()
		return 0.0
	drawn = true
	if phase == "stow":
		# changed his mind mid-stow: the blade is still in hand, carry it straight back
		phase = "pull"
		t = pull_t * 0.5
		return 0.0
	phase = "reach"
	t = 0.0
	return reach_t


func sheathe(instant := false) -> void:
	if not drawn and phase != "reach":
		return
	if instant:
		_to_back()
		return
	drawn = false
	if phase == "reach":
		phase = "let_go"
		t = 0.0
		return
	_from = carrier.global_transform
	carrier.top_level = true
	carrier.global_transform = _from
	phase = "stow"
	t = 0.0


func _hand_target() -> Transform3D:
	return back_socket.global_transform * hand_socket.transform.affine_inverse()


func tick(delta: float) -> void:
	if phase == "":
		return
	t += delta
	match phase:
		"reach":
			var k := clampf(t / reach_t, 0.0, 1.0)
			ik.weight = k * k * (3.0 - 2.0 * k)
			ik.orient = 0.6
			ik.target = _hand_target()
			if t >= reach_t:
				_grab()
		"pull":
			var k := clampf(t / pull_t, 0.0, 1.0)
			ik.weight = 1.0 - k * k * (3.0 - 2.0 * k)
			ik.target = _hand_target()
			var s := k * k * (3.0 - 2.0 * k)
			carrier.global_transform = back_socket.global_transform.interpolate_with(hand_socket.global_transform, s)
			if t >= pull_t:
				_to_hand()
		"stow":
			var k := clampf(t / STOW, 0.0, 1.0)
			ik.weight = k * k * (3.0 - 2.0 * k)
			ik.orient = 0.6
			ik.target = _hand_target()
			var s := k * k * (3.0 - 2.0 * k)
			# the blade rides the hand most of the way, then slides home into the scabbard
			var follow := hand_socket.global_transform
			carrier.global_transform = follow.interpolate_with(back_socket.global_transform, s * s)
			if t >= STOW:
				_to_back()
				phase = "let_go"
				t = 0.0
				ik.weight = 1.0
		"let_go":
			var k := clampf(t / LET_GO, 0.0, 1.0)
			ik.weight = minf(ik.weight, 1.0 - k * k * (3.0 - 2.0 * k))
			ik.target = _hand_target()
			if t >= LET_GO:
				phase = ""
				ik.weight = 0.0


## The hand closes on the hilt: the carrier leaves the scabbard (free in world space for the pull).
func _grab() -> void:
	phase = "pull"
	t = 0.0
	var xf := carrier.global_transform
	carrier.top_level = true
	carrier.global_transform = xf
	_hands(true)


func _to_hand() -> void:
	drawn = true
	phase = ""
	t = 0.0
	if ik != null:
		ik.weight = 0.0
	carrier.top_level = false
	if carrier.get_parent() != hand_socket:
		carrier.reparent(hand_socket, false)
	carrier.transform = Transform3D()
	_hands(true)


func _to_back() -> void:
	drawn = false
	phase = ""
	t = 0.0
	if ik != null:
		ik.weight = 0.0
	carrier.top_level = false
	if carrier.get_parent() != back_socket:
		carrier.reparent(back_socket, false)
	carrier.transform = Transform3D()
	_hands(false)


func _hands(holding: bool) -> void:
	if open_hand == null or fist == null:
		return
	fist.visible = holding
	open_hand.visible = not holding


## True when the sword is home in the scabbard (smoke test).
func on_back() -> bool:
	return carrier.get_parent() == back_socket and phase == ""


func in_hand() -> bool:
	return carrier.get_parent() == hand_socket and phase == ""
