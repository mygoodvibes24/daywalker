extends RefCounted
## Smoke checks for the enterable landmarks (map/cemetery_office.gd, map/clock_tower.gd):
## Sol walks into the cemetery's night-watch office, the watchman talks (subtitles, a gift once
## per Hunt) and is never an enemy; Sol climbs the clock tower's stair to the top room, opens the
## chest there (loot on the tower floor), and walks all the way back down and out; the stair is
## on the navmesh; the frame budget holds inside both. Run from tests/smoke_test.gd (free roam).

const Kit = preload("res://scripts/map/landmark_kit.gd")
const Office = preload("res://scripts/map/cemetery_office.gd")
const Tower = preload("res://scripts/map/clock_tower.gd")

var tree: SceneTree
var main
var check: Callable


func _ok(name: String, cond: bool) -> bool:
	return check.call(name, cond)


func _frames(n: int) -> void:
	for i in n:
		await tree.physics_frame


## Walk Sol toward w (flat), holding forward like a player. Gives up after max_frames.
func _walk_to(p, w: Vector3, max_frames := 300) -> void:
	for n in max_frames:
		var to: Vector3 = w - p.global_position
		to.y = 0.0
		if to.length() < 0.4:
			break
		p.cam_yaw = atan2(-to.x, -to.z)
		Input.action_press("move_forward", 1.0)
		await tree.physics_frame
	Input.action_release("move_forward")


func _walk(p, pts: Array) -> void:
	for w in pts:
		await _walk_to(p, w)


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
	main.time_of_day = 0.5 # day: no street spawns, no tower ambush
	p.dead = false
	p.max_hp = 1e9
	p.hp = 1e9
	var falls0: int = p.falls
	ok = await _office(p) and ok
	ok = await _tower(p) and ok
	ok = _budget() and ok
	ok = _ok("the landmark flags are off unless asked for (?office %s, ?clocktower %s)" % [Kit.wanted_flag(main, "office"), Kit.wanted_flag(main, "clocktower")],
		not Kit.wanted_flag(main, "office") and not Kit.wanted_flag(main, "clocktower")) and ok
	ok = _ok("no falls out of the world in either landmark (%d)" % (p.falls - falls0), p.falls == falls0) and ok
	main.time_of_day = tod
	main.spawn_timer = spawn_t
	p.max_hp = 100.0
	p.hp = 100.0
	return ok


