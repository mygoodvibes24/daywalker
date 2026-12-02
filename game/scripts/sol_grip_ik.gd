extends SkeletonModifier3D
## The two-handed grip (round 5, the Blade bar: "two-handed sword work"). Every library sword clip but
## Attack and the hammer swing is one-handed, so for the two-handed weapon types (items/arsenal_data.gd
## "two_hand") this modifier puts Sol's LEFT hand on the weapon's second grip, the "GripL" marker that
## weapon_forge.gd places down the hilt or shaft below the right fist:
##   1. the pull: a one-handed clip swings the right hand wide of the left shoulder's reach, so the
##      right hand is drawn in toward the left shoulder (keeping its turn, so the blade still points
##      where the clip swings it) by as much as the left arm falls short, up to PULL_MAX. The arc
##      tightens toward the body's centre line: what a cut with both hands on the hilt looks like.
##   2. the clavicle swings the left shoulder toward the grip (up to CLAV_MAX) if it is still far;
##   3. a two-bone IK reaches the left hand there and turns it so the left fist's finger tunnel (the
##      build's BladeL socket) wraps the handle. Both elbows keep the clip's own bend plane.
## What is still out of reach after that lets go softly (REACH_SLACK / REACH_FADE) instead of
## straining the arm straight.
##
## Runs LAST on the skeleton (after SwordWrist, which settles the right hand and so the weapon), so the
## grip follows the weapon exactly this frame. sol_modular_anim.gd eases `weight` in while a two-handed
## weapon's move plays, and out for kicks, hits, the draw / sheathe and the relaxed arm.
## Cost: about 12 bone reads and 7 writes per frame while active; nothing at weight 0.

const LEFT := ["LeftArm", "LeftForeArm", "LeftHand"]
const RIGHT := ["RightArm", "RightForeArm", "RightHand"]
const CLAVICLE := "LeftShoulder"
const CLAV_MAX := 0.5 # radians the clavicle may swing to bring the shoulder in reach
const PULL_MAX := 0.32 # metres the right hand may be drawn in toward the left shoulder
const REACH_SLACK := 0.05 # metres short of the grip the left hand still reaches for (it nearly touches)
const REACH_FADE := 0.12 # ... and over this much further it lets go

var weight := 0.0
## The second grip's frame in the RightHand bone's space (+Z along the handle toward the blade).
var grip_off := Transform3D()
var has_grip := false
## The left fist's finger-tunnel frame (BladeL) in the LeftHand bone's space: the frame that must
## coincide with the grip.
var left_tunnel := Transform3D()
## Extra turn of the left fist about the handle (radians): which way the knuckles face.
var roll := 0.0
## Fallback elbow directions (skeleton space, from the shoulder) when the clip's arm is straight.
var pole_l := Vector3(0.6, -0.7, 0.2)
var pole_r := Vector3(-0.6, -0.7, 0.2)
var _l := PackedInt32Array()
var _r := PackedInt32Array()
var _cb := -1
var record := false # smoke test: last_gap after each pass
var last_gap := -1.0 # metres between the left hand's tunnel centre and the grip (-1 off, -2 let go)
var last_pull := 0.0 # metres the right hand was drawn in
var reach_ok := false # the last pass reached the grip (or nearly)


