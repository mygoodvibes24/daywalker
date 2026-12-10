extends RefCounted
## Smoke checks for round 5 Group N: the combat camera (player.gd _camera_tick), the camera in the
## small interiors (never inside a wall at sampled spots), the kick knockdown and get-up
## (enemy.gd knock_down), the boss heavy stagger (boss_base.gd heavy_stagger) and the scabbard that
## fits its blade (sol_sheath.gd fit_scabbard). Run from tests/smoke_test.gd (free roam).
##   godot --headless -s res://tests/camera_run.gd  runs just these.

const ItemDB = preload("res://scripts/items/item_db.gd")
const ArsenalData = preload("res://scripts/items/arsenal_data.gd")
const Office = preload("res://scripts/map/cemetery_office.gd")
const Tower = preload("res://scripts/map/clock_tower.gd")

var tree: SceneTree
var main
var check: Callable
var verbose := false
var only := ""
var max_up := 0.0 # the highest the lens rose over Sol's feet in the last sample_spots


func _ok(name: String, cond: bool) -> bool:
	return check.call(name, cond)


func _frames(n: int) -> void:
	for i in n:
		await tree.physics_frame


func run(t: SceneTree, m, chk: Callable) -> bool:
	tree = t
	main = m
	check = chk
	var ok := true
	var p = main.player
	for e in main.enemies_root.get_children():
		e.queue_free()
	var tod: float = main.time_of_day
	var spawn_t: float = main.spawn_timer
	main.spawn_timer = 99999.0
	main.time_of_day = 0.9
	p.dead = false
	p.max_hp = 1e9
	p.hp = 1e9
	if only == "" or only == "combat":
		ok = await _combat_camera(p) and ok
		ok = await _knockdown(p) and ok
		ok = await _boss_stagger(p) and ok
		ok = await _scabbards(p) and ok
	main.time_of_day = 0.5 # day: no street spawns, no ambushes while the camera is sampled
	if only == "" or only == "interiors":
		ok = await _interiors(p) and ok # over the shoulder (the default)
		var St = tree.root.get_node("Settings")
		St.camera_mode = 1
		ok = await _interiors(p, " (classic camera)") and ok
		St.camera_mode = 0
	for e in main.enemies_root.get_children():
		e.queue_free()
	main.time_of_day = tod
	main.spawn_timer = spawn_t
	p.max_hp = 100.0
	p.hp = 100.0
	return ok


func _spawn(kind: int, pos: Vector3):
	var e = load("res://scripts/enemy.gd").new()
	e.main = main
	e.kind = kind
	e.position = pos
	main.enemies_root.add_child(e)
	return e


func _place(p, pos: Vector3, yaw := 0.0) -> void:
	p.global_position = pos
	p.velocity = Vector3.ZERO
	p.walk_vel = Vector3.ZERO
	p.facing = yaw
	p.visual.rotation.y = yaw
	p.cam_yaw = yaw + PI
	p.cam_pitch = -0.25
	p.stamina = p.stamina_max
	p.exhausted = false
	p.swing_t = 0.0
	p.attack_cd = 0.0
	p.release_lock()


