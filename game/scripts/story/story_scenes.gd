extends Node
## STORY: the campaign's staged scenes inside a Hunt (docs/CAMPAIGN_TREATMENT.md §5), built on the
## cutscene helper (cutscene/cutscene.gd: shot list, letterbox, skip) with the real Sol, his arm IK
## (cutscene/cutscene_ik.gd) and the world's own people and places. hunt_story.gd owns when they
## play and holds the Hunt while they do; this file only stages them.
##
##   "cold_open"  Act I, before the first briefing: St. Roch at 11:58 PM, Thaddeus Hollow's body
##                by Amos's fresh grave, Sol crouched over it ("...That's me."), Amos with his
##                lantern, the Pack's howls. ~27 s.
##   "aftermath"  Act I, Night 1's boss down: a glass ampoule rolls out of the ash. Sol picks it up:
##                MARROW, INFANT · PVG 1979 · LOT 7. Nia on comms. ~11 s.
##   "dusk"       Act I, the Final Night's dusk: St. Jerome's in the blood-fog; Lucien's Curfew
##                broadcast is cut off by a woman's voice that calls Sol "Elijah". ~16 s.
##
## Skippable once the cutscene helper allows it: Esc, Enter, Space, pad A, pad B or Start (a skip
## jumps to the end state). Dialogue goes through the Dialogue autoload, so subtitles follow the
## Options toggle; no captions for anything else. Every scene ends by handing the camera, the HUD
## and the player's physics back (finished(skipped) after cleanup).

signal finished(skipped: bool)

const Cutscene = preload("res://scripts/cutscene/cutscene.gd")
const CutsceneIK = preload("res://scripts/cutscene/cutscene_ik.gd")
const Face = preload("res://scripts/face_anim.gd")
const NpcLook = preload("res://scripts/world/npc_look.gd")
const CIV := "res://assets/characters/civilian/civilian_anim.scn"
## Thaddeus Hollow: a big man in a brown work coat
const THAD_LOOK := {"jacket": Color(0.3, 0.14, 0.08), "denim": Color(0.12, 0.13, 0.17), "skin": Color(0.78, 0.64, 0.55), "hair": Color(0.2, 0.17, 0.15),
	"height": 1.05, "build": 1.12, "hat": "", "hat_col": Color(0, 0, 0), "glasses": false, "scarf": Color(0, 0, 0, 0)}

var main
var kind := ""
var cs: Cutscene
var ik: CutsceneIK
var skel: Skeleton3D
var player
var beat := 0 # tests / screenshots: the beat on screen
var done := false
var was_skipped := false
var _saved := {}
var _props: Array[Node] = []
var _lit: OmniLight3D
var _keeper: Node3D
var _keeper_from := Vector3.ZERO
var _body: Node3D
var _amp: Node3D
var _amp_rest := Vector3.ZERO
var _at := Vector3.ZERO # the scene's anchor in the world


func setup(main_, kind_: String, at := Vector3.ZERO) -> bool:
	main = main_
	kind = kind_
	_at = at
	player = main.player
	if player == null:
		return false
	process_priority = 100 # after player.gd (see _process)
	cs = Cutscene.new()
	cs.name = "StoryCutscene"
	add_child(cs)
	cs.dof = false
	cs.handheld = 0.018
	cs.clear_view = true # staged where the Hunt is: keep walls out of the lens (Group L)
	cs.clear_exclude = [player.get_rid()]
	match kind:
		"cold_open":
			return _build_cold_open()
		"aftermath":
			return _build_aftermath()
		"dusk":
			return _build_dusk()
	return false


