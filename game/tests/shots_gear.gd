extends SceneTree
## GEAR: screenshots of Sol's outfit pieces, the weapons and the ground loot, for checking the fit and
## the look (gear round).
##   xvfb-run godot --rendering-method gl_compatibility --resolution 1280x720 -s res://tests/shots_gear.gd -- --out=DIR [--set=outfit,weapons,loot,neck,panel] [--only=id,id]
## outfit:  every hat / scarf / gloves / boots piece on Sol, idle and run, front / side / back (plus a
##          close-up of the piece); the poses crouch / draw / attack for the hats and scarves.
## weapons: each weapon type in the hand (stance) and on a plain floor.
## loot:    the ground drops in their beams, one per rarity, and the caches.
## neck:    the idle look-around frames (neck / head limits), and the crouch idle.
## panel:   the lair's wardrobe with the second item of a slot selected (try-on).

const SolOutfit = preload("res://scripts/sol_outfit.gd")
const W = preload("res://scripts/items/wardrobe_data.gd")
const ItemDB = preload("res://scripts/items/item_db.gd")
const WV = preload("res://scripts/items/weapon_visual.gd")

var out := "user://shots_gear"
var sets := ["outfit", "weapons", "loot", "neck", "panel"]
var only: Array = []
var cam: Camera3D
var sol: Node3D
var ap: AnimationPlayer
var stage: Node3D


func _shot(name: String) -> void:
	await process_frame
	await process_frame
	await RenderingServer.frame_post_draw
	var img := root.get_texture().get_image()
	img.save_png(out + "/" + name + ".png")
	print("shot ", name)


func _initialize() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--out="):
			out = a.substr(6)
		elif a.begins_with("--set="):
			sets = Array(a.substr(6).split(","))
		elif a.begins_with("--only="):
			only = Array(a.substr(7).split(","))
	DirAccess.make_dir_recursive_absolute(out)
	await process_frame
	if "panel" in sets:
		await _panel()
	_stage()
	if "outfit" in sets:
		await _outfits()
	if "weapons" in sets:
		await _weapons()
	if "loot" in sets:
		await _loot()
	if "neck" in sets:
		await _neck()
	if "captive" in sets:
		await _captive()
	if "assets" in sets:
		await _assets()
	quit()


# ---------------------------------------------------------------- the stage
func _stage() -> void:
	stage = Node3D.new()
	root.add_child(stage)
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.05, 0.055, 0.07)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.32, 0.34, 0.42)
	env.ambient_light_energy = 0.7
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	var we := WorldEnvironment.new()
	we.environment = env
	stage.add_child(we)
	var key := DirectionalLight3D.new()
	key.rotation_degrees = Vector3(-38, 30, 0)
	key.light_energy = 1.25
	key.light_color = Color(1.0, 0.93, 0.85)
	key.shadow_enabled = true
	stage.add_child(key)
	var rim := DirectionalLight3D.new()
	rim.rotation_degrees = Vector3(-20, 200, 0)
	rim.light_energy = 0.7
	rim.light_color = Color(0.6, 0.7, 1.0)
	stage.add_child(rim)
	var floor_ := MeshInstance3D.new()
	var pm := PlaneMesh.new()
	pm.size = Vector2(30, 30)
	floor_.mesh = pm
	var fm := StandardMaterial3D.new()
	fm.albedo_color = Color(0.12, 0.11, 0.1)
	fm.roughness = 0.9
	floor_.material_override = fm
	stage.add_child(floor_)
	cam = Camera3D.new()
	cam.fov = 40
	stage.add_child(cam)
	cam.current = true
	sol = (load("res://assets/characters/sol/sol_modular.scn") as PackedScene).instantiate()
	stage.add_child(sol)
	ap = sol.get_node("AnimationPlayer")
	var neck_mod = load("res://scripts/sol_neck_limit.gd") if ResourceLoader.exists("res://scripts/sol_neck_limit.gd") else null
	if neck_mod != null:
		var nm: Node = neck_mod.new()
		nm.name = "NeckLimit"
		sol.get_node("Skeleton3D").add_child(nm)


