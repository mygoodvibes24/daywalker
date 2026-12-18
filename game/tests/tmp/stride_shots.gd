extends SceneTree
## Frames of a chasing and a circling enemy (side camera), with a red dot dropped at the planted
## foot every drawn frame: a foot that holds its spot leaves one dot, a sliding one smears a line.
##   xvfb-run godot --rendering-method gl_compatibility --resolution 960x540 -s res://tests/tmp/stride_shots.gd -- --out=DIR [--kind=0] [--hz=60]

var out := "user://stride_shots"
var kind := 0
var hz := 60
var main
var sc
var cam: Camera3D
var dots: Array = []
var dot_mesh: SphereMesh
var dot_mat: StandardMaterial3D


func _initialize() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--out="):
			out = a.substr(6)
		elif a.begins_with("--kind="):
			kind = int(a.substr(7))
		elif a.begins_with("--hz="):
			hz = int(a.substr(5))
	DirAccess.make_dir_recursive_absolute(out)
	load("res://scripts/progression.gd").save_path = "user://stride_shots_save.json"
	load("res://scripts/hunt/hunt_director.gd").force_freeroam = true
	main = load("res://scenes/main.tscn").instantiate()
	root.add_child(main)
	await process_frame
	main.start_game()
	main.time_of_day = 0.5
	Engine.physics_ticks_per_second = hz
	for i in 30: await physics_frame
	main.hud.visible = false
	sc = load("res://tests/slide_checks.gd").new()
	sc.tree = self
	sc.main = main
	sc.check = func(n, c): return c
	sc.home = main.player.global_position
	cam = Camera3D.new()
	cam.fov = 50.0
	main.add_child(cam)
	cam.current = true
	dot_mesh = SphereMesh.new()
	dot_mesh.radius = 0.035
	dot_mesh.height = 0.07
	dot_mat = StandardMaterial3D.new()
	dot_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	dot_mat.albedo_color = Color(1, 0.1, 0.1)
	dot_mat.no_depth_test = true
	await _chase()
	await _circle()
	quit(0)


func _lower_foot(e) -> Vector3:
	var best := Vector3.INF
	for b in ["LeftFoot", "RightFoot", "mixamorig_LeftFoot", "mixamorig_RightFoot"]:
		var i: int = e.skel.find_bone(b)
		if i < 0:
			continue
		var w: Vector3 = e.skel.global_transform * e.skel.get_bone_global_pose(i).origin
		if w.y < best.y:
			best = w
	return best


func _dot(at: Vector3) -> void:
	var m := MeshInstance3D.new()
	m.mesh = dot_mesh
	m.material_override = dot_mat
	main.add_child(m)
	m.global_position = at
	dots.append(m)


func _clear_dots() -> void:
	for d in dots:
		d.queue_free()
	dots.clear()


func _shoot(e, tag: String, frames: int, every: int, frame_cam: Callable) -> void:
	var n := 0
	for i in frames:
		main.player.invuln_t = 99.0
		main.player.hp = main.player.max_hp
		frame_cam.call()
		await process_frame
		if not is_instance_valid(e):
			return
		var f: Vector3 = _lower_foot(e)
		if f != Vector3.INF:
			_dot(f)
		if i % every == 0:
			await RenderingServer.frame_post_draw
			root.get_texture().get_image().save_png("%s/%s_%02d.png" % [out, tag, n])
			n += 1


func _chase() -> void:
	var p = main.player
	sc._clear_enemies()
	sc._reset_sol(sc.home)
	await sc._frames(10)
	sc.fwd = sc._clear_dir(sc.home, 7.0)
	var e = await sc._spawn(kind, sc.home + sc.fwd * 7.0 + Vector3(0, 0.4, 0), false)
	e.special_cd = 99.0
	e.claw_cd = 99.0
	e.flip_cd = 99.0
	var side: Vector3 = sc.fwd.cross(Vector3.UP).normalized()
	var mid: Vector3 = sc.home + sc.fwd * 3.5
	cam.global_position = mid + side * 5.0 + Vector3(0, 1.0, 0)
	cam.look_at(mid + Vector3(0, 0.5, 0))
	_clear_dots()
	await _shoot(e, "chase_%dhz" % hz, 72, 6, func():
		for k in main.attack_tokens.keys():
			if k != e:
				main.attack_tokens.erase(k))


func _circle() -> void:
	var p = main.player
	sc._clear_enemies()
	sc._reset_sol(sc.home)
	await sc._frames(10)
	var takers := [await sc._spawn(0, p.global_position + Vector3(30, 0.4, 0)), await sc._spawn(0, p.global_position + Vector3(-30, 0.4, 0))]
	for k in takers:
		k.set_physics_process(false)
	var e = await sc._spawn(kind, p.global_position + sc.fwd * 4.0 + Vector3(0, 0.4, 0), false)
	e.special_cd = 99.0
	e.claw_cd = 99.0
	e.flip_cd = 99.0
	e.orbit_sign = 1.0
	var hold := func():
		main.attack_tokens.clear()
		for k in takers:
			main.attack_tokens[k] = true
	for i in 40:
		hold.call()
		await physics_frame
	_clear_dots()
	await _shoot(e, "circle_%dhz" % hz, 96, 8, func():
		hold.call()
		var to: Vector3 = e.global_position - p.global_position
		to.y = 0.0
		var out_dir := to.normalized() if to.length() > 0.1 else Vector3.FORWARD
		cam.global_position = e.global_position + out_dir * 3.2 + Vector3(0, 1.2, 0)
		cam.look_at(e.global_position + Vector3(0, 0.4, 0)))
