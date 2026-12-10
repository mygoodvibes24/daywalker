extends RefCounted
## Smoke checks for round 5, Group K: the staged boss entrances (hunt/bosses/boss_entrance.gd),
## the name card shown once (ui/boss_name_card.gd), the Options toggle, the boss music starting as
## the entrance ends, the aura only at the entrance and the enrage beat, the delayed swing and the
## Knight's guard and riposte. Run from tests/smoke_test.gd in the free-roam world.

const BE = preload("res://scripts/hunt/bosses/boss_entrance.gd")
const Card = preload("res://scripts/ui/boss_name_card.gd")
const Vfx = preload("res://scripts/vfx_kit.gd")
const SEEN := "user://smoke_boss_seen.cfg"

var tree: SceneTree
var main
var check: Callable
var audio


func _ok(name: String, cond: bool) -> bool:
	return check.call(name, cond)


func _frames(n: int) -> void:
	for i in n:
		await tree.physics_frame


func _clear() -> void:
	for e in main.enemies_root.get_children():
		main.enemies_root.remove_child(e)
		e.free()
	main.attack_tokens.clear()


func _spawn(script: String, id: String, name_: String, field := false) -> Node3D:
	var b = load(script).new()
	b.main = main
	var p = main.player
	var fwd := Vector3(sin(p.facing), 0, cos(p.facing))
	if field:
		b.variant = "blood_knight"
		b.dormant = true
		b.home = p.global_position + fwd * 7.0
	else:
		b.boss_id = id
		b.entrance_line = {"marcus": "boss_marcus_intro", "alpha": "boss_alpha_intro", "knight": "boss_knight_intro", "abomination": "boss_seraphine_intro"}.get(id, "")
	b.boss_name = name_
	b.in_entrance = not field # as the director does: the entrance starts the frame it spawns
	b.position = p.global_position + fwd * 7.0 + Vector3(0, 0.3, 0)
	main.enemies_root.add_child(b)
	return b


## Fast-forward an entrance (the cutscene runs on real seconds): returns the frames it took.
func _fast_forward(e) -> int:
	var n := 0
	while is_instance_valid(e) and not e.done and n < 400:
		e.cs.t += 0.2
		await tree.process_frame
		n += 1
	return n


