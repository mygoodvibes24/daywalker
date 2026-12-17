extends SceneTree
func _initialize() -> void:
	load("res://scripts/progression.gd").save_path = "user://ol_save.json"
	load("res://scripts/hunt/hunt_director.gd").force_freeroam = true
	var main = load("res://scenes/main.tscn").instantiate()
	root.add_child(main)
	await process_frame
	main.start_game()
	for i in 30: await physics_frame
	var ES = load("res://scripts/enemy.gd")
	for i in 6:
		var e = ES.new(); e.main = main; e.kind = i % 2
		e.position = main.safe_ground(main.player.global_position + Vector3(cos(i), 0, sin(i)) * 7) + Vector3(0, .3, 0)
		main.enemies_root.add_child(e)
	for i in 30: await physics_frame
	var B = load("res://scripts/bench.gd")
	var cnt := {}
	for n in root.find_children("*", "", true, false):
		if B.category(n) == "other":
			var k: String = n.get_script().resource_path.get_file() + (" P" if n.is_processing() else "") + (" F" if n.is_physics_processing() else "")
			cnt[k] = cnt.get(k, 0) + 1
	print("OTHER ", cnt)
	quit(0)
