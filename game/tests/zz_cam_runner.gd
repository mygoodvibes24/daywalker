extends SceneTree
func _initialize() -> void:
	load("res://scripts/story/campaign.gd").memory_only = true
	load("res://scripts/progression.gd").save_path = "user://camrun_save.json"
	var SS = load("res://scripts/save_slots.gd")
	SS.root = "user://camrun_slots"
	SS.legacy_dir = "user://camrun_legacy"
	SS.deactivate()
	load("res://scripts/hunt/hunt_director.gd").force_freeroam = true
	var main = load("res://scenes/main.tscn").instantiate()
	root.add_child(main)
	await process_frame
	await physics_frame
	main.start_game()
	for i in 30: await physics_frame
	var pre := []
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--pre="):
			pre = a.substr(6).split(",", false)
	for f in pre:
		print("RUN ", f)
		await load("res://tests/%s.gd" % f).new().run(self, main, _check)
	await load("res://tests/camera_smooth_checks.gd").new().run(self, main, _check)
	quit()
func _check(name: String, cond: bool) -> bool:
	print(("  ok   " if cond else "  FAIL ") + name)
	return cond
