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


## CAMERA FOLLOW: the clearest heading from `from` (a 24 m run each way, at chest height): the yaw a
## walk would take there.
func _open_yaw(p, from: Vector3, want_back := false) -> float:
	var space: PhysicsDirectSpaceState3D = p.get_world_3d().direct_space_state
	var best := 0.0
	var best_len := -1.0
	for i in 16:
		var y := TAU * i / 16.0
		var fwd := Vector3(-sin(y), 0.0, -cos(y))
		var l := 0.0
		for dirv in ([fwd, -fwd] if want_back else [fwd]):
			var q := PhysicsRayQueryParameters3D.create(from + Vector3(0, 1.0, 0), from + Vector3(0, 1.0, 0) + dirv * 24.0)
			q.exclude = [p.get_rid()]
			var hit := space.intersect_ray(q)
			var d: float = 24.0 if hit.is_empty() else from.distance_to(hit.position)
			l = d if l == 0.0 else minf(l, d)
		if l > best_len:
			best_len = l
			best = y
	return best


## Holds `keys` for `secs` of presentation time, sampling: [time, cam yaw, his heading (NAN standing)].
func _hold(p, s: Sampler, keys: Array, secs: float, each := Callable()) -> Array:
	for k in keys:
		Input.action_press(k)
	var c0: float = s.clock
	var out := []
	while s.clock - c0 < secs:
		await tree.process_frame
		if each.is_valid():
			each.call(s.clock - c0)
		var hv := Vector2(p.walk_vel.x, p.walk_vel.z)
		out.append([s.clock - c0, p.cam_yaw, atan2(-hv.x, -hv.y) if hv.length() > 1.0 else NAN])
		if verbose and out.size() % 16 == 0:
			print("CF t %.2f yaw %.1f head %.1f spd %.2f gain %.2f v %.2f ck %.2f idle %.2f ext %.2f" % [out[-1][0], rad_to_deg(p.cam_yaw), rad_to_deg(out[-1][2]), hv.length(), p._fol_gain, p._fol_v, p.combat_k, p._look_idle, p._fol_ext_t])
	for k in keys:
		Input.action_release(k)
	return out


func _settle(p, at: Vector3, yaw: float) -> void:
	_place(p, at + Vector3(0, 0.2, 0), yaw)
	p.walk_vel = Vector3.ZERO
	p.cam_pitch = -0.25
	for i in 70: await tree.physics_frame # past FOLLOW_DELAY since the placement set the yaw
	var n := 0
	while p.combat_k > 0.0 and n < 400: # the fight's framing (the follow waits it out) has eased off
		await tree.physics_frame
		n += 1