# ---------------------------------------------------------------- the combat camera
func _combat_camera(p) -> bool:
	var ok := true
	var spot := Vector3(10.0, 80.1, 10.0)
	var stage := StaticBody3D.new()
	var cs := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(40, 1, 40)
	cs.shape = box
	stage.add_child(cs)
	main.add_child(stage)
	stage.global_position = spot - Vector3(0, 0.6, 0)
	var St = tree.root.get_node("Settings")
	var mode0: int = St.camera_mode
	ok = _ok("the over-the-shoulder camera is the default (camera_mode %d, distance %.2f)" % [mode0, St.camera_distance], mode0 == 0) and ok
	ok = await _ots(p, spot) and ok
	St.camera_mode = 1 # the classic chase camera below
	_place(p, spot)
	await _frames(240) # calm: the street arm
	var calm: float = p.spring.spring_length
	var e = _spawn(0, spot + Vector3(0, 0.3, 3.0))
	await _frames(4)
	e.speed = 0.0
	e.attack_cd = 99.0
	e.special_cd = 99.0
	await _frames(150)
	var fight: float = p.spring.spring_length
	var k_fight: float = p.combat_k
	# a heavy connect: a short punch-in (arm and FOV), smaller with reduce motion
	var arm0: float = p.spring.spring_length
	var fov0: float = p.camera.fov
	p.cam_punch_in(1.0)
	await _frames(2)
	var punched: float = arm0 - p.spring.spring_length
	var fov1: float = p.camera.fov
	await _frames(60)
	var back: float = arm0 - p.spring.spring_length
	var rm_was: bool = St.reduce_motion if St != null else false
	if St != null:
		St.reduce_motion = true
	p.cam_punch_in(1.0)
	await _frames(2)
	var punched_rm: float = arm0 - p.spring.spring_length
	if St != null:
		St.reduce_motion = rm_was
	await _frames(60)
	ok = _ok("a heavy hit or kick punches the camera in and kicks the FOV, then springs back; reduce motion softens it (in %.2f m, fov %.1f -> %.1f, back %.2f, reduce-motion %.2f m)" % [punched, fov0, fov1, back, punched_rm],
		punched > 0.3 and fov1 < fov0 - 3.0 and absf(back) < 0.05 and punched_rm < punched * 0.5 and punched_rm > 0.05) and ok
	e.queue_free()
	await _frames(400) # the calm hold, then the ease back out
	var after: float = p.spring.spring_length
	ok = _ok("classic camera: the arm pulls in for a fight and eases back out on calm (calm %.2f m, fight %.2f m, after %.2f m)" % [calm, fight, after],
		calm > 4.5 and fight >= 3.3 and fight <= 3.9 and k_fight > 0.9 and after > 4.5) and ok
	St.camera_mode = mode0
	await _frames(60)
	stage.queue_free()
	return ok


## The over-the-shoulder rig: arm in range calm and in a fight, Sol in the left third with the
## street right of him, the shoulder swap, the big-move pull-out.
func _ots(p, spot: Vector3) -> bool:
	var ok := true
	_place(p, spot)
	p.cam_pitch = -0.15
	await _frames(240)
	var calm: float = p.spring.spring_length
	var vp: Vector2 = p.get_viewport().get_visible_rect().size
	var chest: Vector3 = p.global_position + Vector3(0, 1.3, 0)
	var sx: float = p.camera.unproject_position(chest).x / vp.x
	var lens_up: float = p.camera.global_position.y - p.global_position.y
	var e = _spawn(0, spot + Vector3(0, 0.3, 3.5))
	await _frames(4)
	e.speed = 0.0
	e.attack_cd = 99.0
	e.special_cd = 99.0
	await _frames(150)
	var fight: float = p.spring.spring_length
	var ex: float = p.camera.unproject_position(e.global_position + Vector3(0, 1.2, 0)).x / vp.x
	ok = _ok("over-the-shoulder: the arm is close (calm %.2f m, fight %.2f m), the lens at head height (%.2f m), Sol in the left third (x %.2f) and the enemy ahead right of him (x %.2f)" % [calm, fight, lens_up, sx, ex],
		calm >= 1.2 and calm <= 1.8 and fight >= 1.05 and fight < calm and lens_up > 1.3 and lens_up < 2.3 and sx < 0.34 and ex > sx + 0.1) and ok
	p.cam_pull_out(1.0, 0.3)
	await _frames(40)
	var pulled: float = p.spring.spring_length
	await _frames(150)
	var back: float = p.spring.spring_length
	ok = _ok("over-the-shoulder: a big move pulls the camera out, then it returns (%.2f -> %.2f -> %.2f m)" % [fight, pulled, back], pulled > fight + 0.3 and absf(back - fight) < 0.1) and ok
	p.shoulder_side = -1.0
	await _frames(90)
	var sx2: float = p.camera.unproject_position(p.global_position + Vector3(0, 1.3, 0)).x / vp.x
	p.shoulder_side = 1.0
	await _frames(90)
	ok = _ok("the shoulder swap puts Sol on the right (x %.2f)" % sx2, sx2 > 0.66 and InputMap.has_action("shoulder_swap")) and ok
	e.queue_free()
	await _frames(5)
	return ok


