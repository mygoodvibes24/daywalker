extends SceneTree
## Just the Group N camera / reaction checks (tests/camera_checks.gd), without the full smoke test:
##   godot --headless -s res://tests/camera_run.gd [-- --only=combat|interiors --verbose]


func _initialize() -> void:
	load("res://scripts/progression.gd").save_path = "user://camera_run_save.json"
	load("res://scripts/hunt/hunt_director.gd").force_freeroam = true
	var main = load("res://scenes/main.tscn").instantiate()
	root.add_child(main)
	await process_frame
	main.start_game()
	for i in 20: await physics_frame
	var c = load("res://tests/camera_checks.gd").new()
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--only="):
			c.only = a.substr(7)
		elif a == "--verbose":
			c.verbose = true
	var ok: bool = await c.run(self, main, _check)
	print("CAMERA CHECKS: " + ("PASS" if ok else "FAIL"))
	quit(0 if ok else 1)


func _check(name: String, cond: bool) -> bool:
	print(("  ok   " if cond else "  FAIL ") + name)
	return cond
