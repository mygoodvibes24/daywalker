extends SceneTree
const NpcLook = preload("res://scripts/world/npc_look.gd")
func _initialize() -> void:
	var out: String = OS.get_cmdline_user_args()[0]
	var env := WorldEnvironment.new()
	env.environment = Environment.new()
	env.environment.background_mode = Environment.BG_COLOR
	env.environment.background_color = Color(0.3, 0.35, 0.4)
	env.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.environment.ambient_light_color = Color(0.6, 0.6, 0.6)
	root.add_child(env)
	var sun := DirectionalLight3D.new()
	sun.rotation = Vector3(-0.6, 0.4, 0)
	root.add_child(sun)
	var cam := Camera3D.new()
	cam.fov = 30
	root.add_child(cam)
	cam.current = true
	var s: Node3D = load("res://assets/characters/civilian/civilian_anim.scn").instantiate()
	root.add_child(s)
	var sk := s.get_node("Skeleton") as Skeleton3D
	var body := sk.get_node("Body") as MeshInstance3D
	s.scale = Vector3.ONE * (1.74 / body.get_aabb().size.y)
	NpcLook.apply(s, NpcLook.look_for("amos"))
	var ap := s.get_node("AnimationPlayer") as AnimationPlayer
	ap.play("idle")
	ap.seek(0.5, true)
	var hb := sk.find_bone("Head")
	for i in 3: await process_frame
	var h := (sk.global_transform * sk.get_bone_global_pose(hb)).origin
	var views := {"front": Vector3(0, 0.12, 0.9), "side": Vector3(0.9, 0.12, 0.0), "back34": Vector3(-0.6, 0.2, -0.6)}
	for k in views:
		var c := h + Vector3(0, 0.12, 0)
		cam.global_transform = Transform3D(Basis(), c + views[k]).looking_at(c, Vector3.UP)
		for i in 3: await process_frame
		await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_png(out + "/amos_" + k + ".png")
	quit()