# ---------------------------------------------------------------- the office
func _office(p) -> bool:
	var ok := true
	var office = main.city.get_meta("cemetery_office", null)
	ok = _ok("the cemetery office is built with its watchman (%d lights, none shadowed)" % (office.lights.size() if office != null else -1),
		office != null and office.watchman != null and office.lights.size() <= 3 and office.lights.all(func(l): return not l.shadow_enabled)) and ok
	if office == null:
		return false
	var w = office.watchman
	office.drop_sol_at_door()
	await _frames(5)
	ok = _ok("?office drops Sol at the office door (at %s)" % p.global_position, p.global_position.distance_to(Office.DOOR_OUT) < 0.6) and ok
	ok = _ok("...outside, with the street camera arm (%.1f)" % p.cam_arm, not office.contains(p.global_position) and p.cam_arm > 4.0) and ok
	await _walk(p, [Vector3(6.4, 0, 101.6), Vector3(8.3, 0, 102.6)])
	await _frames(3)
	var rain = main.atmo.get("rain")
	ok = _ok("Sol walks in through the door (at %s, inside %s, arm %.1f, rain hidden %s)" % [p.global_position, office.contains(p.global_position), p.cam_arm, rain == null or not rain.visible],
		office.contains(p.global_position) and absf(p.cam_arm - Kit.INDOOR_ARM) < 0.01 and (rain == null or not rain.visible)) and ok
	# the camera stays in the room (the walls and the ceiling stop the arm)
	await _frames(30)
	var cp: Vector3 = p.camera.global_position
	ok = _ok("...and the camera stays inside the room (at %s)" % cp, Office.INNER.grow(0.05).has_point(Vector2(cp.x, cp.z)) and cp.y < Office.CEIL) and ok
	# he is not an enemy: not in the enemy list, nothing to hit, no health
	ok = _ok("the watchman is not hostile and can't be hurt (not an enemy, no hp, no hurt hooks)",
		w.get_parent() != main.enemies_root and w.get("hp") == null and not w.has_method("take_hit") and not w.has_method("take_damage")) and ok
	# he turns to face Sol
	await _frames(60)
	var to: Vector3 = p.global_position - w.global_position
	var facing := Vector3(sin(w.rotation.y), 0, cos(w.rotation.y)).dot(Vector3(to.x, 0, to.z).normalized())
	ok = _ok("the watchman turns to face Sol (dot %.2f) and idles (%s)" % [facing, w.anim.current_animation if w.anim != null else "none"],
		facing > 0.8 and w.anim != null and w.anim.is_playing()) and ok
	# walk up to him: the [E] prompt (free roam: his own), then talk
	await _walk_to(p, w.global_position + Vector3(-1.4, 0, 0.5))
	await _frames(3)
	var prompt: String = main.loot.prompt_text
	ok = _ok("next to him the prompt offers a talk (%s)" % prompt, prompt.contains("TALK")) and ok
	var dlg = tree.root.get_node("Dialogue")
	var au = tree.root.get_node("Audio")
	var was_unlocked: bool = au.unlocked
	au.unlocked = true
	dlg.stop_all()
	var items0: int = main.loot.ground_items.size()
	w.talk()
	await _frames(2)
	var sub1: String = dlg.subtitle_text()
	ok = _ok("[E]: he talks, with a subtitle (%s)" % sub1, w.talks == 1 and sub1.begins_with("LIONEL")) and ok
	w._press_cd = 0.0
	w.talk()
	await _frames(2)
	var sub2: String = dlg.subtitle_text()
	ok = _ok("...his next line, and once per Hunt a gift on the floor (%s; gifts %d, items %d -> %d)" % [sub2, w.gifts, items0, main.loot.ground_items.size()],
		sub2 != sub1 and sub2.begins_with("LIONEL") and w.gifts == 1 and main.loot.ground_items.size() == items0 + 1) and ok
	w._press_cd = 0.0
	w.talk()
	await _frames(2)
	ok = _ok("...but only once (gifts %d after a third talk)" % w.gifts, w.gifts == 1 and w.talks == 3) and ok
	for g in main.loot.ground_items.duplicate():
		if g.node.global_position.distance_to(w.global_position) < 2.5:
			main.loot._remove_item(g)
	dlg.stop_all()
	au.unlocked = was_unlocked
	# and back out of the door
	await _walk(p, [Vector3(7.0, 0, 101.6), Vector3(5.6, 0, 101.6), Vector3(3.4, 0, 101.6)])
	await _frames(3)
	ok = _ok("Sol walks back out (at %s, arm back to %.1f, rain back %s)" % [p.global_position, p.cam_arm, rain == null or rain.visible],
		p.global_position.x < Office.X0 and not office.contains(p.global_position) and p.cam_arm > 4.0 and (rain == null or rain.visible)) and ok
	return ok


# ---------------------------------------------------------------- the clock tower
const UP_PATH := [
	Vector3(50.0, 0, 75.4), Vector3(50.0, 0, 73.1), Vector3(53.1, 0, 73.1), # in at the door, to the first flight
	Vector3(53.1, 0, 67.0), Vector3(52.4, 0, 66.9), Vector3(47.0, 0, 66.9), # up to the pendulum room's corner
	Vector3(46.9, 0, 67.6), Vector3(46.9, 0, 73.1), Vector3(47.6, 0, 73.1), Vector3(53.1, 0, 73.1), # up to the works
	Vector3(53.1, 0, 72.2), Vector3(53.1, 0, 67.0), Vector3(52.4, 0, 66.9), Vector3(47.0, 0, 66.9), # up to the top
	Vector3(47.0, 0, 69.0), Vector3(51.3, 0, 71.9),
]


