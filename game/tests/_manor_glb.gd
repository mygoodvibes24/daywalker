extends SceneTree
func _initialize() -> void:
	var inst = load("res://assets/props/map/plantation_facade.glb").instantiate()
	root.add_child(inst)
	var found := []
	load("res://scripts/props.gd")._collect_meshes(inst, Transform3D.IDENTITY, found)
	var bb := AABB()
	var tris := 0
	for k in found.size():
		var m: Mesh = found[k][0]
		var b: AABB = found[k][1] * m.get_aabb()
		bb = b if k == 0 else bb.merge(b)
		for s in m.get_surface_count():
			tris += m.surface_get_array_index_len(s) / 3
	print("parts ", found.size(), " aabb ", bb, " tris ", tris)
	var env := WorldEnvironment.new()
	env.environment = Environment.new()
	env.environment.background_mode = Environment.BG_COLOR
	env.environment.background_color = Color(0.2, 0.25, 0.3)
	env.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.environment.ambient_light_color = Color(0.6, 0.6, 0.6)
	root.add_child(env)
	var sun := DirectionalLight3D.new()
	sun.rotation = Vector3(-0.8, 0.6, 0)
	root.add_child(sun)
	var cam := Camera3D.new()
	root.add_child(cam)
	var c := bb.get_center()
	var r := bb.size.length()
	var views := [Vector3(0, 0.3, 1), Vector3(1, 0.3, 0), Vector3(0, 0.3, -1), Vector3(-1, 0.3, 0), Vector3(0.6, 1.2, 0.6)]
	for i in views.size():
		cam.look_at_from_position(c + (views[i] as Vector3).normalized() * r * 0.9, c)
		for f in 5: await process_frame
		root.get_texture().get_image().save_png("%s/glb_%d.png" % [OS.get_cmdline_user_args()[0], i])
	quit()
