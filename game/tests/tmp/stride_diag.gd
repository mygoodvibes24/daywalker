extends SceneTree
## Diagnostic: per-sample foot slip of a chasing / circling enemy, as drawn, with its anim state.
##   godot --headless -s res://tests/tmp/stride_diag.gd -- [--kind=0|1|2] [--hz=60,30] [--rows]

var sc
var main
var rows := false


func _initialize() -> void:
	var kind := 0
	var hzs := [60, 30]
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--kind="):
			kind = int(a.substr(7))
		elif a.begins_with("--hz="):
			hzs = Array(a.substr(5).split(",")).map(func(x): return int(x))
		elif a == "--rows":
			rows = true
	load("res://scripts/progression.gd").save_path = "user://slide_run_save.json"
	load("res://scripts/hunt/hunt_director.gd").force_freeroam = true
	main = load("res://scenes/main.tscn").instantiate()
	root.add_child(main)
	await process_frame
	main.start_game()
	main.time_of_day = 0.5 if OS.get_environment("DAY") != "" else 0.9
	for i in 20: await physics_frame
	sc = load("res://tests/slide_checks.gd").new()
	sc.tree = self
	sc.main = main
	sc.check = func(n, c): return c
	sc.home = main.player.global_position
	sc.drawn = true
	var S = load("res://scripts/settings.gd")
	for hz in hzs:
		S.test_physics_hz = hz
		Engine.physics_ticks_per_second = hz
		await _chase(kind, hz)
		await _circle(kind, hz)
	quit(0)


func _summ(name: String, r: Dictionary, log: Array) -> void:
	var by := {}
	var per: Array = r.per
	for j in per.size():
		var st: String = log[j + 1][0] if j + 1 < log.size() else "?"
		if not by.has(st):
			by[st] = [0.0, 0, 0]
		by[st][2] += 1
		if per[j] >= 0.0:
			by[st][0] += per[j]
			by[st][1] += 1
		if rows and j + 1 < log.size():
			var L: Array = log[j + 1]
			print("   %3d %-9s v %.2f gv %.2f rate %.2f slip %s %s" % [j, st, L[1], L[3], L[2], ("%.0f" % per[j]) if per[j] >= 0.0 else "-", ("d %.2f t %.2f lock %s" % [L[4], L[5], str(L[6])]) if L.size() > 4 else ""])
	print("DIAG %-18s rate %6.1f cm/s  mean %6.1f  (%d planted)" % [name, r.rate, r.mean, r.planted])
	for st in by:
		print("      %-10s samples %3d planted %3d  mean slip %6.1f  (sum %.0f)" % [st, by[st][2], by[st][1], by[st][0] / maxf(by[st][1], 1), by[st][0]])


func _chase(kind: int, hz: int) -> void:
	var p = main.player
	sc._clear_enemies()
	sc._reset_sol(sc.home)
	await sc._frames(10)
	p.invuln_t = 99.0
	sc.fwd = sc._clear_dir(sc.home, 7.0)
	var e = await sc._spawn(kind, sc.home + sc.fwd * 7.0 + Vector3(0, 0.4, 0), false)
	if kind == 1 and OS.get_environment("DAY") == "":
		var sp: float = e.speed
		e.speed = 0.0
		for i in 100: await physics_frame # the change
		e.speed = sp
		e.global_position = sc.home + sc.fwd * 7.0 + Vector3(0, 0.1, 0)
	print("chaser model ", e.model_name, " speed ", e.speed)
	e.agent.avoidance_enabled = false
	e.agent = null
	e.special_cd = 99.0
	e.claw_cd = 99.0
	e.flip_cd = 99.0
	e.attack_cd = 0.0
	var log := []
	var r: Dictionary = await sc.measure(e.skel, 150, func(_i):
		for k in main.attack_tokens.keys():
			if k != e:
				main.attack_tokens.erase(k)
		p.invuln_t = 99.0
		p.hp = p.max_hp
		log.append([e.anim_state, e.move_v.length(), e.anim.speed_scale if e.anim else 0.0, e.pace._v, e.global_position.distance_to(p.global_position), e.anim.current_animation_position, "%s pin %d wall %s fy %.3f %.3f" % [e._rm_live, e.feet.pin_foot, e.is_on_wall(), e.skel.get_bone_global_pose(e.feet.bones[0]).origin.y - e.feet.floor_y[0], e.skel.get_bone_global_pose(e.feet.bones[1]).origin.y - e.feet.floor_y[1]]]))
	_summ("chase k%d %dHz" % [kind, hz], r, log)


func _circle(kind: int, hz: int) -> void:
	var p = main.player
	sc._clear_enemies()
	var spot: Vector3 = sc._open_spot(sc.home)
	print("open spot ", spot, " home ", sc.home)
	sc._reset_sol(spot)
	var takers := [await sc._spawn(0, p.global_position + Vector3(30, 0.4, 0)), await sc._spawn(0, p.global_position + Vector3(-30, 0.4, 0))]
	for k in takers:
		k.set_physics_process(false) # (they would hand their tokens back each tick: dist > band)
	var e = await sc._spawn(kind, p.global_position + sc.fwd * 4.0 + Vector3(0, 0.4, 0), false)
	e.special_cd = 99.0
	e.claw_cd = 99.0
	e.flip_cd = 99.0
	if OS.get_environment("ORBIT") != "":
		e.orbit_sign = float(OS.get_environment("ORBIT"))
	print("orbit ", e.orbit_sign, " model ", e.model_name)
	var log := []
	var hold := func(_i):
		p.invuln_t = 99.0
		main.attack_tokens.clear()
		for k in takers:
			main.attack_tokens[k] = true
		log.append([e.anim_state, e.move_v.length(), e.anim.speed_scale if e.anim else 0.0, e.pace._v, e.global_position.distance_to(p.global_position), e.get_real_velocity().length(), "yaw %.2f mv %.2f col %s" % [e.visual.rotation.y, atan2(e.move_v.x, e.move_v.z), (e.get_last_slide_collision().get_collider().name if e.get_last_slide_collision() != null else "-")]])
	if kind == 1 and OS.get_environment("DAY") == "":
		var sp: float = e.speed
		e.speed = float(OS.get_environment("HOLDSPD")) if OS.get_environment("HOLDSPD") != "" else 0.0
		for i in 100:
			hold.call(i)
			await physics_frame
		e.speed = sp
		if OS.get_environment("NOTP") == "":
			e.global_position = p.global_position + sc.fwd * 4.0 + Vector3(0, 0.1, 0)
		if OS.get_environment("NOAGENT") != "":
			e.agent.avoidance_enabled = false
			e.agent = null
	for i in 60:
		hold.call(i)
		await physics_frame
	log.clear()
	var r: Dictionary = await sc.measure(e.skel, 120, hold)
	_summ("circle k%d %dHz" % [kind, hz], r, log)
	p.invuln_t = 0.0
	sc._clear_enemies()
