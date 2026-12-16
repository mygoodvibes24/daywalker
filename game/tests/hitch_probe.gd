extends SceneTree
## PERF probe: what one enemy spawn costs on the main thread, per kind (headless, a free-roam city).
##   godot --headless -s res://tests/hitch_probe.gd


func _initialize() -> void:
	load("res://scripts/progression.gd").save_path = "user://hitch_probe_save.json"
	load("res://scripts/hunt/hunt_director.gd").force_freeroam = true
	if "--phone" in OS.get_cmdline_user_args(): # the phones' warm-up, headless (scripts/prewarm.gd PhoneWarm)
		load("res://scripts/prewarm.gd").force_phone = true
		load("res://scripts/prewarm.gd").force_phone_warm = true
	var main = load("res://scenes/main.tscn").instantiate()
	root.add_child(main)
	await process_frame
	main.start_game()
	main.time_of_day = 0.9
	for i in 20: await physics_frame
	if "--phone" in OS.get_cmdline_user_args():
		for i in 400:
			await process_frame
			if main.get_node_or_null("PhoneWarm") == null:
				break
		print("PHONE WARM: %s, enemies under Enemies %d" % [load("res://scripts/prewarm.gd").last_report, main.enemies_root.get_child_count()])
	var BB = load("res://scripts/hunt/bosses/boss_base.gd")
	for k in BB.ANIM_PATHS:
		var t0 := Time.get_ticks_usec()
		var ps: PackedScene = BB._model_scene(k)
		var t1 := Time.get_ticks_usec()
		var inst = ps.instantiate() if ps != null else null
		var t2 := Time.get_ticks_usec()
		if inst != null:
			root.add_child(inst)
		var t3 := Time.get_ticks_usec()
		print("BOSSBODY %s: load %.1f ms, instantiate %.1f ms, enter tree %.1f ms" % [k, (t1 - t0) / 1000.0, (t2 - t1) / 1000.0, (t3 - t2) / 1000.0])
		if inst != null:
			inst.free()
	var Cfg = load("res://scripts/hunt/hunt_config.gd")
	for d in Cfg.FIELD_BOSSES:
		for rep in 2:
			var t0 := Time.get_ticks_usec()
			var b = load("res://scripts/hunt/bosses/field_boss.gd").new()
			b.main = main
			b.variant = d.id
			b.boss_name = d.name
			b.base_hp = d.hp
			b.dormant = true
			b.home = main.player.global_position + Vector3(20, 0, 0)
			b.position = b.home
			main.enemies_root.add_child(b)
			var t1 := Time.get_ticks_usec()
			await physics_frame
			var t2 := Time.get_ticks_usec()
			print("FIELDBOSS %s #%d: add %.1f ms, next frame %.1f ms" % [d.id, rep, (t1 - t0) / 1000.0, (t2 - t1) / 1000.0])
			b.free()
	var ES = load("res://scripts/enemy.gd")
	var p = main.player
	for kind in [0, 1, 0, 1]:
		var ts := []
		for i in 5:
			var t0 := Time.get_ticks_usec()
			var e = ES.new()
			e.main = main
			e.kind = kind
			e.position = p.global_position + Vector3(8 + i, 0.3, 0)
			main.enemies_root.add_child(e)
			ts.append((Time.get_ticks_usec() - t0) / 1000.0)
			await physics_frame
		print("SPAWN kind %d: %s ms" % [kind, str(ts)])
		var t1 := Time.get_ticks_usec()
		for e in main.enemies_root.get_children():
			e.free()
		print("FREE 5: %.2f ms" % ((Time.get_ticks_usec() - t1) / 1000.0))
	quit(0)
