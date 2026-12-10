extends SceneTree
## Dev runner: only tests/search_checks.gd (the full smoke test runs it too).
func _initialize() -> void:
	load("res://scripts/progression.gd").save_path = "user://probe_save.json"
	var HD = load("res://scripts/hunt/hunt_director.gd")
	HD.force_freeroam = true
	var main = load("res://scenes/main.tscn").instantiate()
	root.add_child(main)
	await process_frame
	await physics_frame
	main.start_game()
	for i in 30:
		await physics_frame
	var cc = load("res://tests/camera_checks.gd").new()
	cc.verbose = true
	cc.tree = self; cc.main = main; cc.check = _check
	var ok: bool = await cc._interiors(main.player)
	print("CAM CHECKS: ", "PASS" if ok else "FAIL")
	quit(0 if ok else 1)


func _check(name: String, cond: bool) -> bool:
	print(("PASS  " if cond else "FAIL  ") + name)
	return cond


func _clear_enemies(main) -> void:
	for e in main.enemies_root.get_children():
		main.enemies_root.remove_child(e)
		e.free()
	main.attack_tokens.clear()


func _spawn(main, kind: int, pos: Vector3):
	var e = load("res://scripts/enemy.gd").new()
	e.main = main
	e.kind = kind
	e.position = pos
	main.enemies_root.add_child(e)
	return e
