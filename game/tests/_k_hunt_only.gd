extends "res://tests/smoke_test.gd"
func _initialize() -> void:
	load("res://scripts/progression.gd").save_path = SMOKE_SAVE
	var ok = await _hunt_checks()
	print("HUNT ONLY: ", ok)
	quit(0)
