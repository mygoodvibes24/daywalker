extends Node
## A small reusable in-engine cutscene player: a shot list of camera moves, timed actor actions and
## dialogue, with letterbox bars, a fade and a skip. The Begin the Hunt cutscene
## (cutscene/hunt_cutscene.gd) is built on it; a boss intro would build its own timeline the same way:
##
##   var cs := Cutscene.new()
##   add_child(cs)
##   cs.shot(0.0, 4.0, [cam_from, look_from, 40.0], [cam_to, look_to, 36.0])   # a dolly between keyframes
##   cs.action(0.5, 3.0, func(k, dt): ...)          # per frame while t is in [0.5, 3.0]; k runs 0..1
##   cs.at(2.0, func(): ...)                          # once
##   cs.line(2.5, "menu_lair_08a")                    # a voiced line / subtitle (Dialogue autoload)
##   cs.fade(9.0, 1.0)                                # to black by t = 10
##   cs.finished.connect(func(skipped): ...)
##   cs.play()
##
## A shot's position / look point may be a Callable (returns a Vector3) to track a moving actor.
## Skip: Esc, Enter, Space, pad A, pad B or Start once `skip_after` seconds have passed. On a skip the
## remaining actions and events do not run; `finished(true)` lets the owner jump to the end state.
## Time runs on real seconds (unaffected by Engine.time_scale) and keeps going while paused.

signal finished(skipped: bool)

## Screenshot runs: cap one frame's step (s) so a slow software renderer doesn't jump past beats
## (0: real time).
static var max_step := 0.0

var length := 0.0
var t := 0.0
var skip_after := 0.5
var playing := false
var done := false
var skipped := false
var camera: Camera3D
var handheld := 0.012 # m of slow handheld sway on every shot (0: locked off)
var letterbox := 0.11 # share of the screen height each bar takes
var dof := true # far depth of field on shots that ask for it (Forward+ only; ignored by the compatibility renderer)
var shot_index := -1 # the shot on screen (tests / screenshots)
var _shots: Array = [] # {t0, t1, from, to, trans, ease, focus}
var _actions: Array = [] # {t0, t1, fn, ended}
var _events: Array = [] # {t, fn, fired}
var _fades: Array = [] # {t0, dur, to}
var _layer: CanvasLayer
var _bars: Array[ColorRect] = []
var _fade_rect: ColorRect
var _attrs: CameraAttributesPractical
var _prev_cam: Camera3D
## Close-up light (round 5, Group L): see face_light().
const FACE_LAYER := 1 << 19
var _key: DirectionalLight3D
var _rim: DirectionalLight3D
var _face_lit := false
var face_lit_k := 0.0 # tests: how much close-up light is on now
## Pull the camera in front of any wall between it and its look point (scenes staged where the
## player happens to stand; the lair cutscene is built for its set and leaves it off).
var clear_view := false
var clear_exclude: Array[RID] = []


func shot(t0: float, t1: float, from: Array, to: Array = [], trans := Tween.TRANS_SINE, ease := Tween.EASE_IN_OUT, focus := -1.0) -> void:
	_shots.append({"t0": t0, "t1": t1, "from": from, "to": to if not to.is_empty() else from, "trans": trans, "ease": ease, "focus": focus})
	length = maxf(length, t1)


func action(t0: float, t1: float, fn: Callable) -> void:
	_actions.append({"t0": t0, "t1": t1, "fn": fn, "ended": false})
	length = maxf(length, t1)


func at(time: float, fn: Callable) -> void:
	_events.append({"t": time, "fn": fn, "fired": false})
	length = maxf(length, time)


func line(time: float, id: String) -> void:
	at(time, func():
		var d = get_node_or_null("/root/Dialogue")
		if d != null and d.has_method("play"):
			d.play(id))


## A close-up's face light, from t0 to t1: a soft warm key from the camera's side and a cool rim
## from behind the head, on the actors' meshes only (FACE_LAYER), so a face reads in a dark set
## without lighting the set. Two shadowless directional lights culled to FACE_LAYER (no extra
## omni in the per-object light list, so the scene's light budget is untouched), only
## while a close-up is on screen (they ease in and out over 0.35 s). `head` returns the face's
## centre (a Callable: it tracks the actor); `actors` are the nodes whose meshes take the light.
func face_light(t0: float, t1: float, head: Callable, actors: Array, key := 1.3, rim := 1.6) -> void:
	action(t0, t1, func(_k, _dt):
		for a in actors:
			if a is Node and is_instance_valid(a) and not (a as Node).has_meta("face_layer"):
				(a as Node).set_meta("face_layer", true)
				for g in (a as Node).find_children("*", "GeometryInstance3D", true, false):
					(g as GeometryInstance3D).layers |= FACE_LAYER
		var ease_k := clampf(minf(t - t0, t1 - t) / 0.35, 0.0, 1.0)
		_face_tick(head.call(), key * ease_k, rim * ease_k)
		face_lit_k = ease_k)


