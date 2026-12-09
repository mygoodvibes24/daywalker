extends RefCounted
## Smoke checks for Belle Rive (map/manor.gd, map/manor_poi.gd): the house is built inside its
## budget; its guard spawns, wakes, dies and clears the POI and drops the brass key; Sol walks in
## the front door, up both flights to the gallery and all the way back out, and up the breach;
## the chests open and drop night-scaled loot on their own floor; the master bedroom stays shut
## until he has the key; the navmesh climbs to the upper floor; the inside views hold the web
## frame budget. Run from tests/smoke_test.gd (free roam).

const FB = preload("res://tests/frame_budget.gd")
const ItemDB = preload("res://scripts/items/item_db.gd")

var tree: SceneTree
var main
var m
var check: Callable


func _ok(name: String, cond: bool) -> bool:
	return check.call(name, cond)


func _frames(n: int) -> void:
	for i in n:
		await tree.physics_frame


## Walk Sol toward a house-local point (flat), holding forward like a player.
func _walk(lw: Vector3, max_frames := 400) -> void:
	var p = main.player
	var w: Vector3 = m.to_global(lw)
	for n in max_frames:
		var to: Vector3 = w - p.global_position
		to.y = 0.0
		if to.length() < 0.4:
			break
		p.cam_yaw = atan2(-to.x, -to.z)
		Input.action_press("move_forward", 1.0)
		await tree.physics_frame
	Input.action_release("move_forward")


func _press() -> void:
	Input.action_press("interact")
	await tree.physics_frame
	await tree.physics_frame
	Input.action_release("interact")
	await tree.physics_frame


func _local() -> Vector3:
	return m.to_local(main.player.global_position)


func _clear_enemies() -> void:
	for e in main.enemies_root.get_children():
		main.release_attack_token(e)
		e.queue_free()
	await tree.process_frame


