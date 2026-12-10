class_name Captive
extends Node3D
## The captive at a micro-POI (micro_poi.gd "captive"), gear round. The owner: the old figure (a capsule
## and a sphere) "isn't good enough". Now it is the textured civilian (assets/characters/civilian,
## the dock worker) on his knees against a post, wrists bound behind it, a rope across the chest, a gag.
##
##   bound    CaptivePose (below) holds a kneeling pose built bone by bone from the rest skeleton, with
##            a fearful idle on top: quick shallow breaths, a tremble, glances over the shoulders, a
##            tug at the ropes every few seconds, and a flinch toward Sol when he comes close.
##   rescue   free(): the ropes and the gag drop, he sags, gets up (the pose eases into the clip
##            idle), turns to Sol for a beat, then runs off down the street (the run clip) and fades.
## One skinned mesh (the shared civilian scene), a few rope primitives without shadows.

const NpcLook = preload("res://scripts/world/npc_look.gd")
const U = preload("res://scripts/util.gd")
const SCENE := "res://assets/characters/civilian/civilian_anim.scn"
const POST := Vector3(0, 0, -0.32) # the post behind him (micro_poi.gd places it)

var model: Node3D
var skel: Skeleton3D
var anim: AnimationPlayer
var pose: CaptivePose
var ropes: Array[Node3D] = []
var player_ref: Node3D # Sol, for the flinch and the thanks
var state := "bound" # bound, rising, thanks, fleeing, gone
var _t := 0.0
static var _scene: PackedScene


func _ready() -> void:
	if _scene == null and ResourceLoader.exists(SCENE):
		_scene = load(SCENE)
	if _scene == null:
		return
	model = _scene.instantiate()
	add_child(model)
	NpcLook.apply(model, NpcLook.look_for("captive")) # QA4 #8: not Amos's twin
	load("res://scripts/face_anim.gd").attach(model, "civilian", "captive")
	for mi in model.find_children("*", "MeshInstance3D", true, false):
		var g := mi as MeshInstance3D
		g.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		g.visibility_range_end = 70.0
		g.visibility_range_end_margin = 6.0
	skel = model.find_children("*", "Skeleton3D", true, false)[0]
	anim = model.find_child("AnimationPlayer", true, false)
	if anim != null and anim.has_animation("idle"):
		anim.play("idle")
	pose = CaptivePose.new()
	pose.name = "CaptivePose"
	skel.add_child(pose)
	pose.setup(skel)
	_build_ropes()


func _build_ropes() -> void:
	var rope := U.mat(Color(0.42, 0.33, 0.2), 0.95)
	var cloth := U.mat(Color(0.75, 0.72, 0.66), 0.9)
	# coils on the post at wrist height and around the chest
	for y in [0.42, 0.5, pose.chest_y() - 0.03, pose.chest_y() + 0.04]:
		var t := TorusMesh.new()
		t.inner_radius = 0.085
		t.outer_radius = 0.11
		t.rings = 14
		t.ring_segments = 6
		ropes.append(_part(self, t, rope, Transform3D(Basis(), POST + Vector3(0, y, 0))))
	# the chest loop: a flattened ring through the post and round his chest
	var chest := TorusMesh.new()
	chest.inner_radius = 0.165
	chest.outer_radius = 0.19
	chest.rings = 22
	chest.ring_segments = 6
	ropes.append(_part(self, chest, rope, Transform3D(Basis().scaled(Vector3(1.05, 1.0, 1.45)), Vector3(0, pose.chest_y(), -0.17))))
	# wrist bindings and the gag ride the bones
	for side in ["LeftHand", "RightHand"]:
		var att := _att(side)
		var w := TorusMesh.new()
		w.inner_radius = 0.035
		w.outer_radius = 0.052
		w.rings = 10
		w.ring_segments = 5
		ropes.append(_part(att, w, rope, Transform3D(Basis(Vector3.RIGHT, PI * 0.5), Vector3(0, 0.02, 0))))
	# the slack between his bound wrists and the post
	var tail := U.cyl(0.014, 0.014, 0.3)
	ropes.append(_part(self, tail, rope, Transform3D(Basis(Vector3.RIGHT, 1.1), POST + Vector3(0, 0.36, 0.13))))
	var head := _att("Head")
	var gag := TorusMesh.new()
	gag.inner_radius = 0.07
	gag.outer_radius = 0.088
	gag.rings = 16
	gag.ring_segments = 6
	var hb := skel.find_bone("Head")
	var hi := skel.get_bone_global_rest(hb).affine_inverse()
	var mouth := skel.get_bone_global_rest(hb).origin + Vector3(0, 0.06, 0.03)
	ropes.append(_part(head, gag, cloth, hi * Transform3D(Basis().scaled(Vector3(1.0, 0.7, 1.12)).rotated(Vector3.RIGHT, -0.12), mouth)))


