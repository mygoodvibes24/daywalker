extends RefCounted
## Smoke checks for the RE-style interaction round (owner backlog #1): searchable furniture
## (world/searchable.gd) is built inside its budget and every authored spot is clear; a drawer opens
## and gives loot; a locked cabinet needs a lockpick and uses one up; a safe opens on the code read
## from its building's note (through the dial UI) and not on a wrong one; the finisher ends a
## staggered enemy on a tap of E and stomps one knocked flat; a picked-up enemy weapon breaks after
## its swings; the edge dulls with blade hits (less damage, shorter parry) and a whetstone restores
## it. Run from tests/smoke_test.gd (free roam).

const ItemDB = preload("res://scripts/items/item_db.gd")

var tree
var main
var check: Callable


func _ok(name: String, cond: bool) -> bool:
	return check.call(name, cond)


func _frames(n: int) -> void:
	for i in n:
		await tree.physics_frame


func run(tree_, main_, check_: Callable) -> bool:
	tree = tree_
	main = main_
	check = check_
	var s = main.search
	var ok := _ok("searchable furniture is built (%s)" % ("yes" if s != null else "missing"), s != null)
	if s == null:
		return false
	var p = main.player
	p.dead = false
	p.max_hp = 1e9
	p.hp = 1e9
	var spawn_t: float = main.spawn_timer
	main.spawn_timer = 99999.0
	tree._clear_enemies(main)
	await _frames(2)
	# ---- budget: a handful of draws for everything, no real lights, every authored spot clear
	var lights := 0
	for L in s.find_children("*", "Light3D", true, false):
		lights += 1
	ok = _ok("...in budget: %d containers, %d notes in %d buildings: %d draws, %d instances, %d lights" % [s.containers.size(), s.notes.size(), s.buildings.size(), s.budget_draws, s.budget_instances, lights],
		s.containers.size() >= 20 and s.notes.size() >= 6 and s.budget_draws <= 3 * s.buildings.size() and s.budget_draws <= 45 and s.budget_instances < 900 and lights == 0) and ok
	var bad: Array = s.audit().filter(func(r): return String(r[3]) != "").map(func(r): return "%s %s %s" % [r[0], r[1], r[3]])
	ok = _ok("...every authored spot is clear of walls and reachable (%s)" % (", ".join(bad) if not bad.is_empty() else "all"), bad.is_empty()) and ok
	# ---- a drawer opens and gives loot
	var c: Dictionary = s.find_container("manor", "drawers", "")
	ok = _ok("...the manor has an unlocked chest of drawers", not c.is_empty()) and ok
	if not c.is_empty():
		var used: bool = s.use(c)
		await _frames(90)
		ok = _ok("a drawer opens and gives loot (%s)" % str(s.last_taken), used and c.opened and c.searched and not s.last_taken.is_empty()) and ok
		ok = _ok("...and stays searched (no second search)", not s.use(c)) and ok
	# ---- a locked cabinet needs a lockpick and uses one up
	var inv = main.inventory
	while s.lockpicks() > 0:
		s.use_lockpick()
	var lc: Dictionary = s.find_container("manor", "cabinet", "pick")
	ok = _ok("...the manor has a locked cabinet", not lc.is_empty()) and ok
	if not lc.is_empty():
		var denied: bool = not s.use(lc)
		await _frames(20)
		ok = _ok("a locked cabinet won't open without a lockpick (%s)" % s._prompt_for(lc), denied and not lc.opened and s._prompt_for(lc).begins_with("~")) and ok
		inv.add(ItemDB.make("lockpick", 0, 2))
		var n0: int = s.lockpicks()
		var opened: bool = s.use(lc)
		await _frames(90)
		# the cabinet's own loot can roll a lockpick: count those back in
		var found := 0
		for t in s.last_taken:
			if str(t).begins_with("lockpick"):
				found += int(str(t).get_slice(":", 1)) if ":" in str(t) else 1
		ok = _ok("...with one it opens and the pick is used up (%d -> %d, %d found inside)" % [n0, s.lockpicks(), found], n0 == 2 and opened and lc.searched and s.lockpicks() == 1 + found) and ok
	# ---- the safe opens with the code from the note, through the dial
	var sb: Dictionary = s.find_container("office", "strongbox", "code")
	ok = _ok("...the office has a strongbox", not sb.is_empty()) and ok
	if not sb.is_empty():
		var body: String = s.note_text("code_office", s.building("office")).body
		var rx := RegEx.new()
		rx.compile("Strongbox: (\\d+)")
		var mt := rx.search(body)
		var code: String = mt.get_string(1) if mt != null else ""
		var wrong := ("1" if code.substr(0, 1) != "1" else "2") + code.substr(1)
		ok = _ok("the office note carries the strongbox code (%s)" % code, code.length() == String(sb.b.code).length() and code.length() >= 3) and ok
		s.use(sb)
		ok = _ok("...the strongbox asks for the code (dial open: %s)" % s.code_ui.visible, s.code_ui.visible and tree.paused) and ok
		s.code_ui.set_code(wrong)
		s.code_ui.submit()
		ok = _ok("...a wrong code won't turn it", s.code_ui.visible and not sb.opened and s.code_ui.tries == 1) and ok
		s.code_ui.set_code(code)
		s.code_ui.submit()
		ok = _ok("...the code from the note opens it", not s.code_ui.visible and not tree.paused and sb.opened) and ok
		await _frames(90)
		ok = _ok("...and the strongbox gives its loot (%s)" % str(s.last_taken), sb.searched and not s.last_taken.is_empty()) and ok
	# ---- notes read
	var nn: Dictionary = s.notes[0]
	s.read_note(nn)
	ok = _ok("a note opens on paper", s.note_ui.visible and tree.paused) and ok
	s.note_ui.call("close")
	await _frames(2)
	ok = _ok("...and closes again", not s.note_ui.visible and not tree.paused) and ok
	# ---- on a staggered enemy a tap of E bites (owner, playtest), holding E finishes; the stomp on a downed one
	p.global_position = Vector3(0, 0.5, 0) if main.city == null else p.global_position
	p.finisher_t = 0.0
	p.attack_cd = 0.0
	p.facing = 0.0
	p.frenzy_t = 0.0
	p.bite_t = 0.0
	var e = tree._spawn(main, 0, p.global_position + Vector3(0, 0.4, 1.8))
	await _frames(3)
	while not e.staggered:
		e.take_hit(10.0, Vector3.FORWARD)
	await _frames(1)
	var bite_prompt: String = p.prompt_text
	Input.action_press("bite")
	await _frames(2)
	Input.action_release("bite")
	await _frames(2)
	var bit: bool = p.bite_t > 0.0 and p.finisher_t <= 0.0
	for i in 120:
		await tree.physics_frame
		if p.bite_t <= 0.0:
			break
	main.clear_slowmo()
	ok = _ok("[E] on a staggered enemy: a tap bites (prompt '%s', bit %s)" % [bite_prompt, bit], bite_prompt.contains("Bite") and bite_prompt.contains("hold  Finish") and bit) and ok
	tree._clear_enemies(main)
	await _frames(30)
	p.bite_t = 0.0
	p.finisher_t = 0.0
	p.attack_cd = 0.0
	e = tree._spawn(main, 0, p.global_position + Vector3(0, 0.4, 1.8))
	await _frames(3)
	while not e.staggered:
		e.take_hit(10.0, Vector3.FORWARD)
	await _frames(1)
	var prompt_ok: bool = p.prompt_text.contains("Finish")
	Input.action_press("bite")
	for i in int((p.BITE_HOLD + 0.1) * Engine.physics_ticks_per_second) + 2:
		await tree.physics_frame
	Input.action_release("bite")
	await _frames(2)
	var was_fin: bool = p.move_name == "finisher" and p.finisher_t > 0.0 and p.bite_t <= 0.0
	for i in 120:
		await tree.physics_frame
		if e.dead:
			break
	main.clear_slowmo()
	ok = _ok("[E] held on a staggered enemy is the finisher (prompt '%s', move %s, dead %s)" % [p.prompt_text if prompt_ok else "-", p.finisher_move, e.dead], prompt_ok and was_fin and e.dead) and ok
	await _frames(60)
	tree._clear_enemies(main)
	p.finisher_t = 0.0
	p.attack_cd = 0.0
	e = tree._spawn(main, 0, p.global_position + Vector3(0, 0.4, 1.8))
	await _frames(3)
	e.max_hp = 400.0
	e.hp = 400.0
	e.knock_down(Vector3(0, 0, 1), true)
	for i in 90:
		await tree.physics_frame
		if String(e.down_phase) == "down":
			break
	var ft = p._finisher_target(true)
	if ft != null:
		p._finisher(ft)
	for i in 90:
		await tree.physics_frame
		if e.dead:
			break
	main.clear_slowmo()
	ok = _ok("...one knocked flat gets the stomp (phase was down: %s, move %s, dead %s)" % [ft != null, p.finisher_move, e.dead], ft != null and p.finisher_move == "fin_stomp" and e.dead) and ok
	await _frames(60)
	tree._clear_enemies(main)
	# ---- a borrowed enemy weapon breaks after N swings
	p.finisher_t = 0.0
	var own: Dictionary = inv.weapon
	var d: Dictionary = s.drop_weapon(p.global_position + p._forward() * 0.6, s.DROPS[0])
	await _frames(2)
	await _frames(2)
	var prompt_w: String = s.prompt
	s.take_drop(d)
	var n_sw: int = int(s.DROPS[0].swings)
	ok = _ok("an enemy weapon can be picked up (prompt '%s'): %s in hand, %d swings" % [prompt_w, String(p.weapon_item.get("id", "")), p.borrowed_swings],
		not p.borrowed.is_empty() and String(p.weapon_item.get("id", "")) == String(s.DROPS[0].id) and p.borrowed_swings == n_sw and not s.drops.has(d)) and ok
	var b0: int = p.borrowed_breaks
	for i in n_sw - 1:
		p.attacked.emit(1, p._forward())
	await _frames(40)
	var still: bool = not p.borrowed.is_empty()
	p.attacked.emit(1, p._forward())
	await _frames(40)
	ok = _ok("...it breaks after %d swings, his own blade back in hand (%s)" % [n_sw, String(p.weapon_item.get("id", ""))],
		still and p.borrowed.is_empty() and p.borrowed_breaks == b0 + 1 and p.weapon_item == own) and ok
	# ---- the edge: dulls with hits, costs damage and parry, a whetstone restores it
	p.edge = 1.0
	var sharp_dmg: float = float(p.weapon_stats().dmg)
	for i in 30:
		p._on_blow_landed()
	var dull_dmg: float = float(p.weapon_stats().dmg)
	ok = _ok("the edge dulls with blade hits (%.2f, dmg %.1f -> %.1f)" % [p.edge, sharp_dmg, dull_dmg], p.edge < 0.8 and p.edge > 0.0 and dull_dmg < sharp_dmg) and ok
	p.parry_cd = 0.0
	p._parry()
	var dull_parry: float = p.parry_t
	ok = _ok("...a dull edge parries in a shorter window (%.3f < %.3f)" % [dull_parry, p.PARRY_WINDOW], dull_parry < p.PARRY_WINDOW - 0.01) and ok
	await _frames(40)
	var w: Dictionary = s.whetstones[0] if not s.whetstones.is_empty() else {}
	ok = _ok("...a whetstone stands in the clock tower and the Undercroft (%d)" % s.whetstones.size(), s.whetstones.size() >= 2) and ok
	if not w.is_empty():
		p.finisher_t = 0.0
		var honing: bool = s.use(w)
		await _frames(90)
		ok = _ok("...and the whetstone restores it (%.2f)" % p.edge, honing and p.edge >= 0.999) and ok
		ok = _ok("...a keen edge needs no stone ('%s')" % s._prompt_for(w), s._prompt_for(w).begins_with("~")) and ok
	p.edge = 1.0
	main.spawn_timer = spawn_t
	return ok
