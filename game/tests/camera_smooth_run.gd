extends SceneTree
## Just the camera steadiness checks (tests/camera_smooth_checks.gd), without the full smoke test:
##   godot --headless -s res://tests/camera_smooth_run.gd


func _initialize() -> void:
	load("res://scripts/progression.gd").save_path = "user://camera_smooth_save.json"
	load("res://scripts/hunt/hunt_director.gd").force_freeroam = true
	var main = load("res://scenes/main.tscn").instantiate()
	root.add_child(main)
	await process_frame
	main.start_game()
	for i in 20: await physics_frame
	var c = load("res://tests/camera_smooth_checks.gd").new()
	c.verbose = "--verbose" in OS.get_cmdline_user_args()
	var ok: bool = await c.run(self, main, _check)
	print("CAMERA SMOOTH CHECKS: " + ("PASS" if ok else "FAIL"))
	quit(0 if ok else 1)


func _check(name: String, cond: bool) -> bool:
	print(("  ok   " if cond else "  FAIL ") + name)
	return cond
