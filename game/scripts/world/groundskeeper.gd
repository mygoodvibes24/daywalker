extends Node3D
## Old Amos, St. Roch's night groundskeeper: a harmless civilian who stands by his fresh grave
## with a lantern and mutters a line when Sol comes near (Dialogue autoload, subtitles).
## Not an enemy: no hurtbox, not in the enemy list, only a capsule so Sol can't walk through him.
## Also runs the warm lights of his shed and dig site, which follow the street lamps (they wake
## at dusk with main's lamp material).

const NpcLook = preload("res://scripts/world/npc_look.gd")
const TALK_R := 5.5
const LINES := "keeper_"

var lights: Array[OmniLight3D] = [] # set by cemetery.gd: [light, full energy] pairs in light_energy
var light_energy: Array[float] = []
var model: Node3D
var anim: AnimationPlayer
var _main: Node = null
var _talk_cd := 0.0
var _yaw0 := 0.0
var spoke := 0 # lines started (tests)


func _ready() -> void:
	_yaw0 = rotation.y
	var ps := load("res://assets/characters/civilian/civilian_anim.scn") as PackedScene
	if ps != null:
		model = ps.instantiate() as Node3D
		add_child(model)
		var sk := model.get_node_or_null("Skeleton") as Skeleton3D
		var body := sk.get_node_or_null("Body") as MeshInstance3D if sk != null else null
		if body != null:
			var h := body.get_aabb().size.y
			if h > 0.1:
				model.scale = Vector3.ONE * (1.74 / h)
			# QA4 #8: an olive work coat, brown cords, grey hair, a flat cap, glasses and a scarf
			# (npc_look.gd), so he never reads as Lionel or one of the Pack's civilians
			NpcLook.apply(model, NpcLook.look_for("amos"))
			load("res://scripts/face_anim.gd").attach(model, "civilian", "keeper")
		anim = model.get_node_or_null("AnimationPlayer") as AnimationPlayer
		if anim != null and anim.has_animation("idle"):
			anim.play("idle")
			anim.speed_scale = 0.8
	var body := StaticBody3D.new()
	body.collision_layer = 1
	body.collision_mask = 0
	var cs := CollisionShape3D.new()
	var cap := CapsuleShape3D.new()
	cap.radius = 0.32
	cap.height = 1.75
	cs.shape = cap
	cs.position = Vector3(0, 0.88, 0)
	body.add_child(cs)
	add_child(body)


func _main_node() -> Node:
	if _main == null:
		var n: Node = get_parent()
		while n != null and n.get("player") == null:
			n = n.get_parent()
		_main = n
	return _main


func _process(delta: float) -> void:
	var m := _main_node()
	if m == null:
		return
	# lights follow the street lamps (lamp_mat energy: 0.2 by day, up to ~6 at night)
	var lm = m.get("lamp_mat")
	if lm != null:
		var k := clampf((float(lm.emission_energy_multiplier) - 0.2) / 3.0, 0.0, 1.0)
		for i in lights.size():
			lights[i].light_energy = light_energy[i] * k
			lights[i].visible = k > 0.02
	var p = m.get("player")
	if p == null:
		return
	_talk_cd -= delta
	var to: Vector3 = p.global_position - global_position
	to.y = 0.0
	var d := to.length()
	# turn to watch Sol while he is close, back to the grave when he leaves
	var want := atan2(to.x, to.z) if d < 9.0 else _yaw0
	rotation.y = lerp_angle(rotation.y, want, minf(1.0, delta * 2.0))
	if d < TALK_R and _talk_cd <= 0.0:
		var dlg := get_node_or_null("/root/Dialogue")
		if dlg != null and dlg.play_group(LINES):
			spoke += 1
		_talk_cd = 14.0
