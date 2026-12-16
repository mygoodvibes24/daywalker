extends RefCounted
## SMOOTHER GAMEPLAY: foot slip in fights (the owner: "the characters tend to slide too much").
## Run from tests/smoke_test.gd, or alone: godot --headless -s res://tests/slide_run.gd
##
## The metric: each foot bone's world position is sampled every tick; a foot is PLANTED while it is
## within PLANT_H of the lowest that foot gets in the sample (its ankle on the ground) and not rising
## fast. Slip = the planted foot's horizontal world speed. Reported per scene as the mean slip speed
## (cm/s over planted ticks) and the total slip (cm the planted feet skated across the street).
## A clean step reads ~0 (the foot is still while it bears weight); ice-skating reads high.
##
## Scenes: Sol's light combo (three presses) and heavy (the held charge) against a dummy, Sol taking
## a hit, Sol's run-to-stop; an enemy taking a hit (the knockback), a vampire's chase into its swipe,
## and a vampire circling Sol while it waits for an attack token.

const PLANT_H := 0.045 # m above the foot's lowest point that still counts as on the ground
const PLANT_VY := 0.5 # m/s: a foot rising faster than this is lifting, not planted
const TICK := 1.0 / 60.0

var tree: SceneTree
var main
var check: Callable
var results := {} # scene -> {"mean": cm/s, "total": cm, "planted": ticks}


func _ok(name: String, cond: bool) -> bool:
	return check.call(name, cond)


func _frames(n: int) -> void:
	for i in n:
		main.clear_slowmo()
		await tree.physics_frame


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
	for i in ticks:
		main.clear_slowmo()
		if step.is_valid():
			step.call(i)
		await tree.process_frame # physics, then the anim (enemies advance theirs in _process)
		var now := Engine.get_physics_frames()
		var dt := float(now - last) * TICK
		last = now
		for k in feet.size():
			var p: Vector3 = skel.global_transform * skel.get_bone_global_pose(feet[k]).origin
			tracks[k].append([p, dt])
	var total := 0.0
	var planted := 0
	var spd_sum := 0.0
	for tr in tracks:
		var lo := INF
		for s in tr:
			lo = minf(lo, s[0].y)
		for j in range(1, tr.size()):
			var a: Vector3 = tr[j - 1][0]
			var b: Vector3 = tr[j][0]
			var dt: float = tr[j][1]
			if dt <= 0.0:
				continue
			if a.y > lo + PLANT_H or b.y > lo + PLANT_H or (b.y - a.y) / dt > PLANT_VY:
				continue
			var d := Vector2(b.x - a.x, b.z - a.z).length()
			total += d
			spd_sum += d / dt
			planted += 1
	return {"mean": 100.0 * spd_sum / maxf(planted, 1), "total": 100.0 * total, "planted": planted}


func _report(name: String, r: Dictionary) -> void:
	results[name] = r
	print("  SLIDE %-22s mean %6.1f cm/s   total %6.1f cm   (%d planted ticks)" % [name, r.mean, r.total, r.planted])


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
	p.facing = 0.0
	p.visual.rotation.y = 0.0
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


