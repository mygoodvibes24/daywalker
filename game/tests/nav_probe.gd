extends SceneTree
## PERF probe (lag round): times NavigationServer3D path queries from each interior.

func _initialize() -> void:
	load("res://scripts/progression.gd").save_path = "user://bench_save.json"
	var HD = load("res://scripts/hunt/hunt_director.gd")
	HD.requested = true
	HD.seed_override = 4242
	load("res://scripts/hunt/hunt_story.gd").never_intro = true
	load("res://scripts/main.gd").started_once = true
	var main = load("res://scenes/main.tscn").instantiate()
	root.add_child(main)
	for i in 30:
		await process_frame
	var map: RID = main.get_world_3d().navigation_map
	print("nav regions ", NavigationServer3D.map_get_regions(map).size())
	for r in NavigationServer3D.map_get_regions(map):
		print("  region polys? ", NavigationServer3D.region_get_connections_count(r))
	var spots := {
		"street": [Vector3(150, 0.1, -40), Vector3(140, 0.1, -20)],
		"club_floor": [Vector3(185, -4.2, -31), Vector3(181, -4.2, -33)],
		"club_floor_to_street": [Vector3(185, -4.2, -31), Vector3(160, 0.1, -30)],
		"den": [Vector3(188, -7.0, -9), Vector3(184, -7.0, -6)],
		"subway": [Vector3(136, -4.2, -45), Vector3(134, -4.2, -50)],
		"camp_to_club": [Vector3(158.7, 0, -2.4), Vector3(181.5, -4.05, -30.6)],
		"club_to_camp": [Vector3(181.5, -4.05, -30.6), Vector3(158.7, 0, -2.4)],
		"camp_to_den": [Vector3(158.7, 0, -2.4), Vector3(188, -7.0, -9)],
		"camp_to_subway": [Vector3(158.7, 0, -2.4), Vector3(136, -4.2, -45)],
		"street_to_crypt": [Vector3(0, 0.1, 0), Vector3(0, -9.0, 25)],
		"street_to_street_far": [Vector3(158.7, 0, -2.4), Vector3(-150, 0.1, 150)],
		"crypt": [Vector3(0, -9.0, 20), Vector3(0, -9.0, 30)],
	}
	var m = main.find_child("BelleRive", true, false)
	if m != null:
		spots["manor"] = [m.to_global(Vector3(0, 1.2, 0)), m.to_global(Vector3(2, 1.2, -3))]
		spots["street_to_manor"] = [m.to_global(Vector3(0, 0, 25)), m.to_global(Vector3(2, 1.2, -3))]
		spots["street_to_manor_up"] = [m.to_global(Vector3(0, 0, 25)), m.to_global(Vector3(2, 4.6, -3))]
	for k in spots:
		var a: Vector3 = spots[k][0]
		var b: Vector3 = spots[k][1]
		var ca := NavigationServer3D.map_get_closest_point(map, a)
		var t0 := Time.get_ticks_usec()
		var path := NavigationServer3D.map_get_path(map, a, b, true)
		var us := Time.get_ticks_usec() - t0
		print("%-22s %8.2f ms  path %d pts  closest(a) %s  end %s" % [k, us / 1000.0, path.size(), ca, path[-1] if path.size() > 0 else "-"])
	quit(0)
