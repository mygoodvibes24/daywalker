extends SceneTree
## VFX round: frame sequences of the effects for contact sheets, through Sol's own game camera, at night.
##   xvfb-run godot --rendering-method gl_compatibility --resolution 960x540 -s res://tests/shots_vfx.gd -- --out=DIR [--only=a,b]
## Writes DIR/<scene>_<i>.png and prints each frame's screen-average luminance (0..1), so the
## Silver Nova cap can be read off the real frame ("lum" lines; the nova must stay under 0.35 and
## within +0.12 of the frame before it).

const ItemDB = preload("res://scripts/items/item_db.gd")
const ArsenalData = preload("res://scripts/items/arsenal_data.gd")
const FRAMES := 6

var out := "user://shots_vfx"
var only: Array = []
var main
var spot := Vector3(10.0, 80.1, 10.0)

## [scene, weapon type, seconds between frames]
const SCENES := [
	["clash", "longsword", 0.035], ["hit", "longsword", 0.03], ["kick", "longsword", 0.05], ["hurt", "longsword", 0.06],
	["art_longsword", "longsword", 0.1], ["art_katana", "katana", 0.08], ["art_daggers", "daggers", 0.15],
	["art_greatsword", "greatsword", 0.1], ["art_halberd", "halberd", 0.07], ["art_scythe", "scythe", 0.12],
	["art_hammer", "hammer", 0.12], ["art_whip", "whip", 0.06], ["art_cleaver", "cleaver", 0.08],
	["frenzy", "longsword", 0.15], ["capsule", "longsword", 0.25], ["rankup", "longsword", 0.12], ["trail", "katana", 0.04],
]


func _item_for(t: String) -> String:
	if t == "longsword":
		return "marrow_silver"
	for id in ItemDB.ITEMS:
		var d: Dictionary = ItemDB.ITEMS[id]
		if d.kind == "blade" and not d.get("unique", false) and ArsenalData.type_of_family(d.family) == t:
			return id
	return ""


func _stage() -> void:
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


func _initialize() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--out="):
			out = a.substr(6)
		elif a.begins_with("--only="):
			only = a.substr(7).split(",")
	DirAccess.make_dir_recursive_absolute(out)
	load("res://scripts/progression.gd").save_path = "user://shots_vfx_save.json"
	load("res://scripts/hunt/hunt_director.gd").force_freeroam = true
	main = load("res://scenes/main.tscn").instantiate()
	root.add_child(main)
	await process_frame
	main.start_game()
	main.time_of_day = 0.9 # night: the effects as the fights see them (and no vampire burning in the sun)
	var p = main.player
	p.auto_sheathe = false
	for i in 30: await physics_frame
	_stage()
	main.hud.visible = false
	for s in SCENES:
		if not only.is_empty() and not s[0] in only:
			continue
		await _shoot(s[0], s[1], float(s[2]))
	quit()


func _reset() -> void:
	var p = main.player
	main.clear_slowmo()
	for e in main.enemies_root.get_children():
		main.enemies_root.remove_child(e)
		e.free()
	p.global_position = spot
	p.velocity = Vector3.ZERO
	p.walk_vel = Vector3.ZERO
	p.facing = 0.0
	p.visual.rotation.y = 0.0
	p.cam_yaw = PI + 0.5 # behind Sol, a little to his right: the enemy in front of him
	p.cam_pitch = -0.22
	p.attack_cd = 0.0
	p.swing_t = 0.0
	p.invuln_t = 0.0
	p.frenzy_t = 0.0
	p.hp = p.max_hp
	p.arsenal.art_cd_t = 0.0
	p.arsenal._events.clear()
	p.stamina = p.stamina_max
	p.exhausted = false


func _lum(img: Image) -> float:
	var small := img.duplicate() as Image
	small.resize(64, 36, Image.INTERPOLATE_BILINEAR)
	var s := 0.0
	for y in 36:
		for x in 64:
			s += small.get_pixel(x, y).get_luminance()
	return s / (64.0 * 36.0)


func _shoot(scene: String, t: String, step: float) -> void:
	var p = main.player
	_reset()
	main.inventory.weapon = ItemDB.make(_item_for(t))
	main.inventory.equipment_changed.emit()
	for i in 4: await physics_frame
	if p.sheath != null:
		p.sheath.draw(true)
	main.hud.visible = scene in ["capsule", "frenzy", "hurt"]
	var e = load("res://scripts/enemy.gd").new()
	e.main = main
	e.kind = 0
	e.position = p.global_position + Vector3(0, 0.4, 2.2)
	main.enemies_root.add_child(e)
	for i in 30: await physics_frame
	e.max_hp = 1e6
	e.hp = 1e6
	e.attack_cd = 99.0
	e.special_cd = 99.0
	e.speed = 0.0
	e.global_position = p.global_position + Vector3(0, 0, 2.2)
	for i in 6: await physics_frame
	await RenderingServer.frame_post_draw
	var base := _lum(root.get_texture().get_image())
	var delay := 0.0
	match scene:
		"clash":
			p._parry()
			p._parry_success(e)
		"hit":
			p.arsenal.perform("ls_llh", e)
			delay = 0.2
		"kick":
			p.arsenal.perform("kick_push", e)
			delay = 0.25
		"hurt":
			p.take_damage(28.0, e)
		"frenzy":
			p.add_hunger(100.0)
		"capsule":
			p.hp = 30.0
			main.inventory.quick = [ItemDB.make("blood_tablet", 0, 4), ItemDB.make("blood_capsule", 0, 2)]
			main.inventory.use_quick(1)
		"rankup":
			main.fx.level_burst(p.global_position)
		"trail":
			p.arsenal.perform("kt_llh", e)
			delay = 0.12
		_:
			p.arsenal.art_pressed()
			var a: Dictionary = p.arsenal.art()
			delay = {"silver_nova": 0.62, "blood_wave": 0.33, "crimson_flurry": 0.1, "rising_launcher": 0.5, "impaling_rush": 0.25,
				"whirlwind": 0.3, "leaping_slam": 1.0, "chain_lash": 0.22, "butcher_cleave": 0.42}.get(String(p.arsenal.wtype.get("art", "")), 0.3)
			if a.is_empty():
				delay = 0.3
	var game_t := 0.0
	for i in FRAMES:
		var at := delay + step * i
		while game_t < at:
			main.clear_slowmo()
			await physics_frame
			game_t += 1.0 / Engine.physics_ticks_per_second
		await RenderingServer.frame_post_draw
		var img := root.get_texture().get_image()
		img.save_png("%s/%s_%d.png" % [out, scene, i])
		print("lum %s %d %.3f (base %.3f)" % [scene, i, _lum(img), base])
	main.hud.visible = false
