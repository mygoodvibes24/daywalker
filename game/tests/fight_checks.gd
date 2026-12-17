extends RefCounted
## FIGHT SMOOTH 3: smoke checks guarding the fight-lag fixes. Run from tests/smoke_test.gd.
## (The full benchmark: godot --headless --fixed-fps 60 -s res://tests/fight_bench.gd -- [--mobile])
##
## - The phone's warm-up (prewarm.gd PhoneWarm) covers what a street fight draws: a short fight
##   (several enemies, hits, kills, a bite, reinforcements, a boss waking, a telegraph and a blast)
##   draws no shader variant the warm-up and the world hadn't drawn already (the dropped weapons
##   included: the warm-up builds them; a modelled Arsenal blade loot.gd loads in a calm on a phone).
## - A dropped weapon is built once per look and instanced after (weapon_visual.gd), not rebuilt
##   (scene load + fist fit, 13-60 ms natively) on every kill.
## - Fight SFX are IMA-ADPCM WAV (each Ogg play() cost ~0.36 ms natively to start its decoder).
## - Sol's mouth sync doesn't take the audio driver's lock (dialogue.gd).

const PW = preload("res://scripts/prewarm.gd")
const WV = preload("res://scripts/items/weapon_visual.gd")
const ItemDB = preload("res://scripts/items/item_db.gd")

var tree: SceneTree
var main
var check: Callable


func _ok(name: String, cond: bool) -> bool:
	return check.call(name, cond)


