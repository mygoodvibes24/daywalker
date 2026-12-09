extends SceneTree
## Dev probe: build the world, audit every searchable spot, print the reports.
func _initialize() -> void:
	load("res://scripts/progression.gd").save_path = "user://probe_save.json"
	var HD = load("res://scripts/hunt/hunt_director.gd")
	HD.force_freeroam = true
	var main = load("res://scenes/main.tscn").instantiate()
	root.add_child(main)
	main.start_game()
	paused = false
	for i in 4:
		await physics_frame
	var s = main.search
	print("buildings ", s.buildings.size(), " containers ", s.containers.size(), " notes ", s.notes.size(), " draws ", s.budget_draws, " inst ", s.budget_instances)
	for r in s.audit():
		print("SPOT %s %s %s  %s" % [r[0], r[1], str(r[2].snapped(Vector3.ONE * 0.01)), "OK" if r[3] == "" else r[3]])
	for c in s.containers:
		if String(c.b.id).begins_with("street"):
			print("STREET %s %s" % [c.type, str((c.b.group.global_transform * c.xf).origin.snapped(Vector3.ONE * 0.1))])
	var space = s.get_world_3d().direct_space_state
	var cands := [["cabinet", Vector3(8.75, -9, 31), -90.0], ["cabinet", Vector3(8.75, -9, 34.5), -90.0], ["cabinet", Vector3(-7.6, -9, 22), 90.0], ["cabinet", Vector3(-8.75, -9, 17), 90.0], ["cabinet", Vector3(-8.75, -9, 28), 90.0]]
	var mh = main.city.find_child("BelleRive", true, false)
	for c in cands:
		var pos: Vector3 = c[1]
		if c[0] == "footlocker":
			pos = mh.to_global(pos)
		print("CAND %s %s %s" % [c[0], str(c[1]), s.spot_report(pos, deg_to_rad(c[2]), s.shape(c[0]).size, space)])
	print(s.street_log.slice(0, 30))
	print("roads ", main.city.road_points.size() if "road_points" in main.city else -1, " caches ", main.loot.caches.size())
	quit(0)
