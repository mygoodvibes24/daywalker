extends SceneTree
## Sol's sword hand, in the real game (every skeleton modifier on): close-ups of the right fist on
## each weapon type in the idle stance, a run, a light swing, the heavy / two-handed move, mid-draw and
## sheathed, plus the in-game over-the-shoulder camera, for judging the grip by eye.
##   xvfb-run godot --rendering-method gl_compatibility --resolution 1280x720 -s res://tests/shots_hand.gd -- --out=DIR [--only=katana,idle] [--views=palm,back,side,rear,ots]
## Files: DIR/<weapon>_<pose>_<view>.png. Prints the grip metrics (scripts/sol_hand_grip.gd) per shot.

const ItemDB = preload("res://scripts/items/item_db.gd")
const SolMoves = preload("res://scripts/sol_moves.gd")
const WV = preload("res://scripts/items/weapon_visual.gd")
const HandGrip = preload("res://scripts/sol_hand_grip.gd")

## weapon label -> [item id, borrowed]
const WEAPONS := {
	"longsword": ["marrow_silver", false], "katana": ["ronin_katana", false], "daggers": ["hawthorn_stakes", false],
	"greatsword": ["belltower_great", false], "cleaver": ["bayou_butcher", false], "hammer": ["foundry_maul", false],
	"halberd": ["levee_halberd", false], "scythe": ["canefield_scythe", false], "whip": ["censer_chain", false],
	"b_cleaver": ["foundry_cleaver", true], "b_machete": ["dock_machete", true], "b_pipe": ["railspike_hammer", true],
}
const POSES := ["idle", "run", "light", "heavy", "draw", "sheathed"]

var out := "user://shots_hand"
var only: Array = []
var views := ["palm", "back", "side", "ots"]
var main
var cam: Camera3D
var spot := Vector3.ZERO


func _initialize() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--out="):
			out = a.substr(6)
		elif a.begins_with("--only="):
			only = Array(a.substr(7).split(","))
		elif a.begins_with("--views="):
			views = Array(a.substr(8).split(","))
	DirAccess.make_dir_recursive_absolute(out)
	load("res://scripts/progression.gd").save_path = "user://shots_hand_save.json"
	load("res://scripts/hunt/hunt_director.gd").force_freeroam = true
	main = load("res://scenes/main.tscn").instantiate()
	root.add_child(main)
	await process_frame
	main.start_game()
	main.time_of_day = 0.42
	main.player.auto_sheathe = false
	for i in 30: await physics_frame
	if main.get("hud") != null:
		main.hud.visible = false
	cam = Camera3D.new()
	cam.fov = 30.0
	root.add_child(cam)
	spot = _stage()
	for w in WEAPONS:
		if not _wanted(w):
			continue
		for pose in POSES:
			if _wanted(pose) or only.all(func(o): return not (o in POSES)):
				await _shoot(w, pose)
	quit()


func _wanted(id: String) -> bool:
	return only.is_empty() or id in only


## A clean slab high above the town, lit by the evening sun, with a lamp near the hand side.
func _stage() -> Vector3:
	var body := StaticBody3D.new()
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(60, 1, 60)
	shape.shape = box
	body.add_child(shape)
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = box.size
	mi.mesh = bm
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(0.16, 0.16, 0.17)
	mat.roughness = 0.35
	mi.material_override = mat
	body.add_child(mi)
	main.add_child(body)
	body.global_position = Vector3(10.0, 79.5, 10.0)
	return Vector3(10.0, 80.1, 10.0)


func _reset() -> void:
	var p = main.player
	Input.action_release("move_forward")
	main.clear_slowmo()
	p.global_position = spot
	p.velocity = Vector3.ZERO
	p.walk_vel = Vector3.ZERO
	p.facing = 0.0
	p.cam_yaw = PI # the camera behind him (he faces +Z)
	p.visual.rotation.y = 0.0
	p.attack_cd = 0.0
	p.combo = 0
	p.combo_t = 0.0
	p.pending = {}
	p.stamina = p.stamina_max
	p.exhausted = false
	p.hp = p.max_hp


