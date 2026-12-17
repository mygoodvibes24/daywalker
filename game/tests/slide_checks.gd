extends RefCounted
## SMOOTHER GAMEPLAY: foot slip in fights (the owner: "the characters tend to slide too much").
## Run from tests/smoke_test.gd, or alone: godot --headless -s res://tests/slide_run.gd
##
## The metric: each foot bone's world position is sampled every physics tick; the STANCE foot is the
## lower of the two (each measured from its own lowest point in the sample), unless it is rising or
## dropping faster than PLANT_VY or is LIFT_H off the ground (a jump). Slip = the stance foot's
## horizontal world speed. Reported per scene as the mean slip speed
## (cm/s over planted ticks) and the total slip (cm the planted feet skated across the street).
## A clean step reads ~0 (the foot is still while it bears weight); ice-skating reads high.
##
## Scenes: Sol's light combo (three presses) and heavy (the held charge) against a dummy, Sol taking
## a hit, Sol's run-to-stop; an enemy taking a hit (the knockback), a vampire's chase into its swipe,
## and a vampire circling Sol while it waits for an attack token.

const LIFT_H := 0.25 # m above the foot's lowest point in the sample: off the ground
const PLANT_VY := 0.5 # m/s: a foot rising faster than this is lifting, not planted
const TICK := 1.0 / 60.0
const BAR := 75.0 # cm of stance-foot slip per second of the scene (headless frame pacing makes it noisy: ~+-15)

var tree: SceneTree
var main
var check: Callable
var results := {} # scene -> {"mean": cm/s, "total": cm, "planted": ticks}
var verbose := OS.get_environment("SLIDE_VERBOSE") != ""
var fwd := Vector3.BACK # a clear way from home (spawns go along it: the start plaza has a lipped cover)
var home := Vector3(10.0, 0.1, 10.0) # an open bit of street (each scene starts here)
## PHONE FPS 4b: the feet as DRAWN (read after every node's _process, each frame, over its game time).
## At Mobile mode's 30 Hz physics the enemies' model is drawn between ticks (enemy.gd _interp_visual),
## so a read right after the tick (before that) sees the body a whole tick ahead of its clip.
var drawn := false


func _ok(name: String, cond: bool) -> bool:
	return check.call(name, cond)


func _frames(n: int) -> void:
	for i in n:
		main.clear_slowmo()
		await tree.physics_frame


class Sampler extends Node:
	signal sampled
	var dt := 0.0
	func _ready() -> void:
		process_priority = 1 << 30 # after every other node's _process: the pose that is drawn
		process_mode = Node.PROCESS_MODE_ALWAYS
	func _process(d: float) -> void:
		dt = d
		sampled.emit()


static func _feet(skel: Skeleton3D) -> Array:
	var out := []
	for b in ["LeftFoot", "RightFoot"]:
		var i := skel.find_bone(b)
		if i >= 0:
			out.append(i)
	return out