func _process_modification() -> void:
	var sk := get_skeleton()
	if sk == null or weight <= 0.001 or not has_grip:
		if record:
			last_gap = -1.0
		reach_ok = false
		return
	if _l.is_empty():
		for i in 3:
			_l.append(sk.find_bone(LEFT[i]))
			_r.append(sk.find_bone(RIGHT[i]))
		_cb = sk.find_bone(CLAVICLE)
		if -1 in _l or -1 in _r:
			_l.clear()
			weight = 0.0
			return
	var tunnel_inv := Transform3D(Basis(Vector3.BACK, roll), Vector3.ZERO) * left_tunnel.affine_inverse()
	var hr := sk.get_bone_global_pose(_r[2])
	var lu := sk.get_bone_global_pose(_l[0])
	var l_len := lu.origin.distance_to(sk.get_bone_global_pose(_l[1]).origin) \
		+ sk.get_bone_global_pose(_l[1]).origin.distance_to(sk.get_bone_global_pose(_l[2]).origin)
	# 1. the pull: the right hand comes in toward the left shoulder by what the left arm lacks
	var want := hr * grip_off * tunnel_inv
	var lack := lu.origin.distance_to(want.origin) - l_len * 0.93
	last_pull = 0.0
	if lack > 0.0:
		var pull := minf(lack, PULL_MAX) * weight
		var dir := (lu.origin - want.origin).normalized()
		var to := hr.origin + dir * pull
		_two_bone(sk, _r, to, hr.basis, 1.0, pole_r)
		hr = Transform3D(hr.basis, to)
		want = hr * grip_off * tunnel_inv
		last_pull = pull
	var grip := hr * grip_off
	# 2. the clavicle: the left shoulder swings toward the grip if it is still out of reach
	var short := lu.origin.distance_to(want.origin) - l_len * 0.97
	if short > 0.0 and _cb >= 0:
		var gc := sk.get_bone_global_pose(_cb)
		var from_v := lu.origin - gc.origin
		var to_v := want.origin - gc.origin
		var ang := minf(from_v.angle_to(to_v), CLAV_MAX * clampf(short / 0.12, 0.0, 1.0)) * weight
		var axis := from_v.cross(to_v)
		if ang > 0.001 and axis.length() > 1e-5:
			var nc := Basis(axis.normalized(), ang) * gc.basis
			var pc := sk.get_bone_parent(_cb)
			var pcg := sk.get_bone_global_pose(pc) if pc >= 0 else Transform3D()
			sk.set_bone_pose_rotation(_cb, (pcg.basis.orthonormalized().inverse() * nc.orthonormalized()).get_rotation_quaternion())
			lu = sk.get_bone_global_pose(_l[0])
	# 3. the left hand onto the grip, or a soft let-go if it is still too far
	var deficit := lu.origin.distance_to(want.origin) - l_len
	var w := weight * clampf(1.0 - (deficit - REACH_SLACK) / REACH_FADE, 0.0, 1.0)
	reach_ok = w > 0.5 * weight
	if w <= 0.001:
		if record:
			last_gap = -2.0
		return
	var hand := _two_bone(sk, _l, want.origin, want.basis, w, pole_l)
	if record:
		last_gap = (hand * left_tunnel).origin.distance_to(grip.origin)


## A two-bone IK on the chain `b` (upper arm, forearm, hand): the wrist to `goal` (blended from the
## clip's by `w`), the hand turned to `basis` (by `w`), the elbow in the clip's own bend plane. Returns
## the hand's new global transform.
static func _two_bone(sk: Skeleton3D, b: PackedInt32Array, goal_pos: Vector3, basis: Basis, w: float, pole: Vector3) -> Transform3D:
	var gu := sk.get_bone_global_pose(b[0])
	var gl := sk.get_bone_global_pose(b[1])
	var gh := sk.get_bone_global_pose(b[2])
	var a := gu.origin
	var e0 := gl.origin
	var c := gh.origin
	var l1 := a.distance_to(e0)
	var l2 := e0.distance_to(c)
	var goal := c.lerp(goal_pos, w)
	var to_goal := goal - a
	var d := clampf(to_goal.length(), absf(l1 - l2) + 0.01, l1 + l2 - 0.002)
	var n := to_goal.normalized() if to_goal.length() > 1e-4 else (c - a).normalized()
	var cos_a := clampf((l1 * l1 + d * d - l2 * l2) / (2.0 * l1 * d), -1.0, 1.0)
	var m := (e0 - a) - n * (e0 - a).dot(n)
	if m.length() < 0.02:
		m = pole - n * pole.dot(n)
	if m.length() < 1e-4:
		m = Vector3.DOWN - n * -n.y
	m = m.normalized()
	var e := a + n * (l1 * cos_a) + m * (l1 * sqrt(1.0 - cos_a * cos_a))
	var nu := Basis(_arc(e0 - a, e - a)) * gu.basis
	var pu := sk.get_bone_parent(b[0])
	var pg := sk.get_bone_global_pose(pu) if pu >= 0 else Transform3D()
	sk.set_bone_pose_rotation(b[0], (pg.basis.orthonormalized().inverse() * nu.orthonormalized()).get_rotation_quaternion())
	var gu2 := Transform3D(nu, a)
	var gl2 := gu2 * (gu.affine_inverse() * gl)
	var c2 := (gl2 * (gl.affine_inverse() * gh)).origin
	var nl := Basis(_arc(c2 - e, goal - e)) * gl2.basis
	sk.set_bone_pose_rotation(b[1], (nu.orthonormalized().inverse() * nl.orthonormalized()).get_rotation_quaternion())
	var gh2 := Transform3D(nl, e) * (gl.affine_inverse() * gh)
	var q := gh2.basis.orthonormalized().get_rotation_quaternion().slerp(basis.orthonormalized().get_rotation_quaternion(), w)
	sk.set_bone_pose_rotation(b[2], (nl.orthonormalized().inverse() * Basis(q)).get_rotation_quaternion())
	return Transform3D(Basis(q), gh2.origin)


static func _arc(from: Vector3, to: Vector3) -> Quaternion:
	var f := from.normalized()
	var t := to.normalized()
	var cr := f.cross(t)
	var dt := f.dot(t)
	if cr.length() < 1e-6:
		return Quaternion() if dt > 0.0 else Quaternion(Vector3.UP, PI)
	return Quaternion(cr.normalized(), acos(clampf(dt, -1.0, 1.0)))