func run(tree_: SceneTree, main_, check_: Callable) -> bool:
	tree = tree_
	main = main_
	check = check_
	m = main.city.get_node_or_null("BelleRive")
	var ok := _ok("Belle Rive is built behind the facade (%s)" % ("yes" if m != null else "missing"), m != null)
	if m == null:
		return false
	var p = main.player
	var tod: float = main.time_of_day
	var spawn_t: float = main.spawn_timer
	main.spawn_timer = 99999.0
	main.time_of_day = 0.9 # night: the vampire court
	p.dead = false
	p.max_hp = 1e9
	p.hp = 1e9
	await _clear_enemies()
	var lights_ok := true
	for L in m.lights:
		if (L[0] as Light3D).visible and (L[0] as Light3D).shadow_enabled and m.WQ.is_web():
			lights_ok = false
	ok = _ok("...in budget: %d tris in %d draws, %d real lights (web <= 4, shadowless)" % [m.budget_tris, m.budget_meshes, m.light_count()],
		m.budget_tris < 200000 and m.budget_meshes <= 110 and m.light_count() <= (4 if m.WQ.is_web() else 8) and lights_ok) and ok
	ok = _ok("...the facade has its doorways cut (cutting material on the model)", m.facade == null or m.facade.find_children("*", "MeshInstance3D", true, false).all(func(mi): return mi.get_surface_override_material(0) is ShaderMaterial)) and ok
	# ---- the POI: registered, its guard spawns inside, wakes, dies, the house clears, the key drops
	p.global_position = m.to_global(m.FRONT + Vector3(0, 0, 6.0))
	await _frames(4)
	var poi = m.poi
	ok = _ok("the manor POI exists (type %s, combat %s)" % [poi.type if poi else "-", poi.is_combat() if poi else false], poi != null and poi.type == "manor" and poi.is_combat()) and ok
	if poi == null:
		return false
	poi.cleared = false
	poi.roused = false
	poi.live.clear()
	poi._refill(false)
	m.key_dropped = false
	m.has_key = false
	for i in 120:
		await tree.physics_frame
		if poi.pending.is_empty():
			break
	var elite = null
	var upstairs := 0
	for l in poi.live:
		if l.spec.elite != "":
			elite = l.e
		if m.to_local(l.e.global_position).y > m.F1 - 0.5:
			upstairs += 1
	ok = _ok("...its guard waits inside, idle (%d, %d upstairs, the elite %s)" % [poi.live.size(), upstairs, elite.get_node("Elite").display_name if elite != null else "-"],
		poi.live.size() >= 4 and upstairs >= 1 and elite != null and not poi.roused) and ok
	p.global_position = m.to_global(Vector3(0.5, m.F0 + 0.1, 1.5))
	await _frames(6)
	ok = _ok("...and wakes when Sol walks in", poi.roused) and ok
	for l in poi.live:
		if is_instance_valid(l.e) and not l.e.dead:
			l.e._die(false)
	await _frames(10)
	ok = _ok("...killing it clears Belle Rive and the mistress drops the brass key", poi.cleared and m.key_dropped and m.key_node != null) and ok
	await _clear_enemies()
	poi.pending.clear()
	main.loot.ground_items.duplicate().map(func(g): main.loot._remove_item(g))
	# ---- walk: front door, flight 1, the landing, flight 2, the gallery; then all the way back out
	var falls0: int = p.falls
	p.global_position = m.to_global(m.FRONT)
	p.velocity = Vector3.ZERO
	await _frames(6)
	for w in [Vector3(0, 0, 2.0), Vector3(-0.5, 0, 1.5), Vector3(-2.3, 0, 1.6)]:
		await _walk(w)
	var hall: Vector3 = _local()
	for w in [Vector3(-2.3, 0, -6.5), Vector3(-2.0, 0, -7.4)]:
		await _walk(w)
	var landing: Vector3 = _local()
	for w in [Vector3(1.0, 0, -7.4), Vector3(2.3, 0, -7.4), Vector3(2.3, 0, -1.0), Vector3(0, 0, 1.0)]:
		await _walk(w)
	await _frames(5)
	var up: Vector3 = _local()
	ok = _ok("Sol walks in the front door (hall %s), up flight 1 to the landing (%s) and flight 2 to the gallery (%s)" % [hall.snapped(Vector3.ONE * 0.01), landing.snapped(Vector3.ONE * 0.01), up.snapped(Vector3.ONE * 0.01)],
		absf(hall.y - m.F0) < 0.2 and absf(landing.y - m.LAND) < 0.25 and absf(up.y - m.F1) < 0.2 and up.z > 0.5 and m.inside) and ok
	ok = _ok("...where the ground is the upper floor (loot lands on it: %.2f)" % main.ground_y(p.global_position.x, p.global_position.z),
		absf(main.ground_y(p.global_position.x, p.global_position.z) - p.global_position.y) < 0.05) and ok
	ok = _ok("...and the camera arm is held short indoors (%.1f)" % p.arm_cap, p.arm_cap > 0.0 and p.arm_cap <= 3.5) and ok
	for w in [Vector3(2.3, 0, -1.0), Vector3(2.3, 0, -7.4), Vector3(1.0, 0, -7.4), Vector3(-2.0, 0, -7.4), Vector3(-2.3, 0, -6.0), Vector3(-2.3, 0, 1.6), Vector3(0, 0, 1.8), Vector3(0, 0, 5.0), Vector3(0, 0, 11.0)]:
		await _walk(w)
	await _frames(5)
	var out: Vector3 = _local()
	ok = _ok("...and back down both flights and out onto the lawn (%s, falls %d, outside %s)" % [out.snapped(Vector3.ONE * 0.01), p.falls - falls0, not m.inside],
		out.z > 10.0 and out.y < 0.3 and p.falls == falls0 and not m.inside and p.arm_cap == 0.0) and ok
	for w in [Vector3(10.5, 0, 8.0), Vector3(10.5, 0, -6.0), Vector3(8.0, 0, -6.0), Vector3(5.8, 0, -6.0)]:
		await _walk(w)
	ok = _ok("...and in through the broken side wall to the dining room (%s)" % _local().snapped(Vector3.ONE * 0.01), absf(_local().y - m.F0) < 0.2 and m.inside) and ok
	# ---- the navmesh joins the storeys: from the lawn up to the gallery
	var nav: RID = main.get_world_3d().navigation_map
	var path: PackedVector3Array = NavigationServer3D.map_get_path(nav, m.to_global(Vector3(0, -0.09, 14)), m.to_global(Vector3(-1.0, m.F1, 1.5)), true)
	var end_l: Vector3 = m.to_local(path[path.size() - 1]) if path.size() > 0 else Vector3.ZERO
	ok = _ok("enemies can follow him in: the navmesh runs from the lawn to the gallery (%d points, ends %s)" % [path.size(), end_l.snapped(Vector3.ONE * 0.1)],
		path.size() > 3 and absf(end_l.y - m.F1) < 0.7 and Vector2(end_l.x + 1.0, end_l.z - 1.5).length() < 1.0) and ok
	# ---- chests: [E] opens one, it drops night-scaled loot on its own floor
	var ch: Dictionary = m.chests[3] # the study strongbox, upstairs
	p.global_position = ch.pos + ch.front * 0.8 + Vector3(0, 0.1, 0)
	await _frames(4)
	var prompt: String = main.loot.prompt_text
	await _press()
	await _frames(4)
	var on_floor: bool = m.last_loot.size() > 0
	for e in m.last_loot:
		if not is_instance_valid(e.node) or absf(e.node.global_position.y - ch.pos.y) > 0.3:
			on_floor = false
	ok = _ok("[E] opens a chest upstairs (%s) and its loot lands on that floor (%d items)" % [prompt, m.last_loot.size()], ch.opened and on_floor and prompt.contains("STRONGBOX")) and ok
	var ni := []
	for n in 3:
		m.test_night = n
		var r := 3
		for i in 12:
			r = mini(r, int(m.chest_loot(false).items[0].r))
		ni.append(r)
	m.test_night = 2
	var rel: Dictionary = m.chest_loot(true)
	m.test_night = -1
	ok = _ok("...scaled to the night (lowest chest rarity per night %s; the Final Night reliquary: %s)" % [ni, rel.items.map(func(i): return "%s r%d" % [i.id, i.r])],
		ni[0] >= ItemDB.UNCOMMON and ni[2] >= ItemDB.RARE and ItemDB.kind_of(rel.items[0]) == "blade" and int(rel.items[0].r) == ItemDB.LEGENDARY) and ok
	main.loot.ground_items.duplicate().map(func(g): main.loot._remove_item(g))
	# ---- the locked room: shut without the key, open with it, the reliquary inside
	var dz: float = m.LOCKED.get_center().x
	var door_front: Vector3 = m.to_global(Vector3(2.4, m.F1 + 0.1, dz))
	m.has_key = false
	p.global_position = door_front
	await _frames(4)
	await _press()
	ok = _ok("the master bedroom is locked without the key (%s)" % main.loot.prompt_text, m.locked) and ok
	await _walk(Vector3(4.6, 0, dz), 90)
	ok = _ok("...and its door holds (Sol at x %.2f)" % _local().x, _local().x < 3.3) and ok
	var kp: Vector3 = m.key_node.global_position if m.key_node != null else Vector3.ZERO
	p.global_position = kp + Vector3(0, 0.2, 0.5)
	await _frames(4)
	await _press()
	ok = _ok("...the brass key is picked up", m.has_key and m.key_node == null) and ok
	p.global_position = door_front
	await _frames(4)
	await _press()
	await _frames(100)
	await _walk(Vector3(4.6, 0, dz), 200)
	ok = _ok("...with it the door opens and Sol walks in (x %.2f, locked %s)" % [_local().x, m.locked], not m.locked and _local().x > 4.0 and absf(_local().y - m.F1) < 0.2) and ok
	var rq: Dictionary = m.chests[4]
	p.global_position = rq.pos + rq.front * 0.8 + Vector3(0, 0.1, 0)
	await _frames(4)
	await _press()
	await _frames(4)
	var blade := false
	for e in m.last_loot:
		if ItemDB.kind_of(e.inst) == "blade" and int(e.inst.r) >= ItemDB.RARE:
			blade = true
	ok = _ok("...and the reliquary gives the better reward (a Hallowed+ blade)", rq.opened and blade) and ok
	main.loot.ground_items.duplicate().map(func(g): main.loot._remove_item(g))
	# ---- the web frame budget from inside (the estimate; real ~ +35-75)
	var worst := {"draws": 0, "tris": 0, "at": ""}
	var views := [["hall", Vector3(1.5, m.F0 + 1.7, 2.0), Vector3(-0.5, m.F0 + 2.0, -6.0)], ["hall up", Vector3(2.0, m.F0 + 1.8, 0.5), Vector3(-1.0, m.F1 + 2.0, -7.0)],
		["gallery", Vector3(2.4, m.F1 + 1.8, -0.3), Vector3(-2.0, m.F1, -6.0)], ["gallery out", Vector3(0.0, m.F1 + 1.7, -0.5), Vector3(0.0, m.F1 + 1.0, 8.0)],
		["dining", Vector3(4.0, m.F0 + 1.7, 2.3), Vector3(5.5, m.F0 + 0.8, -7.0)], ["parlour", Vector3(-3.8, m.F0 + 1.7, 2.3), Vector3(-6.0, m.F0 + 1.0, -1.0)],
		["master bedroom", Vector3(3.8, m.F1 + 1.7, -3.0), Vector3(6.4, m.F1 + 0.8, -7.5)], ["front door, looking out", Vector3(0.0, m.F0 + 1.7, 0.0), Vector3(0.0, m.F0 + 1.0, 12.0)]]
	for v in views:
		var eye: Vector3 = m.to_global(v[1])
		var at: Vector3 = m.to_global(v[2])
		m.interior.visible = true
		var xf := Transform3D(Basis.looking_at(at - eye, Vector3.UP), eye)
		var r: Dictionary = FB.estimate(main, xf, 70.0, p.camera.far, main.sun.directional_shadow_max_distance)
		if r.draws > worst.draws:
			worst.draws = r.draws
			worst.at = v[0]
		worst.tris = maxi(worst.tris, r.tris)
	ok = _ok("inside Belle Rive, worst estimated view %d draws (%s) and %dk triangles (<= 280 / 900k estimated, i.e. <= 350 / 600k real)" % [worst.draws, worst.at, worst.tris / 1000],
		worst.draws <= 280 and worst.tris <= 900000) and ok
	# QA4 #4: inside, the world outside is hidden (656k real primitives in the hall on Medium before)
	var vcam: Camera3D = main.get_viewport().get_camera_3d()
	if vcam != null and vcam != p.camera:
		vcam.current = false
	p.camera.make_current()
	p.global_position = m.to_global(Vector3(-1.0, m.F0 + 0.1, -3.0))
	p.velocity = Vector3.ZERO
	p.cam_yaw = 0.0
	await _frames(12)
	var probe_node: Node3D = null
	for cc in m._culled:
		if is_instance_valid(cc) and cc.get_parent() == main.city and not cc in main.atmo.lamp_cones: # the cones follow the street lamps each frame
			probe_node = cc
			break
	var culled: bool = m.world_culled and probe_node != null and not probe_node.visible
	var diag := "culled %s, Sol inside %s, camera inside %s, %d nodes hidden" % [m.world_culled, m.inside, m.cam_inside, m._culled.size()]
	p.global_position = Vector3(0, 0.3, 6.0)
	p.velocity = Vector3.ZERO
	await _frames(40) # the follow camera has to catch up out of the house first
	diag += "; outside: culled %s" % m.world_culled
	ok = _ok("inside Belle Rive the city and the wilds are culled (as in the subway and the club), and come back outside (%s)" % diag,
		culled and not m.world_culled and probe_node != null and probe_node.visible) and ok
	main.time_of_day = tod
	main.spawn_timer = spawn_t
	p.max_hp = 100.0
	p.hp = 100.0
	return ok
