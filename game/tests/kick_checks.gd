extends RefCounted
## Smoke checks for round 5: the kicks (items/arsenal.gd kick_pressed, arsenal_moves.gd DEFAULT_KICKS)
## and the two-handed sword work (sol_grip_ik.gd, the th_* clips). Run from tests/smoke_test.gd.
## Every check drives the real code paths (kick_pressed, attack_pressed, perform) on a training dummy.

const ItemDB = preload("res://scripts/items/item_db.gd")
const ArsenalData = preload("res://scripts/items/arsenal_data.gd")
const ArsenalMoves = preload("res://scripts/items/arsenal_moves.gd")
const SolMoves = preload("res://scripts/sol_moves.gd")

var tree: SceneTree
var main
var check: Callable


func _ok(name: String, cond: bool) -> bool:
	return check.call(name, cond)


func _frames(n: int) -> void:
	for i in n:
		await tree.physics_frame


func _item_for(t: String) -> String:
	for id in ItemDB.ITEMS:
		var d: Dictionary = ItemDB.ITEMS[id]
		if d.kind == "blade" and not d.get("unique", false) and ArsenalData.type_of_family(d.family) == t:
			return id
	return ""


func _equip(t: String) -> void:
	main.inventory.weapon = ItemDB.make(_item_for(t))
	main.inventory.equipment_changed.emit()


func _reset() -> void:
	var p = main.player
	main.clear_slowmo()
	for e in main.enemies_root.get_children():
		main.enemies_root.remove_child(e)
		e.free()
	p.dead = false
	p.hp = p.max_hp
	p.velocity = Vector3.ZERO
	p.walk_vel = Vector3.ZERO
	p.global_position = Vector3(10.0, 0.1, 10.0)
	p.facing = 0.0
	p.visual.rotation.y = 0.0
	p.attack_cd = 0.0
	p.combo = 0
	p.combo_t = 0.0
	p.swing_t = 0.0
	p.pending = {}
	p.dash_t = 0.0
	p.bite_t = 0.0
	p.finisher_t = 0.0
	p.hold_t = -1.0
	p.attack_block_until = 0
	p.frenzy_t = 0.0
	p.stamina = p.stamina_max
	p.exhausted = false
	var a = p.arsenal
	a._events.clear()
	a.kick_t = 0.0
	a._last_kick = ""
	a.kick_buffer_t = 0.0
	a.cut_buffer_t = 0.0
	a._plunging = false
	a.riposte_t = 0.0
	a.chain_t = 0.0


func _dummy(offset := Vector3(0, 0.4, 1.8)):
	var e = load("res://scripts/enemy.gd").new()
	e.main = main
	e.kind = 0
	e.position = main.player.global_position + offset
	main.enemies_root.add_child(e)
	await _frames(3)
	e.max_hp = 1e6
	e.hp = 1e6
	e.attack_cd = 99.0
	e.special_cd = 99.0
	e.flip_cd = 99.0
	e.speed = 0.0
	return e


## Waits (hit-stop cleared each tick) until Sol can act again, up to `limit` ticks.
func _until_free(limit := 150) -> void:
	var a = main.player.arsenal
	for i in limit:
		main.clear_slowmo()
		await tree.physics_frame
		if a._can_act():
			return


