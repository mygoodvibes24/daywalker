extends Node
## The Begin the Hunt cutscene (the owner: "showing him tightening his boots, straightening his jacket,
## putting on his shades, and leaving his basement bunker"). About 28 s, in engine, on the real Sol of
## the lair (lair/lair_hub.gd: the player with his outfit, coat sim and blade) and the lair set:
##   1  0.0-5.6   close on his boots: Sol crouched at the bench, both hands on the laces (arm IK), tugging
##   2  5.6-10.0  he stands and straightens his jacket: both hands on the lapels, two tugs, the collar
##   3 10.0-15.0  close-up: the shades come out of his inside pocket and go on (the Glasses mesh travels
##                from his right hand to his face, both hands seat them)
##   4 15.0-17.8  Nia, over his shoulder: one line (menu_lair_08a, voiced and subtitled)
##   5 17.8-21.0  a tracking shot as he crosses the lab toward the subway gate, the candles behind him
##   6 21.0-28.4  from down the tunnel: he comes through the gate into the dark, the camera backing away;
##                fade to black. The owner (lair_hub.gd) then loads the Hunt, whose drop-in plays as before.
## Built on cutscene/cutscene.gd (the shot list, letterbox, skip). Skippable after 0.5 s with Esc,
## Enter, Space, pad A or Start. Options > Preferences "Play the Begin the Hunt cutscene" turns it off;
## test flags (?autohunt, ?shorthunt...) never get here or skip it (wanted()).
## No player.gd changes: the hub already holds Sol's physics step off; this file moves him, sets his
## crouch and velocity (the AnimationTree and footsteps read those) and adds CutsceneIK to his skeleton.

const Cutscene = preload("res://scripts/cutscene/cutscene.gd")
const CutsceneIK = preload("res://scripts/cutscene/cutscene_ik.gd")
const Face = preload("res://scripts/face_anim.gd")
const LENGTH := 28.4
const WALK_SPEED := 1.55 # m/s: a purposeful walk (footsteps sound from 1.5)
const KNEEL := Vector3(0.15, 0.12, -2.0) # in front of the workbench's left end
const KNEEL_YAW := 0.9 # facing the front bay (+X +Z), the bench behind him
const NIA_HEAD := Vector3(2.45, 1.62, -4.05)
## His way out: off the platform's left edge, past the pier, through the half-open gate, down the tunnel.
const PATH := [Vector3(0.15, 0, -2.0), Vector3(-0.45, 0, -4.4), Vector3(-1.15, 0, -7.1), Vector3(-1.6, 0, -8.35),
	Vector3(-1.75, 0, -9.6), Vector3(-1.85, 0, -13.4)]

## Tests / screenshots: force it on, or off.
static var force := 0 # 1 always, -1 never, 0 follow the setting and the flags

var hub # lair_hub.gd
var player
var cs: Cutscene
var ik: CutsceneIK
var skel: Skeleton3D
var glasses: Node3D # the worn Glasses (under the head bone)
var shades: Node3D # the copy that travels from his hand to his face
var shades_k := -1.0 # -1 hidden; 0 in the hand .. 1 on the face (tests)
var walk_d := 0.0 # metres along PATH
var beat := 0 # 1..6 (tests)
var _path_len := 0.0
var _yaw := KNEEL_YAW
var _floor_y := 0.12
var _lit: OmniLight3D


static func wanted() -> bool:
	if force != 0:
		return force > 0
	var mm = load("res://scripts/menu/main_menu.gd")
	if mm != null and mm.test_flags():
		return false
	return bool(load("res://scripts/settings.gd").get("hunt_cutscene"))


func setup(hub_) -> void:
	hub = hub_
	player = hub.player
	if player.model_root != null:
		skel = player.model_root.get_node_or_null("Skeleton3D") as Skeleton3D
		glasses = player.model_root.find_child("Glasses", true, false) as Node3D
	if skel != null:
		ik = CutsceneIK.new()
		ik.name = "CutsceneIK"
		skel.add_child(ik) # last on the skeleton: after the clips, the crouch, the arm pose and the grips
	for i in range(1, PATH.size()):
		_path_len += (PATH[i] as Vector3).distance_to(PATH[i - 1])
	cs = Cutscene.new()
	cs.name = "Cutscene"
	add_child(cs)
	cs.dof = hub.set_ != null and bool(hub.set_.cinematic)
	_build()