func run(t: SceneTree, m, chk: Callable) -> bool:
	tree = t
	main = m
	check = chk
	audio = t.root.get_node_or_null("Audio")
	var ok := true
	var p = main.player
	var keep := [p.global_position, p.hp, p.max_hp, main.time_of_day, BE.force_mode, BE.allow_headless, BE.seen_path]
	if FileAccess.file_exists(SEEN):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(SEEN))
	BE.seen_path = SEEN
	BE.allow_headless = true
	BE.force_mode = 0
	p.max_hp = 1e9
	p.hp = 1e9
	main.time_of_day = 0.92
	_clear()
	var Settings = load("res://scripts/settings.gd")
	ok = _ok("Options: Boss entrances Always / First time only / Off, default first time only", Settings.BOSS_ENTRANCES == ["Always", "First time only", "Off"] and int(Settings.defaults.get("boss_entrances", Settings.boss_entrances)) == 1) and ok
	# every night boss: its own entrance, the music waits for it, then starts; the card shows once
	var bosses := [["marcus", "res://scripts/hunt/bosses/velvet_fang.gd", "MARCUS CRANE, THE VELVET FANG", "stair"],
		["alpha", "res://scripts/hunt/bosses/hollow_alpha.gd", "THE HOLLOW ALPHA", "leap"],
		["knight", "res://scripts/hunt/bosses/blood_knight.gd", "CASSIUS VANE, LUCIEN'S BLOOD KNIGHT", "draw"],
		["abomination", "res://scripts/hunt/bosses/abomination.gd", "SERAPHINE'S ABOMINATION", "burst"]]
	var knight: Node3D = null
	for row in bosses:
		var b := _spawn(row[1], row[0], row[2])
		await _frames(2)
		var cards0 := Card.count(row[2])
		audio.set_boss(true, row[0], b)
		b.begin_entrance()
		var e = BE.last
		await tree.process_frame
		var started: bool = e != null and is_instance_valid(e) and e.style == row[3] and b.in_entrance and e.cs.playing
		var music_wait: bool = not audio.boss_engaged() and not b.fighting
		var aura_in: bool = not b.aura_on() # no bubble through the shots; it flares on the arrival beat
		var hud_hidden: bool = not main.hud.visible
		var sera := false
		if row[0] == "abomination":
			e.cs.t = 1.0
			await tree.process_frame
			sera = e.seraphine != null and is_instance_valid(e.seraphine) and e.seraphine.visible
		var stoop = e.stoop
		var sera_node = e.seraphine
		var drew := false
		var flared := false
		var frames := 0
		while is_instance_valid(e) and not e.done and frames < 400:
			e.cs.t += 0.2
			await tree.process_frame
			await tree.physics_frame
			flared = flared or b.aura_on() or b._aura_suppressed()
			drew = drew or (b.get("drawn") == true and is_instance_valid(e) and e.cs.t > 3.5)
			frames += 1
		await _frames(2)
		var theme: String = audio.theme_for(row[0])
		ok = _ok("%s: the %s entrance plays (letterboxed, HUD hidden %s, no aura bubble through the shots %s), the music waits (%s)" % [row[0], row[3], hud_hidden, aura_in, music_wait], started and hud_hidden and aura_in and music_wait) and ok
		await _frames(80) # the arrival flare runs out
		ok = _ok("%s: the entrance ends (%d frames), the fight is on and its music starts (%s)" % [row[0], frames, audio.context], not b.in_entrance and b.fighting and audio.context == theme and main.hud.visible) and ok
		ok = _ok("%s: the name card showed once (%d)" % [row[0], Card.count(row[2]) - cards0], Card.count(row[2]) - cards0 == 1) and ok
		ok = _ok("%s: the aura flares on the arrival beat (%s), then is off in the fight" % [row[0], flared], flared and not b.aura_on()) and ok
		if row[0] == "abomination":
			ok = _ok("the Final Night: Seraphine watches from a roof, then is gone", sera and (sera_node == null or not is_instance_valid(sera_node) or not sera_node.visible)) and ok
		if row[0] == "knight":
			knight = b
			ok = _ok("the Knight drew his blade in his entrance", b.drawn and b.blade != null and b.blade.get_parent() == b._hand_mount) and ok
		if row[0] == "marcus":
			ok = _ok("Marcus came down a stair that stays in the arena", stoop != null and is_instance_valid(stoop)) and ok
			if is_instance_valid(stoop):
				stoop.queue_free()
		# the aura flares on the enrage beat only
		if row[0] != "marcus":
			b.invuln_t = 0.0
			b.take_hit(b.max_hp * 0.55, Vector3.FORWARD)
			await tree.physics_frame
			var on_rage: bool = b.aura_on()
			var veins: float = float(b.overlay.get_shader_parameter("vein_amount"))
			b.aura_t = 0.05
			await _frames(6)
			ok = _ok("%s: the aura flares at the enrage (%s), with veins (%.2f), then goes (%s)" % [row[0], on_rage, veins, b.aura_on()], on_rage and veins > 0.0 and not b.aura_on()) and ok
		audio.set_boss(false)
		if b != knight:
			b.queue_free()
		await _frames(2)
	# a field boss wakes into its short entrance
	var fb := _spawn("res://scripts/hunt/bosses/field_boss.gd", "", "DAME CORVINA, BLOOD KNIGHT", true)
	await _frames(2)
	fb.wake()
	var fe = BE.last
	var flen: float = fe.cs.length if fe != null else 0.0
	await _fast_forward(fe)
	await _frames(2)
	ok = _ok("a field boss wakes into a short entrance (%.1f s), then fights" % flen, flen > 3.5 and flen < 6.5 and not fb.in_entrance and fb.fighting) and ok
	fb.queue_free()
	# Silas Crowe: he turns from his post into his entrance; the duel music starts as it ends
	var r = load("res://scripts/map/undercroft_rival.gd").new()
	r.main = main
	var fw := Vector3(sin(p.facing), 0, cos(p.facing))
	r.position = p.global_position + fw * 7.0 + Vector3(0, 0.2, 0)
	r.facing = atan2(fw.x, fw.z)
	main.enemies_root.add_child(r)
	var rc0 := Card.count(r.boss_name)
	BE.last = null
	await _frames(6)
	var re = BE.last
	var r_started: bool = re != null and re.style == "rival" and r.in_entrance and audio.duel_context() != "rival_crowe"
	if re != null:
		await _fast_forward(re)
	await _frames(3)
	ok = _ok("Silas Crowe: his entrance plays (%s), then the duel and its music (%s), the card once, no name plate" % [r_started, audio.context],
		r_started and not r.in_entrance and r.engaged and audio.duel_context() == "rival_crowe" and Card.count(r.boss_name) - rc0 == 1 and not r.label.visible) and ok
	r.queue_free()
	await _frames(2)
	# skip: after 0.5 s Esc ends it at once, the boss in place, the card still shown once
	var sb := _spawn("res://scripts/hunt/bosses/hollow_alpha.gd", "alpha", "THE HOLLOW ALPHA")
	await _frames(2)
	var c0 := Card.count("THE HOLLOW ALPHA")
	sb.begin_entrance()
	var se = BE.last
	var early := InputEventKey.new()
	early.keycode = KEY_ESCAPE
	early.pressed = true
	se.cs._input(early) # before 0.5 s: ignored
	var early_ignored: bool = not se.done
	se.cs.t = 0.8
	await tree.process_frame
	se.cs._input(early)
	await _frames(2)
	ok = _ok("skip: ignored before 0.5 s (%s), then Esc ends the entrance (skipped %s, in place %.2f m)" % [early_ignored, se.skipped, sb.global_position.distance_to(se.end_pos)],
		early_ignored and se.done and se.skipped and not sb.in_entrance and sb.global_position.distance_to(se.end_pos) < 0.3 and Card.count("THE HOLLOW ALPHA") - c0 == 1) and ok
	sb.queue_free()
	# the toggle: Off = no cutscene (the card and the line still once); First time only = once
	BE.force_mode = 2
	var ob := _spawn("res://scripts/hunt/bosses/velvet_fang.gd", "marcus", "MARCUS CRANE, THE VELVET FANG")
	await _frames(2)
	var oc := Card.count(ob.boss_name)
	BE.last = null
	ob.begin_entrance()
	ok = _ok("toggle Off: no entrance, the boss arrives at once, the card still shows once", BE.last == null and not ob.in_entrance and Card.count(ob.boss_name) - oc == 1 and ob.intro_t > 0.0) and ok
	ob.queue_free()
	BE.force_mode = 1
	ok = _ok("toggle First time only: seen bosses skip, new ones play", BE.seen("marcus") and not BE.wanted("marcus") and BE.wanted("never_met")) and ok
	BE.force_mode = 0
	ok = _ok("toggle Always: even a seen boss plays", BE.wanted("marcus")) and ok
	await _frames(2)
	# the delayed swing: the wind-up hangs, a roll timed to the normal swing is wasted
	if knight != null and is_instance_valid(knight):
		var k = knight
		k.global_position = p.global_position + Vector3(sin(p.facing), 0, cos(p.facing)) * 2.5
		k.cooldown = 99.0
		k.state = "chase"
		var hp0: float = p.hp
		var d0: int = k.delayed_swings
		k._start_attack({"type": "swipe", "windup": 0.5, "delay": 0.6, "range": 3.8, "arc": -1.0, "dmg": 1.0, "recover": 0.5, "cd": 99.0}, p)
		await _frames(30) # 0.5 s: a normal swipe would have landed by now
		var holding: bool = k.state == "windup" and k._holding()
		var slow: bool = k.rigs[0].anim == null or k.rigs[0].anim.speed_scale < 0.1
		var no_parry_yet: bool = not k.parry_open()
		await _frames(50)
		ok = _ok("delayed swing: still winding at 0.5 s (holding %s, clip held %s, no parry window yet %s), lands after (%s)" % [holding, slow, no_parry_yet, k.state],
			k.delayed_swings == d0 + 1 and holding and slow and no_parry_yet and k.state != "windup") and ok
		# the guard: a cut is turned and answered; a kick breaks it
		await _frames(40)
		k.state = "chase"
		k.cooldown = 99.0
		k._start_attack({"type": "guard", "dur": 3.0, "cd": 99.0}, p)
		var guarding: bool = k.guarding()
		var khp: float = k.hp
		Vfx.blunt = false
		k.take_hit(40.0, Vector3.FORWARD)
		ok = _ok("riposte stance: a cut into the guard does nothing (%.0f -> %.0f) and he ripostes (%s, %d)" % [khp, k.hp, k.state, k.ripostes], guarding and k.hp == khp and k.state == "windup" and k.ripostes == 1 and k.parry_open()) and ok
		k.state = "chase"
		k._start_attack({"type": "guard", "dur": 3.0, "cd": 99.0}, p)
		Vfx.blunt = true
		k.take_hit(40.0, Vector3.FORWARD)
		Vfx.blunt = false
		ok = _ok("riposte stance: a kick breaks the guard and opens him to a finisher (hp %.0f -> %.0f, %s)" % [khp, k.hp, k.state], k.guard_breaks == 1 and k.hp < khp and k.state == "recover" and k.finish_open()) and ok
		ok = _ok("every boss has a delayed swing in its move set", _has_delay("res://scripts/hunt/bosses/velvet_fang.gd") and _has_delay("res://scripts/hunt/bosses/hollow_alpha.gd") and _has_delay("res://scripts/hunt/bosses/blood_knight.gd") and _has_delay("res://scripts/hunt/bosses/abomination.gd") and _has_delay("res://scripts/hunt/bosses/field_boss.gd")) and ok
		k.queue_free()
	await _frames(3)
	_clear()
	p.global_position = keep[0]
	p.max_hp = keep[2]
	p.hp = keep[1]
	main.time_of_day = keep[3]
	BE.force_mode = keep[4]
	BE.allow_headless = keep[5]
	BE.seen_path = keep[6]
	main.clear_slowmo()
	return ok


func _has_delay(path: String) -> bool:
	var src := FileAccess.get_file_as_string(path)
	return src.contains("\"delay\":")
