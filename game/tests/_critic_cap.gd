extends SceneTree
## TEMP (critic R4): boss and Sol-locomotion captures. Deleted after use.
##   --out=DIR --mode=boss --boss=alpha|marcus|knight|abomination   or   --mode=sol
var out := "user://critic"
var mode := "sol"
var boss := "alpha"
var main


func _snap(n: String) -> void:
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(out + "/" + n + ".png")
	print("SNAP ", n)


func _initialize() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--out="): out = a.substr(6)
		elif a.begins_with("--mode="): mode = a.substr(7)
		elif a.begins_with("--boss="): boss = a.substr(7)
	DirAccess.make_dir_recursive_absolute(out)
	var HD = load("res://scripts/hunt/hunt_director.gd")
	if mode == "boss":
		var day := 2 if boss == "abomination" else 0
		var s := 1
		if day == 0:
			while HD.bosses_for(s)[0].id != boss: s += 1
		HD.seed_override = s
		HD.force_short = true
		main = load("res://scenes/main.tscn").instantiate()
		root.add_child(main)
		await process_frame
		main.start_game()
		for i in 20: await physics_frame
		var d = main.director
		d.day = day
		d.debug_skip_to("boss")
		var p = main.player
		for i in 40: await physics_frame
		await _snap(boss + "_0_intro")
		for i in 90: await physics_frame
		await _snap(boss + "_1_fight")
		Input.action_press("attack")
		for i in 8: await physics_frame
		Input.action_release("attack")
		for i in 50: await physics_frame
		await _snap(boss + "_2_fight")
		# portrait: camera in front of the boss
		var b = null
		for e in main.enemies_root.get_children():
			if "boss_id" in e: b = e
		if b != null:
			var cam := Camera3D.new()
			root.add_child(cam)
			var bp: Vector3 = b.global_position
			var to: Vector3 = (p.global_position - bp); to.y = 0; to = to.normalized()
			var h: float = b.body_height if "body_height" in b else 2.0
			cam.global_position = bp + to * (h * 1.8 + 1.5) + Vector3(0, h * 0.7, 0)
			cam.look_at(bp + Vector3(0, h * 0.6, 0))
			cam.current = true
			main.hud.visible = false
			for i in 4: await physics_frame
			await _snap(boss + "_3_portrait")
		quit()
		return
	# --- Sol close-ups: free roam at night
	HD.force_freeroam = true
	main = load("res://scenes/main.tscn").instantiate()
	root.add_child(main)
	await process_frame
	main.start_game()
	main.time_of_day = 0.9
	var p = main.player
	for i in 40: await physics_frame
	main.hud.visible = false
	main.spawn_timer = 9999.0
	p.cam_yaw = p.facing + PI * 0.75
	p.cam_pitch = -0.12
	# walk (walk toggle) from the side
	p.walk_mode = true
	Input.action_press("move_forward")
	for k in 4:
		for i in 9: await physics_frame
		await _snap("sol_walk_%d" % k)
	p.walk_mode = false
	for k in 3:
		for i in 7: await physics_frame
		await _snap("sol_run_%d" % k)
	Input.action_release("move_forward")
	for i in 40: await physics_frame
	await _snap("sol_idle")
	p.set_crouch(true)
	for i in 30: await physics_frame
	await _snap("sol_crouch_idle")
	Input.action_press("move_forward")
	for k in 3:
		for i in 10: await physics_frame
		await _snap("sol_crouch_walk_%d" % k)
	Input.action_release("move_forward")
	p.set_crouch(false)
	for i in 30: await physics_frame
	# dash: run then dash, capture the trail
	Input.action_press("move_forward")
	for i in 20: await physics_frame
	Input.action_press("dash")
	await physics_frame
	Input.action_release("dash")
	for k in 4:
		for i in 3: await physics_frame
		await _snap("sol_dash_%d" % k)
	Input.action_release("move_forward")
	quit()
