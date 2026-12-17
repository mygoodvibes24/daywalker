extends SceneTree
func _initialize() -> void:
	var hz := 30
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--hz="):
			hz = int(a.substr(5))
	load("res://scripts/settings.gd").test_physics_hz = hz
	Engine.physics_ticks_per_second = hz
	load("res://scripts/progression.gd").save_path = "user://walk30.json"
	load("res://scripts/hunt/hunt_director.gd").force_freeroam = true
	var main = load("res://scenes/main.tscn").instantiate()
	root.add_child(main)
	await process_frame
	main.start_game()
	for i in 60: await physics_frame
	var p = main.player
	if "--fight" in OS.get_cmdline_user_args():
		await load("res://tests/fight_checks.gd").new().run(self, main, func(n, c): print(("ok " if c else "FAIL ") + n); return c)
		print("after fight: dead %s hp %s paused %s ts %s walk_vel %s state %s" % [p.dead, p.hp, paused, Engine.time_scale, str(p.get("walk_vel")), str(p.get("peaceful"))])
	p.global_position = Vector3(12.0, 0.1, 12.0)
	p.velocity = Vector3.ZERO
	for i in 5: await physics_frame
	print("HZ ", Engine.physics_ticks_per_second)
	var ma = p.mod_anim
	ma.arm_pose.record = true
	for rep in 3:
		p.sheath.sheathe(true)
		for i in 40:
			await physics_frame
			await process_frame
		print("SHEATH drop %.2f relax %.2f" % [ma.arm_pose.last_drop, ma.relax])
		p.sheath.draw(true)
		for i in 20: await physics_frame
	p.walk_mode = true
	Input.action_press("move_forward")
	for i in 60:
		await physics_frame
		if i % 5 == 0:
			print("T %d phys %s proc %s v %.2f pos %s walk_vel %s on_floor %s" % [i, p.is_physics_processing(), p.process_mode, Vector2(p.velocity.x, p.velocity.z).length(), str(p.global_position), str(p.get("walk_vel")), p.is_on_floor()])
	quit()