func play() -> void:
	player.set_physics_process(false)
	player.velocity = Vector3.ZERO
	player.crouched = true
	_place(KNEEL, KNEEL_YAW)
	if player.sheath != null:
		player.sheath.sheathe(true)
	if glasses != null:
		shades = glasses.duplicate() as Node3D
		shades.name = "CutsceneShades"
		add_child(shades)
		shades.top_level = true
		shades.visible = false
		glasses.visible = false # he puts them on in beat 3
	# a soft key on him for the close shots (the hub's fill light rides on him already; this is warmer)
	_lit = OmniLight3D.new()
	_lit.light_color = Color(1.0, 0.66, 0.42)
	_lit.light_energy = 0.0
	_lit.omni_range = 2.4
	_lit.omni_attenuation = 1.6
	player.add_child(_lit)
	_lit.position = Vector3(0.5, 0.9, 0.9)
	cs.play()


# ---------------------------------------------------------------- the timeline
func _build() -> void:
	var k := KNEEL
	var fwd := Vector3(sin(KNEEL_YAW), 0, cos(KNEEL_YAW)) # where he faces at the bench
	var side := -Vector3(fwd.z, 0, -fwd.x) # his right: the open side, away from the bench
	# 1: the boots, low and wide enough for his face (Group L: the old close shot was a headless
	# torso): his hands on the laces low in frame, his face over them in the top third; a slow push in
	cs.shot(0.0, 5.6, [k + fwd * 1.75 + side * 1.2 + Vector3(0, 0.55, 0), _aim.bind("boots", 0.62, 0.0), 42.0],
		[k + fwd * 1.5 + side * 0.98 + Vector3(0, 0.52, 0), _aim.bind("boots", 0.62, 0.0), 39.0], Tween.TRANS_SINE, Tween.EASE_IN_OUT, 1.8)
	cs.at(0.0, func(): beat = 1)
	cs.action(0.0, 5.6, _laces)
	cs.action(0.0, 1.2, func(a, _dt): _lit.light_energy = a * 1.6)
	cs.action(5.6, 8.0, func(a, _dt): _lit.position = Vector3(0.5, lerpf(0.9, 1.6, a), 0.9))
	# 2: he stands; medium shot, the camera easing back and up with him
	cs.at(5.6, func():
		beat = 2
		player.crouched = false)
	# (Group L: a waist-up medium that rises with him; the old one cut his head off as he stood)
	cs.shot(5.6, 10.0, [k + fwd * 2.0 + side * 0.85 + Vector3(0, 1.05, 0), _aim.bind("chest", 0.6, 0.0), 42.0],
		[k + fwd * 2.15 + side * 0.7 + Vector3(0, 1.45, 0), _aim.bind("chest", 0.6, 0.0), 40.0], Tween.TRANS_SINE, Tween.EASE_IN_OUT, 2.4)
	cs.action(6.3, 9.9, _jacket)
	# 3: the shades, a close-up on his face: the eyes on the upper third, forehead to chin in frame
	cs.at(10.0, func(): beat = 3)
	cs.shot(10.0, 15.0, [k + fwd * 0.98 + side * 0.34 + Vector3(0, 1.72, 0), _aim.bind("face", 1.0, 0.06), 31.0],
		[k + fwd * 0.86 + side * 0.26 + Vector3(0, 1.72, 0), _aim.bind("face", 1.0, 0.06), 29.0], Tween.TRANS_SINE, Tween.EASE_IN_OUT, 1.0)
	cs.face_light(10.0, 15.0, _aim.bind("face", 1.0, 0.0), [player.model_root])
	cs.action(10.0, 13.6, _shades)
	cs.action(13.0, 15.0, func(a, _dt): ik.head_pitch = lerpf(0.0, -0.08, _smooth(a)))
	# 4: Nia, over his shoulder; he turns to her
	cs.at(15.0, func(): beat = 4)
	var to_nia := Vector3(NIA_HEAD.x - k.x, 0, NIA_HEAD.z - k.z).normalized()
	var nia_yaw := atan2(to_nia.x, to_nia.z)
	cs.action(14.6, 15.6, func(a, _dt): _place(k, lerp_angle(KNEEL_YAW, nia_yaw, _smooth(a))))
	var nia_side := Vector3(to_nia.z, 0, -to_nia.x)
	# (Group L: tighter, so her face reads and her mouth moves on the line)
	cs.shot(15.0, 17.8, [k - to_nia * 0.75 - nia_side * 0.38 + Vector3(0, 1.72, 0), NIA_HEAD + Vector3(0, -0.12, 0), 24.0],
		[k - to_nia * 0.6 - nia_side * 0.42 + Vector3(0, 1.7, 0), NIA_HEAD + Vector3(0, -0.1, 0), 21.0], Tween.TRANS_SINE, Tween.EASE_IN_OUT, 3.0)
	var nia = hub.set_.get("nia") if hub.set_ != null else null
	if nia != null:
		cs.face_light(15.0, 17.8, func(): return NIA_HEAD, [nia], 1.0, 1.2)
	cs.line(15.25, "menu_lair_08a") # NIA: "If you die out there, I'm keeping the coat."
	cs.action(15.0, 17.6, func(a, _dt): ik.head_pitch = lerpf(-0.08, 0.0, a))
	# 5: he walks out; a tracking shot across the lab, candlelight behind him
	cs.at(17.8, func(): beat = 5)
	cs.action(17.8, 27.6, _walk)
	cs.shot(17.8, 21.0, [_track.bind(Vector3(-1.45, 1.45, 1.35)), _track.bind(Vector3(0, 1.25, 0)), 50.0],
		[_track.bind(Vector3(-1.35, 1.5, 1.6)), _track.bind(Vector3(0, 1.2, -0.3)), 46.0], Tween.TRANS_LINEAR, Tween.EASE_IN_OUT, 3.5)
	cs.at(19.5, func(): Audio.stop(6.0)) # AUDIO HOOK: the lair's music fades as he walks out (the street has no score)
	cs.action(17.8, 19.0, func(a, _dt): _lit.light_energy = (1.0 - a) * 1.6)
	cs.at(20.9, _tunnel_light)
	# 6: down the tunnel, looking back at the gate: he walks out of the candlelight into the dark
	cs.at(21.0, func(): beat = 6)
	cs.shot(21.0, LENGTH, [Vector3(-1.95, 1.3, -11.4), _track.bind(Vector3(0, 1.35, 0)), 46.0],
		[Vector3(-1.9, 1.4, -15.8), _track.bind(Vector3(0, 1.45, 0)), 42.0], Tween.TRANS_SINE, Tween.EASE_IN_OUT, -1.0)
	cs.fade(26.6, 1.6)
	cs.length = LENGTH


