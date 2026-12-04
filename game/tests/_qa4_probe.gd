extends SceneTree
## Scratch probe for the QA4 fixes (not committed). Args after --: mode tier outdir

var main
var out := ""
var tier := 2


func _initialize() -> void:
	var a := OS.get_cmdline_user_args()
	var mode: String = a[0] if a.size() > 0 else "manor"
	tier = int(a[1]) if a.size() > 1 else 2
	out = a[2] if a.size() > 2 else "/tmp"
	load("res://scripts/settings.gd").set_tier_values(tier)
	load("res://scripts/progression.gd").save_path = "user://probe_save.json"
	load("res://scripts/hunt/hunt_director.gd").force_freeroam = mode != "hunt"
	if mode == "hunt":
		load("res://scripts/main.gd").started_once = true
	main = load("res://scenes/main.tscn").instantiate()
	root.add_child(main)
	await process_frame
	if mode != "hunt":
		main.start_game()
	else:
		for i in 60: await process_frame
		if main.hunt != null and main.hunt.story != null and main.hunt.story.playing:
			main.hunt.story.finish_intro()
	main.time_of_day = 0.9
	for i in 30: await physics_frame
	if main.get("spawn_timer") != null:
		main.spawn_timer = 9999.0
	match mode:
		"manor": await _manor()
		"sol": await _sol()
		"hunt": await _hunt()
		"npc": await _npc()
	print("PROBE_DONE")
	quit(0)


func _frames(n: int) -> void:
	for i in n:
		await process_frame


func _shot(name: String) -> void:
	await RenderingServer.frame_post_draw
	var img := root.get_viewport().get_texture().get_image()
	img.save_png(out + "/" + name + ".png")


func _count(n := 4) -> Vector2i:
	var best := Vector2i.ZERO
	for i in n:
		await process_frame
		await RenderingServer.frame_post_draw
		var d := RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME)
		var pr := RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME)
		best = Vector2i(maxi(best.x, d), maxi(best.y, pr))
	return best


func _clear_enemies() -> void:
	for e in main.enemies_root.get_children():
		e.queue_free()


func _manor() -> void:
	var m = null
	for n in main.find_children("BelleRive", "", true, false):
		m = n
	var p = main.player
	var views := [["hall", Vector3(1.5, m.F0 + 1.7, 2.0), Vector3(-0.5, m.F0 + 2.0, -6.0)], ["hall_up", Vector3(2.0, m.F0 + 1.8, 0.5), Vector3(-1.0, m.F1 + 2.0, -7.0)],
		["gallery", Vector3(2.4, m.F1 + 1.8, -0.3), Vector3(-2.0, m.F1, -6.0)], ["gallery_out", Vector3(0.0, m.F1 + 1.7, -0.5), Vector3(0.0, m.F1 + 1.0, 8.0)],
		["dining", Vector3(4.0, m.F0 + 1.7, 2.3), Vector3(5.5, m.F0 + 0.8, -7.0)], ["parlour", Vector3(-3.8, m.F0 + 1.7, 2.3), Vector3(-6.0, m.F0 + 1.0, -1.0)],
		["bedroom", Vector3(3.8, m.F1 + 1.7, -3.0), Vector3(6.4, m.F1 + 0.8, -7.5)], ["door_out", Vector3(0.0, m.F0 + 1.7, 0.0), Vector3(0.0, m.F0 + 1.0, 12.0)]]
	var cam := Camera3D.new()
	cam.fov = 70.0
	main.add_child(cam)
	for v in views:
		var eye: Vector3 = m.to_global(v[1])
		var at: Vector3 = m.to_global(v[2])
		p.global_position = eye - Vector3(0, 1.6, 0) + (eye - at).normalized() * -1.5
		p.velocity = Vector3.ZERO
		cam.global_transform = Transform3D(Basis.looking_at(at - eye, Vector3.UP), eye)
		cam.current = true
		_clear_enemies()
		await _frames(6)
		var c := await _count()
		print("VIEW manor_%s tier=%d draws=%d prims=%d culled=%s" % [v[0], tier, c.x, c.y, m.world_culled])
		await _shot("manor_%s_t%d" % [v[0], tier])
	cam.current = false


func _place(pos: Vector3, yaw: float, tod: float) -> void:
	var p = main.player
	main.time_of_day = tod
	p.global_position = pos
	p.velocity = Vector3.ZERO
	p.cam_yaw = yaw
	p.facing = yaw + PI
	await _frames(30)


func _sol() -> void:
	# daylight, the camera looking into the sun (backlit), then front-lit; the crypt stair foot
	var atmo = main.atmo
	_clear_enemies()
	var sun_dir: Vector3 = -atmo.sun.global_transform.basis.z
	var into_sun := atan2(sun_dir.x, sun_dir.z) # camera yaw that looks along the light => front-lit
	for tod in [0.5, 0.35]:
		for k in [["back", PI], ["front", 0.0]]:
			main.time_of_day = tod
			await _frames(5)
			sun_dir = -atmo.sun.global_transform.basis.z
			into_sun = atan2(sun_dir.x, sun_dir.z)
			await _place(Vector3(-40, 0.3, -150), into_sun + float(k[1]), tod)
			print("SOL %s tod=%.2f fill=%.2f rim=%.2f vis=%s" % [k[0], tod, atmo.fill.light_energy, atmo.rim.light_energy, atmo.fill.visible])
			await _shot("sol_%s_%d_t%d" % [k[0], int(tod * 100), tier])
	await _place(Vector3(0, 0.3, 30), 0.0, 0.9)
	await _shot("sol_night_t%d" % tier)


func _hunt() -> void:
	# Sol at Sanguine's door, and the crypt stair foot
	var V = load("res://scripts/map/velvet_club.gd")
	_clear_enemies()
	await _place(V.STREET + Vector3(-4, 0.2, 0), -PI * 0.5, 0.5)
	await _shot("club_door_t%d" % tier)
	if main.get("depths") != null and main.depths.has_method("drop_sol_at_bottom"):
		main.depths.drop_sol_at_bottom()
		await _frames(40)
		await _shot("crypt_stairfoot_t%d" % tier)
		main.player.global_position = Vector3(4.1, -9.0, 19.1)
		main.player.cam_yaw = -0.6
		await _frames(30)
		await _shot("crypt_fridges_t%d" % tier)


func _npc() -> void:
	pass
