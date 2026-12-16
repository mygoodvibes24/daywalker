extends RefCounted
## SMOOTHER GAMEPLAY (the owner: "I'm not liking how the enemies' animations when they're idling. I don't
## like how they hand is folded upwards"). The street enemies' idle clip is Sol's sword-ready idle
## retargeted onto their T-pose rigs (tools/build_enemy_anims.gd), so every one of them stood with the
## forearms cocked up and the hands raised, as if gripping a blade that isn't there.
##
## This layer runs after the clip each frame (enemy.gd _process) and, eased in while the idle plays:
##  - lets the arms hang: each arm bone is aimed (shortest arc, in skeleton space) at a relaxed
##    direction (the upper arm down and a little out, the forearm down with a soft elbow, the hand
##    following the forearm), per type: the vampire's long arms hang close and still, the Hollow
##    (a street tough) carries his a little wider and looser, the changed wolf's hang heavy and
##    forward from a hunched back;
##  - breathes (chest rise, shoulders), shifts the weight (a slow hips roll the spine counters) and
##    now and then turns the head (a glance aside, back to the hunter);
##  - always (any clip but death and the special attacks): turns the neck and head toward a look target
##    (enemy.gd sets look_yaw, e.g. at Sol while it paces round him), so the body can face its path.
## Per enemy a seed varies the arm spread, the rhythm and the glance timing, so a pack never moves in step.

const ARM := {
	# upper arm dir (x: out, y: down, z: forward), forearm dir, hand dir; breath and sway amounts
	"vampire": {"up": Vector3(0.16, -1.0, 0.05), "fore": Vector3(0.06, -1.0, 0.22), "hand": Vector3(0.02, -1.0, 0.3),
		"hunch": 0.06, "chin": 0.1, "breath": 0.012, "sway": 0.025, "glance": 0.45},
	"civilian": {"up": Vector3(0.24, -1.0, 0.08), "fore": Vector3(0.1, -1.0, 0.3), "hand": Vector3(0.05, -1.0, 0.38),
		"hunch": 0.04, "chin": 0.02, "breath": 0.016, "sway": 0.04, "glance": 0.6},
	"werewolf": {"up": Vector3(0.3, -1.0, 0.35), "fore": Vector3(0.12, -1.0, 0.55), "hand": Vector3(0.05, -1.0, 0.6),
		"hunch": 0.22, "chin": -0.18, "breath": 0.035, "sway": 0.03, "glance": 0.35},
}

var skel: Skeleton3D
var kind := "vampire"
var b := {} # bone name -> index
var aim := {} # bone index -> its pointing axis in its own space (toward the child)
var t := 0.0
var seed_t := 0.0
var spread := 1.0
var idle_w := 0.0 # eased weight of the relaxed arms / breathing / weight shift
var look_w := 0.0 # eased weight of the head look
var look_yaw := 0.0 # radians, relative to the body (set by enemy.gd; 0 = straight ahead)
var want_look := false
var _glance := 0.0
var _glance_to := 0.0
var _glance_t := 2.0


func setup(sk: Skeleton3D, model_name: String, seed_v: int) -> bool:
	skel = sk
	kind = model_name if ARM.has(model_name) else "vampire"
	for n in ["Hips", "Spine02", "Spine01", "Spine", "neck", "Head", "LeftShoulder", "LeftArm", "LeftForeArm", "LeftHand",
			"RightShoulder", "RightArm", "RightForeArm", "RightHand"]:
		var i := sk.find_bone(n)
		if i < 0:
			return false
		b[n] = i
	for pair in [["LeftArm", "LeftForeArm"], ["LeftForeArm", "LeftHand"], ["RightArm", "RightForeArm"], ["RightForeArm", "RightHand"]]:
		aim[b[pair[0]]] = sk.get_bone_rest(b[pair[1]]).origin.normalized()
	# the hand points along its first child (a finger / the hand end), else along the forearm
	for h in ["LeftHand", "RightHand"]:
		var kids := sk.get_bone_children(b[h])
		aim[b[h]] = sk.get_bone_rest(kids[0]).origin.normalized() if kids.size() > 0 else aim[b[h.replace("Hand", "ForeArm")]]
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_v
	seed_t = rng.randf() * 100.0
	spread = rng.randf_range(0.8, 1.25)
	_glance_t = rng.randf_range(1.5, 4.0)
	return true


static func _global(sk: Skeleton3D, i: int) -> Basis:
	return sk.get_bone_global_pose(i).basis.orthonormalized()