## Beat 6: the cutscene key moves to the tunnel mouth as a warm backlight: candlelight behind him,
## the dark tunnel ahead (the same one light, so the lair's light budget holds).
func _tunnel_light() -> void:
	if _lit == null:
		return
	var at := Vector3(-1.4, 1.7, -7.6)
	_lit.reparent(self)
	_lit.global_position = at
	_lit.omni_range = 6.5
	_lit.omni_attenuation = 1.2
	var tw := create_tween()
	tw.tween_property(_lit, "light_energy", 2.2, 1.2)
	var fill = player.get_node_or_null("SolFill") # the hub's fill rides behind him; out here it lights his face
	if fill != null:
		fill.position = Vector3(0.0, 1.9, -1.1)
		fill.light_energy = 1.1


func _track(off: Vector3) -> Vector3:
	return player.global_position + off


## Group L, framing: a look point between a body anchor ("boots": the laces, "chest": the spine,
## "face": the eyes) and his eyes (w = 1: the eyes), `drop` m lower, eased so the camera never
## shakes with the clip's bob. A shot aimed here keeps his face where the shot wants it.
var _aims := {}
func _aim(anchor: String, w: float, drop: float) -> Vector3:
	var fp: Dictionary = Face.points_of(player.model_root, "sol")
	var eye: Vector3 = fp.get("eye", player.global_position + Vector3(0, 1.72, 0))
	var low := eye
	match anchor:
		"boots":
			low = (_bone("LeftFoot").origin + _bone("RightFoot").origin) * 0.5 + Vector3(0, 0.12, 0)
		"chest":
			low = _bone("Spine").origin
	var target := low.lerp(eye, w) - Vector3(0, drop, 0)
	var key := "%s%.2f%.2f" % [anchor, w, drop]
	var now := cs.t if cs != null else 0.0
	if not _aims.has(key) or absf(now - float(_aims[key].t)) > 0.4:
		_aims[key] = {"p": target, "t": now}
	var e: Dictionary = _aims[key]
	e.p = (e.p as Vector3).lerp(target, 1.0 - exp(-5.0 * maxf(now - float(e.t), 0.0)))
	e.t = now
	return e.p