# ---------------------------------------------------------------- kick knockdown
func _knockdown(p) -> bool:
	var ok := true
	var spot := Vector3(10.0, 80.1, 10.0)
	var stage := StaticBody3D.new()
	var cs := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(40, 1, 40)
	cs.shape = box
	stage.add_child(cs)
	main.add_child(stage)
	stage.global_position = spot - Vector3(0, 0.6, 0)
	_place(p, spot)
	var e = _spawn(0, spot + Vector3(0, 0.3, 2.0))
	await _frames(10)
	e.max_hp = 400.0
	e.hp = 400.0
	e.attack_cd = 99.0
	e.special_cd = 99.0
	e.speed = 0.0
	p.arsenal.perform("kick_round", e)
	var downed := false
	var lay := false
	var min_tilt := 0.0
	var got_up := false
	for i in 360:
		await tree.physics_frame
		main.clear_slowmo()
		if e.downed:
			downed = true
			if e.down_phase == "down":
				lay = true
				# a knocked-down enemy takes bonus damage, and isn't finished by it
				if e.get_meta("bonus_probe", false) == false:
					e.set_meta("bonus_probe", true)
					var hp0: float = e.hp
					e.take_hit(10.0, Vector3.FORWARD)
					e.set_meta("bonus_dmg", hp0 - e.hp)
		if downed and not e.downed and not got_up:
			got_up = true
			break
	var bonus: float = e.get_meta("bonus_dmg", 0.0)
	ok = _ok("a hard kick knocks a street enemy down: stumble, fall, a beat on the ground, then up (down %s, lay %s, up %s, alive %s)" % [downed, lay, got_up, not e.dead],
		downed and lay and got_up and not e.dead) and ok
	ok = _ok("a knocked-down enemy takes bonus damage (%.1f from a 10 hit)" % bonus, bonus > 12.0) and ok
	# a light push kick is only a stumble
	e.attack_cd = 99.0
	e.global_position = p.global_position + Vector3(0, 0.1, 2.0)
	await _frames(5)
	e.knock_down(Vector3.FORWARD, false)
	var stumbled: bool = e.down_phase == "stumble"
	await _frames(60)
	ok = _ok("a lighter knock is a stumble that recovers on its feet (stumble %s, downed after %s)" % [stumbled, e.downed], stumbled and not e.downed) and ok
	e.queue_free()
	stage.queue_free()
	await _frames(2)
	return ok


# ---------------------------------------------------------------- boss heavy stagger
func _boss_stagger(p) -> bool:
	var ok := true
	var spot := Vector3(10.0, 80.1, 10.0)
	var stage := StaticBody3D.new()
	var cs := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(40, 1, 40)
	cs.shape = box
	stage.add_child(cs)
	main.add_child(stage)
	stage.global_position = spot - Vector3(0, 0.6, 0)
	_place(p, spot)
	var b = load("res://scripts/hunt/bosses/field_boss.gd").new()
	b.main = main
	b.home = spot + Vector3(0, 0.3, 3.0)
	b.position = b.home
	main.enemies_root.add_child(b)
	await _frames(10)
	if b.get("dormant") == true:
		b.wake()
	b.intro_t = 0.0
	await _frames(5)
	# the boot landing itself (arsenal.gd _kick_impact), so the check never hangs on stamina or a busy move
	p.arsenal._kick_impact(b, (b.global_position - p.global_position).normalized(), load("res://scripts/items/arsenal_moves.gd").MOVES.kick_round, false)
	var reeled := false
	for i in 40:
		await tree.physics_frame
		main.clear_slowmo()
		if b.state == "recover" and String(b.atk.get("type", "")) == "kick_reel":
			reeled = true
	ok = _ok("a boss takes a hard kick as a heavy stagger, never a knockdown (reeled %s, downed %s, staggered %s)" % [reeled, b.get("downed"), b.staggered],
		reeled and b.get("downed") != true and not b.staggered) and ok
	b.queue_free()
	stage.queue_free()
	await _frames(2)
	return ok