func play() -> void:
	_saved = {"pos": player.global_position, "facing": player.facing, "phys": player.is_physics_processing(),
		"crouched": player.crouched, "tod": main.time_of_day}
	player.set_physics_process(false)
	player.velocity = Vector3.ZERO
	player.invuln_t = 999.0
	if player.model_root != null:
		skel = player.model_root.get_node_or_null("Skeleton3D") as Skeleton3D
	if skel != null:
		ik = CutsceneIK.new()
		ik.name = "StoryIK"
		skel.add_child(ik)
	_lit = OmniLight3D.new()
	_lit.light_color = Color(1.0, 0.7, 0.48)
	_lit.light_energy = 0.0
	_lit.omni_range = 3.0
	_lit.omni_attenuation = 1.4
	player.add_child(_lit)
	_lit.position = Vector3(0.6, 1.1, 1.0)
	cs.finished.connect(_on_cs_finished)
	match kind:
		"cold_open":
			_start_cold_open()
		"aftermath":
			_start_aftermath()
		"dusk":
			if _dusk_at != Vector3.INF:
				_place(_dusk_at, _dusk_yaw)
	cs.play()


func skip() -> void:
	if cs != null:
		cs.skip()


func playing() -> bool:
	return cs != null and cs.playing


## The scene's line: cut whatever is talking and say it now (subtitled by the Dialogue autoload).
func _say(time: float, id: String) -> void:
	cs.at(time, func():
		var d = get_node_or_null("/root/Dialogue")
		if d != null and d.has_line(id):
			d.stop_all()
			d.play(id))


func _on_cs_finished(skipped: bool) -> void:
	was_skipped = skipped
	var d = get_node_or_null("/root/Dialogue")
	if d != null and skipped:
		d.stop_all()
	_restore()
	cs.release()
	done = true
	finished.emit(skipped)


func _restore() -> void:
	if is_instance_valid(ik):
		ik.queue_free()
	if is_instance_valid(_lit):
		_lit.queue_free()
	for p in _props:
		if is_instance_valid(p):
			p.queue_free()
	_props.clear()
	if is_instance_valid(_keeper):
		_keeper.position = _keeper_from
		_keeper.set("_talk_cd", 6.0)
	player.crouched = bool(_saved.get("crouched", false))
	player.velocity = Vector3.ZERO
	player.invuln_t = 0.6
	match kind:
		"cold_open":
			# back where the Hunt left him (the Descent places him anyway), at the Hunt's hour
			player.global_position = _saved.pos
			_place(_saved.pos, float(_saved.facing))
			main.time_of_day = float(_saved.tod)
		"dusk":
			if _dusk_at != Vector3.INF:
				_place(_saved.pos, float(_saved.facing))
		_:
			pass
	player.set_physics_process(bool(_saved.get("phys", true)))
	if player.camera != null:
		player.cam_yaw = player.facing + PI


# ================================================================ COLD OPEN
## Thaddeus by the grave, Sol crouched over him; Amos comes up behind with his lantern.
var _grave := Vector3.ZERO
var neck := Vector3.ZERO # the dead man's neck (the close shot and the hand)
const BODY_OFF := Vector3(0.0, 0.0, 2.6) # from the grave's centre: past its foot
const BODY_YAW := 1.57
const KNEEL_OFF := Vector3(0.42, 0.0, 0.5) # from the dead man's neck
var _kneel := Vector3.ZERO
var _kneel_yaw := 0.0


