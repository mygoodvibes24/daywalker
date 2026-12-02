extends SceneTree
# temp runner (not committed): only the VFX checks


func _initialize() -> void:
	load("res://scripts/progression.gd").save_path = "user://smoke_save_vfx.json"
	load("res://scripts/hunt/hunt_director.gd").force_freeroam = true
	var main = load("res://scenes/main.tscn").instantiate()
	root.add_child(main)
	await process_frame
	await physics_frame
	main.start_game()
	for i in 10: await physics_frame
	var ok: bool = await load("res://tests/vfx_checks.gd").new().run(self, main, _check)
	print("VFX RUN: ", "PASS" if ok else "FAIL")
	quit()


func _check(name: String, cond: bool) -> bool:
	print(("  ok   " if cond else "  FAIL ") + name)
	return cond