func _equip(w: String) -> void:
	var p = main.player
	if not p.borrowed.is_empty():
		p._break_borrowed(false)
	var id: String = WEAPONS[w][0]
	if WEAPONS[w][1]:
		main.inventory.weapon = ItemDB.make("marrow_silver")
		main.inventory.equipment_changed.emit()
		p.take_borrowed({"id": id, "name": w, "dmg": 30.0, "swings": 99})
	else:
		main.inventory.weapon = ItemDB.make(id)
		main.inventory.equipment_changed.emit()


func _shoot(w: String, pose: String) -> void:
	var p = main.player
	_reset()
	_equip(w)
	for i in 4: await physics_frame
	if p.sheath != null:
		p.sheath.draw(true)
	for i in 40: await physics_frame
	_reset()
	for i in 10: await physics_frame
	match pose:
		"idle":
			for i in 30: await physics_frame
		"run":
			Input.action_press("move_forward")
			for i in 70: await physics_frame
		"light":
			p._attack()
			for i in 9: await physics_frame
		"heavy":
			var mv: String = p.arsenal.heavy_move() if p.arsenal != null else "charged"
			p.arsenal.perform(mv, null)
			var m := SolMoves.move(mv)
			var dur: float = (float(m.get("to", 1.0)) - float(m.get("from", 0.0))) / maxf(float(m.get("speed", 1.0)), 0.1)
			for i in int(dur * 0.45 * Engine.physics_ticks_per_second): await physics_frame
		"draw":
			if p.sheath == null:
				return
			p.sheath.sheathe(true)
			for i in 20: await physics_frame
			var reach: float = p.sheath.draw()
			for i in int((reach + 0.12) * Engine.physics_ticks_per_second): await physics_frame
		"sheathed":
			if p.sheath == null:
				return
			p.sheath.sheathe(true)
			for i in 40: await physics_frame
	main.clear_slowmo()
	var sock0: Node3D = p.visual.find_child("Blade", true, false)
	print("grip %s %s: %s left_closed %s" % [w, pose, HandGrip.report(p.weapon_visual, sock0), p.mod_anim.left_closed])
	var fwd: Vector3 = p.visual.global_transform.basis.z.normalized()
	var right: Vector3 = -p.visual.global_transform.basis.x.normalized() # Sol's right is -X
	for v in views:
		await process_frame
		# the grip socket (HandR/Blade): +Z along the handle toward the blade, +Y the knuckles, +X the palm
		var sock: Node3D = p.visual.find_child("Blade", true, false)
		var sx: Transform3D = sock.global_transform.orthonormalized()
		var at: Vector3 = sx.origin + sx.basis.z * 0.02
		var pos := Vector3.ZERO
		var up := Vector3.UP
		match v:
			"palm": # square to the flat, from the fingers' side: the curl round the grip, guard on top
				pos = at + sx.basis.x * 0.42 + sx.basis.y * 0.08
				up = sx.basis.z
			"back": # the back of the hand: knuckles, thumb, guard above the index finger
				pos = at - sx.basis.x * 0.42 + sx.basis.y * 0.08
				up = sx.basis.z
			"side": # his right side at arm's length: the forearm, wrist and blade line
				pos = at + right * 1.1 + fwd * 0.5 + Vector3(0, 0.25, 0)
			"rear": # from behind: the scabbard and the hands
				pos = p.global_position + Vector3(0, 1.5, 0) - fwd * 1.2 + right * 0.35
				at = p.global_position + Vector3(0, 1.15, 0)
		if v == "ots":
			p.camera.current = true
		else:
			cam.global_position = pos
			cam.look_at(at, up)
			cam.current = true
		await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_png("%s/%s_%s_%s.png" % [out, w, pose, v])
	Input.action_release("move_forward")
	print("shot %s %s" % [w, pose])