func _build_cold_open() -> bool:
	if main.city == null:
		return false
	_keeper = main.city.get_meta("gy_keeper", null) as Node3D
	if _keeper == null:
		return false
	_keeper_from = _keeper.position
	# the open grave (cemetery.gd DIG): the spoil heap is east, the casket west, Amos and the lantern
	# north; the dead man lies on the open ground at its foot (south), Sol kneels over him there and
	# Amos talks to him across the grave
	var cm: Dictionary = main.city.get_meta("cemetery", {})
	_grave = cm.get("dig", _keeper.global_position + Vector3(1.5, 0.0, 2.1))
	var body_at := _grave + BODY_OFF
	body_at.y = main.ground_y(body_at.x, body_at.z)
	_body = _corpse(body_at, BODY_YAW)
	neck = _bone_of(_body, ["neck", "Neck", "Head", "head"])
	# he kneels at the dead man's head, on the side away from the grave
	_kneel = Vector3(neck.x, 0, neck.z) + KNEEL_OFF
	_kneel.y = main.ground_y(_kneel.x, _kneel.z)
	var to_body := Vector3(neck.x - _kneel.x, 0, neck.z - _kneel.z).normalized()
	_kneel_yaw = atan2(to_body.x, to_body.z)
	var g := _grave + Vector3(0, main.ground_y(_grave.x, _grave.z), 0)
	var k := _kneel
	var fwd := to_body
	var side := Vector3(fwd.z, 0, -fwd.x)
	var amos_dir := Vector3(k.x - _keeper.global_position.x, 0, k.z - _keeper.global_position.z).normalized()
	var amos_to := _keeper_from + amos_dir * 0.8
	# 1  black, the scanner; then wide and low over the headstones toward the lantern
	# (Group L) the scanner speaks over black; the picture fades up once it's done, not under it
	cs.fade(0.0, 0.01, 1.0)
	cs.fade(3.5, 1.6, 0.0)
	_say(0.3, "story_co_reyes")
	cs.at(0.0, func(): beat = 1)
	cs.shot(0.0, 7.3, [g + Vector3(-10.5, 1.1, -9.5), g + Vector3(0.6, 0.5, 0.6), 44.0],
		[g + Vector3(-7.2, 0.85, -6.4), g + Vector3(0.8, 0.45, 0.6), 40.0], Tween.TRANS_SINE, Tween.EASE_OUT)
	# 2  his boots in the mud, the coat hem; a slow push along the ground
	cs.at(7.3, func(): beat = 2)
	cs.shot(7.3, 10.6, [k - fwd * 0.5 + side * 2.3 + Vector3(0, 0.55, 0), k + fwd * 0.35 + Vector3(0, 0.3, 0), 40.0],
		[k - fwd * 0.3 + side * 1.9 + Vector3(0, 0.55, 0), k + fwd * 0.45 + Vector3(0, 0.36, 0), 37.0])
	# 3  close: his hand on the dead man's jaw, his face over it ("...That's me.")
	cs.at(10.6, func(): beat = 3)
	# (Group L: the old single shot cropped his head) 3a from beyond the body and wider: his hand on
	# the dead man's jaw low in frame, his face over it near the top third; 3b the close-up for the
	# line, low, looking back up at his face, eyes on the upper third
	var sol_eye := func(): return Face.points_of(player.model_root, "sol").get("eye", k + Vector3(0, 1.0, 0))
	var nk := neck + fwd * 1.5 + side * 0.75
	var mid := func(): return (sol_eye.call() as Vector3).lerp(neck, 0.5)
	cs.shot(10.6, 12.2, [nk + Vector3(0, 0.75, 0), mid, 40.0], [nk - fwd * 0.1 + Vector3(0, 0.78, 0), mid, 38.0])
	var close := func(): return (sol_eye.call() as Vector3) - Vector3(0, 0.05, 0)
	cs.shot(12.2, 14.2, [func(): return (sol_eye.call() as Vector3) + fwd * 0.85 + side * 0.32 - Vector3(0, 0.12, 0), close, 31.0],
		[func(): return (sol_eye.call() as Vector3) + fwd * 0.78 + side * 0.28 - Vector3(0, 0.12, 0), close, 29.0])
	cs.face_light(12.0, 14.2, sol_eye, [player.model_root], 1.1, 1.4)
	cs.action(10.2, 14.4, _touch)
	_say(12.5, "story_co_sol_1")
	# 4  behind Sol: Amos steps out of the dark with his lantern
	cs.at(14.2, func(): beat = 4)
	cs.action(13.8, 15.8, func(a, _dt): _keeper.position = _keeper_from.lerp(amos_to, _smooth(a)))
	var amos_head := func(): return _keeper.global_position + Vector3(0, 1.55, 0)
	var to_a := Vector3(amos_to.x - k.x, 0, amos_to.z - k.z).normalized()
	var perp := Vector3(to_a.z, 0, -to_a.x)
	# (Group L: tighter on Amos, so his face and his talking read over Sol's shoulder)
	cs.shot(14.2, 19.4, [k - to_a * 1.05 + perp * 0.6 + Vector3(0, 1.3, 0), amos_head, 19.0],
		[k - to_a * 0.9 + perp * 0.55 + Vector3(0, 1.3, 0), amos_head, 17.0])
	cs.face_light(14.6, 19.4, func(): return _keeper.global_position + Vector3(0, 1.58, 0), [_keeper], 1.0, 1.3)
	_say(14.7, "story_co_amos_1")
	_say(16.8, "story_co_sol_2")
	_say(18.2, "story_co_amos_2")
	# 5  the howls; Amos looks off to the north wall
	cs.at(19.4, func():
		beat = 5
		Audio.play("wolf_howl", -2.0, 0.05))
	cs.at(20.4, func(): Audio.play("wolf_howl", -9.0, 0.15))
	cs.at(20.9, func(): Audio.play("wolf_howl", -12.0, 0.2))
	var amos_face := func(): return _keeper.global_position + Vector3(0, 1.5, 0)
	cs.shot(19.4, 22.2, [_keeper_from + (amos_to - _keeper_from) + Vector3(0.9, 1.45, 1.4), amos_face, 32.0],
		[_keeper_from + (amos_to - _keeper_from) + Vector3(0.75, 1.5, 1.2), amos_face, 29.0])
	cs.face_light(19.4, 22.2, amos_face, [_keeper], 1.0, 1.3)
	_say(20.7, "story_co_amos_3")
	# 6  Sol stands into the lantern light, low and looking up; then the crane up and away
	cs.at(22.2, func():
		beat = 6
		player.crouched = false)
	cs.shot(22.2, 24.8, [k + fwd * 1.3 + side * 0.9 + Vector3(0, 0.55, 0), k + Vector3(0, 1.45, 0), 42.0],
		[k + fwd * 1.5 + side * 1.0 + Vector3(0, 0.6, 0), k + Vector3(0, 1.6, 0), 40.0])
	_say(23.0, "story_co_sol_3")
	cs.action(22.0, 23.8, func(a, _dt):
		if ik != null:
			ik.head_pitch = lerpf(0.0, -0.12, _smooth(a)))
	cs.at(24.8, func(): beat = 7)
	cs.shot(24.8, 29.0, [k + side * 2.5 - fwd * 2.0 + Vector3(0, 2.2, 0), k + Vector3(0, 1.0, 0), 46.0],
		[k + side * 9.0 - fwd * 12.0 + Vector3(0, 16.0, 0), k + fwd * 8.0 + Vector3(0, 0.0, 0), 52.0], Tween.TRANS_SINE, Tween.EASE_IN)
	cs.fade(27.8, 1.2, 1.0)
	cs.length = 29.0
	return true