func _face_tick(h: Vector3, key: float, rim: float) -> void:
	if camera == null:
		return
	if _key == null:
		_key = _face_omni(Color(1.0, 0.84, 0.7))
		_rim = _face_omni(Color(0.62, 0.74, 1.0))
	_face_lit = true
	var dir := h - camera.global_position
	dir.y = 0.0
	dir = dir.normalized() if dir.length() > 0.01 else Vector3.FORWARD
	var right := dir.cross(Vector3.UP).normalized()
	_aim_light(_key, h, h - dir * 0.6 + right * 0.42 + Vector3(0, 0.22, 0))
	_aim_light(_rim, h, h + dir * 0.5 - right * 0.32 + Vector3(0, 0.2, 0))
	_key.light_energy = key * 0.4 # directional: no falloff, so about what the old 1.4 m omnis gave at the face
	_rim.light_energy = rim * 0.45
	_key.visible = key > 0.001
	_rim.visible = rim > 0.001


func _aim_light(l: Node3D, h: Vector3, from: Vector3) -> void:
	l.global_position = from
	if from.distance_to(h) > 0.01:
		l.look_at(h, Vector3.UP if absf((h - from).normalized().y) < 0.98 else Vector3.FORWARD)


func _face_omni(col: Color) -> DirectionalLight3D:
	var l := DirectionalLight3D.new()
	l.light_color = col
	l.shadow_enabled = false
	l.sky_mode = DirectionalLight3D.SKY_MODE_LIGHT_ONLY
	l.light_specular = 0.35
	l.light_cull_mask = FACE_LAYER
	l.visible = false
	add_child(l)
	l.top_level = true
	return l


## Where a face sits in the picture (tests, framing): coordinates in the letterboxed picture, 0..1
## from its top-left, of the eye line, the top of the head and the chin; "in" is true when the
## whole head (top to chin) is inside the picture and in front of the camera.
func face_frame(eye: Vector3, top: Vector3, chin: Vector3) -> Dictionary:
	if camera == null:
		return {"in": false}
	var vp := camera.get_viewport()
	var size := vp.get_visible_rect().size if vp != null else Vector2(1280, 720)
	var bar := size.y * letterbox
	var pic := size.y - 2.0 * bar
	var r := {"in": true}
	for k in ["eye", "top", "chin"]:
		var p: Vector3 = eye if k == "eye" else (top if k == "top" else chin)
		if camera.is_position_behind(p):
			r["in"] = false
			r[k] = Vector2(-1, -1)
			continue
		var s := camera.unproject_position(p)
		var f := Vector2(s.x / size.x, (s.y - bar) / pic)
		r[k] = f
		if f.x < 0.0 or f.x > 1.0 or f.y < 0.0 or f.y > 1.0:
			r["in"] = false
	return r


## Fade to black over `dur` seconds from t0 (to = 0.0 fades back in).
func fade(t0: float, dur: float, to := 1.0) -> void:
	_fades.append({"t0": t0, "dur": maxf(dur, 0.01), "to": to})
	length = maxf(length, t0 + dur)


func play() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	var vp := get_viewport()
	_prev_cam = vp.get_camera_3d() if vp != null else null
	camera = Camera3D.new()
	camera.name = "CutsceneCam"
	camera.near = 0.03
	if dof:
		_attrs = CameraAttributesPractical.new()
		_attrs.dof_blur_far_enabled = false
		_attrs.dof_blur_amount = 0.08
		camera.attributes = _attrs
	add_child(camera)
	camera.top_level = true
	_build_overlay()
	_shots.sort_custom(func(a, b): return a.t0 < b.t0)
	t = 0.0
	playing = true
	_apply(0.0)
	camera.current = true


func skip() -> void:
	if not playing or t < skip_after:
		return
	skipped = true
	_end()


func _end() -> void:
	if done:
		return
	playing = false
	done = true
	finished.emit(skipped)


## Hand the screen back (the owner calls this once it no longer needs the cutscene camera).
func release() -> void:
	if camera != null and camera.current and _prev_cam != null and is_instance_valid(_prev_cam):
		_prev_cam.current = true
	if _layer != null:
		_layer.queue_free()


func set_fade(a: float) -> void:
	if _fade_rect != null:
		_fade_rect.color.a = clampf(a, 0.0, 1.0)


func fade_alpha() -> float:
	return _fade_rect.color.a if _fade_rect != null else 0.0


func bars_visible() -> bool:
	return not _bars.is_empty() and _bars[0].visible and _bars[0].size.y > 1.0


