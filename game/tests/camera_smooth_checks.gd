extends RefCounted
## SMOOTHER GAMEPLAY 2: camera steadiness, measured on the frames the screen shows. Run from
## tests/smoke_test.gd (free roam, after camera_checks), or alone:
##   godot --headless -s res://tests/camera_smooth_run.gd
##
## Frames run at 144/s against 60 physics ticks/s (a desktop monitor; the web's frames are uneven the
## same way). A sampler that runs after Sol's _process records the camera's world position and view
## angles each frame, over a scripted fight (three vampires, attacks, lock-on swaps, hits taken) and a
## walk through Belle Rive's rooms (walls, door frames, the collision pull-in). Per run:
##  - judder: the frame-to-frame speed against its 7-frame running mean (RMS, as a share of the mean
##    speed). Stepping with the physics ticks reads 1.5-2.2 here; the smoothed camera 0.05-0.6 (a
##    lunge's or a foot-lock step's start still shows a little through the follow spring).
##  - jerk: RMS third difference of the position (m/s^3) and of the view angle (deg/s^3).
##  - pops: frames where the lens jumped 0.15 m (or 4 degrees) more than its running speed explains.
## Each run is measured with the render interpolation off (the "before") and on.

const FPS := 144
const JUDDER_MAX := 0.65
const POPS_MAX := 3

var tree: SceneTree
var main
var check: Callable
var verbose := false
var results := {}


class Sampler extends Node:
	var cam: Camera3D
	var pos := PackedVector3Array()
	var ang := PackedVector2Array() # yaw, pitch (degrees)
	var t := PackedFloat64Array()
	var shake := PackedVector2Array()
	var clock := 0.0
	var dbg := false
	var ts_prev := 1.0
	func _process(d: float) -> void:
		clock += d / maxf(ts_prev, 0.01) # presentation time: the engine's (smoothed) frame steps, unscaled
		ts_prev = Engine.time_scale # (this frame's delta was scaled by the time scale the frame began with)
		if cam == null or not is_instance_valid(cam):
			return
		var xf := cam.global_transform
		pos.append(xf.origin)
		var f := -xf.basis.z
		ang.append(Vector2(rad_to_deg(atan2(-f.x, -f.z)), rad_to_deg(asin(clampf(f.y, -1.0, 1.0)))))
		t.append(clock)
		shake.append(Vector2(cam.h_offset, cam.v_offset))
		if dbg:
			var sp = cam.get_parent()
			var pl = sp.get_parent().get_parent()
			print("CSF %d z %.3f sx %.3f piv %s cam %s body %s off %s ts %.2f fov %.1f" % [pos.size(), cam.position.z, sp.position.x, sp.get_parent().global_position, xf.origin, pl.global_position, Vector2(cam.h_offset, cam.v_offset), Engine.time_scale, cam.fov])


func _ok(name: String, cond: bool) -> bool:
	return check.call(name, cond)


func _place(p, pos: Vector3, yaw: float) -> void:
	p.global_position = pos
	p.velocity = Vector3.ZERO
	p.cam_yaw = yaw
	p.has_safe = false


## Speeds along a sampled track (m/s or deg/s), one per frame after the first.
static func _speeds(vals: Array, t: PackedFloat64Array) -> Array:
	var out := []
	for i in range(1, vals.size()):
		var dt := maxf(t[i] - t[i - 1], 1e-4)
		out.append(vals[i] / dt)
	return out


## judder, jerk RMS, pops for a per-frame displacement track `d` (vectors) sampled at times `t`.
static func metrics(d: Array, t: PackedFloat64Array, pop: float) -> Dictionary:
	var n := d.size()
	if n < 12:
		return {"judder": 0.0, "jerk": 0.0, "pops": 0, "speed": 0.0}
	var v := [] # velocity per frame
	for i in n:
		var dt := maxf(t[i + 1] - t[i], 1e-4)
		v.append(d[i] / dt)
	var num := 0.0
	var den := 0.0
	var pops := 0
	var cnt := 0
	for i in range(3, n - 3):
		var m = v[i] * 0.0
		for k in range(-3, 4):
			m += v[i + k]
		m /= 7.0
		var e = v[i] - m
		num += e.length_squared() if e is Vector3 or e is Vector2 else e * e
		den += m.length() if m is Vector3 or m is Vector2 else absf(m)
		cnt += 1
		var dt := maxf(t[i + 1] - t[i], 1e-4)
		var lag: float = (d[i] - m * dt).length() if d[i] is Vector3 or d[i] is Vector2 else absf(d[i] - m * dt)
		if lag > pop:
			pops += 1
	var mean_speed := den / maxf(cnt, 1)
	var judder := sqrt(num / maxf(cnt, 1)) / maxf(mean_speed, 0.25)
	var j2 := 0.0
	var jc := 0
	for i in range(3, n):
		var h := maxf((t[i + 1] - t[i - 2]) / 3.0, 1e-4)
		var j = (v[i] - v[i - 1] * 3.0 + v[i - 2] * 3.0 - v[i - 3]) / (h * h)
		j2 += j.length_squared() if j is Vector3 or j is Vector2 else j * j
		jc += 1
	return {"judder": judder, "jerk": sqrt(j2 / maxf(jc, 1)), "pops": pops, "speed": mean_speed}


