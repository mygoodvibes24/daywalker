extends SceneTree
## Dev probe: build the world, audit every searchable spot, print the reports.
func _initialize() -> void:
	load("res://scripts/progression.gd").save_path = "user://probe_save.json"
	var HD = load("res://scripts/hunt/hunt_director.gd")
	HD.force_freeroam = true
	var main = load("res://scenes/main.tscn").instantiate()
	root.add_child(main)
	for i in 4:
		await physics_frame
	var s = main.search
	print("buildings ", s.buildings.size(), " containers ", s.containers.size(), " notes ", s.notes.size(), " draws ", s.budget_draws, " inst ", s.budget_instances)
	for r in s.audit():
		print("SPOT %s %s %s  %s" % [r[0], r[1], str(r[2].snapped(Vector3.ONE * 0.01)), "OK" if r[3] == "" else r[3]])
	for c in s.containers:
		if String(c.b.id).begins_with("street"):
			print("STREET %s %s" % [c.type, str((c.b.group.global_transform * c.xf).origin.snapped(Vector3.ONE * 0.1))])
	quit(0)