func _tower(p) -> bool:
	var ok := true
	var tw = main.city.get_meta("clock_tower", null)
	ok = _ok("the clock tower is built (%d gears, pendulum, bell, %d hands, %d lights none shadowed)" % [tw.gears.size() if tw else 0, tw.hands.size() if tw else 0, tw.lights.size() if tw else 0],
		tw != null and tw.gears.size() >= 4 and tw.pendulum != null and tw.bell != null and tw.hands.size() == 8 and tw.lights.size() <= 4 and tw.lights.all(func(l): return not l.shadow_enabled)) and ok
	if tw == null:
		return false
	tw.ambush_done = true
	# the works move
	var g0: float = tw.gears[0][0].rotation.z
	var pe0: float = tw.pendulum.rotation.z
	# the escape wheel ticks once a second: wait on the tower's own clock, not a frame count
	# (headless CI runs frames far faster than real time, so 40 frames can be under one tick)
	var t0: float = tw._t
	var guard := 0
	var swing := 0.0 # the widest the pendulum strayed from where it was: a sample 1.3 s later can land back near the same phase
	while tw._t - t0 < 1.3 and guard < 2000:
		await _frames(1)
		guard += 1
		swing = maxf(swing, absf(tw.pendulum.rotation.z - pe0))
	ok = _ok("the gears turn and the pendulum swings (gear %.3f -> %.3f, pendulum %.3f, swung %.3f)" % [g0, tw.gears[0][0].rotation.z, pe0, swing],
		absf(tw.gears[0][0].rotation.z - g0) > 0.0001 and swing > 0.01) and ok
	# the stair is on the navmesh: a path from the hall to the top room
	var nav: RID = main.get_world_3d().navigation_map
	var path: PackedVector3Array = NavigationServer3D.map_get_path(nav, Vector3(50.0, 0.1, 72.0), Vector3(49.0, Tower.FLOORS[3], 71.0), true)
	var end_y: float = path[path.size() - 1].y if path.size() > 0 else -99.0
	ok = _ok("the tower's stair is on the navmesh, so enemies can follow (path of %d points ends at y %.1f)" % [path.size(), end_y], path.size() > 2 and absf(end_y - Tower.FLOORS[3]) < 0.6) and ok
	tw.drop_sol_at_door()
	await _frames(5)
	ok = _ok("?clocktower drops Sol at the tower door (at %s)" % p.global_position, p.global_position.distance_to(Tower.DOOR_OUT) < 0.6) and ok
	var cache = tw.chest_cache()
	ok = _ok("the chest at the top is a loot cache with the generated chest (%s)" % [cache.lid.name if cache else "none"], cache != null and String(cache.lid.name) == "LidPivot" and not cache.opened) and ok
	ok = _ok("...and isn't offered from the ground floor below it", main.loot.nearest_cache(Vector3(Tower.CHEST_POS.x, 0.1, Tower.CHEST_POS.z), 3.0) == null) and ok
	var max_y := 0.0
	var arm_in := false
	for w in UP_PATH:
		await _walk_to(p, w)
		max_y = maxf(max_y, p.global_position.y)
		if tw.inside(p.global_position) and absf(p.cam_arm - Kit.INDOOR_ARM) < 0.01:
			arm_in = true
	await _frames(10)
	ok = _ok("Sol climbs the stair to the top room (at %s, max y %.1f, tight camera inside %s, top reached %s)" % [p.global_position, max_y, arm_in, tw.top_reached],
		absf(p.global_position.y - Tower.FLOORS[3]) < 0.4 and tw.top_reached and arm_in and not p.dead) and ok
	var cp: Vector3 = p.camera.global_position
	ok = _ok("...with the camera inside the tower (at %s)" % cp, Tower.INNER.grow(0.1).has_point(Vector2(cp.x, cp.z)) and cp.y > Tower.FLOORS[3] and cp.y < Tower.WALL_TOP) and ok
	# the chest
	var near = main.loot.nearest_cache(p.global_position)
	var items0: int = main.loot.ground_items.size()
	if near != null:
		main.loot.open_cache(near)
	await _frames(5)
	var on_floor := 0
	for g in main.loot.ground_items:
		# effects pass 2: what a chest gives lies in it (on the tower floor, up to the chest's rim)
		if g.node.global_position.y > Tower.FLOORS[3] - 0.1 and g.node.global_position.y < Tower.FLOORS[3] + 1.2 and Tower.INNER.has_point(Vector2(g.node.global_position.x, g.node.global_position.z)):
			on_floor += 1
	ok = _ok("the chest at the top gives loot, in it on the tower floor (cache %s, items %d -> %d, %d up here)" % [near == cache, items0, main.loot.ground_items.size(), on_floor],
		near != null and near == cache and cache.opened and main.loot.ground_items.size() > items0 and on_floor >= 1) and ok
	for g in main.loot.ground_items.duplicate():
		if Tower.INNER.has_point(Vector2(g.node.global_position.x, g.node.global_position.z)):
			main.loot._remove_item(g)
	main.loot.respawn_caches()
	# and all the way back down and out
	var down := UP_PATH.duplicate()
	down.reverse()
	down = down.slice(1)
	down.append(Vector3(50.0, 0, 77.0))
	for w in down:
		await _walk_to(p, w)
	await _frames(10)
	ok = _ok("...and walks back down and out of the door (at %s, arm %.1f)" % [p.global_position, p.cam_arm],
		p.global_position.z > 75.5 and absf(p.global_position.y) < 0.4 and p.cam_arm > 4.0) and ok
	# a night climb springs the ambush once
	main.time_of_day = 0.9
	tw.ambush_done = false
	p.global_position = Vector3(50.0, Tower.FLOORS[1] + 1.4, 70.5)
	await _frames(3)
	var amb = tw.ambusher
	ok = _ok("at night a vampire drops from the works the first time Sol climbs past the pendulum", amb != null and is_instance_valid(amb) and tw.ambush_done) and ok
	if amb != null and is_instance_valid(amb):
		amb.queue_free()
	main.time_of_day = 0.5
	p.global_position = Vector3(50.0, 0.3, 77.0)
	await _frames(5)
	return ok


