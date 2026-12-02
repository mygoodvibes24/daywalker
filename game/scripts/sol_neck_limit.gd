extends SkeletonModifier3D
## Natural neck limits and the calm idle (gear round, the owner's playtest: "that look-around animation
## when he's idle makes his neck move weird"). The look-around fidget clip is gone; two jobs remain:
##
## 1. Limits. Every clip's neck and head rotation (relative to the bone's rest, in its parent's frame)
##    is split into twist (about the bone's own axis: turning the head) and swing (nodding / tilting),
##    and each is clamped to what a neck does: TWIST_MAX and SWING_MAX per bone, so neck + head
##    together turn at most ~50 deg and tilt ~38 deg (the head roll of the retargeted crouch idle read as a cocked, broken neck). The retargeted mocap (CrouchLookAroundBow in
##    particular) sometimes twists the neck one way while the head counter-turns; that read as a
##    broken neck and is the case the limits catch.
## 2. The calm idle. While `idle` (0..1, sol_modular_anim.gd eases it in after IDLE_AFTER s standing
##    still out of combat) is up, a slow breath lifts the chest, the weight shifts hip to hip, and
##    every few seconds the head turns a little (at most LOOK_MAX deg, eased, mostly yaw) to glance
##    about. Additive on top of Idle_02, and inside the limits above.
##
## Order on the skeleton: last (after SwordWrist), so it sees the final pose. Cost: 2-5 bone reads and
## writes per frame.

const BONES := ["neck", "Head"]
const TWIST_MAX := [deg_to_rad(20.0), deg_to_rad(32.0)] # per bone: neck, head
const SWING_MAX := [deg_to_rad(16.0), deg_to_rad(22.0)]
const LOOK_MAX := 16.0 # deg: the idle glance (split 40/60 over neck and head)
const BREATH_PERIOD := 4.6 # s
const SHIFT_PERIOD := 11.0 # s: hip to hip and back

var idle := 0.0 # 0..1, set by sol_modular_anim.gd
var dt := 1.0 / 60.0
var limit := true
var record := false # smoke test: last_max_twist / last_max_swing (deg) after the clamp
var last_max_twist := 0.0
var last_max_swing := 0.0
var raw_max_twist := 0.0 # before the clamp (diagnostics)

var _ids := PackedInt32Array()
var _rest: Array[Quaternion] = []
var _axis: Array[Vector3] = [] # the bone's own axis in its parent's frame (toward the child)
var _hips := -1
var _spine := -1
var _t := 0.0
var _look := 0.0 # current glance yaw (rad), eased toward _look_to
var _look_to := 0.0
var _look_pitch := 0.0
var _look_pitch_to := 0.0
var _next_look := 3.0
var _ok := false
var _tried := false


func _init_bones(sk: Skeleton3D) -> bool:
	_tried = true
	for i in BONES.size():
		var b := sk.find_bone(BONES[i])
		if b < 0:
			return false
		_ids.append(b)
		var r := sk.get_bone_rest(b)
		_rest.append(r.basis.get_rotation_quaternion())
		# the bone's own axis: toward its first child (Head from neck, HeadTop_End from Head), else +Y
		var ax := Vector3.UP
		var kids := sk.get_bone_children(b)
		if kids.size() > 0:
			var o := sk.get_bone_rest(kids[0]).origin
			if o.length() > 0.0001:
				ax = o.normalized()
		_axis.append(ax) # in the bone's own rest frame
	_hips = sk.find_bone("Hips")
	_spine = sk.find_bone("Spine01") if sk.find_bone("Spine01") >= 0 else sk.find_bone("Spine")
	return true


## Split a rotation into swing * twist about `axis` (unit).
static func _swing_twist(q: Quaternion, axis: Vector3) -> Array:
	var p := Vector3(q.x, q.y, q.z).project(axis)
	var twist := Quaternion(p.x, p.y, p.z, q.w)
	if twist.length_squared() < 1e-9:
		twist = Quaternion.IDENTITY
	else:
		twist = twist.normalized()
	var swing := q * twist.inverse()
	return [swing, twist]