static func summarize(s: Sampler) -> Dictionary:
	var dp := []
	var da := []
	for i in range(1, s.pos.size()):
		dp.append(s.pos[i] - s.pos[i - 1])
		var a := s.ang[i] - s.ang[i - 1]
		a.x = wrapf(a.x, -180.0, 180.0)
		da.append(a)
	var tt := s.t
	var pm := metrics(dp, tt, 0.15)
	var am := metrics(da, tt, 4.0)
	var buzz := 0.0
	for i in range(1, s.shake.size()):
		buzz = maxf(buzz, (s.shake[i] - s.shake[i - 1]).length())
	return {"frames": s.pos.size(), "pos_judder": pm.judder, "pos_jerk": pm.jerk, "pos_pops": pm.pops, "speed": pm.speed,
		"ang_judder": am.judder, "ang_jerk": am.jerk, "ang_pops": am.pops, "shake_step": buzz}


static func fmt(r: Dictionary) -> String:
	return "judder %.2f / %.2f (pos / angle), jerk %.0f m/s3 / %.0f deg/s3, pops %d / %d, shake step %.3f m, %d frames" % [
		r.pos_judder, r.ang_judder, r.pos_jerk, r.ang_jerk, r.pos_pops, r.ang_pops, r.shake_step, r.frames]


func _set_interp(p, on: bool) -> void:
	var sc = p.get_script()
	if sc != null and sc.get("interp_on") != null:
		sc.interp_on = on


## The fight: three vampires round Sol; he attacks, locks on, swaps target twice, takes two hits.
func _fight(p, at: Vector3, s: Sampler) -> void:
	var ES = load("res://scripts/enemy.gd")
	var foes := []
	for i in 3:
		var a := TAU * i / 3.0 + 0.4
		var e = ES.new()
		e.main = main
		e.kind = 0
		e.position = main.safe_ground(at + Vector3(cos(a), 0, sin(a)) * 4.0) + Vector3(0, 0.3, 0)
		main.enemies_root.add_child(e)
		e.damage = 0.0
		foes.append(e)
	for i in 10: await tree.physics_frame
	s.pos.clear(); s.ang.clear(); s.t.clear(); s.shake.clear()
	p.toggle_lock()
	s.dbg = verbose
	var swaps := 0
	for f in 330: # ~2.3 s at 144
		await tree.process_frame
		if f % 40 == 0:
			Input.action_press("attack")
		elif f % 40 == 6:
			Input.action_release("attack")
		if f in [90, 200]:
			p.switch_lock(1.0 if swaps == 0 else -1.0)
			swaps += 1
		if f in [140, 250]:
			p.take_damage(1.0, foes[0])
			p.hp = p.max_hp
	Input.action_release("attack")
	s.dbg = false
	p.release_lock()
	for e in foes:
		if is_instance_valid(e):
			e.queue_free()


## A walk in through Belle Rive's front door (1.9 m wide) and down the hall, the view swaying a little:
## the door frame and the hall's walls squeeze the arm and the shoulder.
func _walk(p, s: Sampler) -> void:
	var manor = main.find_child("BelleRive", true, false)
	if manor == null:
		return
	var goal: Vector3 = manor.to_global(Vector3(0.0, manor.F0, -5.0))
	_place(p, manor.to_global(manor.FRONT + Vector3(0.4, 0.1, 1.0)), 0.0)
	var to: Vector3 = goal - p.global_position
	p.cam_yaw = atan2(-to.x, -to.z)
	for i in 20: await tree.physics_frame
	s.pos.clear(); s.ang.clear(); s.t.clear(); s.shake.clear()
	Input.action_press("move_forward")
	s.dbg = verbose
	var yaw0: float = p.cam_yaw
	var walking := true
	var c0: float = s.clock
	for f in 330:
		await tree.process_frame
		# the view sways on a fixed curve of presentation time (no steering from his position: that
		# would put the body's own steps into the input; not the frame index: uneven frames under load
		# would turn into angle judder); he stops once he is down the hall
		p.cam_yaw = yaw0 + 0.35 * sin((s.clock - c0) * 2.4)
		to = goal - p.global_position
		if walking and Vector2(to.x, to.z).length() < 1.2:
			walking = false
			Input.action_release("move_forward")
	Input.action_release("move_forward")
	s.dbg = false


