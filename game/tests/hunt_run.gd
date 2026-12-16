extends "res://tests/smoke_test.gd"
## Just the Hunt checks of the smoke test (_hunt_checks):  godot --headless -s res://tests/hunt_run.gd


func _initialize() -> void:
	load("res://scripts/story/campaign.gd").memory_only = true
	load("res://scripts/progression.gd").save_path = "user://hunt_run_save.json"
	var ok: bool = await _hunt_checks()
	print("HUNT CHECKS: " + ("PASS" if ok else "FAIL"))
	quit(0 if ok else 1)
