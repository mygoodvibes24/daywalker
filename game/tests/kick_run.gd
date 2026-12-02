extends SceneTree
## Just the round-5 kick / two-hand checks (tests/kick_checks.gd), without the full smoke test:
##   godot --headless -s res://tests/kick_run.gd


func _initialize() -> void:
	load("res://scripts/progression.gd").save_path = "user://kick_run_save.json"
	load("res://scripts/hunt/hunt_director.gd").force_freeroam = true
	var main = load("res://scenes/main.tscn").instantiate()
	root.add_child(main)
	await process_frame
	main.start_game()
	main.time_of_day = 0.9
	for i in 20: await physics_frame
	if "--after-arsenal" in OS.get_cmdline_user_args():
		await load("res://tests/arsenal_checks.gd").new().run(self, main, _check)
	var ok: bool = await load("res://tests/kick_checks.gd").new().run(self, main, _check)
	print("KICK CHECKS: " + ("PASS" if ok else "FAIL"))
	quit(0 if ok else 1)


func _check(name: String, cond: bool) -> bool:
	print(("  ok   " if cond else "  FAIL ") + name)
	return cond