# ---------------------------------------------------------------- actor actions
## Beat 1: both hands work the laces of one boot, then the other; tug, pull apart, a small bob.
func _laces(a: float, _dt: float) -> void:
	var t := a * 5.6
	var w := _ramp(t, 0.15, 0.7, 5.0, 5.55)
	var foot := "RightFoot" if t < 2.9 else "LeftFoot"
	var fp := _bone(foot)
	var fwd := _fwd()
	var side := Vector3(fwd.z, 0, -fwd.x)
	var cyc := fmod(t, 0.95) / 0.95
	var pull := sin(cyc * PI) # 0 -> 1 -> 0: the hands draw apart and up, then come back to the knot
	var base := fp.origin + Vector3(0, 0.1, 0) + fwd * 0.13 # the top of the boot, where the laces tie
	ik.arms.L.weight = w
	ik.arms.R.weight = w
	ik.arms.L.pole = Vector3(0.75, -0.15, -0.35)
	ik.arms.R.pole = Vector3(-0.75, -0.15, -0.35)
	ik.arms.L.target = Transform3D(Basis(), base + side * (0.045 + 0.08 * pull) + Vector3(0, 0.07 * pull, 0))
	ik.arms.R.target = Transform3D(Basis(), base - side * (0.045 + 0.08 * pull) + Vector3(0, 0.07 * pull, 0))
	ik.chest_pitch = w * (0.95 + 0.07 * sin(cyc * TAU)) # the bob over the boot
	ik.head_pitch = w * -0.1 # (the chest lean already tips the head down)
	if absf(t - 2.9) < 0.02:
		Audio.play("pounce_whoosh", -26.0, 0.1) # AUDIO HOOK: the coat shifts as he swaps feet


## Beat 2: hands to the lapels, two firm tugs down, then the collar; the coat sim follows the chest.
func _jacket(a: float, _dt: float) -> void:
	var t := 6.3 + a * 3.6
	var w := _ramp(t, 6.3, 6.85, 9.35, 9.9)
	var chest := _bone("Spine")
	var fwd := _fwd()
	var side := Vector3(fwd.z, 0, -fwd.x)
	var tug := 0.0
	for t0 in [7.0, 8.0]:
		var u := clampf((t - t0) / 0.5, 0.0, 1.0)
		tug = maxf(tug, sin(u * PI))
	var collar := _smooth(clampf((t - 8.7) / 0.35, 0.0, 1.0))
	var lap := chest.origin + fwd * 0.16 + Vector3(0, 0.0 - 0.13 * tug, 0) + fwd * 0.03 * tug
	var col := chest.origin + fwd * 0.1 + Vector3(0, 0.2, 0)
	ik.arms.L.weight = w
	ik.arms.R.weight = w
	ik.arms.L.pole = Vector3(0.6, -0.85, -0.1)
	ik.arms.R.pole = Vector3(-0.6, -0.85, -0.1)
	ik.arms.L.target = Transform3D(Basis(), (lap + side * 0.11).lerp(col + side * 0.1, collar))
	ik.arms.R.target = Transform3D(Basis(), (lap - side * 0.11).lerp(col - side * 0.1, collar))
	ik.chest_pitch = -0.06 * w + 0.05 * tug
	ik.head_pitch = 0.12 * w * (1.0 - collar) - 0.04 * collar
	for t0 in [7.05, 8.05, 8.75]:
		if absf(t - t0) < 0.02:
			var p = Audio.play("pounce_whoosh", -24.0, 0.15) # AUDIO HOOK: coat rustle
			if p != null:
				p.pitch_scale *= 0.6


## Beat 3: right hand into the inside pocket, the shades out, up to his face; the left hand helps
## seat them; the travelling copy hands over to the worn Glasses on the head bone.
func _shades(a: float, _dt: float) -> void:
	var t := 10.0 + a * 3.6
	var head := _bone("Head")
	var chest := _bone("Spine")
	var fwd := _fwd()
	var side := Vector3(fwd.z, 0, -fwd.x)
	var pocket := chest.origin + fwd * 0.12 + side * 0.07 - Vector3(0, 0.05, 0)
	var held := head.origin + fwd * 0.34 - side * 0.04 - Vector3(0, 0.12, 0) # in front of his face, looking at them
	var face := head.origin + fwd * 0.17 - side * 0.09 + Vector3(0, 0.02, 0)
	var wr := _ramp(t, 10.2, 10.75, 13.0, 13.6)
	var p := pocket
	if t >= 10.85:
		p = pocket.lerp(held, _smooth(clampf((t - 10.85) / 0.7, 0.0, 1.0)))
	if t >= 11.7:
		p = held.lerp(face, _smooth(clampf((t - 11.7) / 0.6, 0.0, 1.0)))
	ik.arms.R.weight = wr
	ik.arms.R.pole = Vector3(-0.7, -0.6, 0.1)
	ik.arms.R.target = Transform3D(Basis(), p)
	var wl := _ramp(t, 11.85, 12.25, 12.75, 13.3)
	ik.arms.L.weight = wl
	ik.arms.L.pole = Vector3(0.7, -0.6, 0.1)
	ik.arms.L.target = Transform3D(Basis(), head.origin + fwd * 0.17 + side * 0.09 + Vector3(0, 0.02, 0))
	ik.chest_pitch = 0.0
	ik.head_pitch = 0.1 * _ramp(t, 10.0, 10.6, 11.2, 11.8) # a glance down at the pocket
	if shades == null or glasses == null:
		return
	if t < 10.85:
		shades.visible = false
		shades_k = -1.0
		return
	if t < 12.35:
		shades.visible = true
		var hand := _bone("RightHand")
		var in_hand := hand * Transform3D(Basis(Vector3.RIGHT, -1.2), Vector3(0, 0.1, 0.03))
		var on_face := glasses.global_transform
		var kk := _smooth(clampf((t - 11.75) / 0.6, 0.0, 1.0))
		shades_k = kk
		var xf := in_hand.interpolate_with(on_face, kk)
		xf.basis = xf.basis.orthonormalized().scaled(on_face.basis.get_scale())
		shades.global_transform = xf
	else:
		shades.visible = false
		glasses.visible = true
		shades_k = 1.0


