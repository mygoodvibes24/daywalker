extends Node3D
## The dance floor crowd at Sanguine (map/velvet_club.gd): 14-24 clubgoers on the civilian model
## (a few of them the Court in disguise, on the vampire model), dancing to the club's 124 BPM loop.
##
## There is no dance clip, so each dancer runs a procedural dance on top of the idle clip: a bounce
## on the beat with the knees giving, a hip and spine sway on the half beat, a head nod, and one of
## four arm styles (both arms pumping overhead, one hand up waving, a loose low swing, a tight
## bounce), each with its own tempo multiple, phase and slow turn. Offsets are applied in the
## parent bone's space, so they read the same whatever the rig's local axes are.
##
## Cheap: no physics bodies at all (plain Node3Ds), the clips are advanced by hand and the dancers
## are updated in staggered groups (every 2nd frame on desktop, every 3rd on the web, with the
## skipped time carried over), no shadows. The character scenes are instanced as they are (never
## vertex-compressed: that warps skinned meshes).
##
## When fighting starts (Sol swings in the club, a vampire shows itself, or he walks into the VIP
## den) the disguised ones reveal themselves (the club spawns real vampires where they stood) and
## the rest flee: they run the run clip along the way out (the stair, the lobby, the door) and are
## gone once they reach the street.

const NpcLook = preload("res://scripts/world/npc_look.gd")
const BPM := 124.0
const CIV := "res://assets/characters/civilian/civilian_anim.scn"
const VAMP := "res://assets/characters/vampire/vampire_anim.scn"

var club # map/velvet_club.gd
var dancers: Array = [] # dicts, see _make
var exit_path: Array = [] # world points from the dance floor to the street
var fleeing := false
var revealed := false
var web_tier := false
var _frame := 0
var _t := 0.0
static var _arm_sign := {} # model -> {"LeftArm": +-1, "RightArm": +-1}
static var _scenes := {}


static func _scene(path: String) -> PackedScene:
	if not _scenes.has(path):
		_scenes[path] = load(path) as PackedScene if ResourceLoader.exists(path) else null
	return _scenes[path]


## n dancers in `rect` (XZ) on the floor at y, facing roughly towards `look`; `disguised` of them
## on the vampire model.
func spawn(n: int, rect: Rect2, y: float, look: Vector3, disguised: int, rng: RandomNumberGenerator) -> void:
	var placed: Array = []
	var tries := 0
	while placed.size() < n and tries < n * 40:
		tries += 1
		var p := Vector3(rng.randf_range(rect.position.x, rect.end.x), y, rng.randf_range(rect.position.y, rect.end.y))
		var okp := true
		for q in placed:
			if Vector2(q.x - p.x, q.z - p.z).length() < 0.95:
				okp = false
				break
		if okp:
			placed.append(p)
	for i in placed.size():
		var p: Vector3 = placed[i]
		var d := _make(i < disguised, rng)
		if d.is_empty():
			continue
		d.node.position = p
		var to := look - p
		d.yaw0 = atan2(to.x, to.z) + rng.randf_range(-0.9, 0.9)
		d.node.rotation.y = d.yaw0
		dancers.append(d)
	# the disguised ones are mixed through the crowd, not first in the list (the update groups)
	for k in range(dancers.size() - 1, 0, -1):
		var s := rng.randi_range(0, k)
		var t = dancers[k]
		dancers[k] = dancers[s]
		dancers[s] = t


## One figure standing in a pose (the DJ: style "dj"; a victim: style "slump").
func add_figure(p: Vector3, yaw: float, style: String, rng: RandomNumberGenerator) -> Dictionary:
	var d := _make(false, rng)
	if d.is_empty():
		return d
	d.node.position = p
	d.node.rotation.y = yaw
	d.yaw0 = yaw
	d.style = style
	d.fixed = true
	if style == "slump" and d.anim != null and d.anim.has_animation("death"):
		d.anim.play("death")
		d.anim.seek(d.anim.current_animation_length - 0.05, true)
		d.anim.advance(0.0)
		d.state = "still"
	dancers.append(d)
	return d