# ---------------------------------------------------------------- scabbards
func _item_for(t: String) -> String:
	if t == "longsword":
		return "marrow_silver"
	for id in ItemDB.ITEMS:
		var d: Dictionary = ItemDB.ITEMS[id]
		if d.kind == "blade" and not d.get("unique", false) and ArsenalData.type_of_family(d.family) == t:
			return id
	return ""


func _scabbards(p) -> bool:
	var ok := true
	if p.sheath == null:
		return _ok("Sol has a sheath", false)
	var w0 = main.inventory.weapon
	var report := []
	var fits := true
	for t in ArsenalData.TYPES:
		var id := _item_for(t)
		if id == "":
			continue
		main.inventory.weapon = ItemDB.make(id)
		main.inventory.equipment_changed.emit()
		await _frames(3)
		var sh = p.sheath
		var fit: Dictionary = sh.scabbard_fit()
		var bare: bool = not sh.scabbard.visible
		if bare:
			report.append("%s bare" % t)
			fits = fits and t in ["halberd", "scythe", "hammer", "whip"]
			continue
		report.append("%s %.2f/%.2f m, w %.3f/%.3f" % [t, fit.length, fit.blade_len, fit.width, fit.blade_width])
		fits = fits and fit.length >= fit.blade_len - fit.mouth - 0.01 and fit.length <= fit.blade_len - fit.mouth + 0.09 \
			and fit.width >= fit.blade_width and fit.width <= fit.blade_width + 0.07 and fit.tip_width < fit.width * 0.85 and fit.parts >= 4
	main.inventory.weapon = w0
	main.inventory.equipment_changed.emit()
	await _frames(3)
	ok = _ok("each scabbard is shaped to its blade (length, width, a tapered tip, metal fittings); polearms, the hammer and the whip hang bare (%s)" % ", ".join(report), fits) and ok
	return ok


# ---------------------------------------------------------------- the camera in small interiors
## Why the lens is in a bad place right now ("" when it's clear): inside a collider (a 0.1 m sphere
## at the lens), or a wall between Sol's head and the lens.
static func cam_fault(p) -> String:
	var cp: Vector3 = p.camera.global_position
	var space: PhysicsDirectSpaceState3D = p.get_world_3d().direct_space_state
	var q := PhysicsShapeQueryParameters3D.new()
	var s := SphereShape3D.new()
	s.radius = 0.1
	q.shape = s
	q.collision_mask = 1 | 512
	q.exclude = [p.get_rid()]
	q.transform = Transform3D(Basis(), cp)
	var hits := space.intersect_shape(q, 1)
	if not hits.is_empty():
		return "lens inside %s" % str(hits[0].collider.name if hits[0].collider != null else "?")
	var head: Vector3 = p.pivot.global_position
	var rq := PhysicsRayQueryParameters3D.create(head, cp, 1 | 512, [p.get_rid()])
	var h := space.intersect_ray(rq)
	if not h.is_empty():
		return "behind %s" % str(h.collider.name if h.collider != null else "?")
	return ""


## Stand Sol at each spot and turn the camera through 8 yaws at two pitches; count the bad frames.
func sample_spots(p, spots: Array, label: String) -> Array:
	var bad := 0
	var total := 0
	var first := ""
	max_up = 0.0
	for sp in spots:
		p.global_position = sp + Vector3(0, 0.15, 0)
		p.velocity = Vector3.ZERO
		p.walk_vel = Vector3.ZERO
		await _frames(8)
		for pitch in [-0.25, -0.7]:
			for i in 8:
				p.cam_yaw = TAU * i / 8.0
				p.cam_pitch = pitch
				p.velocity = Vector3.ZERO
				await _frames(12)
				total += 1
				max_up = maxf(max_up, p.camera.global_position.y - p.global_position.y)
				var f := cam_fault(p)
				if f != "":
					bad += 1
					if first == "":
						first = "%s at %s yaw %d pitch %.2f: %s" % [label, str(p.global_position.snapped(Vector3.ONE * 0.1)), i, pitch, f]
					if verbose:
						print("    bad: %s at %s yaw %d pitch %.2f: %s (arm %.2f, cam %s)" % [label, p.global_position.snapped(Vector3.ONE * 0.1), i, pitch, f, p.spring.spring_length, p.camera.global_position.snapped(Vector3.ONE * 0.01)])
	return [bad, total, first]


