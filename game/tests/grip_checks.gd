extends RefCounted
## Smoke checks for Sol's sword hand (scripts/sol_hand_grip.gd): for every weapon class and the
## borrowed weapons, the grip runs through the centre of the fist, the guard sits just above the
## thumb and index knuckle, the pommel below the little finger, the grip is slimmed to fit the hand and
## the fist's tunnel is opened round it; the left fist closes on a pair and on a two-handed grip. The
## rig has no finger bones, so the "finger pose" is the fitted fist mesh. Run from smoke_test.gd.

const ItemDB = preload("res://scripts/items/item_db.gd")
const HandGrip = preload("res://scripts/sol_hand_grip.gd")
const SolMoves = preload("res://scripts/sol_moves.gd")

## label -> [item id, borrowed, has a guard, shaft]
const WEAPONS := {
	"longsword": ["marrow_silver", false, true, false], "katana": ["ronin_katana", false, true, false],
	"daggers": ["hawthorn_stakes", false, true, false], "greatsword": ["belltower_great", false, true, false],
	"cleaver": ["bayou_butcher", false, true, false], "hammer": ["foundry_maul", false, false, true],
	"halberd": ["levee_halberd", false, false, true], "scythe": ["canefield_scythe", false, false, true],
	"whip": ["censer_chain", false, false, false],
	"borrowed cleaver": ["foundry_cleaver", true, true, false], "borrowed machete": ["dock_machete", true, true, false],
	"borrowed pipe": ["railspike_hammer", true, false, true],
}
const CENTRE_TOL := 0.004 # m: the grip's line from the fist's centre
const TILT_TOL := 3.0 # deg: the grip's line off the fist's tunnel
## (the guard is found to within one 4 mm cross-section: -3 mm is "touching the knuckles", no more)

var tree: SceneTree
var main
var check: Callable


func _ok(name: String, cond: bool) -> bool:
	return check.call(name, cond)


func _frames(n: int) -> void:
	for i in n:
		await tree.physics_frame


