extends SceneTree
## RE-style interaction round: frame sequences of a cabinet opening, the code dial, a note, the
## finisher and a borrowed weapon (free roam, night).
##   xvfb-run godot --rendering-method gl_compatibility --resolution 1280x720 -s res://tests/shots_search.gd -- --out=DIR

const ItemDB = preload("res://scripts/items/item_db.gd")

var out := "user://shots_search"
var main


func _shot(tag: String) -> void:
	await process_frame
	await RenderingServer.frame_post_draw
	var img := root.get_texture().get_image()
	img.save_png("%s/%s.png" % [out, tag])
	print("shot ", tag)


func _wait(n: int) -> void:
	for i in n:
		await physics_frame


## Stand Sol at a container's front, facing it, the camera over his shoulder.
func _stand_at(s, c: Dictionary, back := 0.35) -> void:
	var p = main.player
	var fp: Vector3 = s.front_point(c)
	var cp: Vector3 = s.world_pos(c, Vector3.ZERO)
	var to: Vector3 = cp - fp
	to.y = 0.0
	to = to.normalized()
	p.global_position = fp - to * back + Vector3(0, 0.1, 0)
	p.velocity = Vector3.ZERO
	p.facing = atan2(to.x, to.z)
	p.visual.rotation.y = p.facing
	p.cam_yaw = atan2(-to.x, -to.z) + 0.5
	await _wait(25)


func _initialize() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--out="):
			out = a.substr(6)
	DirAccess.make_dir_recursive_absolute(out)
	load("res://scripts/progression.gd").save_path = "user://shots_search_save.json"
	var HD = load("res://scripts/hunt/hunt_director.gd")
	HD.force_freeroam = true
	main = load("res://scenes/main.tscn").instantiate()
	root.add_child(main)
	await process_frame
	await physics_frame
	main.start_game()
	main.time_of_day = 0.92
	main.spawn_timer = 99999.0
	var p = main.player
	p.max_hp = 1e9
	p.hp = 1e9
	await _wait(30)
	var s = main.search
	for e in main.enemies_root.get_children():
		e.queue_free()
	# ---- a cabinet opening (the clock tower's tool chest, then the manor's drawers)
	var c: Dictionary = s.find_container("tower", "toolchest", "")
	await _stand_at(s, c)
	await _shot("open_0_prompt")
	s.use(c)
	await _wait(9)
	await _shot("open_1_reach")
	await _wait(12)
	await _shot("open_2_open")
	await _wait(60)
	await _shot("open_3_searched")
	var md: Dictionary = s.find_container("manor", "drawers", "")
	await _stand_at(s, md, 0.2)
	await _shot("drawers_0")
	s.use(md)
	await _wait(22)
	await _shot("drawers_1_open")
	# ---- a locked locker: the prompt without a pick
	var lk: Dictionary = s.find_container("office", "locker", "pick")
	while s.lockpicks() > 0:
		s.use_lockpick()
	await _stand_at(s, lk)
	await _shot("locked_prompt")
	# ---- the code dial on the office strongbox, and the note
	var sb: Dictionary = s.find_container("office", "strongbox", "code")
	await _stand_at(s, sb)
	await _shot("safe_0_prompt")
	s.use(sb)
	s.code_ui.set_code(String(sb.b.code).substr(0, 1) + "00")
	await _shot("safe_1_dial")
	s.code_ui.submit()
	await _shot("safe_2_wrong")
	s.code_ui.set_code(String(sb.b.code))
	s.code_ui.submit()
	await _wait(25)
	await _shot("safe_3_open")
	for n in s.notes:
		if String(n.id) == "code_office":
			s.read_note(n)
	await _wait(2)
	await _shot("note_office")
	s.note_ui.call("close")
	await _wait(5)
	# ---- the finisher: out in the street
	p.global_position = Vector3(10, 0.5, 60)
	var road: Array = Array(main.city.road_points)
	if not road.is_empty():
		p.global_position = road[road.size() / 3] + Vector3(0, 0.3, 0)
	p.facing = 0.0
	p.visual.rotation.y = 0.0
	p.cam_yaw = PI + 0.9
	await _wait(20)
	var e = load("res://scripts/enemy.gd").new()
	e.main = main
	e.kind = 0
	e.position = p.global_position + Vector3(0, 0.4, 1.9)
	main.enemies_root.add_child(e)
	await _wait(20)
	while not e.staggered:
		e.take_hit(10.0, Vector3.FORWARD)
	await _wait(3)
	await _shot("fin_0_prompt")
	p._finisher(p._finisher_target(true))
	for i in 6:
		await _wait(5)
		await _shot("fin_%d" % (i + 1))
	main.clear_slowmo()
	await _wait(60)
	# the spinning heel (every third finisher)
	p.finishers = 2
	e = load("res://scripts/enemy.gd").new()
	e.main = main
	e.kind = 0
	e.position = p.global_position + p._forward() * 1.9 + Vector3(0, 0.4, 0)
	main.enemies_root.add_child(e)
	await _wait(20)
	while not e.staggered:
		e.take_hit(10.0, Vector3.FORWARD)
	p._finisher(p._finisher_target(true))
	for i in 5:
		await _wait(5)
		await _shot("heel_%d" % (i + 1))
	main.clear_slowmo()
	await _wait(60)
	# ---- a dropped cleaver, picked up, swung, broken
	var d: Dictionary = s.drop_weapon(p.global_position + p._forward() * 0.9, s.DROPS[0])
	await _wait(10)
	await _shot("weapon_0_ground")
	s.take_drop(d)
	await _wait(30)
	await _shot("weapon_1_in_hand")
	p.attack_cd = 0.0
	p._attack_pressed()
	await _wait(12)
	await _shot("weapon_2_swing")
	p.edge = 0.45
	p.borrowed_swings = 1
	p._attack_pressed()
	await _wait(40)
	await _shot("weapon_3_broken_edge_meter")
	quit(0)
