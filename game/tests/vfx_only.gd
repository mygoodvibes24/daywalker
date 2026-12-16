extends SceneTree
## Runs tests/vfx_checks.gd alone on the free-roam world (a quick loop while working on effects):
##   godot --headless -s res://tests/vfx_only.gd


func _initialize() -> void:
	load("res://scripts/progression.gd").save_path = "user://vfx_only_save.json"
	load("res://scripts/hunt/hunt_director.gd").force_freeroam = true
	var main = load("res://scenes/main.tscn").instantiate()
	root.add_child(main)
	await process_frame
	main.start_game()
	for i in 30: await physics_frame
	var ok: bool = await load("res://tests/vfx_checks.gd").new().run(self, main, _check)
	print("VFX CHECKS: ", "PASS" if ok else "FAIL")
	quit(0 if ok else 1)


func _check(name: String, cond: bool) -> bool:
	print(("  ok   " if cond else "  FAIL ") + name)
	return cond
