extends SceneTree
## Round 5: frame sequences of Sol's moves for contact sheets (two-handed swings, kicks).
##   xvfb-run godot --rendering-method gl_compatibility --resolution 640x480 -s res://tests/shots_moves.gd -- --out=DIR [--only=name,name]
## Each move is shot from the side and from three-quarter front, FRAMES frames across its clip window,
## as DIR/<weapon>_<move>_<view>_<i>.png, with a training dummy in front. The left-hand grip gap (m) is
## printed per frame ("gap" -1 = grip off).

const ItemDB = preload("res://scripts/items/item_db.gd")
const ArsenalData = preload("res://scripts/items/arsenal_data.gd")
const SolMoves = preload("res://scripts/sol_moves.gd")
const FRAMES := 8

var out := "user://shots_moves"
var only: Array = []
var main
var cam: Camera3D
var spot := Vector3(10.0, 0.1, 10.0)


## A clean stage: a 40 m slab of wet-grey street high above the town (nothing between the lens and
## Sol, the sky behind him), lit by the same sun.
func _stage() -> Vector3:
	var body := StaticBody3D.new()
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(40, 1, 40)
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


func _find_spot() -> Vector3:
	var space: PhysicsDirectSpaceState3D = main.player.get_world_3d().direct_space_state
	for r in range(0, 72, 6):
		for k in 12:
			var a := TAU * k / 12.0
			var c := Vector3(10.0 + cos(a) * r, 0.0, 10.0 + sin(a) * r)
			var hit := space.intersect_ray(PhysicsRayQueryParameters3D.create(c + Vector3(0, 30, 0), c + Vector3(0, -30, 0)))
			if hit.is_empty() or absf(hit.position.y) > 1.0:
				continue
			c.y = hit.position.y + 0.1
			var clear := true
			for off in [Vector3(4.2, 1.7, 0.9), Vector3(-2.4, 2.0, 4.4), Vector3(-4.2, 1.7, 0.9)]:
				for tgt in [Vector3(0, 1.2, 0), Vector3(0, 1.2, 2.4), Vector3(0, 0.5, 0)]:
					if not space.intersect_ray(PhysicsRayQueryParameters3D.create(c + off, c + tgt)).is_empty():
						clear = false
			if clear:
				return c
	return Vector3(10.0, 0.1, 10.0)

## [weapon type, move, how] (how: perform = arsenal.perform, parry = player._parry)
const SHOTS := [
	["greatsword", "gs1", "perform"], ["greatsword", "gs2", "perform"], ["greatsword", "gs3", "perform"],
	["greatsword", "gs_charged", "perform"], ["greatsword", "art_launch", "perform"], ["greatsword", "parry", "parry"],
	["halberd", "hb3", "perform"], ["scythe", "sc_charged", "perform"], ["hammer", "hm_charged", "perform"],
	["hammer", "hm2", "perform"], ["katana", "kt1", "perform"],
	["longsword", "kick_push", "perform"], ["longsword", "kick_round", "perform"], ["longsword", "kick_spin", "perform"],
	["longsword", "kick_fly", "perform"], ["longsword", "kick_slash", "perform"], ["greatsword", "kick_slash", "perform"],
	["greatsword", "idle", "idle"],
]


func _item_for(t: String) -> String:
	if t == "longsword":
		return "marrow_silver"
	for id in ItemDB.ITEMS:
		var d: Dictionary = ItemDB.ITEMS[id]
		if d.kind == "blade" and not d.get("unique", false) and ArsenalData.type_of_family(d.family) == t:
			return id
	return ""