func _build_overlay() -> void:
	_layer = CanvasLayer.new()
	_layer.layer = 40
	add_child(_layer)
	for top in [true, false]:
		var r := ColorRect.new()
		r.color = Color(0, 0, 0, 1)
		r.mouse_filter = Control.MOUSE_FILTER_IGNORE
		r.anchor_right = 1.0
		if top:
			r.anchor_bottom = 0.0
		else:
			r.anchor_top = 1.0
			r.anchor_bottom = 1.0
		_layer.add_child(r)
		_bars.append(r)
	_fade_rect = ColorRect.new()
	_fade_rect.color = Color(0, 0, 0, 0)
	_fade_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_fade_rect.set_anchors_preset(Control.PRESET_FULL_RECT)
	_layer.add_child(_fade_rect)


func _process(delta: float) -> void:
	if not playing:
		return
	var dt := delta / maxf(Engine.time_scale, 0.01)
	if max_step > 0.0:
		dt = minf(dt, max_step)
	t += dt
	_apply(dt)
	if t >= length:
		_end()


func _apply(dt: float) -> void:
	_face_lit = false
	# the bars slide in over the first half second
	var h := get_viewport().get_visible_rect().size.y * letterbox * clampf(t / 0.5, 0.0, 1.0)
	if _bars.size() == 2:
		_bars[0].offset_bottom = h
		_bars[1].offset_top = -h
	for e in _events:
		if not e.fired and t >= float(e.t):
			e.fired = true
			(e.fn as Callable).call()
	for a in _actions:
		if a.ended or t < float(a.t0):
			continue
		var span := maxf(float(a.t1) - float(a.t0), 0.001)
		var k := clampf((t - float(a.t0)) / span, 0.0, 1.0)
		(a.fn as Callable).call(k, dt)
		if t >= float(a.t1):
			a.ended = true
	for f in _fades:
		if t >= float(f.t0):
			var k := clampf((t - float(f.t0)) / float(f.dur), 0.0, 1.0)
			if k < 1.0 or not f.has("done"):
				if not f.has("from"):
					f["from"] = fade_alpha()
				set_fade(lerpf(float(f.from), float(f.to), k))
				if k >= 1.0:
					f["done"] = true
	if not _face_lit and _key != null:
		_key.visible = false
		_rim.visible = false
		face_lit_k = 0.0
	_camera_tick()


func _camera_tick() -> void:
	var cur = null
	var idx := -1
	for i in _shots.size():
		if t >= float(_shots[i].t0) - 0.0001:
			cur = _shots[i]
			idx = i
	if cur == null:
		return
	shot_index = idx
	var span := maxf(float(cur.t1) - float(cur.t0), 0.001)
	var k: float = Tween.interpolate_value(0.0, 1.0, clampf(t - float(cur.t0), 0.0, span), span, cur.trans, cur.ease)
	var pos := _v(cur.from[0]).lerp(_v(cur.to[0]), k)
	var look := _v(cur.from[1]).lerp(_v(cur.to[1]), k)
	var fov := lerpf(float(cur.from[2]), float(cur.to[2]), k)
	if handheld > 0.0:
		pos += Vector3(sin(t * 0.61) + 0.5 * sin(t * 1.37), sin(t * 0.83 + 1.1) * 0.7, cos(t * 0.53)) * handheld
		look += Vector3(sin(t * 0.47 + 0.4), sin(t * 0.71) * 0.6, 0.0) * handheld * 0.6
	if clear_view and camera.is_inside_tree() and pos.distance_to(look) > 0.3:
		# a shot staged wherever the player happens to be: never film the inside of a wall
		var q := PhysicsRayQueryParameters3D.create(look, pos, 1)
		q.exclude = clear_exclude
		var hit: Dictionary = camera.get_world_3d().direct_space_state.intersect_ray(q)
		if not hit.is_empty():
			pos = (hit.position as Vector3) + (look - pos).normalized() * 0.18
	if pos.distance_to(look) > 0.001:
		var up := Vector3.UP if absf((look - pos).normalized().y) < 0.98 else Vector3.FORWARD
		camera.global_transform = Transform3D(Basis.looking_at(look - pos, up), pos)
	camera.fov = fov
	if _attrs != null:
		var focus := float(cur.focus)
		_attrs.dof_blur_far_enabled = focus > 0.0
		if focus > 0.0:
			_attrs.dof_blur_far_distance = focus
			_attrs.dof_blur_far_transition = maxf(focus * 0.8, 1.0)


func _v(x) -> Vector3:
	return (x as Callable).call() if x is Callable else x


func _input(event: InputEvent) -> void:
	if not playing:
		return
	var hit := false
	if event is InputEventKey and event.pressed and not event.echo:
		hit = event.keycode in [KEY_ESCAPE, KEY_ENTER, KEY_KP_ENTER, KEY_SPACE]
	elif event is InputEventJoypadButton and event.pressed:
		hit = event.button_index in [JOY_BUTTON_A, JOY_BUTTON_B, JOY_BUTTON_START]
	if not hit:
		return
	get_viewport().set_input_as_handled() # nothing under the cutscene sees the press
	skip()
