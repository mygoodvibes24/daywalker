extends SceneTree
func _initialize() -> void:
	load("res://scripts/hunt/hunt_director.gd").force_freeroam = true
	var main = load("res://scenes/main.tscn").instantiate()
	root.add_child(main)
	await process_frame
	main.start_game()
	await physics_frame
	var m = main.city.get_node("BelleRive")
	print("manor tris %d meshes %d lights %d" % [m.budget_tris, m.budget_meshes, m.light_count()])
	var p = main.player
	p.global_position = m.to_global(m.FRONT)
	for i in 30: await physics_frame
	print("at front ", m.to_local(p.global_position), " inside ", m.inside)
	quit()