func _start_cold_open() -> void:
	main.time_of_day = 0.965
	player.crouched = true
	_place(_kneel, _kneel_yaw)
	if player.sheath != null:
		player.sheath.sheathe(true)
	_keeper.set("_talk_cd", 999.0) # his own muttering waits till the scene is over
	_lit.light_energy = 1.3
	_lit.position = Vector3(-0.4, 1.0, 1.2)


## Beat 3: his right hand to the dead man's jaw, turns it; a lean over the body.
func _touch(a: float, _dt: float) -> void:
	if ik == null or _body == null:
		return
	var t := a * 4.2
	var w := _ramp(t, 0.3, 1.0, 3.7, 4.2)
	var neck := _bone_of(_body, ["neck", "Neck", "Head", "head"])
	ik.arms.R.weight = w
	ik.arms.R.pole = Vector3(-0.7, -0.5, -0.2)
	ik.arms.R.target = Transform3D(Basis(), neck + Vector3(0, 0.06 - 0.03 * sin(clampf(t - 1.2, 0.0, 1.5) * PI / 1.5), 0))
	ik.chest_pitch = 0.55 * w
	ik.head_pitch = 0.18 * w


# ================================================================ NIGHT 1 AFTERMATH
func _build_aftermath() -> bool:
	var p: Vector3 = _at
	p.y = main.ground_y(p.x, p.z)
	var from: Vector3 = player.global_position
	var dir := Vector3(p.x - from.x, 0, p.z - from.z)
	dir = dir.normalized() if dir.length() > 0.3 else Vector3(0, 0, 1)
	var start := p - dir * 2.3
	start.y = main.ground_y(start.x, start.z)
	var stop := p - dir * 0.62
	stop.y = main.ground_y(stop.x, stop.z)
	var yaw := atan2(dir.x, dir.z)
	var side := Vector3(dir.z, 0, -dir.x)
	_amp_rest = p + side * 0.08 + Vector3(0, 0.03, 0)
	_amp = _ampoule()
	_amp.global_position = _amp_rest + side * 0.45
	_saved_start = start
	_saved_stop = stop
	_saved_yaw = yaw
	# 1  ground level: the ampoule rolls to a stop; his boots walk into frame behind it
	cs.at(0.0, func(): beat = 1)
	cs.shot(0.0, 3.4, [_amp_rest - side * 0.9 + dir * 0.7 + Vector3(0, 0.16, 0), _amp_rest + Vector3(0, 0.05, 0), 34.0],
		[_amp_rest - side * 0.75 + dir * 0.6 + Vector3(0, 0.14, 0), _amp_rest - dir * 0.6 + Vector3(0, 0.25, 0), 34.0])
	cs.action(0.0, 1.6, func(a, _dt):
		_amp.global_position = (_amp_rest + side * 0.45).lerp(_amp_rest, 1.0 - pow(1.0 - a, 2.0))
		_amp.rotation = Vector3(0, yaw, PI * 0.5 + a * 7.0))
	cs.action(0.6, 3.2, func(a, _dt):
		var q := start.lerp(stop, _smooth(a))
		_place(q, yaw)
		player.velocity = dir * (1.3 if a < 0.95 else 0.0))
	# 2  he crouches and picks it up
	cs.at(3.4, func():
		beat = 2
		player.velocity = Vector3.ZERO
		player.crouched = true)
	cs.shot(3.4, 6.4, [stop + side * 2.3 + dir * 1.7 + Vector3(0, 0.95, 0), stop + dir * 0.25 + Vector3(0, 0.7, 0), 40.0],
		[stop + side * 2.0 + dir * 1.5 + Vector3(0, 1.2, 0), stop + dir * 0.2 + Vector3(0, 1.05, 0), 36.0])
	cs.action(3.6, 9.6, _pick)
	# 3  close, at his eye line (Group L: the old low angle filmed his coat): the ampoule held up
	# beside his face in the foreground, his eyes on the upper third behind it
	cs.at(6.4, func(): beat = 3)
	var face_at := func(): return Face.points_of(player.model_root, "sol").get("eye", stop + Vector3(0, 1.72, 0))
	var two_shot := func(): return (face_at.call() as Vector3).lerp(_amp.global_position, 0.4) - Vector3(0, 0.05, 0)
	cs.shot(6.4, 11.2, [func(): return (face_at.call() as Vector3) + dir * 1.0 + side * 0.26 + Vector3(0, 0.01, 0), two_shot, 30.0],
		[func(): return (face_at.call() as Vector3) + dir * 0.9 + side * 0.22 + Vector3(0, 0.0, 0), two_shot, 27.0])
	cs.face_light(6.2, 11.6, face_at, [player.model_root])
	_say(6.7, "story_af_sol_1")
	_say(8.1, "story_af_nia_1")
	_say(9.8, "story_af_sol_2")
	cs.length = 11.8
	return true


