extends SceneTree

var out := ""


func _initialize() -> void:
	out = OS.get_cmdline_user_args()[0]
	var NL = load("res://scripts/world/npc_look.gd")
	var w := Node3D.new()
	root.add_child(w)
	var env := WorldEnvironment.new()
	env.environment = Environment.new()
	env.environment.background_mode = Environment.BG_COLOR
	env.environment.background_color = Color(0.2, 0.22, 0.26)
	env.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.environment.ambient_light_color = Color(0.5, 0.5, 0.55)
	env.environment.tonemap_mode = Environment.TONE_MAPPER_ACES
	w.add_child(env)
	var sun := DirectionalLight3D.new()
	sun.rotation = Vector3(-0.7, 0.5, 0)
	sun.light_energy = 1.2
	w.add_child(sun)
	var fl := MeshInstance3D.new()
	var pm := PlaneMesh.new()
	pm.size = Vector2(30, 30)
	fl.mesh = pm
	w.add_child(fl)
	var ps := load("res://assets/characters/civilian/civilian_anim.scn") as PackedScene
	var x := -4.2
	var lion = load("res://scripts/world/watchman.gd").new()
	lion.position = Vector3(x, 0, 0)
	w.add_child(lion)
	var gk = load("res://scripts/world/groundskeeper.gd").new()
	gk.position = Vector3(x + 1.2, 0, 0)
	w.add_child(gk)
	var cap = ps.instantiate()
	cap.position = Vector3(x + 2.4, 0, 0)
	w.add_child(cap)
	NL.apply(cap, NL.look_for("captive"))
	for i in 5:
		var m = ps.instantiate()
		m.position = Vector3(x + 3.6 + i * 1.2, 0, 0)
		w.add_child(m)
		NL.apply(m, NL.random_look(100 + i * 13))
	var plain = ps.instantiate()
	plain.position = Vector3(x + 9.6, 0, 0)
	w.add_child(plain)
	var cam := Camera3D.new()
	w.add_child(cam)
	cam.fov = 50
	cam.look_at_from_position(Vector3(1.0, 1.4, 6.4), Vector3(1.0, 1.1, 0), Vector3.UP)
	cam.current = true
	for i in 20: await process_frame
	await RenderingServer.frame_post_draw
	root.get_viewport().get_texture().get_image().save_png(out + "/npcs_front.png")
	cam.look_at_from_position(Vector3(-3.6, 1.75, 1.5), Vector3(-3.6, 1.6, 0), Vector3.UP)
	for i in 5: await process_frame
	await RenderingServer.frame_post_draw
	root.get_viewport().get_texture().get_image().save_png(out + "/npcs_close.png")
	cam.look_at_from_position(Vector3(-3.6, 1.75, -1.6), Vector3(-3.6, 1.6, 0), Vector3.UP)
	for i in 5: await process_frame
	await RenderingServer.frame_post_draw
	root.get_viewport().get_texture().get_image().save_png(out + "/npcs_back.png")
	quit()