func _att(bone: String) -> BoneAttachment3D:
	var a := BoneAttachment3D.new()
	a.bone_name = bone
	skel.add_child(a)
	return a


func _part(parent: Node3D, mesh: Mesh, mat: Material, xf: Transform3D) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = mat
	mi.transform = xf
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.visibility_range_end = 60.0
	parent.add_child(mi)
	return mi


func _process(delta: float) -> void:
	if pose == null:
		return
	_t += delta
	var sol_local := Vector3.ZERO
	var near := 99.0
	if player_ref != null and is_instance_valid(player_ref):
		sol_local = to_local(player_ref.global_position)
		near = Vector2(sol_local.x, sol_local.z).length()
	pose.dt = delta
	match state:
		"bound":
			pose.fear = 1.0
			pose.watch = sol_local if near < 7.0 else Vector3.ZERO
		"rising":
			pose.amount = move_toward(pose.amount, 0.0, delta * 1.2)
			pose.watch = sol_local
			if pose.amount <= 0.0:
				state = "thanks"
				_t = 0.0
		"thanks":
			# face Sol a moment
			if near < 30.0:
				var want := atan2(sol_local.x, sol_local.z)
				model.rotation.y = lerp_angle(model.rotation.y, want, minf(delta * 5.0, 1.0))
			if _t > 1.3:
				state = "fleeing"
				_t = 0.0
				if anim != null and anim.has_animation("run"):
					anim.play("run", 0.25)
				# run away from Sol
				model.rotation.y = atan2(-sol_local.x, -sol_local.z) if near < 30.0 else model.rotation.y
		"fleeing":
			var fwd := Vector3(sin(model.rotation.y), 0, cos(model.rotation.y))
			model.position += fwd * 5.5 * delta
			if _t > 2.2:
				state = "gone"
				model.visible = false


## Cut loose: the ropes fall, he stands, thanks Sol and runs.
func free_captive(sol: Node3D) -> void:
	if state != "bound":
		return
	player_ref = sol
	state = "rising"
	pose.fear = 0.4
	for r in ropes:
		if not is_instance_valid(r):
			continue
		var tw := r.create_tween()
		var gp := r.global_position
		r.top_level = true
		r.global_position = gp
		tw.tween_property(r, "global_position:y", 0.03, 0.35 + randf() * 0.2).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
		tw.tween_interval(3.0)
		tw.tween_callback(r.hide)


