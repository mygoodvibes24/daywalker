extends SceneTree
## REAL EFFECTS PASS 2: blood on the street (hits, a bite, a kill pool spreading, a wounded enemy's
## drips), the boss ground telegraphs and the wolf's pounce cue, the Curfew wall round a boss arena,
## and loot (an opened coffin / crate, a dropped item, a searched cabinet). Through Sol's own camera
## ("_g") and a low close-up ("_c").
##   xvfb-run godot --rendering-method gl_compatibility --resolution 1280x720 -s res://tests/shots_fx2.gd -- --out=DIR [--mobile] [--only=a,b]
## Works on the code before the pass too (the same script gives the before and after sheets).

const HFx = preload("res://scripts/hunt/hunt_fx.gd")
var vk

var out := "user://shots_fx2"
var only: Array = []
var mobile := false
var main
var cam: Camera3D
var spot := Vector3.ZERO
var fwd := Vector3.FORWARD


func _initialize() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--out="):
			out = a.substr(6)
		elif a.begins_with("--only="):
			only = a.substr(7).split(",")
		elif a == "--mobile":
			mobile = true
	DirAccess.make_dir_recursive_absolute(out)
	load("res://scripts/progression.gd").save_path = "user://shots_fx2_save.json"
	load("res://scripts/hunt/hunt_director.gd").force_freeroam = true
	vk = load("res://scripts/vfx_kit.gd")
	main = load("res://scenes/main.tscn").instantiate()
	root.add_child(main)
	await process_frame
	var st = root.get_node_or_null("Settings")
	var keep_mobile: bool = bool(load("res://scripts/settings.gd").mobile_mode)
	if st != null:
		st.set_value("mobile_mode", mobile)
		st.apply_all()
		st.apply_graphics()
	main.start_game()
	main.time_of_day = 0.9
	for i in 60: await physics_frame
	main.hud.visible = false
	spot = main.player.global_position
	cam = Camera3D.new()
	cam.fov = 55.0
	main.add_child(cam)
	for s in ["blood_hits", "blood_kill", "blood_drips", "tele_circle", "tele_line", "pounce", "curfew", "loot_drop", "loot_cache", "loot_cabinet"]:
		if only.is_empty() or s in only:
			await _shoot(s)
	if st != null: # set_value saves settings.cfg: put the mode back (a later smoke run must not inherit it)
		st.set_value("mobile_mode", keep_mobile)
	quit()


func _reset() -> void:
	var p = main.player
	main.clear_slowmo()
	for e in main.enemies_root.get_children():
		main.enemies_root.remove_child(e)
		e.free()
	p.global_position = spot
	p.velocity = Vector3.ZERO
	p.facing = 0.0
	p.visual.rotation.y = 0.0
	p.cam_yaw = PI
	p.cam_pitch = -0.25
	p.hp = p.max_hp
	p.invuln_t = 0.0
	p.shake = 0.0


func _snap(name: String) -> void:
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png("%s/%s_g.png" % [out, name])
	var pc: Camera3D = main.player.camera
	cam.make_current()
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png("%s/%s_c.png" % [out, name])
	pc.make_current()


func _wait(s: float) -> void:
	var t := 0.0
	while t < s:
		main.clear_slowmo()
		main.player.shake = 0.0
		await physics_frame
		t += 1.0 / Engine.physics_ticks_per_second


func _enemy(at: Vector3, kind := 0):
	var e = load("res://scripts/enemy.gd").new()
	e.main = main
	e.kind = kind
	e.position = at
	main.enemies_root.add_child(e)
	e.process_mode = Node.PROCESS_MODE_DISABLED
	return e


func _close(at: Vector3, d: float, h: float) -> void:
	var side := fwd.cross(Vector3.UP).normalized()
	cam.global_position = at - fwd * d * 0.85 + side * d * 0.35 + Vector3(0, h, 0)
	cam.look_at(at + Vector3(0, 0.2, 0), Vector3.UP)


