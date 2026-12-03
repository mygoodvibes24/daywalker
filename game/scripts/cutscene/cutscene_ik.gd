extends SkeletonModifier3D
## Cutscene arm IK: an analytic two-bone solve per arm (the same solve as sol_draw_ik.gd's draw reach)
## that pulls each hand to a world-space target, plus a little chest / head bend. A cutscene
## (cutscene/hunt_cutscene.gd, later boss intros) adds it as the LAST modifier on Sol's skeleton and
## drives the public fields every frame; at weight 0 it costs nothing.
##
##   arms["L"] / arms["R"]: {weight 0..1, target: Transform3D (global; origin = wrist), pole: Vector3
##   (skeleton space, from the shoulder: where the elbow points), orient 0..1 (how much of the hand's
##   rotation follows target.basis)}
##   chest_pitch / head_pitch: radians forward (positive looks down), added on top of the clip.

const BONES := {"L": ["LeftArm", "LeftForeArm", "LeftHand"], "R": ["RightArm", "RightForeArm", "RightHand"]}
const SPINE := ["Spine02", "Spine01", "Spine"] # bottom to top: the lean is shared out over all three
const HEAD := "Head"

var arms := {
	"L": {"weight": 0.0, "target": Transform3D(), "pole": Vector3(0.6, -0.4, -0.3), "orient": 0.0},
	"R": {"weight": 0.0, "target": Transform3D(), "pole": Vector3(-0.6, -0.4, -0.3), "orient": 0.0},
}
var chest_pitch := 0.0
var head_pitch := 0.0
var head_yaw := 0.0
var solves := 0 # tests: arm solves run
var _ids := {}
var _spine := PackedInt32Array()
var _head := -1


func _ensure(sk: Skeleton3D) -> bool:
	if not _ids.is_empty():
		return true
	for side in BONES:
		var ids := PackedInt32Array()
		for n in BONES[side]:
			ids.append(sk.find_bone(n))
		if ids.has(-1):
			return false
		_ids[side] = ids
	for n in SPINE:
		var b := sk.find_bone(n)
		if b >= 0:
			_spine.append(b)
	_head = sk.find_bone(HEAD)
	return true


func _process_modification() -> void:
	var sk := get_skeleton()
	if sk == null or not _ensure(sk):
		return
	if absf(chest_pitch) > 0.0005:
		for b in _spine:
			_bend(sk, b, chest_pitch / float(_spine.size()), 0.0)
	if (absf(head_pitch) > 0.0005 or absf(head_yaw) > 0.0005) and _head >= 0:
		_bend(sk, _head, head_pitch, head_yaw)
	for side in arms:
		var a: Dictionary = arms[side]
		if float(a.weight) > 0.001:
			_solve(sk, _ids[side], a)
			solves += 1


## Turn a bone about the skeleton's side (X) axis and up (Y) axis, in skeleton space.
func _bend(sk: Skeleton3D, b: int, pitch: float, yaw: float) -> void:
	var g := sk.get_bone_global_pose(b)
	var nb := Basis(Vector3.UP, yaw) * Basis(Vector3.RIGHT, pitch) * g.basis
	var p := sk.get_bone_parent(b)
	var pg := sk.get_bone_global_pose(p) if p >= 0 else Transform3D()
	sk.set_bone_pose_rotation(b, (pg.basis.orthonormalized().inverse() * nb.orthonormalized()).get_rotation_quaternion())


func _solve(sk: Skeleton3D, ids: PackedInt32Array, a: Dictionary) -> void:
	var ub := ids[0]
	var lb := ids[1]
	var hb := ids[2]
	var weight := clampf(float(a.weight), 0.0, 1.0)
	var t_sk: Transform3D = sk.global_transform.affine_inverse() * (a.target as Transform3D)
	var pole: Vector3 = a.pole
	var gu := sk.get_bone_global_pose(ub)
	var gl := sk.get_bone_global_pose(lb)
	var gh := sk.get_bone_global_pose(hb)
	var p0 := gu.origin
	var p1 := gl.origin
	var p2 := gh.origin
	var l1 := p0.distance_to(p1)
	var l2 := p1.distance_to(p2)
	var goal := p2.lerp(t_sk.origin, weight)
	var to_goal := goal - p0
	var d := clampf(to_goal.length(), absf(l1 - l2) + 0.01, l1 + l2 - 0.005)
	var n := to_goal.normalized() if to_goal.length() > 1e-4 else (p2 - p0).normalized()
	var cos_a := clampf((l1 * l1 + d * d - l2 * l2) / (2.0 * l1 * d), -1.0, 1.0)
	var m := pole - n * pole.dot(n)
	if m.length() < 1e-4:
		m = Vector3.UP - n * n.y
	m = m.normalized()
	var e := p0 + n * (l1 * cos_a) + m * (l1 * sqrt(1.0 - cos_a * cos_a))
	var nu := Basis(_arc(p1 - p0, e - p0)) * gu.basis
	var pu := sk.get_bone_parent(ub)
	var pg := sk.get_bone_global_pose(pu) if pu >= 0 else Transform3D()
	sk.set_bone_pose_rotation(ub, (pg.basis.orthonormalized().inverse() * nu.orthonormalized()).get_rotation_quaternion())
	var gu2 := Transform3D(nu, p0)
	var gl2 := gu2 * (gu.affine_inverse() * gl)
	var c2 := (gl2 * (gl.affine_inverse() * gh)).origin
	var nl := Basis(_arc(c2 - e, goal - e)) * gl2.basis
	sk.set_bone_pose_rotation(lb, (nu.orthonormalized().inverse() * nl.orthonormalized()).get_rotation_quaternion())
	var orient := float(a.get("orient", 0.0))
	if orient > 0.001:
		var gh2 := Transform3D(nl, e) * (gl.affine_inverse() * gh)
		var want := gh2.basis.orthonormalized().get_rotation_quaternion().slerp(t_sk.basis.orthonormalized().get_rotation_quaternion(), orient * weight)
		sk.set_bone_pose_rotation(hb, (nl.orthonormalized().inverse() * Basis(want)).get_rotation_quaternion())


static func _arc(from: Vector3, to: Vector3) -> Quaternion:
	var f := from.normalized()
	var t := to.normalized()
	var cr := f.cross(t)
	var dt := f.dot(t)
	if cr.length() < 1e-6:
		return Quaternion() if dt > 0.0 else Quaternion(Vector3.UP, PI)
	return Quaternion(cr.normalized(), acos(clampf(dt, -1.0, 1.0)))