static func _clamp_angle(q: Quaternion, max_a: float) -> Quaternion:
	if q.w < 0.0:
		q = -q
	var a := q.get_angle()
	if a <= max_a or a < 1e-5:
		return q
	return Quaternion(q.get_axis().normalized(), max_a)


func _process_modification() -> void:
	var sk := get_skeleton()
	if sk == null:
		return
	if not _tried:
		_ok = _init_bones(sk)
	if not _ok:
		return
	_t += dt
	var k := smoothstep(0.0, 1.0, idle)
	# the calm idle: breath, weight shift, the occasional glance
	if k > 0.001:
		if _spine >= 0:
			var br := sin(_t * TAU / BREATH_PERIOD)
			var sp := sk.get_bone_pose_rotation(_spine)
			sk.set_bone_pose_rotation(_spine, sp * Quaternion(Vector3.RIGHT, deg_to_rad(-1.4) * br * k))
		if _hips >= 0:
			var sh := sin(_t * TAU / SHIFT_PERIOD)
			var hp := sk.get_bone_pose_position(_hips)
			var hr := sk.get_bone_pose_rotation(_hips)
			# skeleton space and hips space agree closely enough for a 1.5 cm sway
			sk.set_bone_pose_position(_hips, hp + Vector3(sh * 0.015 * k, -absf(sh) * 0.004 * k, 0.0))
			sk.set_bone_pose_rotation(_hips, Quaternion(Vector3.FORWARD, deg_to_rad(1.2) * sh * k) * hr)
		_next_look -= dt
		if _next_look <= 0.0:
			# glance: left, right, or back to centre; a small pitch with it
			if absf(_look_to) > 0.01:
				_look_to = 0.0
				_look_pitch_to = 0.0
				_next_look = randf_range(3.5, 6.0)
			else:
				_look_to = deg_to_rad(randf_range(8.0, LOOK_MAX)) * (1.0 if randf() < 0.5 else -1.0)
				_look_pitch_to = deg_to_rad(randf_range(-4.0, 3.0))
				_next_look = randf_range(2.2, 3.6)
	else:
		_look_to = 0.0
		_look_pitch_to = 0.0
		_next_look = 3.0
	# critically damped-ish ease toward the glance (about a second to turn)
	var e := 1.0 - exp(-dt * 2.4)
	_look = lerpf(_look, _look_to, e)
	_look_pitch = lerpf(_look_pitch, _look_pitch_to, e)
	var mt := 0.0
	var ms := 0.0
	var raw := 0.0
	for i in _ids.size():
		var b := _ids[i]
		var rest: Quaternion = _rest[i]
		var pose := sk.get_bone_pose_rotation(b)
		var delta := rest.inverse() * pose # the turn from rest, in the bone's rest frame
		var ax: Vector3 = _axis[i]
		if absf(_look) > 0.0001 or absf(_look_pitch) > 0.0001:
			var share := 0.4 if i == 0 else 0.6
			delta = delta * Quaternion(ax, _look * share * k) * Quaternion(ax.cross(Vector3.FORWARD).normalized() if absf(ax.dot(Vector3.FORWARD)) < 0.95 else Vector3.RIGHT, _look_pitch * share * k)
		var st := _swing_twist(delta, ax)
		var tw: Quaternion = st[1]
		var sw: Quaternion = st[0]
		raw = maxf(raw, rad_to_deg(_clamp_angle(tw, PI).get_angle()))
		if limit:
			tw = _clamp_angle(tw, TWIST_MAX[i])
			sw = _clamp_angle(sw, SWING_MAX[i])
			delta = sw * tw
		sk.set_bone_pose_rotation(b, (rest * delta).normalized())
		if record:
			mt = maxf(mt, rad_to_deg((tw if tw.w >= 0.0 else -tw).get_angle()))
			ms = maxf(ms, rad_to_deg((sw if sw.w >= 0.0 else -sw).get_angle()))
	if record:
		last_max_twist = mt
		last_max_swing = ms
		raw_max_twist = maxf(raw_max_twist, raw)
