extends SceneTree
## Building-scale frames (scripts/world_scale.gd, BACKLOG "Buildings look too small next to Sol"):
## Sol from the in-game over-the-shoulder camera, each framing twice (the exploring arm and the
## fight arm), beside a street door, a shopfront, an Old Quarter townhouse with its gallery, a street
## lamp, a street-wide view and two landmarks (the clock tower, Belle Rive). Run before and after a
## scale change and compare the sheets.
##   xvfb-run godot --rendering-method gl_compatibility --resolution 1280x720 -s res://tests/shots_ratio.gd -- --out=DIR [--only=a,b]

const ClockTower = preload("res://scripts/map/clock_tower.gd")
const Manor = preload("res://scripts/map/manor.gd")

var out := "user://shots_ratio"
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
	load("res://scripts/progression.gd").save_path = "user://shots_ratio_save.json"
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
	print("camera fov %.1f pivot %.2f arm %.2f / %.2f" % [p.camera.fov, p.OTS_PIVOT, p.OTS_ARM, p.OTS_FIGHT])
	for s in ["door", "shop", "townhouse", "lamp", "street", "tower", "manor"]:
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


func _ground(v: Vector3) -> Vector3:
	var y: float = main.city.height_at(v.x, v.z) if main.city.has_method("height_at") else 0.0
	return Vector3(v.x, y + 0.3, v.z)


## Sol at `pos` looking towards `target` (the camera behind him, over his shoulder), pitched up a
## touch so the storeys show. Two frames: exploring, then the fight arm.
func _pair(name: String, pos: Vector3, target: Vector3, pitch := 0.06) -> void:
	_clear()
	pos = _ground(pos)
	var d := target - pos
	var yaw := atan2(d.x, d.z)
	p.global_position = pos
	p.velocity = Vector3.ZERO
	p.facing = yaw
	p.visual.rotation.y = yaw
	p.cam_yaw = yaw + PI
	p.cam_pitch = pitch
	p.combat_k = 0.0
	p._combat_hold = 0.0
	await _wait(150)
	await _shot(name + "_explore")
	p._combat_hold = 99.0
	await _wait(120)
	p.cam_pitch = pitch
	await _wait(30)
	await _shot(name + "_fight")
	p._combat_hold = 0.0
	p.combat_k = 0.0


func _near_door(min_d: float, quarter: bool):
	var best = null
	var bd := 1e9
	for d in main.city.door_spots:
		var dp: Vector3 = d.pos
		if absf(dp.x - 150.0) < 22.0:
			continue
		var is_q := absf(dp.x) < 60.0 and dp.z > -60.0 and dp.z < 60.0
		if quarter != is_q:
			continue
		if dp.length() < bd and dp.length() > min_d:
			bd = dp.length()
			best = d
	return best


## Sol beside a street door, about a metre off the wall, the door just ahead of him.
func door() -> void:
	var d = _near_door(20.0, true)
	if d == null:
		print("no door")
		return
	var n: Vector3 = d.n
	var along := Vector3(n.z, 0, -n.x)
	print("door at ", d.pos, " h ", d.h, " w ", d.w)
	# Sol on the step beside the door, turned three-quarters to it: the camera over his shoulder sees
	# the door and its storey beside him
	await _pair("door", d.pos + n * 1.5 - along * 1.6, d.pos + along * 0.4 + Vector3(0, 1.4, 0), 0.12)


## A shopfront on an ordinary (not Old Quarter) street: Sol on the sidewalk, the shop bays ahead.
func shop() -> void:
	var best = null
	var bd := 1e9
	for s in main.city.sign_spots:
		if String(s[2]) == "quarter" or String(s[2]) == "docks":
			continue
		var f = s[0]
		var c: Vector3 = f.p(f.w * 0.5, 0, 0)
		if absf(c.x - 150.0) < 22.0:
			continue
		if c.length() < bd and c.length() > 30.0 and f.w > 7.0:
			bd = c.length()
			best = s
	if best == null:
		print("no shop")
		return
	var f = best[0]
	print("shop facade ", f.p(f.w * 0.5, 0, 0), " w ", f.w, " ground storey ", best[1], " ", best[2])
	await _pair("shop", f.p(f.w * 0.5 - 2.5, 0, 1.3), f.p(f.w * 0.5 + 1.5, 1.2, 0.2))


## An Old Quarter townhouse with its gallery: from across the street, looking up at it.
func townhouse() -> void:
	var d = _near_door(15.0, true)
	if d == null:
		print("no townhouse")
		return
	var n: Vector3 = d.n
	var along := Vector3(n.z, 0, -n.x)
	await _pair("townhouse", d.pos + n * 7.5 + along * 1.0, d.pos + Vector3(0, 4.0, 0), 0.22)


## Sol next to a street lamp.
func lamp() -> void:
	var best := Transform3D()
	var bd := 1e9
	for xf: Transform3D in main.city.props.get("lamp", []):
		var o := xf.origin
		if absf(o.x - 150.0) < 22.0 or o.length() < 25.0:
			continue
		if o.length() < bd:
			bd = o.length()
			best = xf
	if bd > 1e8:
		print("no lamp")
		return
	var o := best.origin
	# along the kerb: the street direction is square to the lamp's facing
	var face := best.basis.z
	face.y = 0.0
	face = face.normalized()
	var along := Vector3(face.z, 0, -face.x)
	print("lamp at ", o)
	await _pair("lamp", o - along * 2.4 + face * 0.6, o + along * 1.0 + Vector3(0, 1.5, 0))


## A street-wide view: Sol in the middle of an Old Quarter street, looking down it.
func street() -> void:
	var d = _near_door(20.0, true)
	if d == null:
		return
	var n: Vector3 = d.n
	var along := Vector3(n.z, 0, -n.x)
	var c: Vector3 = d.pos + n * 6.0 # the street centre (facades 6 m off it)
	await _pair("street", c - along * 4.0, c + along * 30.0 + Vector3(0, 1.4, 0), 0.1)


func tower() -> void:
	var o := ClockTower.DOOR_OUT
	await _pair("tower", o + Vector3(1.5, 0, 6.0), ClockTower.C + Vector3(0, 6.0, 0), 0.25)


func manor() -> void:
	var o := Manor.ORIGIN
	await _pair("manor", o + Vector3(2.5, 0, 16.0), o + Vector3(0, 4.0, 0), 0.18)
