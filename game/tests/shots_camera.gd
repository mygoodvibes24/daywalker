extends SceneTree
## Round 5 Group N frames: the over-the-shoulder camera on a night street with enemies ahead, the
## classic camera, a kick knockdown, the interiors, the scabbard, clash sparks and the dash ghosts.
##   xvfb-run godot --rendering-method gl_compatibility --resolution 1280x720 -s res://tests/shots_camera.gd -- --out=DIR [--only=a,b]

const ItemDB = preload("res://scripts/items/item_db.gd")

var out := "user://shots_camera"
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
	load("res://scripts/progression.gd").save_path = "user://shots_camera_save.json"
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
	for s in ["street", "classic", "kick", "sparks", "dash", "scabbard", "office", "tower", "manor", "subway", "club"]:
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


func _place(pos: Vector3, yaw: float) -> void:
	p.global_position = pos
	p.velocity = Vector3.ZERO
	p.facing = yaw
	p.visual.rotation.y = yaw
	p.cam_yaw = yaw + PI
	p.cam_pitch = -0.12


const STREET := Vector3(150.0, 0.3, -40.0) # the Velvet Mile, looking north up the street


func _street_pack(yaw: float) -> Array:
	var fwd := Vector3(sin(yaw), 0, cos(yaw))
	var side := Vector3(fwd.z, 0, -fwd.x)
	var es := []
	for o in [[4.0, 0.6], [6.5, -1.4], [9.0, 1.8], [13.0, -0.5]]:
		var e = _enemy(STREET + fwd * o[0] + side * o[1] + Vector3(0, 0.2, 0))
		es.append(e)
	await _wait(5)
	for e in es:
		e.speed = 0.0
		e.attack_cd = 99.0
		e.special_cd = 99.0
	return es


func street() -> void:
	_clear()
	var yaw := 0.0
	_place(STREET, yaw)
	main.inventory.weapon = ItemDB.make("marrow_silver")
	main.inventory.equipment_changed.emit()
	await _street_pack(yaw)
	if p.sheath != null:
		p.sheath.draw(true)
	await _wait(150)
	await _shot("ots_street_fight")
	p.arsenal.kick_pressed()
	await _wait(18)
	await _shot("ots_street_kick_pullout")
	await _wait(60)
	_clear()
	await _wait(200)
	await _shot("ots_street_explore")


func classic() -> void:
	_clear()
	var St = root.get_node("Settings")
	St.camera_mode = 1
	var yaw := 0.0
	_place(STREET, yaw)
	p.cam_pitch = -0.25
	await _street_pack(yaw)
	await _wait(150)
	await _shot("classic_street_fight")
	St.camera_mode = 0
	_clear()


func kick() -> void:
	_clear()
	var yaw := 0.0
	_place(STREET, yaw)
	var fwd := Vector3(sin(yaw), 0, cos(yaw))
	var e = _enemy(STREET + fwd * 1.8 + Vector3(0, 0.2, 0))
	await _wait(5)
	e.speed = 0.0
	e.attack_cd = 99.0
	e.max_hp = 1000.0
	e.hp = 1000.0
	await _wait(100)
	p.cam_yaw = yaw + PI - 0.5 # a three-quarter view of the boot landing
	await _wait(30)
	p.arsenal.perform("kick_round", e)
	var t := 0
	for i in 12:
		await _wait(10 if i < 6 else 18)
		await _shot("kick_%02d" % i)
	_clear()


func sparks() -> void:
	_clear()
	var yaw := 0.0
	_place(STREET, yaw)
	var fwd := Vector3(sin(yaw), 0, cos(yaw))
	var e = _enemy(STREET + fwd * 2.0 + Vector3(0, 0.2, 0))
	await _wait(5)
	e.speed = 0.0
	e.attack_cd = 99.0
	e.max_hp = 1e6
	e.hp = 1e6
	await _wait(100)
	p._parry()
	p._parry_success(e)
	for i in 4:
		await _wait(2)
		await _shot("sparks_clash_%d" % i)
	main.time_of_day = 0.5
	await _wait(40)
	p._parry_success(e)
	for i in 3:
		await _wait(2)
		await _shot("sparks_day_%d" % i)
	main.time_of_day = 0.9
	_clear()


func dash() -> void:
	_clear()
	var yaw := 0.0
	_place(STREET, yaw)
	await _wait(60)
	p.cam_yaw = yaw + PI + 1.1 # from the side: the trail across the frame
	await _wait(40)
	Input.action_press("move_right" if false else "move_forward")
	await _wait(10)
	if p.has_method("_dash"):
		p._dash()
	else:
		Input.action_press("dash")
	for i in 3:
		await _wait(4)
		await _shot("dash_%d" % i)
	Input.action_release("move_forward")
	Input.action_release("dash")
	await _wait(30)


func scabbard() -> void:
	_clear()
	_place(STREET, 0.0)
	for id in ["belltower_great", "marrow_silver"]:
		main.inventory.weapon = ItemDB.make(id)
		main.inventory.equipment_changed.emit()
		await _wait(5)
		if p.sheath != null:
			p.sheath.sheathe(true)
		await _wait(30)
		var cam := Camera3D.new()
		root.add_child(cam)
		var back: Vector3 = p.global_position - Vector3(sin(p.facing), 0, cos(p.facing)) * 1.7 + Vector3(0, 1.4, 0) + Vector3(cos(p.facing), 0, -sin(p.facing)) * 0.5
		cam.look_at_from_position(back, p.global_position + Vector3(0, 1.1, 0))
		cam.fov = 45.0
		cam.current = true
		await _wait(3)
		await _shot("scabbard_%s" % id)
		cam.queue_free()
		p.camera.current = true
	main.inventory.weapon = ItemDB.make("marrow_silver")
	main.inventory.equipment_changed.emit()
	await _wait(5)


func _interior(name: String, pos: Vector3, yaw: float) -> void:
	_clear()
	main.time_of_day = 0.5
	_place(pos, yaw)
	await _wait(120)
	await _shot(name)
	main.time_of_day = 0.9


func office() -> void:
	var o = main.city.get_meta("cemetery_office", null)
	if o == null:
		return
	p._look_idle = 9.0
	await _interior("int_office", Vector3(6.6, 0.25, 103.6), PI * 0.5)
	await _wait(60)
	await _shot("int_office_lionel")


func tower() -> void:
	var tw = main.city.get_meta("clock_tower", null)
	if tw != null:
		tw.ambush_done = true
	await _interior("int_tower_hall", Vector3(50.0, 0.3, 73.4), PI)


func manor() -> void:
	var m = main.city.get_node_or_null("BelleRive")
	if m != null:
		await _interior("int_manor_hall", m.to_global(Vector3(0.5, m.F0 + 0.2, 3.0)), m.global_rotation.y + PI)


func subway() -> void:
	await _interior("int_subway_platform", Vector3(136.0, -4.0, -40.0), PI)


func club() -> void:
	await _interior("int_club_floor", Vector3(178.5, -4.0, -31.0), PI * 0.5)
	await _interior("int_club_door", Vector3(164.8, 0.3, -30.0), PI * 0.5)