func _make(vamp: bool, rng: RandomNumberGenerator) -> Dictionary:
	var ps := _scene(VAMP if vamp else CIV)
	if ps == null:
		return {}
	var root := Node3D.new()
	root.name = "Dancer%d" % dancers.size()
	add_child(root)
	var model := ps.instantiate() as Node3D
	root.add_child(model)
	var sk := model.get_node_or_null("Skeleton") as Skeleton3D
	var body := sk.get_node_or_null("Body") as MeshInstance3D if sk != null else null
	if body != null:
		var h := body.get_aabb().size.y
		model.scale = Vector3.ONE * (1.74 / maxf(h, 0.1))
		body.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		if not vamp: # QA4 #8: every civilian dancer gets their own clothes, skin, hair, build and extras
			NpcLook.apply(model, NpcLook.random_look(rng.randi()))
		else:
			model.scale *= rng.randf_range(0.93, 1.06)
	var anim := model.get_node_or_null("AnimationPlayer") as AnimationPlayer
	if anim != null:
		anim.callback_mode_process = AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_MANUAL
		anim.playback_default_blend_time = 0.0
		if anim.has_animation("idle"):
			anim.play("idle")
			anim.seek(rng.randf() * anim.current_animation_length, true)
	var bones := {}
	if sk != null:
		for b in ["Hips", "Spine01", "Spine02", "Spine", "Head", "LeftArm", "RightArm", "LeftForeArm", "RightForeArm", "LeftUpLeg", "RightUpLeg", "LeftLeg", "RightLeg"]:
			bones[b] = sk.find_bone(b)
	var key := VAMP if vamp else CIV
	if sk != null and not _arm_sign.has(key):
		_arm_sign[key] = _probe_arm_signs(sk, bones)
	return {"node": root, "model": model, "skel": sk, "anim": anim, "bones": bones, "vamp": vamp,
		"key": key, "style": ["pump", "wave", "sway", "bounce"][rng.randi() % 4], "phase": rng.randf() * TAU,
		"tempo": [1.0, 1.0, 0.5, 2.0][rng.randi() % 4], "turn": rng.randf_range(-0.25, 0.25), "amp": rng.randf_range(0.75, 1.15),
		"side": 1.0 if rng.randf() < 0.5 else -1.0, "yaw0": 0.0, "state": "dance", "acc": 0.0, "delay": 0.0,
		"path_i": 0, "speed": rng.randf_range(4.0, 5.2), "fixed": false, "updates": 0}


## Which way round the model's forward axis raises each upper arm (the rig's axes are its own).
static func _probe_arm_signs(sk: Skeleton3D, bones: Dictionary) -> Dictionary:
	var out := {}
	for side in ["Left", "Right"]:
		var arm: int = bones.get(side + "Arm", -1)
		var hand := sk.find_bone(side + "Hand")
		if arm < 0 or hand < 0:
			out[side + "Arm"] = 1.0
			continue
		var q0 := sk.get_bone_pose_rotation(arm)
		var y0 := sk.get_bone_global_pose(hand).origin.y
		_rot_about(sk, arm, Vector3(0, 0, 1), 0.8)
		var y1 := sk.get_bone_global_pose(hand).origin.y
		sk.set_bone_pose_rotation(arm, q0)
		out[side + "Arm"] = 1.0 if y1 > y0 else -1.0
	return out


## Rotate bone `b` by `ang` about `axis`, given in skeleton (model) space, pivoting on the bone.
static func _rot_about(sk: Skeleton3D, b: int, axis: Vector3, ang: float) -> void:
	if b < 0 or absf(ang) < 0.0001:
		return
	var par := sk.get_bone_parent(b)
	var pb := sk.get_bone_global_pose(par).basis if par >= 0 else Basis()
	var la := (pb.inverse() * axis).normalized()
	sk.set_bone_pose_rotation(b, Quaternion(la, ang) * sk.get_bone_pose_rotation(b))


func dancing_count() -> int:
	var n := 0
	for d in dancers:
		if d.state == "dance" and not d.fixed:
			n += 1
	return n


func visible_count() -> int:
	var n := 0
	for d in dancers:
		if is_instance_valid(d.node) and d.node.visible:
			n += 1
	return n


## The web tier shows fewer (the frame budget): every dancer past `n` is hidden.
func set_limit(n: int) -> void:
	var k := 0
	for d in dancers:
		if d.fixed or not is_instance_valid(d.node):
			continue
		d.node.visible = k < n
		k += 1


## Fighting started: the disguised ones go to the club (it spawns their real bodies), the rest run.
func panic() -> Array:
	var reveals: Array = []
	if not fleeing:
		fleeing = true
		var rng := RandomNumberGenerator.new()
		rng.seed = 404
		for d in dancers:
			if d.fixed or d.state != "dance":
				continue
			if d.vamp:
				reveals.append({"pos": d.node.global_position, "yaw": d.node.rotation.y})
				d.state = "gone"
				d.node.queue_free()
				continue
			if not d.node.visible:
				d.state = "gone"
				d.node.queue_free()
				continue
			d.state = "flee"
			d.delay = rng.randf_range(0.0, 0.7)
			d.path_i = 0
			if d.anim != null and d.anim.has_animation("sprint"):
				d.anim.play("sprint" if rng.randf() < 0.5 else "run")
				d.anim.speed_scale = 1.0
	revealed = true
	return reveals


func _process(delta: float) -> void:
	if not is_visible_in_tree():
		return
	_t += delta
	_frame += 1
	var groups := 3 if web_tier else 2
	var beat_w := TAU * BPM / 60.0
	for i in dancers.size():
		var d: Dictionary = dancers[i]
		if d.state == "gone" or d.state == "still":
			continue
		d.acc += delta
		if d.state == "flee":
			_flee_step(d, delta)
			if d.state == "gone":
				continue
		if (i + _frame) % groups != 0:
			continue
		if d.state == "dance" and not d.node.visible:
			d.acc = 0.0 # PERF (lag round): a dancer the tier's limit hides isn't animated either
			continue
		var dt: float = d.acc
		d.acc = 0.0
		d.updates += 1
		if d.anim != null:
			d.anim.advance(dt)
		if d.state == "dance":
			_dance(d, beat_w)