func run(t: SceneTree, m, c: Callable) -> bool:
	tree = t
	main = m
	check = c
	var ok := true
	var p = main.player
	var keep := {"hp": p.hp, "max_hp": p.max_hp, "pos": p.global_position, "tod": main.time_of_day,
		"night": main.night_count, "spawn": main.spawn_timer, "hunger": p.hunger, "borrowed": p.borrowed.duplicate()}

	# --- dropped weapons: built once per look
	var inst := {"id": "marrow_silver", "r": 0}
	var a: Node3D = WV.build(inst, 0.014, true, false)
	var n0: int = WV.built_fresh
	var t0 := Time.get_ticks_usec()
	var b: Node3D = WV.build(inst, 0.014, true, false)
	var ms := (Time.get_ticks_usec() - t0) / 1000.0
	ok = _ok("fight: a second drop of a blade is instanced from the first build (%.2f ms, no rebuild)" % ms,
		a != null and b != null and WV.built_fresh == n0 and ms < 5.0
		and b.find_children("*", "MeshInstance3D", true, false).size() == a.find_children("*", "MeshInstance3D", true, false).size()) and ok
	for x in [a, b]:
		if x != null:
			x.free()

	# --- fight SFX: ADPCM
	var au = tree.root.get_node_or_null("Audio")
	var wav := true
	for s in ["sword_swing_1", "sword_hit_1", "flesh_hit_1", "kick_impact_1", "bite", "step_stone_1"]:
		var st = au.stream("sfx/" + s) if au != null else null
		if not (st is AudioStreamWAV):
			print("  fight: sfx/%s is %s" % [s, st.get_class() if st != null else "missing"])
			wav = false
	ok = _ok("fight: the fight SFX are ADPCM WAV (no Ogg decoder started per hit)", au != null and wav) and ok

	# --- mouth sync: no driver lock
	var locks := 0
	for line in (load("res://scripts/audio/dialogue.gd").source_code as String).split("\n"):
		if line.get_slice("#", 0).contains("get_time_since_last_mix"):
			locks += 1
	ok = _ok("fight: the mouth sync doesn't call AudioServer.get_time_since_last_mix (driver lock)", locks == 0) and ok

	# --- the phone warm-up covers the fight
	PW.PhoneWarm.warmed.clear()
	var pw = PW.PhoneWarm.new()
	pw.main = main
	main.add_child(pw)
	var drained := false
	for i in 1200:
		await tree.process_frame
		if not is_instance_valid(pw): # it frees itself once all is drawn
			drained = true
			break
			drained = true
			break
	if is_instance_valid(pw):
		pw.queue_free()
	await tree.process_frame
	ok = _ok("fight: the phone warm-up runs through (%d drawn)" % PW.PhoneWarm.warmed.size(), drained and PW.PhoneWarm.warmed.size() > 20) and ok
	# a kill's loot: every code-built Arsenal blade at every rarity is drawn with a warmed variant
	var miss: Array = []
	for id in ["levee_halberd", "riverboat_pike", "mooring_chain", "censer_chain", "foundry_maul", "foundry_cleaver", "dock_machete"]:
		for rr in 4:
			var vis: Node3D = WV.build(ItemDB.make(id, rr), 0.014, true, false)
			if vis == null:
				continue
			for g in [vis] + vis.find_children("*", "GeometryInstance3D", true, false):
				for k in PW.drawn_keys(g):
					if not PW.PhoneWarm.warmed.has(k):
						miss.append("%s r%d %s" % [id, rr, k.get_slice(",", 0)])
			vis.free()
	ok = _ok("fight: the phone warm-up drew every street-drop blade's variants (%d missed %s)" % [miss.size(), miss.slice(0, 4)], miss.is_empty()) and ok
	var r: Dictionary = await load("res://tests/fight_bench_core.gd").new().run(tree, true, 12.0, true, main)
	# (an Arsenal blade with a model to load drops mid-fight now and then: on a phone loot.gd builds and
	# draws the next one while nothing fights Sol; here, without the calm, it may still be new)
	var news: Array = []
	for s in r.get("new_shaders", []):
		var at := String(s).find("/Loot/Drop_")
		if at >= 0:
			var id := String(s).substr(at + 11).get_slice("/", 0)
			if load("res://scripts/items/weapon_forge.gd").MODELS.has(String(ItemDB.get_def(id).get("family", ""))) and id != "railspike_hammer":
				print("  fight: (a model blade's first drop, loaded in a calm on a phone) %s" % s)
				continue
		news.append(s)
	for s in news:
		print("  fight: first drawn mid-fight: %s" % s)
	ok = _ok("fight: the short street fight ran (kills %d, bites %d, spawns %d, blasts %d)" % [r.get("kills", 0), r.get("bites", 0), r.get("spawns", 0), r.get("explosions", 0)],
		int(r.get("kills", 0)) + int(r.get("bites", 0)) >= 2 and int(r.get("explosions", 0)) >= 1) and ok
	ok = _ok("fight: no shader variant first drawn mid-fight beyond the phone warm-up (%d new)" % news.size(), news.is_empty()) and ok
	print("  fight: frame ms mean %.2f p95 %.2f p99 %.2f max %.2f; slowest calls %s" % [r.get("mean", 0.0), r.get("p95", 0.0), r.get("p99", 0.0), r.get("max", 0.0), r.get("event_worst_ms", {})])

	# leave the world as it was
	PW.PhoneWarm.warmed.clear()
	for i in 4:
		await tree.process_frame

	# --- a phone loads the next kill drop's model while nothing fights Sol (loot.gd)
	var loot = main.loot
	var fp0: bool = PW.force_phone
	PW.force_phone = true
	var blade := {}
	for i in 60: # roll until the next drop is a blade
		loot._next_drop = {}
		var nd: Dictionary = loot._roll_next_drop()
		if ItemDB.get_def(nd.inst.id).get("kind", "") == "blade":
			blade = nd
			break
	var built0: int = WV.built_fresh
	loot._next_check = 0.0
	loot._warm_next_drop(0.1, p)
	var warmed_ok: bool = not blade.is_empty() and bool(loot._next_drop.get("warm", false))
	var taken: Dictionary = loot._take_next_drop()
	var built1: int = WV.built_fresh
	var t1 := Time.get_ticks_usec()
	var again: Node3D = WV.build(taken, 0.014, true, false)
	var again_ms := (Time.get_ticks_usec() - t1) / 1000.0
	if again != null:
		again.free()
	PW.force_phone = fp0
	ok = _ok("fight: a phone builds the next drop's blade before the kill (warm %s, %d built, then %.2f ms on the kill)" % [warmed_ok, built1 - built0, again_ms],
		warmed_ok and taken.get("id", "") == blade.inst.id and WV.built_fresh == built1 and again_ms < 5.0) and ok
	Input.action_release("attack")
	Input.action_release("kick")
	Input.action_release("move_forward")
	p.max_hp = keep.max_hp
	p.hp = keep.hp
	p.global_position = keep.pos
	p.velocity = Vector3.ZERO
	# the fight's after-effects on Sol: a werewolf bite's rage and burn, a vampire's speed, the bite
	# lean, the slow-motion, a borrowed weapon he walked over, the lock-on
	for k in ["rage_t", "burn_t", "bite_t", "speed_boost_t", "frenzy_t", "shake"]:
		if p.get(k) != null:
			p.set(k, 0.0)
	p.hunger = keep.hunger
	if (keep.borrowed as Dictionary).is_empty() and not p.borrowed.is_empty():
		p._break_borrowed(false) # his own blade back in hand
	for d in main.search.drops.duplicate(): # the weapons the fight let fall
		main.search.drops.erase(d)
		if is_instance_valid(d.node):
			d.node.queue_free()
	p.lock_target = null
	main.clear_slowmo()
	main.time_of_day = keep.tod
	main.night_count = keep.night
	main.spawn_timer = keep.spawn
	if main.get("attack_tokens") != null:
		main.attack_tokens.clear()
	for i in 60: # his swing / flinch / bite blends run out
		await tree.physics_frame
	return ok