func _follow(p, at: Vector3, s: Sampler) -> bool:
	var ok := true
	var St = load("res://scripts/settings.gd")
	var was_on: bool = St.camera_follow
	var was_k: float = St.camera_follow_strength
	St.camera_follow = true
	St.camera_follow_strength = 1.0
	var go := _open_yaw(p, at)
	# 1. a sustained walk to his right: the camera comes round behind him within ~1.5 s, smoothly, and
	# he keeps walking the same way in the world (no circling a fixed point, no spiral)
	await _settle(p, at, go + PI * 0.5) # the camera looks 90 degrees left of the open street
	s.pos.clear(); s.ang.clear(); s.t.clear(); s.shake.clear()
	var tr := await _hold(p, s, ["move_right"], 2.4)
	var side := summarize(s)
	var t_behind := INF
	var h0 := NAN
	var drift := 0.0
	for r in tr:
		if is_nan(r[2]):
			continue
		if is_nan(h0) and r[0] > 0.3:
			h0 = r[2]
		if not is_nan(h0):
			drift = maxf(drift, absf(wrapf(r[2] - h0, -PI, PI)))
		if t_behind == INF and absf(wrapf(r[1] - r[2], -PI, PI)) < deg_to_rad(15.0):
			t_behind = r[0]
	var end_err: float = absf(wrapf(tr[-1][1] - tr[-1][2], -PI, PI)) if not is_nan(tr[-1][2]) else PI
	print("CAMERA FOLLOW sideways: behind him (15 deg) at %.2f s, %.1f deg off at %.1f s, heading drift %.1f deg; %s" % [t_behind, rad_to_deg(end_err), tr[-1][0], rad_to_deg(drift), fmt(side)])
	ok = _ok("walking sideways, the camera comes round behind Sol in %.2f s (<= 1.5; %.1f deg off at the end)" % [t_behind, rad_to_deg(end_err)],
		t_behind <= 1.5 and end_err < deg_to_rad(6.0)) and ok
	ok = _ok("the camera follow is smooth and he walks a straight line while it turns (angle judder %.2f, pops %d, heading drift %.1f deg)" % [side.ang_judder, side.ang_pops, rad_to_deg(drift)],
		side.ang_judder < JUDDER_MAX and side.ang_pops == 0 and side.pos_pops <= POPS_MAX and drift < deg_to_rad(8.0)) and ok
	# 1b. the same walk at 30 fps (a phone): the same curve on real time
	Engine.max_fps = 30
	await _settle(p, at, _open_yaw(p, at) + PI * 0.5)
	var tr30 := await _hold(p, s, ["move_right"], 2.4)
	Engine.max_fps = FPS
	var t30 := INF
	for r in tr30:
		if not is_nan(r[2]) and absf(wrapf(r[1] - r[2], -PI, PI)) < deg_to_rad(15.0):
			t30 = r[0]
			break
	ok = _ok("the follow is frame-rate independent (behind him at %.2f s at 30 fps, %.2f s at 144)" % [t30, t_behind], absf(t30 - t_behind) < 0.15) and ok
	# 2. backing up (straight at the lens): the camera holds still
	go = _open_yaw(p, at, true)
	await _settle(p, at, go + PI) # the camera faces back along the open line: S walks him down it
	var yaw0: float = p.cam_yaw
	var tb := await _hold(p, s, ["move_back"], 1.6)
	var turned := absf(wrapf(tb[-1][1] - yaw0, -PI, PI))
	ok = _ok("backing up toward the camera, it holds still (turned %.2f deg)" % rad_to_deg(turned), turned < deg_to_rad(2.0)) and ok
	# 3. manual look (the right stick) overrides at once and holds the follow off for the delay
	go = _open_yaw(p, at)
	await _settle(p, at, go + PI * 0.5)
	var f_mid := [0.0, 0.0, 0.0]
	var cb := func(t: float) -> void:
		if t >= 0.6 and t < 0.8:
			Input.action_press("look_right", 0.35)
		elif t >= 0.8 and f_mid[0] == 0.0:
			Input.action_release("look_right")
			f_mid[0] = p.follow_turned
		if t >= 1.2 and f_mid[1] == 0.0:
			f_mid[1] = p.follow_turned # 0.4 s after the stick let go: still held off
		if t >= 2.8 and f_mid[2] == 0.0:
			f_mid[2] = p.follow_turned
	var ft0: float = p.follow_turned
	var turned_before := [0.0]
	var cb2 := func(t: float) -> void:
		if t < 0.6:
			turned_before[0] = p.follow_turned - ft0
		cb.call(t)
	await _hold(p, s, ["move_right"], 3.0, cb2)
	Input.action_release("look_right")
	print("CAMERA FOLLOW manual: follow turned %.1f deg before the stick, %.2f deg in the 0.4 s after it, %.1f deg after the delay" % [rad_to_deg(turned_before[0]), rad_to_deg(f_mid[1] - f_mid[0]), rad_to_deg(f_mid[2] - f_mid[1])])
	ok = _ok("manual look overrides the follow at once and holds it off for the delay (%.2f deg in the 0.4 s after), then it resumes (%.1f deg)" % [rad_to_deg(f_mid[1] - f_mid[0]), rad_to_deg(f_mid[2] - f_mid[1])],
		turned_before[0] > deg_to_rad(5.0) and absf(f_mid[1] - f_mid[0]) < 1e-4 and f_mid[2] - f_mid[1] > deg_to_rad(10.0)) and ok
	# 4. Options: off means off
	St.camera_follow = false
	await _settle(p, at, _open_yaw(p, at) + PI * 0.5)
	var ft1: float = p.follow_turned
	await _hold(p, s, ["move_right"], 1.2)
	ok = _ok("Camera follows movement off: the camera stays put (%.2f deg)" % rad_to_deg(p.follow_turned - ft1), p.follow_turned - ft1 < 1e-4) and ok
	St.camera_follow = was_on
	St.camera_follow_strength = was_k
	for i in 30: await tree.physics_frame
	return ok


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
	ok = await _follow(p, at, s) and ok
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