func _interiors(p, tag := "") -> bool:
	var ok := true
	var sets := []
	var office = main.city.get_meta("cemetery_office", null)
	if office != null:
		sets.append(["office", [Vector3(6.0, 0.1, 101.4), Vector3(9.4, 0.1, 102.9), Vector3(11.2, 0.1, 105.6), Vector3(6.1, 0.1, 105.6), Vector3(8.5, 0.1, 103.4)]])
	var tw = main.city.get_meta("clock_tower", null)
	if tw != null:
		tw.ambush_done = true
		sets.append(["clock tower", [Vector3(50.0, 0.2, 73.1), Vector3(47.0, 6.3, 66.9), Vector3(47.6, 12.3, 73.1), Vector3(47.0, 18.3, 69.0), Vector3(51.3, 18.3, 71.9)]])
	sets.append(["subway", [Vector3(145.0, -4.0, -62.0), Vector3(157.0, -4.0, -66.0), Vector3(136.0, -4.0, -45.0), Vector3(131.0, -4.0, -30.0)]])
	sets.append(["club", [Vector3(166.7, 0.15, -30.0), Vector3(165.2, 0.15, -30.0), Vector3(167.2, 0.15, -32.6), Vector3(186.0, -4.0, -31.0), Vector3(177.0, -4.0, -40.0), Vector3(193.0, -4.0, -16.0), Vector3(188.0, -6.8, -6.0), Vector3(180.5, -6.8, -10.5)]])
	var manor = main.city.get_node_or_null("BelleRive")
	if manor != null:
		sets.append(["manor", [manor.to_global(Vector3(0.5, manor.F0 + 0.1, 1.5)), manor.to_global(Vector3(-2.3, 2.6, -2.0)), # (on the stair flight, not inside it)
			manor.to_global(Vector3(-1.0, manor.F1 + 0.1, 1.5)), manor.to_global(Vector3(2.4, manor.F1 + 0.1, -2.0))]])
	var summary := []
	var all_clear := true
	for s in sets:
		var r: Array = await sample_spots(p, s[1], s[0])
		summary.append("%s %d/%d" % [s[0], r[0], r[1]])
		if r[0] > 0:
			all_clear = false
			summary.append("(" + String(r[2]) + ")")
	# back out to the street
	p.global_position = Vector3(30.0, 0.3, 0.0)
	p.velocity = Vector3.ZERO
	await _frames(20)
	ok = _ok("the camera is never inside a wall at sampled spots in the office, the clock tower, the subway, the club (and its door) and the manor%s (bad/samples: %s)" % [tag, " ".join(summary)], all_clear and sets.size() >= 5) and ok
	if office != null and office.watchman != null:
		ok = await _lionel(p, office) and ok
	ok = await _club_lock(p) and ok
	return ok


## QA4 #3: in the office, with the camera left alone, Lionel comes into frame.
func _lionel(p, office) -> bool:
	var w: Node3D = office.watchman
	p.global_position = Vector3(7.0, 0.25, 104.6)
	p.velocity = Vector3.ZERO
	var to: Vector3 = w.global_position - p.global_position
	p.cam_yaw = atan2(to.x, to.z) # looking away from him
	p.cam_pitch = -0.3
	p._look_idle = 9.0
	await _frames(150)
	var head: Vector3 = w.global_position + Vector3(0, 1.5, 0)
	var vp: Vector2 = p.get_viewport().get_visible_rect().size
	var sp: Vector2 = p.camera.unproject_position(head)
	var in_view: bool = not p.camera.is_position_behind(head) and sp.x > vp.x * 0.05 and sp.x < vp.x * 0.95 and sp.y > 0.0 and sp.y < vp.y
	var space: PhysicsDirectSpaceState3D = p.get_world_3d().direct_space_state
	var hit := space.intersect_ray(PhysicsRayQueryParameters3D.create(p.camera.global_position, head, 1, [p.get_rid()]))
	var clear: bool = hit.is_empty() or hit.position.distance_to(head) < 0.45 # (his own body)
	return _ok("in the office the idle camera turns to keep Lionel in frame (screen %s of %s, line of sight %s%s)" % [sp.round(), vp, clear, "" if hit.is_empty() else " hit %s at %.2f m from his head" % [hit.collider.name, hit.position.distance_to(head)]], in_view and clear)


