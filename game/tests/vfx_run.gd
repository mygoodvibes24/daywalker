extends SceneTree
## Just the VFX checks (tests/vfx_checks.gd) on the free-roam world, for a quick run:
##   godot --headless -s res://tests/vfx_run.gd


func _initialize() -> void:
	load("res://scripts/story/campaign.gd").memory_only = true
	load("res://scripts/progression.gd").save_path = "user://vfx_run_save.json"
	load("res://scripts/hunt/hunt_director.gd").force_freeroam = true
	var main = load("res://scenes/main.tscn").instantiate()
	root.add_child(main)
	await process_frame
	await physics_frame
	main.start_game()
	main.time_of_day = 0.9
	for i in 30: await physics_frame
	var ok: bool = await load("res://tests/vfx_checks.gd").new().run(self, main, _check)
	print("VFX RUN: ", "PASS" if ok else "FAIL")
	quit(0 if ok else 1)


func _check(name: String, cond: bool) -> bool:
	print(("  ok   " if cond else "  FAIL ") + name)
	return cond