func run(t: SceneTree, m, c: Callable) -> bool:
	tree = t
	main = m
	check = c
	var ok := true
	var p = main.player
	var keep_weapon: Dictionary = main.inventory.weapon
	var keep_sheathe: bool = p.auto_sheathe
	p.auto_sheathe = false
	var sk: Skeleton3D = p.model_root.find_child("Skeleton3D", true, false) as Skeleton3D if p.model_root != null else null
	var fingers := 0
	if sk != null:
		for i in sk.get_bone_count():
			var bn := sk.get_bone_name(i).to_lower()
			if bn.contains("index") or bn.contains("thumb") or bn.contains("finger") or bn.contains("pinky"):
				fingers += 1
	# the rig has no finger bones (a finger pose would go on them); the fist mesh carries the grip instead
	ok = _ok("grip: the rig has no finger bones, so the fist mesh is fitted to the grip (%d finger bones)" % fingers, sk != null and fingers == 0) and ok
	var socket: Node3D = p.sheath.hand_socket if p.sheath != null else p.visual.find_child("Blade", true, false) as Node3D
	var fist := socket.get_parent().get_node_or_null("HandMesh") as MeshInstance3D if socket != null else null
	for label in WEAPONS:
		var w: Array = WEAPONS[label]
		if not p.borrowed.is_empty():
			p._break_borrowed(false)
		if w[1]:
			main.inventory.weapon = ItemDB.make("marrow_silver")
			main.inventory.equipment_changed.emit()
			p.take_borrowed({"id": w[0], "name": label, "dmg": 20.0, "swings": 99})
		else:
			main.inventory.weapon = ItemDB.make(w[0])
			main.inventory.equipment_changed.emit()
		if p.sheath != null:
			p.sheath.draw(true)
		await _frames(3)
		var wv: Node3D = p.weapon_visual
		# measured afresh from the weapon's live meshes in the fist's frame (not the fit's own numbers)
		var rep := HandGrip.measure_live(wv, socket, w[3]) if wv != null and wv.has_meta("grip_fit") else {}
		if rep.is_empty():
			# a forge-built weapon (no model): its grip is built on the tunnel's axis at a hand's thickness
			ok = _ok("grip %s: a hand-built weapon, grip on the axis" % label, wv != null and not wv.has_meta("grip_fit") and wv.transform.origin.length() < 0.001) and ok
		else:
			ok = _ok("grip %s: the grip runs through the fist's centre (%.1f mm off, %.1f deg)" % [label, rep.centre_off * 1000.0, rep.tilt_deg],
				rep.centre_off < CENTRE_TOL and rep.tilt_deg < TILT_TOL) and ok
			var want_r: float = HandGrip.SHAFT_R if w[3] else HandGrip.GRIP_R
			ok = _ok("grip %s: the grip fits the hand (radius %.1f mm, modelled %.1f)" % [label, rep.r * 1000.0, float(wv.get_meta("grip_fit").r_h) * 1000.0], rep.r <= want_r * 1.2) and ok
			if w[2]:
				ok = _ok("grip %s: the guard sits just above the thumb and index knuckle (%.1f mm)" % [label, rep.guard_above * 1000.0],
					rep.guard_above >= -0.003 and rep.guard_above <= 0.015) and ok
				ok = _ok("grip %s: the pommel is below the little finger (%.1f mm)" % [label, rep.pommel_below * 1000.0], rep.pommel_below >= -0.004) and ok
		# the fist: its tunnel opened round this grip, no finger inside the handle
		var r: float = float(wv.get_meta("grip_fit").r) if wv != null and wv.has_meta("grip_fit") else HandGrip.GRIP_R + 0.002
		var inside := _deepest(fist, fist.transform.affine_inverse() * socket.transform if fist != null else Transform3D())
		ok = _ok("grip %s: the fist closes round the grip, not through it (fingers %.1f mm from the axis, grip %.1f mm)" % [label, inside * 1000.0, r * 1000.0],
			fist != null and fist.mesh != null and fist.mesh.resource_name == "FistGrip" and inside >= r - 0.0015) and ok
	# the left fist: closed on the left dagger, and on a two-handed grip while a move plays
	var ma = p.mod_anim
	if not p.borrowed.is_empty():
		p._break_borrowed(false)
	main.inventory.weapon = ItemDB.make("hawthorn_stakes")
	main.inventory.equipment_changed.emit()
	p.sheath.draw(true)
	await _frames(4)
	var lsock: Node3D = p.visual.find_child("BladeL", true, false) as Node3D
	var lfist := lsock.get_parent().get_node_or_null("HandMesh") as MeshInstance3D if lsock != null else null
	ok = _ok("grip: the left fist closes on the left dagger", ma != null and ma.left_closed and lfist != null and lfist.mesh.resource_name == "FistGripL") and ok
	var lrep := HandGrip.measure_live(p.arsenal.get("_left_visual"), lsock)
	ok = _ok("grip: the left dagger runs through the left fist's centre (%s)" % str(lrep), not lrep.is_empty() and lrep.centre_off < CENTRE_TOL and lrep.tilt_deg < TILT_TOL) and ok
	main.inventory.weapon = ItemDB.make("belltower_great")
	main.inventory.equipment_changed.emit()
	p.sheath.draw(true)
	await _frames(4)
	var open_l: bool = not ma.left_closed
	var mv: String = p.arsenal.heavy_move()
	p.arsenal.perform(mv, null)
	var closed := false
	for i in 90:
		await tree.physics_frame
		main.clear_slowmo()
		if ma.left_closed:
			closed = true
			break
	ok = _ok("grip: the left hand is open at rest and closes on the two-handed grip in a swing", open_l and closed) and ok
	# let the swing play out, so the checks after this one start from a still Sol
	for i in 240:
		await tree.physics_frame
		main.clear_slowmo()
		if p.swing_t <= 0.0 and p.attack_cd <= 0.0 and p.arsenal._events.is_empty() and not ma.left_closed:
			break
	main.inventory.weapon = keep_weapon
	main.inventory.equipment_changed.emit()
	p.auto_sheathe = keep_sheathe
	await _frames(30)
	return ok


## The nearest the fist's surface comes to its tunnel axis inside the fist (m): the handle's room.
static func _deepest(fist: MeshInstance3D, sock: Transform3D) -> float:
	if fist == null or fist.mesh == null:
		return 0.0
	var inv := sock.affine_inverse()
	var best := 1.0
	var v: PackedVector3Array = fist.mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
	for q in v:
		var s := inv * q
		if absf(s.z) < 0.04:
			best = minf(best, Vector2(s.x, s.y).length())
	return best
