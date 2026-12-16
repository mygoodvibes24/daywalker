extends SceneTree
## PERF probe: a scripted street fight (8 enemies round Sol, attacks every 0.35 s), natively. Prints
## per-second frame and navigation-server times and how often the nav map re-syncs.
##   godot --headless --fixed-fps 60 -s res://tests/fight_probe.gd


class Prof extends Node:
	var es: Array = []
	var phys_us := 0
	var proc_us := 0
	var spikes: Array = []
	func _physics_process(dt: float) -> void:
		for e in es:
			if not is_instance_valid(e) or not e.is_inside_tree():
				continue
			var t := Time.get_ticks_usec()
			e._physics_process(dt)
			var u := Time.get_ticks_usec() - t
			phys_us += u
			if u > 1500:
				spikes.append("phys %.1f ms kind %d state %s special '%s' down '%s' stag %s hp %.0f dead %s" % [u / 1000.0, e.kind, e.anim_state, e.special, e.down_phase, e.staggered, e.hp, e.dead])
	var noanim := false
	func _process(dt: float) -> void:
		if noanim:
			return
		for e in es:
			if not is_instance_valid(e) or not e.is_inside_tree():
				continue
			var t := Time.get_ticks_usec()
			e._process(dt)
			var u := Time.get_ticks_usec() - t
			proc_us += u
			if u > 1500:
				spikes.append("proc %.1f ms kind %d state %s" % [u / 1000.0, e.kind, e.anim_state])


func _initialize() -> void:
	load("res://scripts/progression.gd").save_path = "user://fight_probe_save.json"
	load("res://scripts/hunt/hunt_director.gd").force_freeroam = true
	var main = load("res://scenes/main.tscn").instantiate()
	root.add_child(main)
	await process_frame
	main.start_game()
	main.time_of_day = 0.9
	main.spawn_timer = 99999.0
	for i in 20: await physics_frame
	var p = main.player
	p.max_hp = 1e9
	p.hp = 1e9
	var ES = load("res://scripts/enemy.gd")
	var at: Vector3 = p.global_position
	var n_en := 0 if "--none" in OS.get_cmdline_user_args() else 8
	for i in n_en:
		var a := TAU * i / 8.0
		var e = ES.new()
		e.main = main
		e.kind = i % 2
		e.position = main.safe_ground(at + Vector3(cos(a), 0, sin(a)) * 7.0) + Vector3(0, 0.3, 0)
		main.enemies_root.add_child(e)
	if "--calls" in OS.get_cmdline_user_args():
		await _time_calls(main, p)
		quit(0)
		return
	var prof: Prof = null
	if "--prof" in OS.get_cmdline_user_args() or "--noanim" in OS.get_cmdline_user_args():
		for i in 2: await physics_frame
		prof = Prof.new()
		for e in main.enemies_root.get_children():
			e.set_physics_process(false)
			e.set_process(false)
			prof.es.append(e)
		prof.noanim = "--noanim" in OS.get_cmdline_user_args()
		root.add_child(prof)
	var map: RID = p.get_world_3d().navigation_map
	var it0: int = NavigationServer3D.map_get_iteration_id(map)
	var nav_sum := 0.0
	var fr := 0
	var t_last := Time.get_ticks_usec()
	var worst := 0.0
	var ft_sum := 0.0
	var tot_sum := 0.0
	var tot_n := 0
	var tot_worst := 0.0
	for f in 1200:
		await process_frame
		var now := Time.get_ticks_usec()
		var ft := (now - t_last) / 1000.0
		t_last = now
		worst = maxf(worst, ft)
		ft_sum += ft
		if f >= 120:
			tot_sum += ft; tot_n += 1; tot_worst = maxf(tot_worst, ft)
		nav_sum += Performance.get_monitor(Performance.TIME_NAVIGATION_PROCESS) * 1000.0
		fr += 1
		if f % 21 == 0:
			if Input.is_action_pressed("attack"):
				Input.action_release("attack")
			else:
				Input.action_press("attack")
		if fr == 120:
			var it: int = NavigationServer3D.map_get_iteration_id(map)
			print("FIGHT: frame %.2f ms avg, worst %.1f, nav %.2f ms avg, map re-syncs %d in 120 frames, alive %d" % [ft_sum / fr, worst, nav_sum / fr, it - it0, main.living_enemies()])
			it0 = it
			var ESc = load("res://scripts/enemy.gd")
			print("FIGHT:   path queries %d in 120 frames" % ESc.path_queries)
			ESc.path_queries = 0
			if prof != null:
				print("FIGHT:   enemy phys %.2f ms/frame, proc %.2f ms/frame" % [prof.phys_us / 1000.0 / fr, prof.proc_us / 1000.0 / fr])
				for sp in prof.spikes: print("FIGHT:     ", sp)
				prof.phys_us = 0; prof.proc_us = 0; prof.spikes.clear()
			print("FIGHT:   nav agents %d, maps %d, regions %d, polys %d, enemies-root children %d" % [Performance.get_monitor(Performance.NAVIGATION_AGENT_COUNT), Performance.get_monitor(Performance.NAVIGATION_ACTIVE_MAPS), Performance.get_monitor(Performance.NAVIGATION_REGION_COUNT), Performance.get_monitor(Performance.NAVIGATION_POLYGON_COUNT), main.enemies_root.get_child_count()])
			fr = 0; nav_sum = 0.0; worst = 0.0; ft_sum = 0.0
	print("FIGHT_TOTAL: frame %.2f ms avg over the fight (after the first 2 s), worst %.1f" % [tot_sum / maxi(tot_n, 1), tot_worst])
	quit(0)