func _pose(clip: String, t: float) -> void:
	if not ap.has_animation(clip):
		clip = "idle"
	ap.play(clip)
	ap.seek(t, true)
	ap.pause()
	await physics_frame
	await physics_frame


## Look at a point on Sol from a yaw (deg; 0 = in front of him: Sol faces +Z) at `dist`.
func _look(target: Vector3, yaw_deg: float, dist: float, height := 0.0, fov := 40.0) -> void:
	var y := deg_to_rad(yaw_deg)
	cam.fov = fov
	cam.global_position = target + Vector3(sin(y) * dist, height, cos(y) * dist)
	cam.look_at(target, Vector3.UP)


func _wanted(id: String) -> bool:
	return only.is_empty() or id in only


# ---------------------------------------------------------------- outfits
func _outfits() -> void:
	sol.visible = true
	var views := {"front": 0.0, "side": 90.0, "back": 180.0}
	for slot in ["hat", "scarf", "gloves", "boots"]:
		for id in W.items_for(slot):
			if not _wanted(id) or String(W.get_def(id).get("look", {}).get("kind", "x")) in ["none", "bare"] or W.get_def(id).get("look", {}).get("keep", false):
				continue
			var o := W.DEFAULT_OUTFIT.duplicate()
			o[slot] = id
			SolOutfit.apply(sol, o)
			await process_frame
			for pose in [["idle", 0.5], ["run", 0.2]]:
				await _pose(pose[0], pose[1])
				var focus := _focus(slot)
				# whole body
				for v in views:
					_look(Vector3(0, 1.0, 0), views[v], 3.6, 0.15)
					await _shot("%s_%s_%s_%s" % [slot, id, pose[0], v])
				# close-up on the piece
				for v in views:
					_look(focus[0], views[v] + (25.0 if v == "front" else 0.0), focus[1], 0.05)
					await _shot("%s_%s_%s_%s_close" % [slot, id, pose[0], v])
			if slot in ["hat", "scarf", "gloves"]:
				for pose in [["crouch_idle", 2.0], ["combo1", 0.35], ["heavy1", 0.5], ["thrust", 0.6]]:
					await _pose(pose[0], pose[1])
					var f := _focus(slot)
					_look(f[0], 35.0, f[1] * 1.3, 0.1)
					await _shot("%s_%s_%s" % [slot, id, pose[0]])
	SolOutfit.apply(sol, W.DEFAULT_OUTFIT)


## [point, distance] for a close-up of the slot, following the animated bones.
func _focus(slot: String) -> Array:
	var sk := sol.get_node("Skeleton3D") as Skeleton3D
	var bone: String = {"hat": "Head", "scarf": "neck", "gloves": "RightHand", "boots": "LeftFoot"}[slot]
	var p := sk.global_transform * sk.get_bone_global_pose(sk.find_bone(bone)).origin
	match slot:
		"hat":
			p += Vector3(0, 0.12, 0)
			return [p, 0.85]
		"scarf":
			return [p, 0.75]
		"gloves":
			return [p, 0.6]
		_:
			p += Vector3(0, 0.12, 0)
			return [p, 0.9]


# ---------------------------------------------------------------- weapons
const HandGrip = preload("res://scripts/sol_hand_grip.gd")
const TYPE_ITEM := {"longsword": "hunter_silver", "cleaver": "bayou_butcher", "katana": "ronin_katana", "daggers": "hawthorn_stakes",
	"greatsword": "belltower_great", "halberd": "levee_halberd", "scythe": "canefield_scythe", "hammer": "foundry_maul", "whip": "censer_chain"}