## Samples `skel`'s feet for `ticks` physics ticks while `step` (called each tick, may be empty) drives
## the scene. Returns {"mean", "total", "planted"}.
func measure(skel: Skeleton3D, ticks: int, step := Callable()) -> Dictionary:
	var feet := _feet(skel)
	var tracks := []
	for f in feet:
		tracks.append([])
	var last := Engine.get_physics_frames()
	var smp_node: Sampler = null
	if drawn:
		smp_node = Sampler.new()
		tree.root.add_child(smp_node)
	var sim_t := 0.0
	var i := 0
	# (drawn: `ticks` 60 Hz ticks of game time, however many frames that is)
	while (sim_t < ticks * TICK - 0.0001) if drawn else (i < ticks):
		main.clear_slowmo()
		if step.is_valid():
			step.call(i)
		i += 1
		var dt := 0.0
		if drawn:
			await smp_node.sampled
			dt = smp_node.dt
			sim_t += dt
		else:
			await tree.process_frame # physics, then the anim (enemies advance theirs in _process)
			var now := Engine.get_physics_frames()
			dt = float(now - last) * TICK
			last = now
		for k in feet.size():
			var p: Vector3 = skel.global_transform * skel.get_bone_global_pose(feet[k]).origin
			tracks[k].append([p, dt, skel.global_transform.origin])
	if smp_node != null:
		smp_node.queue_free()
	var total := 0.0
	var planted := 0
	var spd_sum := 0.0
	if tracks.size() < 2:
		return {"mean": 0.0, "total": 0.0, "planted": 0}
	var lo := [INF, INF]
	for k in 2:
		for smp in tracks[k]:
			lo[k] = minf(lo[k], smp[0].y)
	for j in range(1, tracks[0].size()):
		var dt: float = tracks[0][j][1]
		if dt <= 0.0:
			continue
		# the stance foot: the lower one (above its own lowest point in the sample), not lifting or
		# dropping fast, and not both feet off the ground
		var k := 0 if tracks[0][j][0].y - lo[0] <= tracks[1][j][0].y - lo[1] else 1
		var a: Vector3 = tracks[k][j - 1][0]
		var b: Vector3 = tracks[k][j][0]
		if b.y - lo[k] > LIFT_H or absf(b.y - a.y) / dt > PLANT_VY:
			continue
		var d := Vector2(b.x - a.x, b.z - a.z).length()
		if verbose and d > 0.02:
			var bo: Vector3 = tracks[k][j][2] - tracks[k][j - 1][2]
			print("    tick %d foot %d slip %.3f m (%.3f, %.3f) body (%.3f, %.3f)" % [j, k, d, b.x - a.x, b.z - a.z, bo.x, bo.z])
		total += d
		spd_sum += d / dt
		planted += 1
	return {"mean": 100.0 * spd_sum / maxf(planted, 1), "total": 100.0 * total, "planted": planted,
		"rate": 100.0 * total / maxf(sim_t if drawn else ticks * TICK, 0.01)}


func _report(name: String, r: Dictionary) -> void:
	results[name] = r
	print("  SLIDE %-22s rate %6.1f cm/s   total %6.1f cm   mean while planted %6.1f cm/s   (%d stance ticks)" % [name, r.rate, r.total, r.mean, r.planted])


func _clear_enemies() -> void:
	for e in main.enemies_root.get_children():
		main.enemies_root.remove_child(e)
		e.free()
	main.attack_tokens.clear()


func _reset_sol(at := Vector3(10.0, 0.1, 10.0)) -> void:
	var p = main.player
	main.clear_slowmo()
	p.dead = false
	p.hp = p.max_hp
	p.velocity = Vector3.ZERO
	p.walk_vel = Vector3.ZERO
	p.global_position = at
	p.facing = atan2(fwd.x, fwd.z)
	p.visual.rotation.y = p.facing
	p.attack_cd = 0.0
	p.combo = 0
	p.combo_t = 0.0
	p.swing_t = 0.0
	p.lunge_t = 0.0
	p.pending = {}
	p.dash_t = 0.0
	p.bite_t = 0.0
	p.finisher_t = 0.0
	p.hold_t = -1.0
	p.invuln_t = 0.0
	p.attack_block_until = 0
	p.frenzy_t = 0.0
	p.stamina = p.stamina_max
	p.exhausted = false
	p.lock_target = null
	if p.mod_anim != null:
		p.mod_anim.stop_moves()


func _spawn(kind: int, pos: Vector3, parked := true):
	var e = load("res://scripts/enemy.gd").new()
	e.main = main
	e.kind = kind
	e.position = pos
	main.enemies_root.add_child(e)
	await _frames(3)
	if parked:
		e.max_hp = 1e6
		e.hp = 1e6
		e.attack_cd = 99.0
		e.special_cd = 99.0
		e.claw_cd = 99.0
		e.flip_cd = 99.0
		e.speed = 0.0
	return e