func _t(label: String, c: Callable, n := 8) -> void:
	var us: Array = []
	for i in n:
		var t := Time.get_ticks_usec()
		c.call(i)
		us.append(Time.get_ticks_usec() - t)
		await physics_frame
	print("CALLS: %-22s first %6.2f ms, then %s" % [label, us[0] / 1000.0, ", ".join(us.slice(1).map(func(u): return "%.2f" % (u / 1000.0)))])


func _time_calls(main, p) -> void:
	var es: Array = []
	for e in main.enemies_root.get_children():
		es.append(e)
	if "--paths" in OS.get_cmdline_user_args():
		var map0: RID = p.get_world_3d().navigation_map
		var us: Array = []
		for k in 60:
			var e = es[k % es.size()]
			var from: Vector3 = e.global_position + Vector3(randf_range(-6, 6), 0, randf_range(-6, 6))
			var to: Vector3 = p.global_position + Vector3(randf_range(-3, 3), 0, randf_range(-3, 3))
			var t := Time.get_ticks_usec()
			var path := NavigationServer3D.map_get_path(map0, from, to, true)
			us.append([(Time.get_ticks_usec() - t) / 1000.0, path.size(), from.distance_to(to)])
			await physics_frame
		us.sort_custom(func(a, b): return a[0] > b[0])
		print("CALLS: path queries (60, enemy-ish to Sol): worst ", us.slice(0, 6), " median ", us[30])
		return
	if "--first" in OS.get_cmdline_user_args():
		var at1: Vector3 = p.global_position + Vector3(0, 1, 2)
		var e0 = es[0]
		await _t("HFx.opt", func(i): load("res://scripts/hunt/hunt_fx.gd").opt("reduce_flashing", false), 3)
		await _t("blood_spray", func(i): load("res://scripts/hunt/hunt_fx.gd").blood_spray(main, at1, Vector3.FORWARD, 12, 1.0), 3)
		await _t("Vfx.enemy_hit", func(i): load("res://scripts/vfx_kit.gd").enemy_hit(main, at1, Vector3.FORWARD, 10.0), 3)
		await _t("Audio.on_enemy_hurt", func(i): root.get_node("/root/Audio").on_enemy_hurt(e0), 3)
		await _t("_anim_hit", func(i): e0._anim_hit(), 3)
		await _t("release_token", func(i): main.release_attack_token(e0), 3)
		return
	if "--audio" in OS.get_cmdline_user_args():
		var D = root.get_node("/root/Dialogue")
		var A = root.get_node("/root/Audio")
		await _t("bark_kill_", func(i): D.current = {}; D.queue.clear(); D._last.clear(); D.play_group("bark_kill_"), 10)
		await _t("bark_dodge_", func(i): D.current = {}; D.queue.clear(); D._last.clear(); D.play_group("bark_dodge_"), 6)
		var names: Array = A.SFX.keys()
		var tot := 0.0
		var worst := 0.0
		var wn := ""
		for n in names:
			var t := Time.get_ticks_usec()
			A._pick(n)
			var u := (Time.get_ticks_usec() - t) / 1000.0
			tot += u
			if u > worst: worst = u; wn = n
		print("CALLS: first pick of %d SFX names: %.1f ms total, worst %.2f ms (%s); cached streams before: see above" % [names.size(), tot, worst, wn])
		return
	if "--drops" in OS.get_cmdline_user_args():
		var at0: Vector3 = p.global_position + Vector3(0, 0, 2)
		await _t("search drop_weapon", func(i): main.search.drop_weapon(at0, main.search.DROPS[i % 3]), 6)
		var IDB = load("res://scripts/items/item_db.gd")
		var r := RandomNumberGenerator.new()
		await _t("loot random item", func(i): main.loot.spawn_item(IDB.random_item(r, true, false, 0.0), at0), 16)
		return
	var HFx = load("res://scripts/hunt/hunt_fx.gd")
	var Vfx = load("res://scripts/vfx_kit.gd")
	var at: Vector3 = p.global_position + Vector3(0, 1, 2)
	await _t("enemy take_hit 5", func(i): es[i % es.size()].take_hit(5.0, Vector3.FORWARD))
	await _t("enemy take_hit 30", func(i): es[i % es.size()].take_hit(30.0, Vector3.FORWARD))
	await _t("player take_damage", func(i): p.take_damage(5.0, es[0]))
	await _t("HFx.blood_spray", func(i): HFx.blood_spray(main, at, Vector3.FORWARD, 18, 1.0))
	await _t("HFx.puff", func(i): HFx.puff(main, at, Color(0.5, 0, 0), 18, 0.2, 3.5))
	await _t("Vfx.enemy_hit", func(i): Vfx.enemy_hit(main, at, Vector3.FORWARD, 30.0))
	await _t("Vfx.player_hit", func(i): Vfx.player_hit(main, 10.0, Vector3.FORWARD))
	await _t("Vfx.kick_hit", func(i): Vfx.kick_hit(main, at, Vector3.FORWARD, true))
	await _t("soft_ground_cue", func(i): HFx.soft_ground_cue(main, at, 2.0, 0.5))
	await _t("audio claw_swipe", func(i): root.get_node("/root/Audio").play_at("claw_swipe", at, -3.0))
	await _t("knock_down", func(i): es[i % es.size()].knock_down(Vector3.FORWARD), 4)
	var ItemDB = load("res://scripts/items/item_db.gd")
	var rng := RandomNumberGenerator.new()
	await _t("loot spawn_motes", func(i): main.loot.spawn_motes(at, 30))
	await _t("loot random item", func(i): main.loot.spawn_item(ItemDB.random_item(rng, true, false, 0.0), at))
	await _t("loot tablet", func(i): main.loot.spawn_item(ItemDB.make("blood_tablet"), at))
	if main.search != null:
		await _t("search drop_weapon", func(i): main.search.drop_weapon(at, main.search.DROPS[i % 3]), 6)
	for e in es:
		e.hp = 1.0
	await _t("enemy kill (take_hit)", func(i): if i < es.size() and is_instance_valid(es[i]): es[i].take_hit(50.0, Vector3.FORWARD), 6)