func _weapons() -> void:
	SolOutfit.apply(sol, W.DEFAULT_OUTFIT)
	var grip := sol.find_child("Blade", true, false) as Node3D
	var gripl := sol.find_child("BladeL", true, false) as Node3D
	for c in grip.get_children():
		(c as Node3D).visible = false
	for t in TYPE_ITEM:
		if not _wanted(t):
			continue
		var inst := ItemDB.make(TYPE_ITEM[t])
		inst.r = 3 if t in ["katana", "hammer", "scythe"] else 2
		var wv: Node3D = WV.build(inst, 0.014, true)
		grip.add_child(wv)
		var wl: Node3D = WV.build_left(inst)
		if wl != null:
			gripl.add_child(wl)
		# the fist round this grip, as player.gd fits it (scripts/sol_hand_grip.gd)
		var fist := grip.get_parent().get_node("HandMesh") as MeshInstance3D
		if not fist.has_meta("src_mesh"):
			fist.set_meta("src_mesh", fist.mesh)
		fist.mesh = HandGrip.fist_mesh(fist.get_meta("src_mesh"), fist.transform.affine_inverse() * grip.transform, float(wv.get_meta("grip_fit", {}).get("r", HandGrip.GRIP_R + 0.002)))
		await _pose("stance", 0.4)
		_look(Vector3(0, 1.1, 0), 40.0, 3.2, 0.2)
		await _shot("weapon_%s_hand" % t)
		_look(Vector3(-0.3, 1.1, 0.2), -60.0, 2.0, 0.1)
		await _shot("weapon_%s_hand_close" % t)
		wv.free()
		if wl != null:
			wl.free()
		# on its own, lying across a plinth in good light
		sol.visible = false
		var lone: Node3D = WV.build(inst, 0.014, true)
		stage.add_child(lone)
		lone.position = Vector3(0, 0.8, 0)
		lone.rotation = Vector3(0, PI / 2.0, 0)
		var tip: float = WV.tip_length(inst)
		_look(Vector3(tip * 0.4 - 0.2, 0.8, 0), 0.0, 0.6 + tip * 1.1, 0.25)
		await _shot("weapon_%s_alone" % t)
		_look(Vector3(tip * 0.8 - 0.1, 0.8, 0), 20.0, 0.55, 0.12)
		await _shot("weapon_%s_alone_close" % t)
		lone.free()
		sol.visible = true


# ---------------------------------------------------------------- loot
func _loot() -> void:
	sol.visible = false
	var stub := Node.new()
	var sc := GDScript.new()
	sc.source_code = "extends Node\nvar progression = {\"death_drop\": {}}\nvar city = null\nvar player = null\nvar started = false\nvar lair_pos = Vector3(999, 0, 999)\n"
	sc.reload()
	stub.set_script(sc)
	root.add_child(stub)
	var loot := (load("res://scripts/loot.gd") as GDScript).new() as Node3D
	loot.main = stub
	stage.add_child(loot)
	await process_frame
	var x := -4.0
	var i := 0
	for t in TYPE_ITEM:
		var inst := ItemDB.make(TYPE_ITEM[t])
		inst.r = i % 5
		loot.spawn_item(inst, Vector3(x, 0, 0))
		x += 1.0
		i += 1
	for k in 40:
		await physics_frame
	_look(Vector3(0, 0.9, 0), 0.0, 7.5, 1.0, 45.0)
	await _shot("loot_row")
	_look(Vector3(-2.0, 0.85, 0), 15.0, 2.6, 0.4, 40.0)
	await _shot("loot_close_left")
	_look(Vector3(2.0, 0.85, 0), -15.0, 2.6, 0.4, 40.0)
	await _shot("loot_close_right")
	# night street darkness: the beams at range
	_look(Vector3(0, 1.5, 0), 0.0, 16.0, 2.0, 45.0)
	await _shot("loot_far")
	# caches (the first two spots are near the start)
	for c in loot.caches.slice(0, 2):
		var p: Vector3 = c.pos
		_look(p + Vector3(0, 0.5, 0), 35.0, 3.0, 0.9, 45.0)
		await _shot("loot_cache_%s" % ("coffin" if c.coffin else "crate"))
	loot.free()
	stub.free()
	sol.visible = true


# ---------------------------------------------------------------- neck
func _neck() -> void:
	SolOutfit.apply(sol, W.DEFAULT_OUTFIT)
	for clip in ["idle_look", "idle", "crouch_idle"]:
		if not ap.has_animation(clip):
			continue
		var n := 6
		var L := ap.get_animation(clip).length
		for k in n:
			var t := L * float(k) / n
			await _pose(clip, t)
			var sk := sol.get_node("Skeleton3D") as Skeleton3D
			var h := sk.global_transform * sk.get_bone_global_pose(sk.find_bone("Head")).origin
			_look(h, 30.0, 1.1, 0.0, 40.0)
			await _shot("neck_%s_%d" % [clip, k])