func _dance(d: Dictionary, beat_w: float) -> void:
	var sk: Skeleton3D = d.skel
	if sk == null:
		return
	var b: Dictionary = d.bones
	var ph: float = d.phase
	var bt: float = _t * beat_w * float(d.tempo) + ph # one cycle per beat (x tempo)
	var half := _t * beat_w * 0.5 + ph
	var amp: float = d.amp
	var bounce := absf(sin(bt * 0.5)) # 0..1, a dip on every beat
	var signs: Dictionary = _arm_sign.get(d.key, {"LeftArm": 1.0, "RightArm": 1.0})
	var fwd := Vector3(0, 0, 1)
	var side := Vector3(1, 0, 0)
	# the bounce: hips drop, knees give
	var hips: int = b.Hips
	if hips >= 0:
		var hp := sk.get_bone_pose_position(hips)
		sk.set_bone_pose_position(hips, hp + Vector3(sin(half) * 0.035 * amp, -(1.0 - bounce) * 0.055 * amp, 0) / maxf(d.model.scale.x, 0.01))
		_rot_about(sk, hips, Vector3.UP, sin(half) * 0.18 * amp)
	for s in [["LeftUpLeg", "LeftLeg"], ["RightUpLeg", "RightLeg"]]:
		_rot_about(sk, b[s[0]], side, -(1.0 - bounce) * 0.22 * amp)
		_rot_about(sk, b[s[1]], side, (1.0 - bounce) * 0.4 * amp)
	_rot_about(sk, b.Spine01, fwd, sin(half) * 0.1 * amp)
	_rot_about(sk, b.Spine02, side, (1.0 - bounce) * 0.08)
	_rot_about(sk, b.Head, side, sin(bt) * 0.12 * amp)
	var la: float = signs.LeftArm
	var ra: float = signs.RightArm
	match String(d.style):
		"pump":
			var up := 2.3 + 0.35 * sin(bt)
			_rot_about(sk, b.LeftArm, fwd, la * up * amp)
			_rot_about(sk, b.RightArm, fwd, ra * up * amp)
			_rot_about(sk, b.LeftForeArm, side, -0.5 - 0.4 * bounce)
			_rot_about(sk, b.RightForeArm, side, -0.5 - 0.4 * bounce)
		"wave":
			var arm: String = "LeftArm" if d.side > 0 else "RightArm"
			var fore: String = "LeftForeArm" if d.side > 0 else "RightForeArm"
			var sg: float = la if d.side > 0 else ra
			_rot_about(sk, b[arm], fwd, sg * (2.5 + 0.2 * sin(half * 2.0)))
			_rot_about(sk, b[fore], fwd, sg * 0.5 * sin(bt))
			var other: String = "RightArm" if d.side > 0 else "LeftArm"
			_rot_about(sk, b[other], side, -0.4 * sin(half))
		"sway":
			_rot_about(sk, b.LeftArm, side, 0.6 * sin(half) * amp)
			_rot_about(sk, b.RightArm, side, -0.6 * sin(half) * amp)
			_rot_about(sk, b.LeftArm, fwd, la * 0.5)
			_rot_about(sk, b.RightArm, fwd, ra * 0.5)
			_rot_about(sk, b.LeftForeArm, side, -0.7)
			_rot_about(sk, b.RightForeArm, side, -0.7)
		"bounce":
			_rot_about(sk, b.LeftArm, fwd, la * (0.9 + 0.3 * bounce))
			_rot_about(sk, b.RightArm, fwd, ra * (0.9 + 0.3 * bounce))
			_rot_about(sk, b.LeftForeArm, side, -1.2)
			_rot_about(sk, b.RightForeArm, side, -1.2)
		"dj":
			_rot_about(sk, b.Head, side, sin(bt) * 0.18)
			_rot_about(sk, b.RightArm, fwd, ra * (2.6 + 0.25 * sin(bt)))
			_rot_about(sk, b.LeftArm, side, -0.9)
			_rot_about(sk, b.LeftForeArm, side, -1.0)
	if not d.fixed:
		d.node.rotation.y = d.yaw0 + sin(_t * 0.23 + ph) * 0.6 + _t * float(d.turn) * 0.2


func _flee_step(d: Dictionary, delta: float) -> void:
	if d.delay > 0.0:
		d.delay -= delta
		return
	if d.path_i >= exit_path.size():
		d.state = "gone"
		d.node.queue_free()
		return
	var p: Vector3 = d.node.position
	var tgt: Vector3 = exit_path[d.path_i]
	if d.path_i == 0:
		tgt += Vector3(0, 0, sin(float(d.phase)) * 0.8) # don't all funnel onto one line
	var to := tgt - p
	var L := to.length()
	var step: float = float(d.speed) * delta
	if L <= step:
		d.node.position = tgt
		d.path_i += 1
	else:
		d.node.position = p + to / L * step
		d.node.rotation.y = lerp_angle(d.node.rotation.y, atan2(to.x, to.z), minf(1.0, delta * 10.0))