# ======================================================================== the pose
## The kneeling, bound pose and the fearful idle, as a skeleton modifier over the clip idle. Bones are
## aimed in skeleton space (each bone's rest direction turned onto a target direction), walking the
## chain from the hips, then written back as local rotations blended by `amount`.
class CaptivePose extends SkeletonModifier3D:
	var amount := 1.0
	var fear := 1.0
	var watch := Vector3.ZERO # Sol in model space (0 = nobody close)
	var dt := 1.0 / 60.0
	var sk: Skeleton3D
	var ids := {}
	var rest_g: Array[Transform3D] = []
	var parent: PackedInt32Array
	var order: PackedInt32Array
	var t := 0.0
	var glance := 0.0
	var glance_to := 0.0
	var next_glance := 1.0
	var tug := 0.0
	var next_tug := 3.0
	var flinch := 0.0
	var _was_near := false
	var _rng := RandomNumberGenerator.new()

	func setup(s: Skeleton3D) -> void:
		sk = s
		_rng.randomize()
		t = _rng.randf() * 10.0
		for i in sk.get_bone_count():
			ids[sk.get_bone_name(i)] = i
			rest_g.append(sk.get_bone_global_rest(i))
			parent.append(sk.get_bone_parent(i))
		order = PackedInt32Array(range(sk.get_bone_count())) # parents come first in this rig

	func _b(n: String) -> int:
		return int(ids.get(n, -1))

	func _len(a: String, b: String) -> float:
		if _b(a) < 0 or _b(b) < 0:
			return 0.4
		return rest_g[_b(a)].origin.distance_to(rest_g[_b(b)].origin)

	func chest_y() -> float:
		return _hip_y() + 0.3

	func _hip_y() -> float:
		var thigh := _len("LeftUpLeg", "LeftLeg")
		return 0.1 + thigh * 0.78 + 0.06

	## The pose, as target directions in skeleton space for each bone (toward its child).
	func _targets() -> Dictionary:
		var br := sin(t * TAU / 1.6) # quick shallow breaths
		var trem := sin(t * 41.0) * 0.006 + sin(t * 29.0) * 0.004
		var tg := tug
		var d := {}
		d["LeftUpLeg"] = Vector3(0.12, -0.78, 0.6)
		d["RightUpLeg"] = Vector3(-0.12, -0.78, 0.6)
		d["LeftLeg"] = Vector3(0.02, -0.08, -1.0)
		d["RightLeg"] = Vector3(-0.02, -0.08, -1.0)
		d["LeftFoot"] = Vector3(0.0, -0.25, -1.0)
		d["RightFoot"] = Vector3(0.0, -0.25, -1.0)
		var lean := 0.22 + br * 0.02 + tg * 0.12 - flinch * 0.1
		d["Spine02"] = Vector3(0, 1, lean * 0.6)
		d["Spine01"] = Vector3(0, 1, lean * 0.8)
		d["Spine"] = Vector3(trem, 1, lean)
		# the head: bowed, glancing over a shoulder, snapping toward Sol when he comes close
		var look := glance
		var lift := 0.0
		if watch != Vector3.ZERO:
			look = clampf(atan2(watch.x, watch.z), -1.0, 1.0)
			lift = 0.2
		var hz := cos(look) * (0.75 - lift * 0.6)
		d["neck"] = Vector3(sin(look) * 0.25, 1, 0.35 - lift * 0.3)
		d["Head"] = Vector3(sin(look) * 0.7 + trem * 3.0, 1.0 - 0.3 + lift * 0.4, hz)
		# arms behind him round the post; a tug pulls the shoulders forward
		var pull := tg * 0.25
		d["LeftArm"] = Vector3(0.25, -0.72, -0.55 + pull)
		d["RightArm"] = Vector3(-0.25, -0.72, -0.55 + pull)
		d["LeftForeArm"] = Vector3(-0.75, -0.15, -0.45)
		d["RightForeArm"] = Vector3(0.75, -0.15, -0.45)
		d["LeftHand"] = Vector3(-0.6, -0.5, -0.3)
		d["RightHand"] = Vector3(0.6, -0.5, -0.3)
		return d

	func _child_of(b: int) -> int:
		for i in parent.size():
			if parent[i] == b:
				return i
		return -1

	func _process_modification() -> void:
		if sk == null or amount <= 0.001:
			return
		t += dt
		_idle(dt)
		var targ := _targets()
		var glob: Array[Transform3D] = []
		glob.resize(sk.get_bone_count())
		var hips := _b("Hips")
		for i in order:
			var p := parent[i]
			var g: Transform3D
			if p < 0:
				g = rest_g[i]
				g.origin = Vector3(rest_g[i].origin.x, _hip_y() - flinch * 0.03, rest_g[i].origin.z - 0.08)
				# the hips tip back as he sits on his heels
				g.basis = Basis(Vector3.RIGHT, -0.15) * g.basis
			else:
				var local_rest := rest_g[p].affine_inverse() * rest_g[i]
				g = glob[p] * local_rest
			var name := sk.get_bone_name(i)
			if targ.has(name):
				var c := _child_of(i)
				if c >= 0:
					var d0 := (rest_g[c].origin - rest_g[i].origin).normalized()
					# the rest direction as it stands now (after the parents turned)
					var cur := (g.basis * (rest_g[i].basis.inverse() * d0)).normalized()
					var d1: Vector3 = (targ[name] as Vector3).normalized()
					var q := Quaternion(cur, d1) if cur.dot(d1) > -0.999 else Quaternion(Vector3.UP, PI)
					g.basis = Basis(q) * g.basis
			glob[i] = g
		# write back as local poses, blended over the animated pose
		for i in order:
			var p := parent[i]
			var loc := (glob[p].affine_inverse() * glob[i]) if p >= 0 else glob[i]
			var cur_r := sk.get_bone_pose_rotation(i)
			sk.set_bone_pose_rotation(i, cur_r.slerp(loc.basis.get_rotation_quaternion(), amount))
			if i == hips:
				sk.set_bone_pose_position(i, sk.get_bone_pose_position(i).lerp(loc.origin, amount))

	func _idle(delta: float) -> void:
		# glances: a quick turn to one side, held, back (fear makes them jumpy)
		next_glance -= delta
		if next_glance <= 0.0:
			glance_to = 0.0 if absf(glance_to) > 0.05 else _rng.randf_range(0.35, 0.8) * (1.0 if _rng.randf() < 0.5 else -1.0)
			next_glance = _rng.randf_range(0.8, 2.4) / maxf(fear, 0.3)
		glance = lerpf(glance, glance_to, 1.0 - exp(-delta * 9.0))
		# a tug at the ropes every few seconds
		next_tug -= delta
		if next_tug <= 0.0 and fear > 0.5:
			next_tug = _rng.randf_range(3.0, 6.5)
			tug = 1.0
		tug = move_toward(tug, 0.0, delta * 2.2)
		# flinch when someone steps close
		var near := watch != Vector3.ZERO and Vector2(watch.x, watch.z).length() < 4.0
		if near and not _was_near:
			flinch = 1.0
		_was_near = near
		flinch = move_toward(flinch, 0.0, delta * 1.5)
