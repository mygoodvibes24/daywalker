extends Node3D
## The Descent: Sol's entrance into a Hunt. A ~3 s cinematic at one of the deployment
## points on the map edge (never the plaza): climbing out of a Vesper Line station mouth,
## bursting up through a storm-drain manhole, dropping off a roofline with a landing slam,
## climbing a quay ladder out of the river, walking out of the pines on a trail, or poling
## in across the bayou in a skiff, while the camera swoops in. Control is handed over at the end.

const HFx = preload("res://scripts/hunt/hunt_fx.gd")
const Dressing = preload("res://scripts/hunt/poi_dressing.gd")

signal finished

var main: Main
var point: Dictionary
var cam: Camera3D
var t := 0.0
var dur := 3.0
var playing := false
var cam_from := Vector3.ZERO
var cam_to := Vector3.ZERO
var dressing := {}
var slammed := false
var tw: Tween
var _last_pos := Vector3.ZERO
var _ground_y := 0.0


## Build the dressing for every deployment point (they're part of the city in any Hunt).
static func build_points(parent: Node3D) -> Dictionary:
	var out := {}
	for d in preload("res://scripts/hunt/hunt_config.gd").DEPLOY_POINTS:
		var root := Node3D.new()
		root.name = "Deploy_" + d.name.replace(" ", "_").replace(".", "")
		parent.add_child(root)
		root.position = Vector3(d.pos.x, preload("res://scripts/map/terrain.gd").height_at(d.pos.x, d.pos.z), d.pos.z) # TERRAIN HOOK
		if d.get("built", false):
			out[d.name] = {} # VELVET UNDER HOOK: a real station head (map/vesper_subway.gd), no pit dressing
			continue
		out[d.name] = Dressing.deploy_point(d.type, root, d.face)
	return out


