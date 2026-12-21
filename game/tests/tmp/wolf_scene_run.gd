extends SceneTree
func _initialize() -> void:
	var hz := 60
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--hz="): hz = int(a.substr(5))
	load("res://scripts/settings.gd").test_physics_hz = hz
	Engine.physics_ticks_per_second = hz
	load("res://scripts/progression.gd").save_path = "user://ws.json"
	load("res://scripts/hunt/hunt_director.gd").force_freeroam = true
	var main = load("res://scenes/main.tscn").instantiate()
	root.add_child(main)
	await process_frame
	main.start_game()
	main.time_of_day = 0.9
	for i in 20: await physics_frame
	var s = load("res://tests/tmp/wolf_scene.gd").new()
	s.tree = self; s.main = main; s.home = main.player.global_position; s.drawn = true
	s.check = func(n, c): return c
	for k in [1, 0]:
		print("=== CHASE kind ", k); await s._scene_chase("", k)
		print("=== CIRCLE kind ", k); s._report("circ", await s._scene_circle(k))
	quit(0)
