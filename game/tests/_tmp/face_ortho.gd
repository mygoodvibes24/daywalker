extends SceneTree
## Ortho front view of each face at rest, unshaded: writes PNG + mapping info.
var out := ""
func _initialize() -> void:
	out = OS.get_cmdline_user_args()[0]
	var neck: bool = OS.get_cmdline_user_args().size() > 1
	var rigs := {"sol": "res://assets/characters/sol/sol_modular.scn", "nia": "res://assets/characters/nia/nia.scn",
		"civilian": "res://assets/characters/civilian/civilian_anim.scn", "vampire": "res://assets/characters/vampire/vampire_anim.scn",
		"marcus": "res://assets/characters/marcus/marcus_anim.scn"}
	var env := WorldEnvironment.new()
	env.environment = Environment.new()
	env.environment.background_mode = Environment.BG_COLOR
	env.environment.background_color = Color(0, 1, 0)
	root.add_child(env)
	var cam := Camera3D.new()
	cam.projection = Camera3D.PROJECTION_ORTHOGONAL
	cam.size = 0.32
	root.add_child(cam)
	cam.current = true
	if neck:
		cam.size = 0.16
	for k in rigs:
		if neck and k != "sol": continue
		var s: Node3D = load(rigs[k]).instantiate()
		root.add_child(s)
		for sk in s.find_children("*", "Skeleton3D", true, false):
			sk.reset_bone_poses()
		var ap = s.get_node_or_null("AnimationPlayer")
		if ap: ap.active = false
		var head_mi: MeshInstance3D = null
		for mi in s.find_children("*", "MeshInstance3D", true, false):
			if mi.mesh == null: continue
			if mi.name == "Coat" or (mi.name == "Body" and k == "sol" and not neck):
				mi.visible = false
				continue
			var mat = mi.get_active_material(0)
			if mat is StandardMaterial3D:
				var m2: StandardMaterial3D = mat.duplicate()
				m2.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
				mi.material_override = m2
			if mi.name in ["Body", "HeadMesh"]:
				head_mi = mi
		var gl = s.find_child("Glasses", true, false)
		if gl: gl.visible = false
		var arr = head_mi.mesh.surface_get_arrays(0)
		var v: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
		var top := -INF
		for p in v: top = maxf(top, p.y)
		var cy := top - (0.27 if neck else 0.13)
		var cx := 0.0
		var n := 0
		var zmax := -INF
		for p in v:
			if p.y > cy - 0.1 and absf(p.x) < 0.12 and p.z > zmax: zmax = p.z
			if p.y > cy - 0.05: cx += p.x; n += 1
		cx /= max(n, 1)
		var hx: Transform3D = head_mi.global_transform
		var c := hx * Vector3(cx, cy, zmax + 0.5)
		if neck:
			c = Vector3(cx + 0.0, cy, 0.6)
			cam.global_transform = Transform3D(Basis(Vector3.UP, 0.5), c.rotated(Vector3.UP, 0.5))
		if not neck: cam.global_transform = Transform3D(Basis(), c)
		for i in 6: await process_frame
		await RenderingServer.frame_post_draw
		var img := root.get_texture().get_image()
		img.save_png(out + "/face_" + k + ("_neck" if neck else "") + ".png")
		print("FACE ", k, " center=", Vector3(cx, cy, zmax), " size=", cam.size, " img=", img.get_size(), " xf=", hx)
		s.free()
	quit()
