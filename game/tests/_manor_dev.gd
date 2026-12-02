extends SceneTree
var m
func _walk(p, lw: Vector3, max_frames := 400) -> void:
	var w: Vector3 = m.to_global(lw)
	for n in max_frames:
		var to: Vector3 = w - p.global_position
		to.y = 0.0
		if to.length() < 0.4:
			break
		p.cam_yaw = atan2(-to.x, -to.z)
		Input.action_press("move_forward", 1.0)
		await physics_frame
	Input.action_release("move_forward")
	print("  -> ", lw, " at ", m.to_local(p.global_position).snapped(Vector3.ONE * 0.01))
func _rays(p) -> void:
	var sp = p.get_world_3d().direct_space_state
	for h in [0.1, 0.3, 0.6, 1.0, 1.6]:
		for d in [Vector3(1,0,0), Vector3(0,0,1), Vector3(0,0,-1), Vector3(-1,0,0)]:
			var o = p.global_position + Vector3(0, h, 0)
			var q = PhysicsRayQueryParameters3D.create(o, o + d * 1.5, 1)
			q.exclude = [p.get_rid()]
			var hit = sp.intersect_ray(q)
			if hit: print("   h", h, " dir ", d, " hit ", hit.collider.name, " shape ", hit.shape, " at ", m.to_local(hit.position))

func _initialize() -> void:
	load("res://scripts/hunt/hunt_director.gd").force_freeroam = true
	var main = load("res://scenes/main.tscn").instantiate()
	root.add_child(main)
	await process_frame
	main.start_game()
	await physics_frame
	m = main.city.get_node("BelleRive")
	main.spawn_timer = 99999.0
	main.time_of_day = 0.5
	var p = main.player
	p.max_hp = 1e9; p.hp = 1e9
	p.global_position = m.to_global(m.FRONT)
	for i in 3: await physics_frame
	m.poi.pending.clear()
	for e in main.enemies_root.get_children(): e.queue_free()
	m.poi.live.clear()
	for i in 10: await physics_frame
	for w in [Vector3(0,0,2.0), Vector3(-0.5,0,1.5), Vector3(-2.3,0,1.6), Vector3(-2.3,0,-6.5), Vector3(-2.0,0,-7.4), Vector3(1.0,0,-7.4), Vector3(2.3,0,-7.4), Vector3(2.3,0,-1.0), Vector3(0,0,1.0), Vector3(0,0,2.4)]:
		await _walk(p, w)
	print("upper: inside ", m.inside, " falls ", p.falls)
	for w in [Vector3(2.3,0,-1.0), Vector3(2.3,0,-7.4), Vector3(1.0,0,-7.4), Vector3(-2.0,0,-7.4), Vector3(-2.3,0,-6.0), Vector3(-2.3,0,1.6), Vector3(0,0,1.8), Vector3(0,0,5.0), Vector3(0,0,11.0)]:
		await _walk(p, w)
		if w.z < -7.0: _rays(p)
	# the breach
	for w in [Vector3(10.5,0,8.0), Vector3(10.5,0,-6.0), Vector3(8.0,0,-6.0), Vector3(5.0,0,-6.0), Vector3(4.0,0,-4.1), Vector3(1.0,0,-4.1)]:
		await _walk(p, w)
	# navmesh
	var nav = main.get_world_3d().navigation_map
	var path = NavigationServer3D.map_get_path(nav, m.to_global(Vector3(0, -0.09, 14)), m.to_global(Vector3(-1.0, 6.2, 1.5)), true)
	print("nav path pts ", path.size(), " end ", m.to_local(path[path.size()-1]) if path.size() > 0 else null)
	quit()