# ---------------------------------------------------------------- the wardrobe panel
func _panel() -> void:
	var Meta = load("res://scripts/hunt/hunt_meta.gd")
	Meta.path = "user://shots_gear_meta.json"
	Meta.reset_meta()
	Meta.data.sunmarks = 500
	var lair = load("res://scenes/lair.tscn").instantiate()
	root.add_child(lair)
	for k in 30:
		await physics_frame
	var Rooms = load("res://scripts/lair/lair_rooms.gd")
	lair.player.global_position = Rooms.STATIONS.mirror.pos + Vector3(0, 0.1, 0)
	await physics_frame
	await _shot("panel_0_before_station")
	lair.use_station("mirror")
	for k in 40:
		await physics_frame
	for slot in ["hat", "coat", "boots"]:
		lair.panel._slot(slot)
		await process_frame
		await process_frame
		var ids: Array = W.items_for(slot)
		var pick: String = ids[2] if ids.size() > 2 else ids[-1]
		var b: Button = lair.panel.rows.get(pick)
		if b != null:
			b.grab_focus()
		for k in 30:
			await physics_frame
		await _shot("panel_%s_selected_%s" % [slot, pick])
	lair.panel.close()
	for k in 10:
		await physics_frame
	lair.free()


# ---------------------------------------------------------------- the captive (micro-POI)
func _captive() -> void:
	sol.visible = false
	var post := MeshInstance3D.new()
	post.mesh = load("res://scripts/util.gd").cyl(0.075, 0.095, 2.0)
	post.position = Vector3(0, 1.0, -0.32)
	stage.add_child(post)
	var cap = load("res://scripts/hunt/captive.gd").new()
	stage.add_child(cap)
	var dummy := Node3D.new()
	stage.add_child(dummy)
	dummy.position = Vector3(3.0, 0, 6.0)
	cap.player_ref = dummy
	for k in 20:
		await process_frame
	for v in [["front", 0.0, 2.6], ["side", 80.0, 2.6], ["back", 160.0, 2.6], ["q", 35.0, 1.6]]:
		_look(Vector3(0, 0.55, 0), v[1], v[2], 0.5)
		await _shot("captive_bound_" + v[0])
	# the fearful idle over time, and Sol stepping close (the flinch / the look)
	dummy.position = Vector3(1.2, 0, 2.0)
	for k in 4:
		for j in 12:
			await process_frame
		_look(Vector3(0, 0.6, 0), 30.0, 2.0, 0.4)
		await _shot("captive_idle_%d" % k)
	cap.free_captive(dummy)
	for k in 6:
		for j in 18:
			await process_frame
		_look(Vector3(0, 0.9, 0.5), 30.0, 4.0, 0.5)
		await _shot("captive_rescue_%d" % k)
	cap.free()
	post.free()
	dummy.free()
	sol.visible = true


# ---------------------------------------------------------------- the generated pieces, alone
func _assets() -> void:
	sol.visible = false
	var d := DirAccess.open("res://assets/gear/")
	if d == null:
		return
	for f in d.get_files():
		if not f.ends_with(".scn") or not _wanted(f.get_basename()):
			continue
		var n: Node3D = load("res://assets/gear/" + f).instantiate()
		stage.add_child(n)
		n.position = Vector3(0, 1.0, 0)
		var aabb: AABB = (n.get_node("Mesh") as MeshInstance3D).get_aabb()
		var c: Vector3 = n.position + aabb.get_center()
		var r := aabb.size.length()
		for v in [["front", 0.0, 0.0], ["side", 90.0, 0.0], ["top", 20.0, 1.0], ["q", 40.0, 0.4]]:
			_look(c, v[1], r * 1.3 + 0.2, r * float(v[2]), 40.0)
			await _shot("asset_%s_%s" % [f.get_basename(), v[0]])
		n.free()
	sol.visible = true
