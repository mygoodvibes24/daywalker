extends Node3D
## Lionel, St. Roch's night watchman: a friendly civilian in a navy security uniform, peaked cap
## and badge, a flashlight in his hand, minding the camera monitors in the cemetery's security
## office (map/cemetery_office.gd). Never hostile: not in the enemy list, no hurtbox, no health;
## a capsule so Sol can't walk through him. He idles, turns to face Sol when he comes in, greets
## him, and talks when Sol presses [E] / [Y] (the Hunt's interaction via landmark_poi.gd, or this
## node's own prompt outside a Hunt). Lines go through the Dialogue autoload (subtitles only: no
## voice clip fits). Once per Hunt he hands over a little something to keep Sol on his feet.
##
## Built from the civilian model (assets/characters/civilian/civilian_anim.scn), instanced as-is:
## the skinned mesh is never re-saved or vertex-compressed here.

const ItemDB = preload("res://scripts/items/item_db.gd")
const LORE := ["watch_1", "watch_2", "watch_3", "watch_4", "watch_5", "watch_6"]
const REWARD_LINE := "watch_gift"
const GREET := "watch_hi_"
const REACH := 2.6
const NAVY := Color(0.07, 0.1, 0.2)

var model: Node3D
var anim: AnimationPlayer
var lens: MeshInstance3D
var beam: SpotLight3D
var talks := 0 # times Sol talked to him (tests)
var spoke := 0 # lines started (tests)
var gifts := 0 # rewards handed over (tests)
var _lore_i := 0
var _gift_key := -2 # the Hunt (instance id) he last gave a gift in; -1 = free roam
var _main: Node
var _yaw0 := 0.0
var _greet_cd := 0.0
var _press_cd := 0.0
var prompt := "" # free roam: this node's [E] prompt (folded into loot.prompt_text)


func _ready() -> void:
	_yaw0 = rotation.y
	process_physics_priority = 20 # after loot.gd clears its prompt (free roam prompt)
	var ps := load("res://assets/characters/civilian/civilian_anim.scn") as PackedScene
	if ps != null:
		model = ps.instantiate() as Node3D
		add_child(model)
		var sk := model.get_node_or_null("Skeleton") as Skeleton3D
		var body := sk.get_node_or_null("Body") as MeshInstance3D if sk != null else null
		if body != null:
			var h := body.get_aabb().size.y
			if h > 0.1:
				model.scale = Vector3.ONE * (1.8 / h)
			# the uniform: a navy wash over the civilian's clothes (a translucent overlay, lit)
			var tint := StandardMaterial3D.new()
			tint.albedo_color = Color(NAVY.r, NAVY.g, NAVY.b, 0.78)
			tint.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
			tint.roughness = 0.8
			body.material_overlay = tint
			_gear(sk)
		anim = model.get_node_or_null("AnimationPlayer") as AnimationPlayer
		if anim != null and anim.has_animation("idle"):
			anim.play("idle")
			anim.speed_scale = 0.7
		for mi in model.find_children("*", "GeometryInstance3D", true, false):
			(mi as GeometryInstance3D).visibility_range_end = 45.0
	var sb := StaticBody3D.new()
	sb.name = "WatchmanBody"
	sb.collision_layer = 1
	sb.collision_mask = 0
	var cs := CollisionShape3D.new()
	var cap := CapsuleShape3D.new()
	cap.radius = 0.32
	cap.height = 1.8
	cs.shape = cap
	cs.position = Vector3(0, 0.9, 0)
	sb.add_child(cs)
	add_child(sb)
	# his flashlight's beam: from hand height, forward and down (no shadows)
	beam = SpotLight3D.new()
	beam.name = "Flashlight"
	beam.position = Vector3(0.22, 0.95, 0.25)
	beam.rotation = Vector3(-0.55, 0, 0)
	beam.rotate_object_local(Vector3.UP, PI) # SpotLight shines down -Z; he faces +Z
	beam.light_color = Color(1.0, 0.93, 0.78)
	beam.light_energy = 2.2
	beam.spot_range = 6.0
	beam.spot_angle = 22.0
	beam.spot_attenuation = 1.2
	beam.shadow_enabled = false
	add_child(beam)