var _dusk_at := Vector3.INF
var _dusk_yaw := 0.0
var _saved_start := Vector3.ZERO
var _saved_stop := Vector3.ZERO
var _saved_yaw := 0.0


func _start_aftermath() -> void:
	_place(_saved_start, _saved_yaw)
	_lit.light_color = Color(1.0, 0.55, 0.45)
	_lit.light_energy = 1.2


## The pick-up: the right hand down to the glass, it rides the hand up to his eyeline.
func _pick(a: float, _dt: float) -> void:
	if ik == null:
		return
	var t := 3.6 + a * 6.0
	var reach := _ramp(t, 3.7, 4.5, 8.8, 9.6)
	var hand_xf := _bone("RightHand")
	var head := _bone("Head").origin
	var fwd := Vector3(sin(_saved_yaw), 0, cos(_saved_yaw))
	var lift := _smooth(clampf((t - 4.9) / 1.3, 0.0, 1.0))
	var eye := head + fwd * 0.42 - Vector3(fwd.z, 0, -fwd.x) * 0.1 + Vector3(0, 0.06, 0) # up beside his face, his right hand
	var target := _amp_rest.lerp(eye, lift) if t >= 4.6 else _amp_rest + Vector3(0, 0.04, 0)
	if lift > 0.05 and player.crouched:
		player.crouched = false
	ik.arms.R.weight = reach
	ik.arms.R.pole = Vector3(-0.7, -0.6, 0.0)
	ik.arms.R.target = Transform3D(Basis(), target)
	ik.chest_pitch = 0.4 * reach * (1.0 - lift)
	ik.head_pitch = 0.2 * reach
	if t >= 4.6 and _amp != null:
		_amp.global_position = hand_xf.origin + fwd * 0.04 + Vector3(0, 0.03, 0)
		_amp.rotation = Vector3(0, _saved_yaw + PI * 0.5, PI * 0.5 * (1.0 - lift) + 0.05)