## A hard hit's shake and punch, with the frames now and then stalled 60-120 ms (a phone hitching in
## a fight): the largest frame-to-frame step of the lens offset.
func _shake_hitch(p, s: Sampler) -> float:
	for i in 5: await tree.process_frame
	s.shake.clear()
	var step := 0.0
	for f in 120:
		if f % 30 == 0:
			p.shake = maxf(p.shake, 0.6)
			p.punch += Vector2(0.12, -0.08) if f % 60 == 0 else Vector2(-0.1, 0.1)
		if f % 7 == 3:
			OS.delay_msec(60 + (f * 13) % 61) # this frame runs long: the next one's delta is
		await tree.process_frame
	for i in range(1, s.shake.size()):
		step = maxf(step, (s.shake[i] - s.shake[i - 1]).length())
	return step


func run(tree_: SceneTree, main_, check_: Callable) -> bool:
	tree = tree_
	main = main_
	check = check_
	var p = main.player
	var ok := true
	for e in main.enemies_root.get_children():
		e.queue_free()
	var spawn_t: float = main.spawn_timer
	main.spawn_timer = 99999.0
	var tod: float = main.time_of_day
	main.time_of_day = 0.9
	p.dead = false
	p.max_hp = 1e9
	p.hp = 1e9
	var start: Vector3 = p.global_position
	var fps0 := Engine.max_fps
	Engine.max_fps = FPS
	var s := Sampler.new()
	s.cam = p.camera
	s.process_priority = (1 << 30) + 1
	s.process_mode = Node.PROCESS_MODE_ALWAYS
	tree.root.add_child(s)
	var at: Vector3 = main.safe_ground(start)
	for on in [false, true]:
		_set_interp(p, on)
		_place(p, at + Vector3(0, 0.2, 0), 0.0)
		for i in 10: await tree.physics_frame
		await _fight(p, at, s)
		results["fight_" + ("on" if on else "off")] = summarize(s)
		await _walk(p, s)
		results["walk_" + ("on" if on else "off")] = summarize(s)
	_set_interp(p, true)
	var hitch := await _shake_hitch(p, s)
	s.queue_free()
	Engine.max_fps = fps0
	for k in results:
		print("CAMERA SMOOTH %s: %s" % [k, fmt(results[k])])
	var fo: Dictionary = results.fight_on
	var ff: Dictionary = results.fight_off
	var wo: Dictionary = results.walk_on
	var wf: Dictionary = results.walk_off
	ok = _ok("camera at 144 fps in a fight follows smoothly (judder %.2f, was %.2f without the interpolation; angle %.2f; pops %d / %d)" % [fo.pos_judder, ff.pos_judder, fo.ang_judder, fo.pos_pops, fo.ang_pops],
		fo.frames > 200 and fo.pos_judder < JUDDER_MAX and fo.pos_judder < ff.pos_judder * 0.45 and fo.ang_judder < JUDDER_MAX and fo.pos_pops + fo.ang_pops <= POPS_MAX) and ok
	ok = _ok("camera at 144 fps on a walk through Belle Rive's rooms follows smoothly (judder %.2f, was %.2f; angle %.2f; pops %d / %d)" % [wo.pos_judder, wf.pos_judder, wo.ang_judder, wo.pos_pops, wo.ang_pops],
		wo.frames > 200 and wo.pos_judder < JUDDER_MAX and wo.pos_judder < wf.pos_judder * 0.45 and wo.ang_judder < JUDDER_MAX and wo.pos_pops + wo.ang_pops <= POPS_MAX) and ok
	ok = _ok("the camera shake is smooth noise and capped (largest step %.3f m a frame at 144 fps)" % fo.shake_step, fo.shake_step < 0.08) and ok # smooth ~11 Hz noise at the 0.16 m cap moves at most ~0.077 m a frame at 144 fps (the old shake: 0.13-0.26)
	ok = _ok("a slow frame mid-shake never jumps the lens (largest step %.3f m a frame with 60-120 ms hitches)" % hitch, hitch < 0.08) and ok
	_place(p, start, 0.0)
	main.spawn_timer = spawn_t
	main.time_of_day = tod
	p.max_hp = 100.0
	p.hp = 100.0
	for i in 5: await tree.physics_frame
	return ok
