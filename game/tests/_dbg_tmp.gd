extends SceneTree
func _initialize():
	load("res://scripts/progression.gd").save_path = "user://slide_run_save.json"
	load("res://scripts/hunt/hunt_director.gd").force_freeroam = true
	var main = load("res://scenes/main.tscn").instantiate()
	root.add_child(main)
	await process_frame
	main.start_game()
	main.time_of_day = 0.9
	for i in 20: await physics_frame
	var p = main.player
	p.draw_sword()
	for i in 60: await physics_frame
	var ma = p.mod_anim
	var sk: Skeleton3D = ma._skel
	var mv = "charged" if "--heavy" in OS.get_cmdline_user_args() else ""
	if mv != "": p._special(mv)
	else: p.attack_buffer_t = 0.2
	var pl := Vector3.ZERO
	var pr := Vector3.ZERO
	var pp = p.global_position
	for i in 90:
		if i in [26, 52]:
			p.attack_cd = 0.0
			p.attack_buffer_t = 0.2
		await physics_frame
		await process_frame
		var l = sk.global_transform * sk.get_bone_global_pose(ma._feet[0]).origin
		var r = sk.global_transform * sk.get_bone_global_pose(ma._feet[1]).origin
		if i > 0 and (absf(l.z-pl.z)+absf(r.z-pr.z)+absf(l.x-pl.x)+absf(r.x-pr.x)) > 0.03:
			var st = 0 if l.y <= r.y else 1
			var a: Vector3 = pl if st == 0 else pr
			var b: Vector3 = l if st == 0 else r
			print("t%02d c=%d st=%d dfoot=(%.3f,%.3f) dy=%.3f dbody=(%.3f,%.3f) yaw=%.3f lunge=%.2f rmon=%s move=%s" % [i, p.combo, st, b.x-a.x, b.z-a.z, b.y-a.y, p.global_position.x-pp.x, p.global_position.z-pp.z, p.visual.rotation.y, p.lunge_t, ma._rm_on, ma.move_playing()])
		pl = l
		pr = r
		pp = p.global_position
	quit()