# ================================================================ ACT I FINAL DUSK
## Where he stands for the dusk (Group L): on the plaza's south side, the cathedral's west front
## ahead across the Undercroft well, so the over-the-shoulder shot looks at St. Jerome's and not at
## whatever wall the Final Night dropped him by. He goes back where he was afterwards.
const DUSK_SPOT := Vector3(2.4, 0.0, 9.0)


func _build_dusk() -> bool:
	var k: Vector3 = player.global_position
	var yaw: float = player.facing
	if main.city != null:
		k = DUSK_SPOT
		k.y = main.ground_y(k.x, k.z)
		yaw = atan2(-k.x, -26.0 - k.z) + 0.35 # turned a little off the cathedral; beat 3 turns him to it
		_dusk_at = k
		_dusk_yaw = yaw
	var fwd := Vector3(sin(yaw), 0, cos(yaw))
	var side := Vector3(fwd.z, 0, -fwd.x)
	# close-ups aim just under the eyes: the eye line lands on the upper third (Group L)
	var head := func(): return Face.points_of(player.model_root, "sol").get("eye", player.global_position + Vector3(0, 1.72, 0)) - Vector3(0, 0.06, 0)
	# 1  St. Jerome's west front in the fog, a slow push up the towers; the broadcast starts
	cs.at(0.0, func(): beat = 1)
	cs.shot(0.0, 5.2, [Vector3(4.0, 2.2, 12.0), Vector3(0.0, 16.0, -26.0), 50.0],
		[Vector3(2.5, 3.2, 4.0), Vector3(0.0, 19.0, -26.0), 46.0], Tween.TRANS_SINE, Tween.EASE_IN_OUT)
	cs.at(0.3, func(): Audio.play("thunder", -8.0, 0.05))
	_say(0.6, "story_fd_lucien")
	_say(2.7, "story_fd_sera_1")
	# 2  Sol, close, listening; he lifts his head
	cs.at(5.2, func(): beat = 2)
	cs.shot(5.2, 9.2, [k + fwd * 0.95 + side * 0.35 + Vector3(0, 1.62, 0), head, 32.0],
		[k + fwd * 0.8 + side * 0.28 + Vector3(0, 1.64, 0), head, 29.0])
	cs.face_light(5.2, 9.2, func(): return Face.points_of(player.model_root, "sol").get("eye", head.call()), [player.model_root])
	_say(5.5, "story_fd_sera_2")
	_say(7.6, "story_fd_sol_1")
	cs.action(5.2, 7.5, func(a, _dt):
		if ik != null:
			ik.head_pitch = lerpf(0.15, -0.06, _smooth(a)))
	# 3  over his shoulder toward the cathedral, the fog between them
	cs.at(9.2, func(): beat = 3)
	var toward := Vector3(-k.x, 0, -26.0 - k.z).normalized()
	cs.shot(9.2, 13.4, [k - toward * 1.4 + Vector3(toward.z, 0, -toward.x) * 0.5 + Vector3(0, 1.75, 0), k + toward * 30.0 + Vector3(0, 9.0, 0), 44.0],
		[k - toward * 1.1 + Vector3(toward.z, 0, -toward.x) * 0.45 + Vector3(0, 1.72, 0), k + toward * 30.0 + Vector3(0, 9.0, 0), 38.0])
	cs.action(9.0, 9.8, func(a, _dt): _place(k, lerp_angle(yaw, atan2(toward.x, toward.z), _smooth(a))))
	_say(9.4, "story_fd_sera_3")
	# 4  his face again; Nia, quietly
	cs.at(13.4, func(): beat = 4)
	cs.shot(13.4, 16.6, [k + toward * 0.9 - Vector3(toward.z, 0, -toward.x) * 0.3 + Vector3(0, 1.6, 0), head, 30.0],
		[k + toward * 0.82 - Vector3(toward.z, 0, -toward.x) * 0.26 + Vector3(0, 1.62, 0), head, 28.0])
	cs.face_light(13.4, 16.6, func(): return Face.points_of(player.model_root, "sol").get("eye", head.call()), [player.model_root])
	_say(13.6, "story_fd_nia_1")
	cs.length = 16.6
	return true