func _initialize() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--out="):
			out = a.substr(6)
		elif a.begins_with("--only="):
			only = a.substr(7).split(",")
	DirAccess.make_dir_recursive_absolute(out)
	load("res://scripts/progression.gd").save_path = "user://shots_moves_save.json"
	load("res://scripts/hunt/hunt_director.gd").force_freeroam = true
	main = load("res://scenes/main.tscn").instantiate()
	root.add_child(main)
	await process_frame
	main.start_game()
	main.time_of_day = 0.42
	var p = main.player
	p.auto_sheathe = false
	for i in 30: await physics_frame
	cam = Camera3D.new()
	cam.fov = 38.0
	root.add_child(cam)
	if main.get("hud") != null:
		main.hud.visible = false
	spot = _stage()
	print("spot ", spot)
	for s in SHOTS:
		if not only.is_empty() and not (s[1] in only or (s[0] + "_" + s[1]) in only):
			continue
		await _shoot(s[0], s[1], s[2])
	quit()


func _equip(t: String) -> void:
	main.inventory.weapon = ItemDB.make(_item_for(t))
	main.inventory.equipment_changed.emit()


func _reset(clear := true) -> void:
	var p = main.player
	main.clear_slowmo()
	for e in (main.enemies_root.get_children() if clear else []):
		main.enemies_root.remove_child(e)
		e.free()
	p.global_position = spot
	p.velocity = Vector3.ZERO
	p.walk_vel = Vector3.ZERO
	p.facing = 0.0
	p.visual.rotation.y = 0.0
	p.attack_cd = 0.0
	p.combo = 0
	p.combo_t = 0.0
	p.pending = {}
	p.stamina = p.stamina_max
	p.exhausted = false
	p.arsenal._events.clear()
	p.hp = p.max_hp


func _shoot(t: String, mv: String, how: String) -> void:
	var p = main.player
	_reset()
	_equip(t)
	for i in 4: await physics_frame
	if p.sheath != null:
		p.sheath.draw(true)
	for i in 30: await physics_frame
	var e = load("res://scripts/enemy.gd").new()
	e.main = main
	e.kind = 1
	e.position = p.global_position + Vector3(0, 0.4, 2.4)
	main.enemies_root.add_child(e)
	for i in 3: await physics_frame
	e.max_hp = 1e6
	e.hp = 1e6
	e.attack_cd = 99.0
	e.special_cd = 99.0
	e.speed = 0.0
	var m: Dictionary = SolMoves.move("parry_2h" if how == "parry" and p.mod_anim.two_hand else mv) if how != "idle" else {"from": 0.0, "to": 1.6, "speed": 1.0}
	var dur: float = (float(m.to) - float(m.from)) / (float(m.speed) * 1.0)
	p.mod_anim.grip_ik.record = true
	for view in ["side", "front"]:
		_reset(false)
		e.global_position = p.global_position + Vector3(0, 0.4, 2.4)
		for i in 20: await physics_frame
		match how:
			"perform":
				p.arsenal.perform(mv, e)
			"parry":
				p._parry()
		var game_t := 0.0 # counted in physics ticks (the hit-stop is cleared every tick)
		for i in FRAMES:
			var at := dur * (float(i) + 0.5) / FRAMES
			while game_t < at:
				main.clear_slowmo()
				await physics_frame
				game_t += 1.0 / Engine.physics_ticks_per_second
				_place_cam(view)
			_place_cam(view)
			await RenderingServer.frame_post_draw
			var img := root.get_texture().get_image()
			img.save_png("%s/%s_%s_%s_%d.png" % [out, t, mv, view, i])
			print("shot %s %s %s %d gap %.3f grip %.2f reach %s pull %.2f" % [t, mv, view, i, p.mod_anim.grip_ik.last_gap, p.mod_anim.grip, p.mod_anim.grip_ik.reach_ok, p.mod_anim.grip_ik.last_pull])
	e.queue_free()


func _place_cam(view: String) -> void:
	var p = main.player
	var c: Vector3 = p.global_position + Vector3(0, 1.1, 0.9)
	var off := Vector3(4.2, 0.6, 0.0) if view == "side" else Vector3(-2.4, 0.9, 3.5)
	cam.global_position = c + off
	cam.look_at(c, Vector3.UP)
	cam.current = true