func play(p: Dictionary, dressings: Dictionary) -> void:
	point = p
	dressing = dressings.get(p.name, {})
	var pl = main.player
	var face: Vector3 = p.face
	var yaw := atan2(face.x, face.z)
	pl.set_physics_process(false)
	pl.velocity = Vector3.ZERO
	pl.facing = yaw
	pl.visual.rotation.y = yaw
	pl.cam_yaw = atan2(-face.x, -face.z) # the follow camera ends up behind him, looking in
	pl.cam_pitch = -0.22
	cam = Camera3D.new()
	cam.fov = 62.0
	if pl.camera != null:
		cam.far = pl.camera.far # the follow camera's far plane (atmosphere.gd _set_far): nothing past the fog
	add_child(cam)
	cam.current = true
	var pos: Vector3 = p.pos
	var side := Vector3(face.z, 0, -face.x)
	tw = create_tween()
	match p.type:
		"subway":
			dur = 3.0
			pl.global_position = pos - face * 3.6 + Vector3(0, -2.6, 0)
			tw.tween_property(pl, "global_position", pos - face * 1.7 + Vector3(0, -0.7, 0), 1.4).set_trans(Tween.TRANS_SINE)
			tw.tween_property(pl, "global_position", pos + face * 1.2 + Vector3(0, 0.15, 0), 0.9).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
			cam_from = pos + face * 5.5 + side * 2.0 + Vector3(0, 0.6, 0)
			cam_to = pos - face * 3.4 + side * 1.2 + Vector3(0, 2.6, 0)
		"manhole":
			dur = 2.6
			pl.global_position = pos + Vector3(0, -2.2, 0)
			tw.tween_property(pl, "global_position", pos + face * 0.6 + Vector3(0, 3.2, 0), 0.55).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
			tw.tween_property(pl, "global_position", pos + face * 1.6 + Vector3(0, 0.15, 0), 0.45).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
			tw.tween_callback(_slam.bind(0.25))
			if dressing.has("cover"):
				var cover: Node3D = dressing.cover
				var ct := create_tween()
				ct.tween_property(cover, "position", cover.position + Vector3(0.6, 2.4, 0.2), 0.35).set_ease(Tween.EASE_OUT)
				ct.parallel().tween_property(cover, "rotation", Vector3(2.8, 0.7, 1.2), 0.7)
				ct.tween_property(cover, "position", cover.position + Vector3(1.6, 0.04, 0.9), 0.4).set_ease(Tween.EASE_IN)
			HFx.puff(main, pos + Vector3(0, 0.2, 0), Color(0.22, 0.2, 0.19), 10, 0.14, 1.6)
			cam_from = pos + face * 6.0 + side * 3.0 + Vector3(0, 1.0, 0)
			cam_to = pos - face * 2.4 + side * 1.0 + Vector3(0, 2.8, 0)
		"ladder":
			# up the quay ladder out of the black river
			dur = 2.8
			pl.global_position = pos - face * 3.4 + Vector3(0, -2.4, 0)
			tw.tween_property(pl, "global_position", pos - face * 3.2 + Vector3(0, 0.4, 0), 1.3).set_trans(Tween.TRANS_SINE)
			tw.tween_property(pl, "global_position", pos + face * 1.0 + Vector3(0, 0.15, 0), 0.8).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
			cam_from = pos + face * 6.0 + side * 3.5 + Vector3(0, 0.8, 0)
			cam_to = pos - face * 2.8 + side * 1.2 + Vector3(0, 2.7, 0)
		"trail":
			# out of the trees along the trail
			dur = 2.6
			pl.global_position = pos - face * 9.0 + Vector3(0, 0.15, 0)
			tw.tween_property(pl, "global_position", pos + face * 1.0 + Vector3(0, 0.15, 0), 2.2).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
			cam_from = pos + face * 7.0 - side * 3.0 + Vector3(0, 1.2, 0)
			cam_to = pos - face * 3.0 + side * 1.2 + Vector3(0, 2.6, 0)
		"boat":
			# poled in across the swamp in a skiff, then a hop onto the boards
			dur = 3.2
			var boat: Node3D = dressing.get("boat")
			var moored := pos - face * 1.8
			if boat != null:
				boat.global_position = moored - face * 12.0 + Vector3(0, 0.05, 0)
				var bt := create_tween()
				bt.tween_property(boat, "global_position", moored + Vector3(0, 0.05, 0), 2.0).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
			pl.global_position = moored - face * 12.0 + Vector3(0, 0.45, 0)
			tw.tween_property(pl, "global_position", moored + Vector3(0, 0.45, 0), 2.0).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
			tw.tween_property(pl, "global_position", pos + face * 1.2 + Vector3(0, 1.4, 0), 0.3).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
			tw.tween_property(pl, "global_position", pos + face * 1.8 + Vector3(0, 0.15, 0), 0.3).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
			tw.tween_callback(_slam.bind(0.2))
			cam_from = pos + face * 5.0 + side * 6.0 + Vector3(0, 2.0, 0)
			cam_to = pos - face * 3.0 + side * 1.4 + Vector3(0, 2.6, 0)
		_: # rooftop
			dur = 3.2
			pl.global_position = pos - face * 5.0 + side * 6.0 + Vector3(0, 14.0, 0)
			tw.tween_interval(0.7)
			tw.tween_property(pl, "global_position", pos + Vector3(0, 0.15, 0), 0.75).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
			tw.tween_callback(_slam.bind(1.0))
			# V9 (critic R4) / Group M: the camera used to start 24 m up and out past the map edge, so
			# the first image of the Hunt was the backdrop's window-grid boxes and the far HLOD band
			# under the haze. It starts low behind the drop now, looking in over the street at Sol on
			# the roofline against the sky (the horizon sits at the frame's foot), and follows him down.
			cam_from = pos - face * 13.0 + side * 2.0 + Vector3(0, 9.0, 0)
			cam_to = pos - face * 3.6 + side * 1.4 + Vector3(0, 2.6, 0)
	cam.global_position = cam_from
	playing = true
	t = 0.0
	_last_pos = pl.global_position
	_ground_y = float(pos.y)
	_animate(0.0)
	if main.hud != null:
		main.hud.announce("THE HUNT BEGINS\n" + p.name)