## Beats 5-6: he turns onto the path and walks it; the feet follow the floor (a ray down).
func _walk(a: float, dt: float) -> void:
	var t := 17.8 + a * 9.8
	if walk_d == 0.0:
		_yaw = player.facing
	if walk_d >= _path_len:
		player.velocity = Vector3.ZERO
		return
	var spd := WALK_SPEED * _smooth(clampf((t - 17.8) / 0.7, 0.0, 1.0))
	walk_d = minf(walk_d + spd * dt, _path_len)
	var p := _path_at(walk_d)
	var ahead := _path_at(minf(walk_d + 0.6, _path_len))
	var dir := Vector3(ahead.x - p.x, 0, ahead.z - p.z)
	if dir.length() > 0.01:
		dir = dir.normalized()
		_yaw = lerp_angle(_yaw, atan2(dir.x, dir.z), minf(dt * 5.0, 1.0))
	p.y = _ground(p)
	_place(p, _yaw)
	player.velocity = dir * spd
	ik.arms.L.weight = 0.0
	ik.arms.R.weight = 0.0
	ik.head_pitch = 0.0


func _path_at(d: float) -> Vector3:
	var left := d
	for i in range(1, PATH.size()):
		var a: Vector3 = PATH[i - 1]
		var b: Vector3 = PATH[i]
		var seg := a.distance_to(b)
		if left <= seg:
			return a.lerp(b, left / maxf(seg, 0.001))
		left -= seg
	return PATH[-1]


func _ground(p: Vector3) -> float:
	var space = player.get_world_3d().direct_space_state
	var q := PhysicsRayQueryParameters3D.create(Vector3(p.x, 1.0, p.z), Vector3(p.x, -1.5, p.z), 1)
	q.exclude = [player.get_rid()]
	var hit: Dictionary = space.intersect_ray(q)
	if not hit.is_empty():
		_floor_y = lerpf(_floor_y, float(hit.position.y), 0.35)
	return _floor_y


# ---------------------------------------------------------------- helpers
func _place(p: Vector3, yaw: float) -> void:
	player.global_position = Vector3(p.x, p.y if p.y != 0.0 else player.global_position.y, p.z)
	player.facing = yaw
	if player.visual != null:
		player.visual.rotation.y = yaw


func _fwd() -> Vector3:
	var y: float = player.visual.rotation.y if player.visual != null else _yaw
	return Vector3(sin(y), 0, cos(y))


func _bone(n: String) -> Transform3D:
	if skel == null:
		return player.global_transform
	var b := skel.find_bone(n)
	return skel.global_transform * skel.get_bone_global_pose(b) if b >= 0 else player.global_transform


static func _ramp(t: float, in0: float, in1: float, out0: float, out1: float) -> float:
	if t <= in0 or t >= out1:
		return 0.0
	if t < in1:
		return _smooth((t - in0) / (in1 - in0))
	if t > out0:
		return 1.0 - _smooth((t - out0) / (out1 - out0))
	return 1.0


static func _smooth(x: float) -> float:
	x = clampf(x, 0.0, 1.0)
	return x * x * (3.0 - 2.0 * x)


func _exit_tree() -> void:
	if is_instance_valid(ik):
		ik.queue_free() # the skeleton goes back to the clips alone
	if is_instance_valid(glasses):
		glasses.visible = true
	if is_instance_valid(_lit):
		_lit.queue_free()
