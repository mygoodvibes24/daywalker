extends SceneTree
## World-scale frames (scripts/world_scale.gd), matched to the owner's Resident Evil Requiem
## references: the default over-the-shoulder camera on an ordinary night street with a parked car
## and walkers ahead, Sol at a street door, and the Velvet Mile.
##   xvfb-run godot --rendering-method gl_compatibility --resolution 1280x720 -s res://tests/shots_scale.gd -- --out=DIR [--only=a,b]

var out := "user://shots_scale"
var only: Array = []
var main
var p


func _initialize() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--out="):
			out = a.substr(6)
		elif a.begins_with("--only="):
			only = a.substr(7).split(",")
	DirAccess.make_dir_recursive_absolute(out)
	load("res://scripts/progression.gd").save_path = "user://shots_scale_save.json"
	load("res://scripts/hunt/hunt_director.gd").force_freeroam = true
	main = load("res://scenes/main.tscn").instantiate()
	root.add_child(main)
	await process_frame
	main.start_game()
	main.time_of_day = 0.9
	main.spawn_timer = 99999.0
	p = main.player
	p.auto_sheathe = false
	p.max_hp = 1e9
	p.hp = 1e9
	for i in 30: await physics_frame
	main.hud.visible = false
	for s in ["street", "street_side", "door", "mile"]:
		if only.is_empty() or s in only:
			await call(s)
	quit()


func _wait(n: int) -> void:
	for i in n:
		main.clear_slowmo()
		await physics_frame


func _shot(name: String) -> void:
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png("%s/%s.png" % [out, name])
	print("shot ", name)


func _clear() -> void:
	for e in main.enemies_root.get_children():
		main.enemies_root.remove_child(e)
		e.free()


func _enemy(pos: Vector3, kind := 0):
	var e = load("res://scripts/enemy.gd").new()
	e.main = main
	e.kind = kind
	e.position = pos
	main.enemies_root.add_child(e)
	return e


func _place(pos: Vector3, yaw: float, pitch := -0.08) -> void:
	p.global_position = pos
	p.velocity = Vector3.ZERO
	p.facing = yaw
	p.visual.rotation.y = yaw
	p.cam_yaw = yaw + PI
	p.cam_pitch = pitch


## A parked car on an ordinary street (not the Mile), near the hub: [car origin, along-street dir,
## road-centre point beside it].
func _street_car() -> Array:
	var best := []
	var best_d := 1e9
	for cs in main.city.car_bodies.get_children():
		var xf: Transform3D = (cs as Node3D).global_transform
		var o := xf.origin
		if absf(o.x - 150.0) < 22.0 or o.length() < 22.0 or absf(o.x) > 90.0 or absf(o.z) > 90.0:
			continue
		if o.length() < best_d:
			best_d = o.length()
			var fwd := xf.basis.z
			fwd.y = 0.0
			fwd = fwd.normalized()
			# the street centre: the nearest grid line parallel to the car
			var c := o
			if absf(fwd.x) > absf(fwd.z):
				c.z = roundf(o.z / 20.0) * 20.0
			else:
				c.x = roundf(o.x / 20.0) * 20.0
			c.y = 0.0
			best = [o, fwd, c]
	return best


func _walkers(at: Vector3, fwd: Vector3) -> void:
	var side := Vector3(fwd.z, 0, -fwd.x)
	var es := []
	for o in [[3.2, 0.9, 2], [5.0, -0.6, 3], [8.5, 1.6, 4], [12.0, -1.2, 5]]:
		es.append(_enemy(at + fwd * o[0] + side * o[1] + Vector3(0, 0.3, 0), o[2]))
	await _wait(5)
	for e in es:
		e.speed = 0.0
		e.attack_cd = 99.0
		e.special_cd = 99.0


func street() -> void:
	_clear()
	var sc := _street_car()
	if sc.is_empty():
		print("no street car")
		return
	var fwd: Vector3 = sc[1]
	var start: Vector3 = sc[2] - fwd * 7.0 + Vector3(0, 0.3, 0)
	# face along the street, toward the car
	if (sc[0] - start).dot(fwd) < 0.0:
		fwd = -fwd
		start = sc[2] - fwd * 7.0 + Vector3(0, 0.3, 0)
	print("street spot ", start, " car ", sc[0])
	_place(start, atan2(fwd.x, fwd.z))
	await _walkers(start, fwd)
	await _wait(200)
	await _shot("scale_street")
	_clear()
	await _wait(120)
	await _shot("scale_street_explore")


## The same street from beside Sol, square to the facades: Sol, a car, a door and a storey in one
## flat frame (the ratio shot).
func street_side() -> void:
	_clear()
	var doors: Array = main.city.get("door_spots") if main.city.get("door_spots") != null else []
	var best = null
	var bd := 1e9
	for d in doors:
		var dp: Vector3 = d.pos
		if absf(dp.x - 150.0) < 22.0:
			continue
		if dp.length() < bd and dp.length() > 20.0:
			bd = dp.length()
			best = d
	if best == null:
		print("no door")
		return
	var n: Vector3 = best.n
	var along := Vector3(n.z, 0, -n.x)
	var spot: Vector3 = best.pos + n * 0.9 + along * 1.4 + Vector3(0, 0.3, 0)
	_place(spot, atan2(-along.x, -along.z))
	var St = root.get_node("Settings")
	St.camera_mode = 1 # the classic chase rig, swung square to the wall
	await _wait(10)
	p.cam_yaw = atan2(n.x, n.z) # the camera out over the street, looking at the facade
	p.cam_pitch = -0.05
	await _wait(150)
	await _shot("scale_side_door")
	St.camera_mode = 0


func door() -> void:
	_clear()
	var doors: Array = main.city.get("door_spots") if main.city.get("door_spots") != null else []
	var best = null
	var bd := 1e9
	for d in doors:
		var dp: Vector3 = d.pos
		if absf(dp.x - 150.0) < 22.0:
			continue
		if dp.length() < bd and dp.length() > 20.0:
			bd = dp.length()
			best = d
	if best == null:
		print("no door")
		return
	var n: Vector3 = best.n
	var spot: Vector3 = best.pos + n * 1.6 + Vector3(0, 0.3, 0)
	print("door at ", best.pos, " h ", best.h, " w ", best.w)
	_place(spot, atan2(-n.x, -n.z), -0.02)
	await _wait(180)
	await _shot("scale_door")


func mile() -> void:
	_clear()
	var spot := Vector3(150.0, 0.3, -40.0)
	_place(spot, 0.0)
	await _walkers(spot, Vector3(0, 0, 1))
	await _wait(200)
	await _shot("scale_mile")
	_clear()