## Set bone i's local rotation so its global basis becomes `g` (parent global basis `pg`), mixed with
## the clip's own by w.
func _set_global(i: int, pg: Basis, g: Basis, w: float) -> Basis:
	var local := Quaternion((pg.inverse() * g).orthonormalized())
	var cur := skel.get_bone_pose_rotation(i)
	var q := cur.slerp(local, clampf(w, 0.0, 1.0))
	skel.set_bone_pose_rotation(i, q)
	return (pg * Basis(q)).orthonormalized()


## Aim bone i (parent global basis pg, own global basis g) so its axis points along `dir` (skeleton space).
func _aim(i: int, pg: Basis, g: Basis, dir: Vector3, w: float) -> Basis:
	var cur: Vector3 = (g * aim[i]).normalized()
	var to := dir.normalized()
	if cur.dot(to) > 0.99999:
		return g
	var axis := cur.cross(to)
	var ang := cur.angle_to(to)
	if axis.length() < 1e-5:
		return g
	var turned := Basis(axis.normalized(), ang) * g
	return _set_global(i, pg, turned, w)


func _arm(side: String, sgn: float, a: Dictionary, w: float, breath: float) -> void:
	var sh := b[side + "Shoulder"] as int
	var pg := _global(skel, sh)
	var up: Vector3 = a.up
	var fore: Vector3 = a.fore
	var hand: Vector3 = a.hand
	var out := Vector3(sgn * spread, 1.0, 1.0)
	var ui := b[side + "Arm"] as int
	var g_up := (pg * Basis(skel.get_bone_pose_rotation(ui))).orthonormalized()
	g_up = _aim(ui, pg, g_up, up * out + Vector3(0, 0, breath * 0.6), w)
	var fi := b[side + "ForeArm"] as int
	var g_fore := (g_up * Basis(skel.get_bone_pose_rotation(fi))).orthonormalized()
	g_fore = _aim(fi, g_up, g_fore, fore * out + Vector3(0, 0, breath), w)
	var hi := b[side + "Hand"] as int
	var g_hand := (g_fore * Basis(skel.get_bone_pose_rotation(hi))).orthonormalized()
	_aim(hi, g_fore, g_hand, hand * out, w * 0.85)


## Rotate bone i about the skeleton's axis `axis` by `ang` (on top of its current pose).
func _turn(i: int, axis: Vector3, ang: float) -> void:
	if absf(ang) < 1e-5:
		return
	var p := skel.get_bone_parent(i)
	var pg := _global(skel, p) if p >= 0 else Basis()
	var g := (pg * Basis(skel.get_bone_pose_rotation(i))).orthonormalized()
	_set_global(i, pg, Basis(axis, ang) * g, 1.0)


## Per frame, after the clip: `idle` while the idle clip plays (the relaxed arms and the life in it).
func apply(delta: float, idle: bool, allow_look: bool) -> void:
	t += delta
	idle_w = move_toward(idle_w, 1.0 if idle else 0.0, delta * (4.0 if idle else 8.0))
	look_w = move_toward(look_w, 1.0 if (want_look and allow_look) else 0.0, delta * 3.0)
	var a: Dictionary = ARM[kind]
	var tt := t + seed_t
	# the glance: every few seconds a look aside, then back
	_glance_t -= delta
	if _glance_t <= 0.0:
		if absf(_glance_to) > 0.01:
			_glance_to = 0.0
			_glance_t = randf_range(2.5, 5.5)
		else:
			_glance_to = randf_range(0.5, 1.0) * float(a.glance) * (1.0 if randf() < 0.5 else -1.0)
			_glance_t = randf_range(0.8, 1.6)
	_glance = lerpf(_glance, _glance_to, minf(delta * 3.0, 1.0))
	if idle_w > 0.001:
		var w := idle_w
		var breath := sin(tt * (2.3 if kind == "werewolf" else 1.6)) * float(a.breath)
		var sway := sin(tt * 0.45) * float(a.sway)
		# the weight shift: a slow roll of the trunk over the planted legs (the hips stay put, so the feet
		# do), the chest rising with the breath
		_turn(b.Spine02, Vector3.FORWARD, sway * w)
		_turn(b.Spine, Vector3.FORWARD, -sway * 0.5 * w)
		_turn(b.Spine01, Vector3.RIGHT, (float(a.hunch) + breath) * w)
		_turn(b.Spine, Vector3.RIGHT, (-breath * 0.6) * w)
		_arm("Left", 1.0, a, w, breath)
		_arm("Right", -1.0, a, w, breath)
		_turn(b.Head, Vector3.RIGHT, (float(a.chin) - breath * 0.5) * w)
	var yaw := clampf(look_yaw, -1.1, 1.1) * look_w + _glance * idle_w * (1.0 - look_w * 0.7)
	if absf(yaw) > 0.001:
		_turn(b.neck, Vector3.UP, yaw * 0.4)
		_turn(b.Head, Vector3.UP, yaw * 0.6)