# ---------------------------------------------------------------- the budget inside
func _budget() -> bool:
	var FB = load("res://tests/frame_budget.gd")
	var spots := [
		["office, at the door", Vector3(5.8, 1.6, 101.6), Vector3(11.0, 1.0, 104.0)],
		["office, at the desk", Vector3(7.0, 1.7, 105.2), Vector3(11.0, 1.0, 102.5)],
		["tower hall", Vector3(50.0, 1.7, 73.0), Vector3(53.0, 2.0, 67.0)],
		["tower works", Vector3(47.0, 13.7, 72.8), Vector3(50.5, 13.0, 69.5)],
		["tower top", Vector3(47.2, 19.7, 72.8), Vector3(52.0, 20.0, 66.5)],
		["tower top, through a face", Vector3(50.0, 20.0, 68.5), Vector3(50.0, 20.0, 60.0)],
	]
	var worst := {"draws": 0, "tris": 0, "at": ""}
	var worst_t := {"tris": 0, "at": ""}
	for s in spots:
		var xf := Transform3D(Basis(), s[1]).looking_at(s[2])
		var r: Dictionary = FB.estimate(main, xf, 70.0, main.player.camera.far, main.sun.directional_shadow_max_distance)
		if r.draws > worst.draws:
			worst.draws = r.draws
			worst.at = s[0]
		if r.tris > worst_t.tris:
			worst_t.tris = r.tris
			worst_t.at = s[0]
	var ok := _ok("landmark interiors inside the frame budget: worst %d est. draws at %s (<= 280, i.e. <= 350 real)" % [worst.draws, worst.at], worst.draws <= 280)
	ok = _ok("...and %dk est. triangles at %s (<= 900k, i.e. <= 600k real)" % [worst_t.tris / 1000, worst_t.at], worst_t.tris <= 900000) and ok
	return ok