func run(t: SceneTree, m, c: Callable) -> bool:
	tree = t
	main = m
	check = c
	var p = main.player
	var a = p.arsenal
	var ok := true
	# --- the binding
	var keys := []
	var pads := []
	for ev in InputMap.action_get_events("kick"):
		if ev is InputEventKey:
			keys.append(ev.physical_keycode)
		elif ev is InputEventJoypadButton:
			pads.append(ev.button_index)
	ok = _ok("kick: F and D-pad Right", KEY_F in keys and JOY_BUTTON_DPAD_RIGHT in pads) and ok
	var dpad_moves := false
	for ev in InputMap.action_get_events("move_right"):
		if ev is InputEventJoypadButton and ev.button_index == JOY_BUTTON_DPAD_RIGHT:
			dpad_moves = true
	ok = _ok("kick: D-pad Right no longer moves", not dpad_moves) and ok
	# --- every kick move and its clip exists, for every weapon type
	for k in ArsenalMoves.DEFAULT_KICKS.values():
		ok = _ok("kick move %s plays a clip" % k, SolMoves.has_move(k) and p.mod_anim.lib.has_animation(String(SolMoves.move(k).clip))) and ok
	for clip in ["th_c1", "th_c2", "th_c3", "th_chop", "th_overhead", "th_rising", "parry_2h", "kick_push", "kick_round", "kick_spin", "kick_fly", "kick_slam"]:
		ok = _ok("round-5 clip %s in Sol's library" % clip, p.mod_anim.lib.has_animation(clip)) and ok
	# --- the push kick: knocks back, every weapon type
	var all_kick := true
	for wt in ArsenalData.TYPES:
		if _item_for(wt) == "":
			continue
		_reset()
		_equip(wt)
		await _frames(2)
		await _until_free()
		p.attack_cd = 0.0
		var did: bool = a.kick_pressed()
		if not did or p.move_name != "kick_push":
			all_kick = false
			print("  kick failed with ", wt, " -> ", p.move_name)
		await _until_free()
	ok = _ok("every weapon type kicks", all_kick) and ok
	_reset()
	_equip("longsword")
	await _frames(2)
	var e = await _dummy()
	var at0: Vector3 = e.global_position
	var hits0: int = a.kick_hits
	a.kick_pressed()
	var moved := 0.0
	for i in 70:
		main.clear_slowmo()
		await tree.physics_frame
		moved = maxf(moved, Vector2(e.global_position.x - at0.x, e.global_position.z - at0.z).length())
	ok = _ok("push kick lands (%d)" % (a.kick_hits - hits0), a.kick_hits > hits0) and ok
	ok = _ok("push kick knocks back (%.2f m)" % moved, moved > 1.2) and ok
	# --- the guard break: a kick on an enemy winding up staggers it
	_reset()
	e = await _dummy()
	e.windup_t = 0.6
	var gb0: int = a.guard_breaks
	a.kick_pressed()
	for i in 60:
		e.windup_t = maxf(e.windup_t, 0.3) if a.kick_hits == hits0 + 1 else e.windup_t # held until the boot lands
		main.clear_slowmo()
		await tree.physics_frame
		if a.guard_breaks > gb0:
			break
	ok = _ok("kick breaks a guard mid wind-up", a.guard_breaks > gb0 and e.staggered) and ok
	# --- the routes: kick, kick = roundhouse; kick, attack = the cut; 2 hits + kick = spinning heel; sprint = flying
	_reset()
	await _dummy(Vector3(0, 0.4, 6.0))
	a.kick_pressed()
	await _until_free()
	a.kick_pressed()
	ok = _ok("kick, kick = roundhouse (%s)" % p.move_name, p.move_name == "kick_round") and ok
	await _until_free()
	_reset()
	a.kick_pressed()
	a.attack_pressed() # mashed mid-kick: buffered until the boot has landed
	ok = _ok("attack mid-kick does not cancel the kick", p.move_name == "kick_push") and ok
	var cut := false
	for i in 120:
		main.clear_slowmo()
		await tree.physics_frame
		if p.move_name == "kick_slash":
			cut = true
			break
	ok = _ok("kick, attack = the kick into a cut", cut) and ok
	await _until_free()
	_reset()
	p.combo = 2
	p.combo_t = 0.6
	a.kick_pressed()
	ok = _ok("slash, slash, kick = spinning heel (%s)" % p.move_name, p.move_name == "kick_spin") and ok
	await _until_free()
	_reset()
	p.sprinting = true
	a.kick_pressed()
	ok = _ok("sprint + kick = flying kick (%s)" % p.move_name, p.move_name == "kick_fly") and ok
	p.sprinting = false
	await _until_free()
	# --- two-handed: the greatsword's chain is the th_* set, both hands on the hilt; a kick frees the arms
	_reset()
	_equip("greatsword")
	await _frames(4)
	if p.sheath != null:
		p.sheath.draw(true)
	await _frames(40)
	var ma = p.mod_anim
	ok = _ok("greatsword: two-handed", ma.two_hand and ma.grip_ik != null and ma.grip_ik.has_grip) and ok
	var chain: Array = SolMoves.chain("great")
	ok = _ok("greatsword chain swings the th_ clips", chain.size() >= 3
		and String(SolMoves.move(chain[0]).clip).begins_with("th_")) and ok
	a.perform(String(chain[0]))
	var gmax := 0.0
	for i in 25:
		main.clear_slowmo()
		await tree.physics_frame
		gmax = maxf(gmax, ma.grip)
	ok = _ok("two-handed swing: the left hand takes the grip (%.2f)" % gmax, gmax > 0.6) and ok
	await _until_free()
	a.kick_pressed()
	var gk := 1.0
	for i in 20:
		main.clear_slowmo()
		await tree.physics_frame
		gk = ma.grip
	ok = _ok("kick with a greatsword: the arms swing free (grip %.2f)" % gk, gk < 0.2) and ok
	await _until_free()
	# --- the two-handed finisher sends them
	_reset()
	e = await _dummy(Vector3(0, 0.4, 1.8))
	at0 = e.global_position
	a.perform(String(ArsenalData.TYPES.greatsword.heavy))
	moved = 0.0
	var kb := 0.0 # the shove itself (m/s): a prop nearby may stop the slide, not the shove
	for i in 110:
		main.clear_slowmo()
		await tree.physics_frame
		moved = maxf(moved, Vector2(e.global_position.x - at0.x, e.global_position.z - at0.z).length())
		kb = maxf(kb, Vector2(e.knockback.x, e.knockback.z).length())
	ok = _ok("greatsword charged slash shoves (%.1f m/s, slid %.2f m)" % [kb, moved], kb >= 10.0) and ok
	_reset()
	return ok
