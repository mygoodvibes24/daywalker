extends SceneTree
## Just the foot-slip checks (tests/slide_checks.gd), without the full smoke test:
##   godot --headless -s res://tests/slide_run.gd [-- --hz=30] [-- --bosses]


func _initialize() -> void:
	for a in OS.get_cmdline_user_args(): # --hz=30: Mobile mode's physics rate
		if a.begins_with("--hz="):
			load("res://scripts/settings.gd").test_physics_hz = int(a.substr(5))
			Engine.physics_ticks_per_second = int(a.substr(5))
	load("res://scripts/progression.gd").save_path = "user://slide_run_save.json"
	load("res://scripts/hunt/hunt_director.gd").force_freeroam = true
	var main = load("res://scenes/main.tscn").instantiate()
	root.add_child(main)
	await process_frame
	main.start_game()
	main.time_of_day = 0.9
	for i in 20: await physics_frame
	if "--bosses" in OS.get_cmdline_user_args(): # only the bosses' scenes
		var bok: bool = await load("res://tests/slide_checks.gd").new().run_bosses(self, main, _check)
		print("SLIDE CHECKS (bosses): " + ("PASS" if bok else "FAIL"))
		quit(0 if bok else 1)
		return
	var ok: bool = await load("res://tests/slide_checks.gd").new().run(self, main, _check)
	ok = await load("res://tests/slide_checks.gd").new().run_30hz(self, main, _check) and ok
	ok = await load("res://tests/slide_checks.gd").new().run_bosses(self, main, _check) and ok
	print("SLIDE CHECKS: " + ("PASS" if ok else "FAIL"))
	quit(0 if ok else 1)


func _check(name: String, cond: bool) -> bool:
	print(("  ok   " if cond else "  FAIL ") + name)
	return cond
