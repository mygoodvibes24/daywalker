extends SceneTree
## Just the landmark checks (tests/landmark_checks.gd), without the full smoke test:
##   godot --headless -s res://tests/landmark_run.gd


func _initialize() -> void:
	load("res://scripts/progression.gd").save_path = "user://landmark_run_save.json"
	load("res://scripts/hunt/hunt_director.gd").force_freeroam = true
	var main = load("res://scenes/main.tscn").instantiate()
	root.add_child(main)
	await process_frame
	main.start_game()
	main.time_of_day = 0.9
	for i in 20: await physics_frame
	var ok: bool = await load("res://tests/landmark_checks.gd").new().run(self, main, _check)
	print("LANDMARK CHECKS: " + ("PASS" if ok else "FAIL"))
	quit(0 if ok else 1)


func _check(name: String, cond: bool) -> bool:
	print(("  ok   " if cond else "  FAIL ") + name)
	return cond