## Cap, badge and flashlight on the head, chest and right hand bones.
func _gear(sk: Skeleton3D) -> void:
	var s := 1.0 / maxf(model.scale.x, 0.001)
	var navy := StandardMaterial3D.new()
	navy.albedo_color = NAVY
	navy.roughness = 0.7
	var gold := StandardMaterial3D.new()
	gold.albedo_color = Color(0.85, 0.66, 0.25)
	gold.metallic = 0.8
	gold.roughness = 0.35
	var black := StandardMaterial3D.new()
	black.albedo_color = Color(0.04, 0.04, 0.045)
	black.roughness = 0.5
	black.metallic = 0.4
	var head := _attach(sk, "Head")
	if head != null:
		var crown := MeshInstance3D.new()
		var cyl := CylinderMesh.new()
		cyl.top_radius = 0.125
		cyl.bottom_radius = 0.108
		cyl.height = 0.085
		cyl.radial_segments = 12
		crown.mesh = cyl
		crown.material_override = navy
		crown.scale = Vector3.ONE * s
		crown.position = Vector3(0, 0.165, -0.005) * s
		head.add_child(crown)
		var peak := MeshInstance3D.new()
		var pm := BoxMesh.new()
		pm.size = Vector3(0.19, 0.012, 0.085)
		peak.mesh = pm
		peak.material_override = black
		peak.scale = crown.scale
		peak.position = Vector3(0, 0.13, 0.1) * s
		peak.rotation.x = 0.18
		head.add_child(peak)
		var cap_badge := MeshInstance3D.new()
		var cb := BoxMesh.new()
		cb.size = Vector3(0.035, 0.03, 0.01)
		cap_badge.mesh = cb
		cap_badge.material_override = gold
		cap_badge.scale = crown.scale
		cap_badge.position = Vector3(0, 0.175, 0.112) * s
		head.add_child(cap_badge)
	var chest := _attach(sk, "Spine")
	if chest != null:
		var badge := MeshInstance3D.new()
		var bm := BoxMesh.new()
		bm.size = Vector3(0.05, 0.06, 0.012)
		badge.mesh = bm
		badge.material_override = gold
		badge.scale = Vector3.ONE * s
		badge.position = Vector3(-0.09, 0.12, 0.13) * s
		chest.add_child(badge)
	var hand := _attach(sk, "RightHand")
	if hand != null:
		var torch := MeshInstance3D.new()
		var tm := CylinderMesh.new()
		tm.top_radius = 0.022
		tm.bottom_radius = 0.03
		tm.height = 0.24
		tm.radial_segments = 8
		torch.mesh = tm
		torch.material_override = black
		torch.scale = Vector3.ONE * s
		torch.position = Vector3(0, 0.07, 0.03) * s
		hand.add_child(torch)
		lens = MeshInstance3D.new()
		var lm := CylinderMesh.new()
		lm.top_radius = 0.034
		lm.bottom_radius = 0.034
		lm.height = 0.02
		lm.radial_segments = 8
		lens.mesh = lm
		var glow := StandardMaterial3D.new()
		glow.albedo_color = Color(1, 0.95, 0.8)
		glow.emission_enabled = true
		glow.emission = Color(1, 0.93, 0.75)
		glow.emission_energy_multiplier = 4.0
		lens.material_override = glow
		lens.scale = torch.scale
		lens.position = Vector3(0, 0.19, 0.03) * s
		hand.add_child(lens)


func _attach(sk: Skeleton3D, bone: String) -> BoneAttachment3D:
	var bi := sk.find_bone(bone)
	if bi < 0:
		return null
	var att := BoneAttachment3D.new()
	att.bone_idx = bi
	sk.add_child(att)
	return att


func _main_node() -> Node:
	if _main == null:
		var n: Node = get_parent()
		while n != null and n.get("player") == null:
			n = n.get_parent()
		_main = n
	return _main


func _process(delta: float) -> void:
	var m := _main_node()
	if m == null or m.get("player") == null:
		return
	var p = m.player
	var to: Vector3 = p.global_position - global_position
	var dy := absf(to.y)
	to.y = 0.0
	var d := to.length()
	# turn to face Sol while he is in the room (or at the door), back to the monitors after
	var near := d < 6.0 and dy < 2.0
	var want := atan2(to.x, to.z) if near else _yaw0
	rotation.y = lerp_angle(rotation.y, want, minf(1.0, delta * 3.0))
	_greet_cd -= delta
	_press_cd -= delta
	if near and d < 4.5 and _greet_cd <= 0.0 and talks == 0:
		var dlg := get_node_or_null("/root/Dialogue")
		if dlg != null and not dlg.is_speaking() and dlg.play_group(GREET):
			spoke += 1
		_greet_cd = 60.0


## Free roam (no Hunt to offer the [E]): this node shows the prompt and takes the press.
func _physics_process(_delta: float) -> void:
	prompt = ""
	var m := _main_node()
	if m == null or m.get("hunt") != null or m.get("player") == null or not m.started:
		return
	var p = m.player
	if p.dead or p.bite_ready or m.loot.prompt_text != "":
		return
	if p.global_position.distance_to(global_position) > REACH:
		return
	prompt = "%s  TALK TO THE WATCHMAN" % ("[Y]" if m.hud.using_pad else "[E]")
	m.loot.prompt_text = prompt
	if Input.is_action_just_pressed("interact"):
		talk()


## Sol talks to him: the next line; once per Hunt (his second line) a gift.
func talk() -> void:
	if _press_cd > 0.0:
		return
	_press_cd = 0.35
	var m := _main_node()
	var dlg := get_node_or_null("/root/Dialogue")
	talks += 1
	var hunt_key := -1
	if m != null and m.get("hunt") != null:
		hunt_key = m.hunt.get_instance_id()
	var id: String
	if talks >= 2 and _gift_key != hunt_key:
		_gift_key = hunt_key
		id = REWARD_LINE
		_give(m)
	else:
		id = LORE[_lore_i % LORE.size()]
		_lore_i += 1
	if dlg != null:
		if dlg.is_speaking() and String(dlg.current.get("speaker", "")) == "watchman":
			dlg._stop_current() # [E] again skips to his next line
		if dlg.play(id):
			spoke += 1


## The gift: Blood Tablets if the game has them, else two Blood Vials, set down in front of him.
func _give(m) -> void:
	if m == null or m.get("loot") == null:
		return
	var inst: Dictionary
	if not ItemDB.get_def("blood_tablet").is_empty():
		inst = ItemDB.make("blood_tablet", ItemDB.COMMON, 2)
	else:
		inst = ItemDB.make("blood_vial", ItemDB.COMMON, 2)
	var fwd := Vector3(sin(rotation.y), 0, cos(rotation.y))
	m.loot.spawn_item(inst, global_position + fwd * 0.9)
	gifts += 1
	if m.get("hud") != null:
		m.hud.popup("THE WATCHMAN HANDS YOU SOMETHING")
