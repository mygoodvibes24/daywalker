extends "res://tests/smoke_test.gd"
## Just the search / finisher / bite checks (tests/search_checks.gd), without the full smoke test:
##   godot --headless -s res://tests/search_run.gd


func _initialize() -> void:
	load("res://scripts/progression.gd").save_path = "user://search_run_save.json"
	load("res://scripts/hunt/hunt_director.gd").force_freeroam = true
	var main = load("res://scenes/main.tscn").instantiate()
	root.add_child(main)
	await process_frame
	main.start_game()
	main.time_of_day = 0.9
	for i in 20: await physics_frame
	var ok: bool = await load("res://tests/search_checks.gd").new().run(self, main, _check)
	print("SEARCH CHECKS: " + ("PASS" if ok else "FAIL"))
	quit(0 if ok else 1)