## A direction from `from` with nothing (a bench, a lamp post) in the way for `dist` m at knee and chest height.
func _clear_dir(from: Vector3, dist: float) -> Vector3:
	var space: PhysicsDirectSpaceState3D = main.get_world_3d().direct_space_state
	for i in 16:
		var d := Vector3(sin(PI + i * TAU / 16.0), 0.0, cos(PI + i * TAU / 16.0)) # from behind him first
		var clear := true
		for h in [0.08, 0.25, 0.6, 1.2]:
			var q := PhysicsRayQueryParameters3D.create(from + Vector3(0, h, 0), from + Vector3(0, h, 0) + d * (dist + 1.0), 0xFFFF)
			q.exclude = [main.player.get_rid()]
			if not space.intersect_ray(q).is_empty():
				clear = false
		if clear:
			return d
	return Vector3.BACK


func run(t: SceneTree, m, c: Callable) -> bool:
	tree = t
	main = m
	check = c
	var p = main.player
	var ok := true
	if p.mod_anim == null or p.model_root == null:
		return _ok("slide: Sol's modular body is loaded", false)
	var sskel := p.model_root.get_node("Skeleton3D") as Skeleton3D
	# the foot-slip metric reads the feet against the ticked body: the render interpolation (player.gd,
	# SMOOTHER GAMEPLAY 2) shifts Sol's visual between ticks on frames with no tick, which reads here as slip
	var PS = p.get_script()
	var interp0: bool = PS.interp_on
	PS.interp_on = false
	var was_day: float = main.time_of_day
	main.time_of_day = 0.9 # night: vampires don't burn (and the Hollow stay changed)
	_clear_enemies()
	home = p.global_position # where the game put him: open street
	_reset_sol(home)
	await _frames(2)
	p.draw_sword()
	await _frames(60)
	var swung: bool = await _scene_chase()
	_clear_enemies()
	_reset_sol(home)
	p.invuln_t = 0.0
	await _frames(30)
	# --- baselines: standing still and a steady run read the metric's floor
	_report("sol_idle", await measure(sskel, 40))
	Input.action_press("move_forward")
	await _frames(40)
	_report("sol_run_steady", await measure(sskel, 40))
	Input.action_release("move_forward")
	_reset_sol(home)
	await _frames(30)
	# --- Sol: the light combo (three presses on the chain) against a parked dummy
	var dummy = await _spawn(0, p.global_position + fwd * 2.2 + Vector3(0, 0.4, 0))
	_reset_sol(home)
	await _frames(20)
	_report("sol_light_combo", await measure(sskel, 90, func(i):
		if i in [0, 26, 52]:
			p.attack_cd = 0.0
			p.attack_buffer_t = 0.2))
	# --- Sol: the heavy (held charge)
	_clear_enemies()
	dummy = await _spawn(0, p.global_position + fwd * 2.2 + Vector3(0, 0.4, 0))
	_reset_sol(home)
	await _frames(30)
	_report("sol_heavy", await measure(sskel, 80, func(i):
		if i == 0:
			p._special("charged")))
	# --- Sol: a hit reaction (standing)
	_clear_enemies()
	_reset_sol(home)
	await _frames(30)
	_report("sol_hit_react", await measure(sskel, 45, func(i):
		if i == 0:
			p.take_damage(4.0, null)
			p.hp = p.max_hp))
	# --- Sol: run then stop
	_reset_sol(home)
	await _frames(10)
	Input.action_press("move_forward")
	await _frames(45)
	_report("sol_run_stop", await measure(sskel, 40, func(i):
		if i == 0:
			Input.action_release("move_forward")))
	Input.action_release("move_forward")
	await _scene_enemy_hit()
	# --- enemy: circling while the attack tokens are taken
	_clear_enemies()
	_reset_sol(home)
	var takers := [await _spawn(0, p.global_position + Vector3(30, 0.4, 0)), await _spawn(0, p.global_position + Vector3(-30, 0.4, 0))]
	var e = await _spawn(0, p.global_position + fwd * 4.0 + Vector3(0, 0.4, 0), false)
	_report("enemy_turn", await measure(takers[0].skel, 60)) # it turns ~90 deg to face Sol
	_report("enemy_idle", await measure(takers[1].skel, 60)) # (turned by now)
	# the idle's arms hang (the owner: "I don't like how they hand is folded upwards"): each hand below
	# its elbow, each elbow below its shoulder
	var sk: Skeleton3D = takers[1].skel
	var hang: bool = takers[1].get("pose") != null and takers[1].anim_state == "idle"
	for side in ["Left", "Right"]:
		var hy := sk.get_bone_global_pose(sk.find_bone(side + "Hand")).origin.y
		var ey := sk.get_bone_global_pose(sk.find_bone(side + "ForeArm")).origin.y
		var sy := sk.get_bone_global_pose(sk.find_bone(side + "Arm")).origin.y
		hang = hang and hy < ey - 0.12 and ey < sy - 0.12
	ok = _ok("slide: an idle vampire's arms hang (hands below elbows below shoulders)", hang) and ok
	e.special_cd = 99.0
	e.flip_cd = 99.0
	var hold := func(_i):
		p.invuln_t = 99.0
		main.attack_tokens.clear()
		for k in takers:
			main.attack_tokens[k] = true
	for i in 30:
		hold.call(i)
		await tree.physics_frame
	var circ := await measure(e.skel, 120, hold)
	_report("enemy_circling", circ)
	# the werewolf (changed) circling and the human Hollow, for the record
	_clear_enemies()
	takers[0] = await _spawn(0, p.global_position + Vector3(30, 0.4, 0))
	takers[1] = await _spawn(0, p.global_position + Vector3(-30, 0.4, 0))
	e = await _spawn(1, p.global_position + fwd * 4.0 + Vector3(0, 0.4, 0), false)
	e.special_cd = 99.0
	for i in 150:
		hold.call(i)
		await tree.physics_frame
	_report("wolf_circling", await measure(e.skel, 120, hold))
	p.invuln_t = 0.0
	_clear_enemies()
	_reset_sol(home)
	main.time_of_day = was_day
	# the bar: over a whole scene the stance foot skates less than BAR cm a second (before this round:
	# light combo ~220, heavy ~150, an enemy's hit ~280, chase into the swipe ~170, circling ~40)
	var keys := ["sol_light_combo", "sol_heavy", "sol_hit_react", "enemy_hit_react", "enemy_circling"]
	if swung:
		keys.append("enemy_chase_attack") # (only if the chaser got to Sol: a kerb can stop him short)
	for k in keys:
		ok = _ok("slide: %s keeps its feet (%.1f cm/s of slip < %.0f)" % [k, results[k].rate, BAR], results[k].rate < BAR) and ok
	# FIGHT SMOOTH 3: Sol's flinch plays above the hips only (sol_modular_anim.gd): his planted feet
	# stay put (it read ~35 cm/s when the clip's foot shuffle played on them, ~0.3 after)
	ok = _ok("slide: Sol's hit react leaves his feet planted (%.1f cm/s < 10)" % results.sol_hit_react.rate, results.sol_hit_react.rate < 10.0) and ok
	PS.interp_on = interp0
	return ok