func run(t: SceneTree, m, c: Callable) -> bool:
	tree = t
	main = m
	check = c
	var p = main.player
	var ok := true
	if p.mod_anim == null or p.model_root == null:
		return _ok("slide: Sol's modular body is loaded", false)
	var sskel := p.model_root.get_node("Skeleton3D") as Skeleton3D
	var was_day: float = main.time_of_day
	main.time_of_day = 0.0 # night: vampires don't burn (and the Hollow stay changed)
	_clear_enemies()
	_reset_sol()
	await _frames(2)
	p.draw_sword()
	await _frames(60)
	# --- baselines: standing still and a steady run read the metric's floor
	_report("sol_idle", await measure(sskel, 40))
	Input.action_press("move_forward")
	await _frames(40)
	_report("sol_run_steady", await measure(sskel, 40))
	Input.action_release("move_forward")
	_reset_sol(p.global_position)
	await _frames(30)
	# --- Sol: the light combo (three presses on the chain) against a parked dummy
	var dummy = await _spawn(0, p.global_position + Vector3(0, 0.4, 2.2))
	_reset_sol(p.global_position)
	await _frames(20)
	_report("sol_light_combo", await measure(sskel, 90, func(i):
		if i in [0, 26, 52]:
			p.attack_cd = 0.0
			p.attack_buffer_t = 0.2))
	# --- Sol: the heavy (held charge)
	_clear_enemies()
	dummy = await _spawn(0, p.global_position + Vector3(0, 0.4, 2.2))
	_reset_sol(p.global_position)
	await _frames(30)
	_report("sol_heavy", await measure(sskel, 80, func(i):
		if i == 0:
			p._special("charged")))
	# --- Sol: a hit reaction (standing)
	_clear_enemies()
	_reset_sol(p.global_position)
	await _frames(30)
	_report("sol_hit_react", await measure(sskel, 45, func(i):
		if i == 0:
			p.take_damage(4.0, null)
			p.hp = p.max_hp))
	# --- Sol: run then stop
	_reset_sol(p.global_position)
	await _frames(10)
	Input.action_press("move_forward")
	await _frames(45)
	_report("sol_run_stop", await measure(sskel, 40, func(i):
		if i == 0:
			Input.action_release("move_forward")))
	Input.action_release("move_forward")
	# --- enemy: a hit reaction (the blade's knockback)
	_clear_enemies()
	_reset_sol(p.global_position)
	var e = await _spawn(0, p.global_position + Vector3(0, 0.4, 2.5))
	await _frames(40)
	_report("enemy_hit_react", await measure(e.skel, 45, func(i):
		if i == 0:
			e.take_hit(10.0, Vector3(0, 0, 1))))
	# --- enemy: a vampire chases in from 11 m and swipes
	_clear_enemies()
	_reset_sol(p.global_position)
	p.invuln_t = 99.0
	e = await _spawn(0, p.global_position + Vector3(0, 0.4, 11.0), false)
	e.special_cd = 99.0
	e.claw_cd = 99.0
	e.flip_cd = 99.0
	e.attack_cd = 0.0
	var chase := await measure(e.skel, 120, func(_i):
		p.invuln_t = 99.0
		p.hp = p.max_hp)
	_report("enemy_chase_attack", chase)
	ok = _ok("slide: the chaser reached Sol and swung", e.glints > 0) and ok
	# --- enemy: circling while the attack tokens are taken
	_clear_enemies()
	_reset_sol(p.global_position)
	var takers := [await _spawn(0, p.global_position + Vector3(30, 0.4, 0)), await _spawn(0, p.global_position + Vector3(-30, 0.4, 0))]
	e = await _spawn(0, p.global_position + Vector3(0, 0.4, 4.0), false)
	_report("enemy_idle", await measure(takers[0].skel, 40))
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
	e = await _spawn(1, p.global_position + Vector3(0, 0.4, 4.0), false)
	e.special_cd = 99.0
	for i in 60:
		hold.call(i)
		await tree.physics_frame
	_report("wolf_circling", await measure(e.skel, 120, hold))
	p.invuln_t = 0.0
	_clear_enemies()
	_reset_sol(p.global_position)
	main.time_of_day = was_day
	# the bar: planted feet that barely move (the before numbers are in the round's report)
	ok = _ok("slide: Sol's light combo keeps his feet (< 40 cm/s mean slip)", results.sol_light_combo.mean < 40.0) and ok
	ok = _ok("slide: Sol's heavy keeps his feet (< 40 cm/s)", results.sol_heavy.mean < 40.0) and ok
	ok = _ok("slide: an enemy's hit reaction is a stagger step, not a glide (< 40 cm/s)", results.enemy_hit_react.mean < 40.0) and ok
	ok = _ok("slide: chase into the swipe (< 40 cm/s)", results.enemy_chase_attack.mean < 40.0) and ok
	ok = _ok("slide: circling (< 40 cm/s)", results.enemy_circling.mean < 40.0) and ok
	return ok
