extends SceneTree
## PERF probe: what one enemy spawn costs on the main thread, per kind (headless, a free-roam city).
##   godot --headless -s res://tests/hitch_probe.gd


func _initialize() -> void:
	load("res://scripts/progression.gd").save_path = "user://hitch_probe_save.json"
	load("res://scripts/hunt/hunt_director.gd").force_freeroam = true
	var main = load("res://scenes/main.tscn").instantiate()
	root.add_child(main)
	await process_frame
	main.start_game()
	main.time_of_day = 0.9
	for i in 20: await physics_frame
	var ES = load("res://scripts/enemy.gd")
	var p = main.player
	for kind in [0, 1, 0, 1]:
		var ts := []
		for i in 5:
			var t0 := Time.get_ticks_usec()
			var e = ES.new()
			e.main = main
			e.kind = kind
			e.position = p.global_position + Vector3(8 + i, 0.3, 0)
			main.enemies_root.add_child(e)
			ts.append((Time.get_ticks_usec() - t0) / 1000.0)
			await physics_frame
		print("SPAWN kind %d: %s ms" % [kind, str(ts)])
		var t1 := Time.get_ticks_usec()
		for e in main.enemies_root.get_children():
			e.free()
		print("FREE 5: %.2f ms" % ((Time.get_ticks_usec() - t1) / 1000.0))
	quit(0)