## A vampire chases in from 7 m and swipes. True if it got to Sol and swung.
func _scene_chase(suffix := "") -> bool:
	var p = main.player
	# --- enemy: a vampire chases in from 11 m and swipes
	_clear_enemies()
	_reset_sol(home)
	p.invuln_t = 99.0
	fwd = _clear_dir(home, 7.0)
	var cdir := fwd
	var e = await _spawn(0, home + cdir * 7.0 + Vector3(0, 0.4, 0), false)
	e.agent.avoidance_enabled = false
	e.agent = null # straight in (the test spot's navmesh is not what is measured)
	e.special_cd = 99.0
	e.claw_cd = 99.0
	e.flip_cd = 99.0
	e.attack_cd = 0.0
	var chase := await measure(e.skel, 150, func(_i):
		for k in main.attack_tokens.keys():
			if k != e:
				main.attack_tokens.erase(k) # this one's turn (no other enemy's token in the way)
		p.invuln_t = 99.0
		p.hp = p.max_hp)
	_report("enemy_chase_attack" + suffix, chase)
	print("  slide: the chaser reached Sol and swung (%d tells, %.1f m off: %s / %s, %s, v %s, circling %s, tokens %s)" % [e.glints, e.global_position.distance_to(p.global_position),
		e.global_position, p.global_position, e.anim_state, e.get_real_velocity(), cdir,
		(e.get_last_slide_collision().get_collider().get_path() if e.get_last_slide_collision() != null else "no contact")])
	return e.glints > 0


