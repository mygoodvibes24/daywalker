extends SceneTree
## CAMERA FOLLOW frames: Sol walks a curve on the street (forward, then forward-right, then right, then
## forward again), a frame every 0.25 s, with the camera yaw / his heading printed per frame.
##   xvfb-run godot --rendering-method gl_compatibility --resolution 960x540 -s res://tests/shots_camfollow.gd -- --out=DIR [--tag=after]

var out := "user://shots_camfollow"
var tag := "run"


func _initialize() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--out="):
			out = a.substr(6)
		elif a.begins_with("--tag="):
			tag = a.substr(6)
	DirAccess.make_dir_recursive_absolute(out)
	load("res://scripts/progression.gd").save_path = "user://shots_camfollow_save.json"
	load("res://scripts/hunt/hunt_director.gd").force_freeroam = true
	var main = load("res://scenes/main.tscn").instantiate()
	root.add_child(main)
	await process_frame
	main.start_game()
	main.time_of_day = 0.45
	main.spawn_timer = 99999.0
	for e in main.enemies_root.get_children():
		e.queue_free()
	var p = main.player
	p.max_hp = 1e9
	p.hp = 1e9
	for i in 60: await physics_frame
	main.hud.visible = false
	# an open patch of street near the spawn (he spawns by the lair stair's balustrade)
	var space: PhysicsDirectSpaceState3D = p.get_world_3d().direct_space_state
	var best := Vector3.ZERO
	var best_yaw := 0.0
	var best_s := -1.0
	var start: Vector3 = p.global_position
	for ring in [10.0, 16.0, 22.0, 30.0]:
		for i in 12:
			var a := TAU * i / 12.0
			var c: Vector3 = main.safe_ground(start + Vector3(cos(a), 0, sin(a)) * ring)
			for j in 8:
				var y := TAU * j / 8.0
				var sc := 99.0
				for dy in [0.0, -PI * 0.5, -PI * 0.25]: # forward, right, forward-right of that yaw
					var f := Vector3(-sin(y + dy), 0.0, -cos(y + dy))
					var q := PhysicsRayQueryParameters3D.create(c + Vector3(0, 1.0, 0), c + Vector3(0, 1.0, 0) + f * 26.0)
					q.exclude = [p.get_rid()]
					var hit := space.intersect_ray(q)
					sc = minf(sc, 26.0 if hit.is_empty() else c.distance_to(hit.position))
				if sc > best_s:
					best_s = sc
					best = c
					best_yaw = y
	p.global_position = best + Vector3(0, 0.2, 0)
	p.cam_yaw = best_yaw
	p.velocity = Vector3.ZERO
	print("CAMFOLLOW start %s yaw %.0f clear %.1f m" % [best, rad_to_deg(best_yaw), best_s])
	for i in 60: await physics_frame
	# the curve: [seconds, actions held]
	var plan := [[1.5, ["move_forward"]], [2.0, ["move_forward", "move_right"]], [2.5, ["move_right"]], [1.5, ["move_forward"]], [1.0, ["move_back"]], [0.75, []]]
	var t := 0.0
	var next_shot := 0.0
	var n := 0
	for step in plan:
		for a in step[1]:
			Input.action_press(a)
		var end: float = t + float(step[0])
		while t < end:
			await process_frame
			t += p.get_process_delta_time()
			if t >= next_shot:
				next_shot += 0.25
				var hv := Vector2(p.velocity.x, p.velocity.z)
				var head := rad_to_deg(atan2(-hv.x, -hv.y)) if hv.length() > 0.5 else NAN
				print("CAMFOLLOW %s %02d t %.2f keys %s cam_yaw %.1f heading %.1f facing %.1f pitch %.2f" % [tag, n, t, str(step[1]), rad_to_deg(wrapf(p.cam_yaw, -PI, PI)), head, rad_to_deg(wrapf(p.facing + PI, -PI, PI)), p.cam_pitch])
				root.get_texture().get_image().save_png("%s/%s_%02d.png" % [out, tag, n])
				n += 1
		for a in step[1]:
			Input.action_release(a)
	quit()
