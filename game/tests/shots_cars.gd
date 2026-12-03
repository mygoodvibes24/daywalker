extends SceneTree
## Screenshots of parked cars on the city streets, at night and in the day (the Vehicles item):
##   xvfb-run godot --rendering-method gl_compatibility --resolution 1280x720 -s res://tests/shots_cars.gd -- --out=DIR

var out := "user://shots_cars"


func _shot(name: String) -> void:
	for i in 3:
		await process_frame
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(out + "/" + name + ".png")
	print("shot ", name)


## The parked car with the most other cars within 25 m (a street that reads as a parked row).
func _busiest_car(main) -> Transform3D:
	var cars: Array = []
	for cs in main.city.car_bodies.get_children():
		cars.append((cs as Node3D).global_transform)
	var best: Transform3D = cars[0]
	var best_n := -1
	for a: Transform3D in cars:
		if a.origin.length() < 25.0 or absf(a.origin.x) > 75.0 or absf(a.origin.z) > 75.0:
			continue
		var n := 0
		for b: Transform3D in cars:
			if a.origin.distance_to(b.origin) < 25.0:
				n += 1
		if n > best_n:
			best_n = n
			best = a
	print("busiest car at ", best.origin, " with ", best_n, " neighbours; ground there ", main.ground_y(best.origin.x, best.origin.z))
	return best


func _initialize() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--out="):
			out = a.substr(6)
	DirAccess.make_dir_recursive_absolute(out)
	var HD = load("res://scripts/hunt/hunt_director.gd")
	HD.force_freeroam = true
	var main = load("res://scenes/main.tscn").instantiate()
	root.add_child(main)
	await process_frame
	await physics_frame
	main.start_game()
	main.spawn_timer = 99999.0
	for i in 20:
		await physics_frame
	main.hud.visible = false
	var p = main.player
	p.max_hp = 1e9
	p.hp = 1e9
	var car := _busiest_car(main)
	var fwd: Vector3 = car.basis.z.normalized()
	var right: Vector3 = Vector3.UP.cross(fwd).normalized()
	# park Sol out of frame, behind the camera
	p.global_position = car.origin - fwd * 30.0 + Vector3(0, 0.5, 0)
	var cam := Camera3D.new()
	cam.fov = 60.0
	cam.far = 400.0
	main.add_child(cam)
	var views := [
		["street", car.origin - fwd * 9.0 + right * 3.2 + Vector3(0, 1.7, 0), car.origin + fwd * 12.0 + Vector3(0, 0.6, 0)],
		["close", car.origin + right * 4.6 + fwd * 3.2 + Vector3(0, 1.4, 0), car.origin + Vector3(0, 0.6, 0)],
		["wheel", car.origin - right * 3.2 - fwd * 1.0 + Vector3(0, -0.3, 0), car.origin - right * 1.0 + fwd * 1.5 + Vector3(0, -0.4, 0)],
		["row", car.origin + fwd * 14.0 + Vector3(0, 5.5, 0) - right * 2.0, car.origin - fwd * 10.0],
	]
	for tod in [["night", 0.95], ["day", 0.5]]:
		main.time_of_day = tod[1]
		for i in 30:
			p.velocity = Vector3.ZERO
			await process_frame
		for v in views:
			cam.global_position = v[1]
			cam.look_at(v[2], Vector3.UP)
			for i in 10:
				cam.make_current()
				await process_frame
			await _shot("%s_%s" % [tod[0], v[0]])
	# a car with its lights glinting (night), seen from the front and from behind
	main.time_of_day = 0.95
	for kind in ["sedan", "pickup"]:
		var xfs: Array = main.city.props.get(kind, [])
		var cus: Array = main.city.car_custom.get(kind, [])
		for k in cus.size():
			if (cus[k] as Color).g < 0.75:
				continue
			var cx: Transform3D = xfs[k]
			var f: Vector3 = cx.basis.z
			for end in [["front", 1.0], ["rear", -1.0]]:
				cam.global_position = cx.origin + f * 7.0 * end[1] + cx.basis.x * 1.5 + Vector3(0, 1.3, 0)
				cam.look_at(cx.origin + Vector3(0, 0.7, 0), Vector3.UP)
				for i in 10:
					cam.make_current()
					await process_frame
				await _shot("night_lights_%s_%s" % [kind, end[0]])
			break
	quit()