func _shoot(scene: String) -> void:
	var p = main.player
	_reset()
	for i in 20: await physics_frame
	fwd = -p.camera.global_transform.basis.z
	fwd.y = 0.0
	fwd = fwd.normalized() if fwd.length() > 0.1 else Vector3.FORWARD
	var side := fwd.cross(Vector3.UP).normalized()
	var at: Vector3 = spot + fwd * 5.0
	match scene:
		"blood_hits":
			_close(at, 3.2, 1.4)
			var e = _enemy(at)
			await _wait(0.1)
			for i in 5:
				var d: Vector3 = (fwd + side * randf_range(-0.6, 0.6)).normalized()
				vk.enemy_hit(main, at + Vector3(0, 1.2, 0), d, 30.0)
				HFx.blood_spray(main, at + Vector3(0, 1.2, 0), d, 18, 1.0)
				await _wait(0.15)
			e.visible = false
			await _wait(0.6)
			await _snap(scene)
		"blood_kill":
			_close(at, 3.6, 1.6)
			var e = _enemy(at)
			e.process_mode = Node.PROCESS_MODE_INHERIT
			await _wait(0.1)
			if e.has_method("drain"):
				e.drain()
			await _wait(1.2)
			await _snap(scene + "_0")
			await _wait(5.0)
			await _snap(scene + "_1")
		"blood_drips":
			_close(at, 3.6, 1.8)
			var e = _enemy(at - side * 2.0)
			e.process_mode = Node.PROCESS_MODE_INHERIT
			e.hp = e.max_hp * 0.3
			e.set_physics_process(false) # stays put: walk it along by hand, dripping
			for i in 90:
				e.global_position = at - side * 2.0 + side * (4.0 * i / 90.0)
				if e.has_method("_drip_tick"):
					e._drip_tick(1.0 / 60.0)
				await physics_frame
			e.visible = false
			await _wait(0.3)
			await _snap(scene)
		"tele_circle":
			_close(at, 7.0, 3.0)
			HFx.circle_telegraph(main, at, 4.5, 1.4, Color(1.0, 0.1, 0.05))
			await _wait(0.7)
			await _snap(scene + "_0")
			await _wait(0.5)
			await _snap(scene + "_1")
		"tele_line":
			_close(at, 7.0, 3.0)
			HFx.line_telegraph(main, at + fwd * 5.0, -fwd, 11.0, 2.6, 1.0, Color(1.0, 0.05, 0.15))
			await _wait(0.8)
			await _snap(scene)
		"pounce":
			_close(at, 5.0, 2.2)
			HFx.soft_ground_cue(main, at, 2.5, 1.0)
			await _wait(0.8)
			await _snap(scene)
		"curfew":
			var ring = load("res://scripts/hunt/curfew_ring.gd").new()
			ring.main = main
			main.add_child(ring)
			ring.set_center(spot + fwd * 4.0)
			ring.set_radius(16.0)
			cam.global_position = spot - fwd * 2.0 + Vector3(0, 2.2, 0)
			cam.look_at(spot + fwd * 22.0 + Vector3(0, 2.0, 0), Vector3.UP)
			await _wait(0.5)
			await _snap(scene + "_0")
			ring.set_radius(8.0)
			await _wait(0.3)
			await _snap(scene + "_1")
			ring.queue_free()
		"loot_drop":
			_close(at, 2.6, 1.3)
			var ItemDB = load("res://scripts/items/item_db.gd")
			main.loot.spawn_item(ItemDB.make("blood_vial", 0, 1), at)
			main.loot.spawn_item(ItemDB.random_item(RandomNumberGenerator.new(), true, false, 1.0), at + side * 1.0)
			await _wait(0.8)
			await _snap(scene)
			for it in main.loot.ground_items.duplicate():
				main.loot._remove_item(it)
		"loot_cache":
			if main.loot.caches.is_empty():
				return
			var c: Dictionary = main.loot.caches[0]
			c.node.global_position = at
			c.node.rotation.y = atan2(side.x, side.z)
			c.pos = at
			for mi in c.node.find_children("*", "GeometryInstance3D", true, false):
				(mi as GeometryInstance3D).visibility_range_end = 0.0
			await _wait(0.2)
			await _snap(scene + "_0")
			main.loot.open_cache(c)
			await _wait(1.0)
			_close(at, 2.2, 1.6)
			await _snap(scene + "_1")
			for it in main.loot.ground_items.duplicate():
				main.loot._remove_item(it)
		"loot_cabinet":
			var s = main.search
			if s == null or s.containers.is_empty():
				return
			var best = null
			var bd := 1e9
			for c in s.containers:
				var w: Vector3 = s.world_pos(c, Vector3.ZERO)
				if String(c.type) in ["cabinet", "drawers", "wardrobe", "footlocker", "toolchest"] and String(c.lock) == "" and w.y > -0.5 and w.y < 1.0:
					var dd := w.distance_to(spot)
					if dd < bd:
						bd = dd
						best = c
			if best == null:
				return
			var w2: Vector3 = s.world_pos(best, Vector3.ZERO)
			var face: Vector3 = (s.world_pos(best, Vector3(0, 0, 1)) - w2).normalized()
			p.global_position = w2 + face * 1.2
			p.velocity = Vector3.ZERO
			p.cam_yaw = atan2(face.x, face.z)
			p.cam_pitch = -0.2
			cam.global_position = w2 + face * 0.9 + Vector3(0, 1.3, 0) + face.cross(Vector3.UP) * 0.25
			print("FX2 cabinet ", best.type, " at ", w2, " face ", face)
			cam.look_at(w2 + Vector3(0, 0.6, 0), Vector3.UP)
			await _wait(0.3)
			await _snap(scene + "_0")
			s.open(best)
			await _wait(0.9)
			await _snap(scene + "_1")
	await _wait(1.0)