# ================================================================ props and helpers
func _corpse(at: Vector3, yaw: float) -> Node3D:
	var ps := load(CIV) as PackedScene
	if ps == null:
		return null
	var root := Node3D.new()
	root.name = "StoryBody"
	main.add_child(root)
	root.global_position = at
	root.rotation.y = yaw
	var model := ps.instantiate() as Node3D
	root.add_child(model)
	var sk := model.get_node_or_null("Skeleton") as Skeleton3D
	var mesh := sk.get_node_or_null("Body") as MeshInstance3D if sk != null else null
	if mesh != null:
		var h := mesh.get_aabb().size.y
		if h > 0.1:
			model.scale = Vector3.ONE * (1.78 / h)
	NpcLook.apply(model, THAD_LOOK)
	var anim := model.get_node_or_null("AnimationPlayer") as AnimationPlayer
	if anim != null and anim.has_animation("death"):
		anim.play("death")
		anim.seek(anim.current_animation_length - 0.05, true)
		anim.advance(0.0)
		anim.pause()
	_props.append(root)
	return root


## A small hospital ampoule: clear glass, dark blood inside, a yellowed paper label.
func _ampoule() -> Node3D:
	var root := Node3D.new()
	root.name = "StoryAmpoule"
	main.add_child(root)
	var glass := MeshInstance3D.new()
	var cm := CylinderMesh.new()
	cm.top_radius = 0.011
	cm.bottom_radius = 0.011
	cm.height = 0.075
	glass.mesh = cm
	var gm := StandardMaterial3D.new()
	gm.albedo_color = Color(0.85, 0.9, 0.92, 0.35)
	gm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	gm.roughness = 0.05
	gm.metallic_specular = 0.9
	glass.material_override = gm
	root.add_child(glass)
	var blood := MeshInstance3D.new()
	var bm := CylinderMesh.new()
	bm.top_radius = 0.0085
	bm.bottom_radius = 0.0085
	bm.height = 0.05
	blood.mesh = bm
	var bmat := StandardMaterial3D.new()
	bmat.albedo_color = Color(0.32, 0.0, 0.02)
	bmat.emission_enabled = true
	bmat.emission = Color(0.55, 0.02, 0.04)
	bmat.emission_energy_multiplier = 0.9
	blood.material_override = bmat
	blood.position.y = -0.008
	root.add_child(blood)
	var label := MeshInstance3D.new()
	var lm := CylinderMesh.new()
	lm.top_radius = 0.0115
	lm.bottom_radius = 0.0115
	lm.height = 0.026
	label.mesh = lm
	var lmat := StandardMaterial3D.new()
	lmat.albedo_color = Color(0.86, 0.8, 0.62)
	lmat.roughness = 0.9
	label.material_override = lmat
	label.position.y = 0.012
	root.add_child(label)
	var text := Label3D.new()
	text.text = "MARROW, INFANT\nPVG 1979 · LOT 7"
	text.font_size = 22
	text.pixel_size = 0.00042
	text.modulate = Color(0.12, 0.08, 0.06)
	text.outline_size = 0
	text.position = Vector3(0, 0.012, 0.0122)
	text.billboard = BaseMaterial3D.BILLBOARD_DISABLED
	root.add_child(text)
	_props.append(root)
	return root