## An enemy taking a hit (the blade's knockback).
func _scene_enemy_hit(suffix := "") -> void:
	var p = main.player
	# --- enemy: a hit reaction (the blade's knockback)
	_clear_enemies()
	_reset_sol(home)
	var e = await _spawn(0, p.global_position + fwd * 2.5 + Vector3(0, 0.4, 0))
	await _frames(40)
	_report("enemy_hit_react" + suffix, await measure(e.skel, 45, func(i):
		if i == 0:
			e.take_hit(10.0, Vector3(0, 0, 1))))


## PHONE FPS 4b: the enemies' slip at Mobile mode's 30 Hz physics, as drawn (the model between
## ticks), each scene read at 60 Hz and then at 30 Hz with the same drawn-pose metric (it reads more
## than run()'s per-tick one, which skips frames with no tick): the hit's knockback under the bar, and
## the chase into the swipe no worse at 30 Hz than at 60 (its run stride slips at both rates).
func run_30hz(t: SceneTree, m, c: Callable) -> bool:
	tree = t
	main = m
	check = c
	var p = main.player
	if p.mod_anim == null:
		return _ok("slide 30 Hz: Sol's modular body is loaded", false)
	var hz0 := Engine.physics_ticks_per_second
	var S = load("res://scripts/settings.gd")
	var test_hz0: int = S.test_physics_hz
	var was_day: float = main.time_of_day
	main.time_of_day = 0.9
	home = p.global_position
	drawn = true
	var swung := {}
	for hz in [60, 30]:
		S.test_physics_hz = hz
		Engine.physics_ticks_per_second = hz
		_clear_enemies()
		_reset_sol(home)
		await _frames(10)
		swung[hz] = await _scene_chase("_%dhz" % hz)
		_clear_enemies()
		_reset_sol(home)
		p.invuln_t = 0.0
		await _frames(10)
		await _scene_enemy_hit("_%dhz" % hz)
	_clear_enemies()
	_reset_sol(home)
	drawn = false
	S.test_physics_hz = test_hz0
	Engine.physics_ticks_per_second = hz0
	main.time_of_day = was_day
	var ok := true
	var hr: float = results.enemy_hit_react_30hz.rate
	ok = _ok("slide 30 Hz: an enemy's hit react keeps its feet, as drawn (%.1f cm/s of slip < %.0f; %.1f at 60 Hz)" % [hr, BAR, results.enemy_hit_react_60hz.rate], hr < BAR) and ok
	if swung[30] and swung[60]:
		var c30: float = results.enemy_chase_attack_30hz.rate
		var c60: float = results.enemy_chase_attack_60hz.rate
		ok = _ok("slide 30 Hz: the chase into the swipe slips no more than at 60 Hz, as drawn (%.1f cm/s vs %.1f + 5; ~104 with no drawing between ticks)" % [c30, c60], c30 < c60 + 5.0) and ok
	return ok