func _slam(power: float) -> void:
	if slammed:
		return
	slammed = true
	var pos: Vector3 = main.player.global_position
	HFx.explosion(main, pos, 3.0 + 6.0 * power, Color(1.0, 0.2, 0.15), "dust", 0.5 + 0.7 * power) # VFX: Sol lands
	HFx.puff(main, pos + Vector3(0, 0.3, 0), Color(0.22, 0.2, 0.19), 12, 0.16, 2.0 + 3.0 * power)
	main.player.shake = maxf(main.player.shake, 0.3 + 0.4 * power)
	main.rumble(0.4, 0.8 * power, 0.35)
	if power > 0.5:
		main.set_slowmo(0.35, 0.35)


## QA3 #2: the player's physics step (which feeds his clips) is off for the Descent, so he slid
## along in the bind pose. Feed the animation here instead: a walk or run out of the trees and up
## the stairs or ladder, standing on the skiff, the jump / fall clip while airborne.
func _animate(delta: float) -> void:
	var pl = main.player
	var ma = pl.get("mod_anim")
	if ma == null or ma.tree == null:
		return
	if not ma.tree.active:
		ma.tree.active = true
	# tick the clips from here (manual mode) so nothing that waits on the player's physics step can
	# leave the skeleton at rest; finish() hands the tree back to its physics callback
	ma.tree.callback_mode_process = AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_MANUAL
	var p: Vector3 = pl.global_position
	var v := (p - _last_pos) / maxf(delta, 0.0001) if delta > 0.0 else Vector3.ZERO
	_last_pos = p
	var hs := Vector2(v.x, v.z).length()
	var type := String(point.get("type", ""))
	var airborne := false
	match type:
		"manhole", "rooftop":
			airborne = p.y > _ground_y + 0.45 # bursting up / dropping off the roof: the jump clip
		"boat":
			airborne = p.y > _ground_y + 0.7 # the hop off the skiff onto the boards
			if t < 2.0:
				hs = 0.0 # carried by the skiff: he stands, he doesn't run on the water
	var sh = pl.get("sheath")
	ma.armed = sh == null or sh.drawn
	ma.relaxed = sh != null and not sh.drawn
	ma.in_combat = false
	ma.crouching = false
	ma.update(delta, {"speed": minf(hs, 7.5), "on_floor": not airborne})
	anim_ticks += 1
	ma.tree.advance(delta) # delta 0 on the first frame: pose it now, never the rest pose


var anim_ticks := 0 # smoke test: the Descent drives Sol's clips


func _process(delta: float) -> void:
	if not playing:
		return
	t += delta
	_animate(delta)
	var k := clampf(t / dur, 0.0, 1.0)
	var e := k * k * (3.0 - 2.0 * k)
	cam.global_position = cam_from.lerp(cam_to, e)
	var look: Vector3 = main.player.global_position + Vector3(0, 1.3, 0)
	if cam.global_position.distance_to(look) > 0.5:
		cam.look_at(look, Vector3.UP)
	if t >= dur:
		finish()


## Hand control to the player (also used to skip the cinematic).
func finish() -> void:
	if not playing:
		return
	playing = false
	if tw != null and tw.is_valid():
		tw.kill()
	var pl = main.player
	pl.global_position = Vector3(pl.global_position.x, float(point.get("pos", Vector3.ZERO).y) + 0.15, pl.global_position.z) # TERRAIN HOOK: the point's ground
	pl.set_physics_process(true)
	var ma = pl.get("mod_anim")
	if ma != null and ma.tree != null:
		ma.tree.callback_mode_process = AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_PHYSICS
	if point.has("look"): # QA2 #15: face the open street, not the wall the dressing opens onto
		var lk: Vector3 = point.look
		pl.facing = atan2(lk.x, lk.z)
		pl.visual.rotation.y = pl.facing
		pl.cam_yaw = atan2(-lk.x, -lk.z)
	pl.camera.current = true
	pl.block_attack()
	if cam != null:
		cam.queue_free()
	finished.emit()
