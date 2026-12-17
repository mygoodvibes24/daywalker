extends SceneTree
func _initialize() -> void:
	load("res://scripts/progression.gd").save_path = "user://sp_save.json"
	load("res://scripts/hunt/hunt_director.gd").force_freeroam = true
	var main = load("res://scenes/main.tscn").instantiate()
	root.add_child(main)
	await process_frame
	main.start_game()
	main.spawn_timer = 99999.0
	main.time_of_day = 0.9
	for i in 20: await physics_frame
	var ES = load("res://scripts/enemy.gd")
	var Face = load("res://scripts/face_anim.gd")
	var p = main.player
	for kind in [0, 1, 0, 1, 0, 1]:
		var ps: PackedScene = ES._model_scene("vampire" if kind == 0 else "civilian")
		var t0 := Time.get_ticks_usec()
		var inst = ps.instantiate()
		var t1 := Time.get_ticks_usec()
		inst.free()
		var e = ES.new()
		e.main = main
		e.kind = kind
		e.position = main.safe_ground(p.global_position + Vector3(9, 0, 0)) + Vector3(0, 0.3, 0)
		var t2 := Time.get_ticks_usec()
		main.enemies_root.add_child(e)
		var t3 := Time.get_ticks_usec()
		await physics_frame
		var t4 := Time.get_ticks_usec()
		await physics_frame
		var t5 := Time.get_ticks_usec()
		print("SPAWNP kind %d: instantiate-only %.2f, add_child(_ready) %.2f, frame1 %.2f, frame2 %.2f" % [kind, (t1-t0)/1000.0, (t3-t2)/1000.0, (t4-t3)/1000.0, (t5-t4)/1000.0])
	quit(0)