func _place(p: Vector3, yaw: float) -> void:
	if not player.is_inside_tree():
		return
	# stand him on whatever collider is under the mark (the ground mesh can sit off the height map)
	var q := PhysicsRayQueryParameters3D.create(p + Vector3(0, 1.2, 0), p - Vector3(0, 2.0, 0), 1)
	q.exclude = [player.get_rid()]
	var hit: Dictionary = player.get_world_3d().direct_space_state.intersect_ray(q)
	if not hit.is_empty():
		p.y = float(hit.position.y)
	player.global_position = p + Vector3(0, 0.03, 0)
	player.facing = yaw
	if player.visual != null:
		player.visual.rotation.y = yaw
	# his physics step is off: settle him on the floor so the clips read "grounded", not the fall pose
	var v: Vector3 = player.velocity
	player.velocity = Vector3(0, -4.0, 0)
	player.move_and_slide()
	player.velocity = Vector3(v.x, 0.0, v.z)


func _bone(n: String) -> Transform3D:
	if skel == null:
		return player.global_transform
	var b := skel.find_bone(n)
	return skel.global_transform * skel.get_bone_global_pose(b) if b >= 0 else player.global_transform


func _bone_of(root: Node3D, names: Array) -> Vector3:
	var sk := root.find_child("Skeleton", true, false) as Skeleton3D
	if sk == null:
		return root.global_position + Vector3(0, 0.25, 0)
	for n in names:
		var b := sk.find_bone(n)
		if b >= 0:
			return (sk.global_transform * sk.get_bone_global_pose(b)).origin
	return root.global_position + Vector3(0, 0.25, 0)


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


## His physics step is off, so the CharacterBody's floor flag goes stale and the clips would blend
## in the fall pose: hold the air blend at zero after player.gd has set it (late process priority).
func _process(_delta: float) -> void:
	if cs == null or not cs.playing or player == null:
		return
	var ma = player.get("mod_anim")
	if ma != null and ma.tree != null:
		ma.air = 0.0
		ma.was_air = true
		ma.tree.set("parameters/air/blend_amount", 0.0)


func _exit_tree() -> void:
	if not done and player != null and is_instance_valid(player):
		_restore()
