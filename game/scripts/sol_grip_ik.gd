extends SkeletonModifier3D
## The two-handed grip (round 5, the Blade bar: "two-handed sword work"). Every library sword clip is
## one-handed, so for the two-handed weapon types (items/arsenal_data.gd "two_hand") this modifier puts
## Sol's LEFT hand on the weapon's second grip, the "GripL" marker that weapon_forge.gd places down the
## hilt or shaft below the right fist. A two-bone IK on the left arm (LeftArm, LeftForeArm, LeftHand)
## reaches the hand there and turns it so the left fist's finger tunnel (the build's BladeL socket)
## wraps the handle. The elbow keeps the clip's own bend plane, so the arm still reads as the clip.
##
## Runs LAST on the skeleton (after SwordWrist, which settles the right hand and so the weapon), so the
## grip follows the weapon exactly this frame. sol_modular_anim.gd eases `weight` in while a two-handed
## weapon is drawn and fighting, and out for kicks, hits, the draw / sheathe and the relaxed arm.
## Cost: 4 bone reads and 3 writes per frame while active; nothing at weight 0.

const UPPER := "LeftArm"
const LOWER := "LeftForeArm"
const HAND := "LeftHand"
const RIGHT_HAND := "RightHand"

var weight := 0.0
## The second grip's frame in the RightHand bone's space (+Z along the handle toward the blade).
var grip_off := Transform3D()
var has_grip := false
## The left fist's finger-tunnel frame (BladeL) in the LeftHand bone's space: the frame that must
## coincide with the grip.
var left_tunnel := Transform3D()
## Extra turn of the left fist about the handle (radians): which way the knuckles face.
var roll := 0.0
## Fallback elbow direction (skeleton space, from the shoulder) when the clip's arm is straight.
var pole := Vector3(0.6, -0.7, 0.2)
var _ub := -1
var _lb := -1
var _hb := -1
var _rh := -1
var record := false # smoke test: last_gap after each pass
var last_gap := -1.0 # metres between the left hand's tunnel centre and the grip


func _process_modification() -> void:
	var sk := get_skeleton()
	if sk == null or weight <= 0.001 or not has_grip:
		if record:
			last_gap = -1.0
		return
	if _ub < 0:
		_ub = sk.find_bone(UPPER)
		_lb = sk.find_bone(LOWER)
		_hb = sk.find_bone(HAND)
		_rh = sk.find_bone(RIGHT_HAND)
		if _ub < 0 or _lb < 0 or _hb < 0 or _rh < 0:
			weight = 0.0
			return
	var grip := sk.get_bone_global_pose(_rh) * grip_off
	var want := grip * Transform3D(Basis(Vector3.BACK, roll), Vector3.ZERO) * left_tunnel.affine_inverse()
	var gu := sk.get_bone_global_pose(_ub)
	var gl := sk.get_bone_global_pose(_lb)
	var gh := sk.get_bone_global_pose(_hb)
	var a := gu.origin
	var b := gl.origin
	var c := gh.origin
	var l1 := a.distance_to(b)
	var l2 := b.distance_to(c)
	var goal := c.lerp(want.origin, weight)
	var to_goal := goal - a
	var d := clampf(to_goal.length(), absf(l1 - l2) + 0.01, l1 + l2 - 0.002)
	var n := to_goal.normalized() if to_goal.length() > 1e-4 else (c - a).normalized()
	var cos_a := clampf((l1 * l1 + d * d - l2 * l2) / (2.0 * l1 * d), -1.0, 1.0)
	# the elbow stays in the clip's own bend plane (the elbow's offset from the shoulder-wrist line)
	var m := (b - a) - n * (b - a).dot(n)
	if m.length() < 0.02:
		m = pole - n * pole.dot(n)
	if m.length() < 1e-4:
		m = Vector3.DOWN - n * -n.y
	m = m.normalized()
	var e := a + n * (l1 * cos_a) + m * (l1 * sqrt(1.0 - cos_a * cos_a))
	var nu := Basis(_arc(b - a, e - a)) * gu.basis
	var pu := sk.get_bone_parent(_ub)
	var pg := sk.get_bone_global_pose(pu) if pu >= 0 else Transform3D()
	sk.set_bone_pose_rotation(_ub, (pg.basis.orthonormalized().inverse() * nu.orthonormalized()).get_rotation_quaternion())
	var gu2 := Transform3D(nu, a)
	var gl2 := gu2 * (gu.affine_inverse() * gl)
	var c2 := (gl2 * (gl.affine_inverse() * gh)).origin
	var nl := Basis(_arc(c2 - e, goal - e)) * gl2.basis
	sk.set_bone_pose_rotation(_lb, (nu.orthonormalized().inverse() * nl.orthonormalized()).get_rotation_quaternion())
	# the fist closes around the handle: the hand turns onto the grip frame
	var gh2 := Transform3D(nl, e) * (gl.affine_inverse() * gh)
	var q := gh2.basis.orthonormalized().get_rotation_quaternion().slerp(want.basis.orthonormalized().get_rotation_quaternion(), weight)
	sk.set_bone_pose_rotation(_hb, (nl.orthonormalized().inverse() * Basis(q)).get_rotation_quaternion())
	if record:
		var hand_now := Transform3D(Basis(q), gh2.origin)
		last_gap = (hand_now * left_tunnel).origin.distance_to(grip.origin)


static func _arc(from: Vector3, to: Vector3) -> Quaternion:
	var f := from.normalized()
	var t := to.normalized()
	var cr := f.cross(t)
	var dt := f.dot(t)
	if cr.length() < 1e-6:
		return Quaternion() if dt > 0.0 else Quaternion(Vector3.UP, PI)
	return Quaternion(cr.normalized(), acos(clampf(dt, -1.0, 1.0)))