## QA4 #1/#3: a field boss in Sanguine's doorway, locked on from the Mile: the camera stays behind
## Sol at head height, not overhead over the marquee.
func _club_lock(p) -> bool:
	for e in main.enemies_root.get_children():
		e.queue_free()
	var b = load("res://scripts/hunt/bosses/field_boss.gd").new()
	b.main = main
	b.home = Vector3(165.2, 0.2, -30.0)
	b.position = b.home
	main.enemies_root.add_child(b)
	await _frames(5)
	b.speed = 0.0
	p.global_position = Vector3(160.5, 0.25, -30.0)
	p.velocity = Vector3.ZERO
	p.cam_yaw = -PI * 0.5
	p.facing = PI * 0.5
	await _frames(5)
	p._set_lock(b)
	var worst_up := 0.0
	var worst_pitch := 0.0
	for i in 120:
		await tree.physics_frame
		b.velocity = Vector3.ZERO
		b.global_position = b.home
		worst_up = maxf(worst_up, p.camera.global_position.y - p.global_position.y)
		worst_pitch = minf(worst_pitch, p.pivot.rotation.x)
	var lp: Vector3 = p._lock_point(b)
	var vp: Vector2 = p.get_viewport().get_visible_rect().size
	var sp: Vector2 = p.camera.unproject_position(lp)
	var framed: bool = not p.camera.is_position_behind(lp) and sp.x > 0.0 and sp.x < vp.x and sp.y > 0.0 and sp.y < vp.y
	p.release_lock()
	b.queue_free()
	await _frames(2)
	return _ok("locked on to a field boss in Sanguine's doorway the camera stays behind Sol, not overhead (lens up to %.2f m over his feet, pitch down to %.2f, boss framed %s)" % [worst_up, worst_pitch, framed],
		worst_up < 4.2 and worst_pitch > -0.55 and framed)


## The lair (its own scene): lair_checks.gd calls this with its player.
func lair(t: SceneTree, p, chk: Callable) -> bool:
	tree = t
	check = chk
	# the stations, the front wall behind the wardrobe and the fridges (QA4 #3)
	var spots := [Vector3(3.35, 0.12, 1.9), Vector3(1.0, 0.12, -2.25), Vector3(0.55, 0.12, 2.2), Vector3(0.55, 0.12, -5.75), Vector3(-1.9, 0.0, -7.4), Vector3(2.45, 0.12, -3.2),
		Vector3(0.6, 0.12, 3.5), Vector3(2.4, 0.12, 3.6), Vector3(2.3, 0.12, -6.9), Vector3(3.4, 0.12, -6.9)]
	var pos0: Vector3 = p.global_position
	var r: Array = await sample_spots(p, spots, "lair")
	# looking right down from the top of the pitch: the lens stays under the vault
	p.global_position = Vector3(0.6, 0.27, 3.4)
	p.cam_pitch = -1.1
	await _frames(40)
	var top_y: float = p.camera.global_position.y
	var ok_top := _ok("the lair camera stays under the vault even looking straight down by the front wall (lens at y %.2f, max over Sol %.2f m)" % [top_y, max_up], top_y < 3.85 and cam_fault(p) == "")
	p.global_position = pos0
	p.cam_yaw = 0.0
	p.cam_pitch = -0.18
	await _frames(5)
	return _ok("the camera is never inside a wall at sampled spots in the lair (bad %d/%d%s)" % [r[0], r[1], (": " + String(r[2])) if r[0] > 0 else ""], r[0] == 0) and ok_top
