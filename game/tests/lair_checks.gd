extends RefCounted
## Smoke checks for the walkable lair (scenes/lair.tscn, scripts/lair/) and the wardrobe
## (items/wardrobe_data.gd, sol_outfit.gd): Start goes to the lair, Sol walks but can't fight there,
## every station opens its panel, the blade and each clothing slot change both the stats and the
## look, Begin the Hunt hands over to the Hunt, ?autohunt still skips the lair, results come home to
## the lair, and the lair stays inside the web budget. Run from tests/smoke_test.gd.

const Meta = preload("res://scripts/hunt/hunt_meta.gd")
const W = preload("res://scripts/items/wardrobe_data.gd")
const Rooms = preload("res://scripts/lair/lair_rooms.gd")
const FB = preload("res://tests/frame_budget.gd")
const DRAW_BUDGET := 350
const TRI_BUDGET := 600000

var tree: SceneTree
var check: Callable


func _ok(name: String, cond: bool) -> bool:
	return check.call(name, cond)


func _frames(n: int) -> void:
	for i in n:
		await tree.physics_frame


func run(t: SceneTree, c: Callable) -> bool:
	tree = t
	check = c
	var ok := true
	var HD = load("res://scripts/hunt/hunt_director.gd")
	Meta.path = "user://smoke_lair_meta.json"
	if FileAccess.file_exists(Meta.path):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(Meta.path))
	Meta.reset_meta()
	# ---- the data
	var n_items := W.ITEMS.size()
	var per_slot := true
	for s in W.SLOTS:
		per_slot = per_slot and W.items_for(s).size() >= 4
	ok = _ok("wardrobe: %d pieces over %d slots, 4+ each" % [n_items, W.SLOTS.size()], n_items >= 25 and W.SLOTS.size() == 7 and per_slot) and ok
	var defaults_clean := W.outfit_mods(W.DEFAULT_OUTFIT).is_empty()
	var all_start := true
	for s in W.DEFAULT_OUTFIT:
		all_start = all_start and Meta.owns_cloth(W.DEFAULT_OUTFIT[s])
	var sources := {"start": 0, "price": 0, "drop": 0}
	for id in W.ITEMS:
		var d: Dictionary = W.ITEMS[id]
		for k in sources:
			if d.get(k, false):
				sources[k] += 1
	ok = _ok("the default outfit is owned and stat-free; pieces come from the start / Sunmarks / Hunts %s" % sources,
		defaults_clean and all_start and sources.start >= 7 and sources.price >= 10 and sources.drop >= 6) and ok
	var s := {"speed": 0.9, "max_hp_pct": -2.0, "dmg_taken": -3.0}
	W.clamp_totals(s)
	var capped := W.outfit_mods({"hat": "flat_cap", "scarf": "no_scarf", "coat": "courier_coat", "shirt": "black_henley", "gloves": "bare_hands", "pants": "runner_slacks", "boots": "courier_boots"})
	ok = _ok("stat caps: totals clamp (speed %.2f, health %.2f, taken %.2f), an outfit's speed caps at %.2f (%.2f)" % [s.speed, s.max_hp_pct, s.dmg_taken, W.OUTFIT_CAP.speed, capped.speed],
		is_equal_approx(s.speed, 0.45) and is_equal_approx(s.max_hp_pct, -0.3) and is_equal_approx(s.dmg_taken, -0.6) and capped.speed <= W.OUTFIT_CAP.speed + 0.0001) and ok
	# ---- Start goes to the lair; ?autohunt still goes straight to a Hunt
	var menu = load("res://scenes/main_menu.tscn").instantiate()
	tree.root.add_child(menu)
	for i in 3: await tree.process_frame
	menu.new_button.pressed.emit() # New Game: a fresh slot (the smoke test's sandbox), then the lair
	var to_lair: bool = menu.target_scene == menu.LAIR_SCENE and menu.state == "loading"
	load("res://scripts/save_slots.gd").deactivate()
	Meta.path = "user://smoke_lair_meta.json" # (New Game pointed it at the sandbox slot)
	Meta.reset_meta()
	_kill_tweens() # stop the fade before it starts a (threaded) scene load
	menu.queue_free()
	await tree.process_frame
	var menu2 = load("res://scenes/main_menu.tscn").instantiate()
	tree.root.add_child(menu2)
	for i in 3: await tree.process_frame
	menu2._begin_hunt()
	var to_hunt: bool = menu2.target_scene == menu2.GAME_SCENE and HD.requested
	_kill_tweens()
	menu2.queue_free()
	HD.requested = false
	await tree.process_frame
	ok = _ok("main menu New Game loads the playable lair (scenes/lair.tscn)", to_lair) and ok
	ok = _ok("?autohunt / --autohunt still skips the lair straight into a Hunt", to_hunt and FileAccess.get_file_as_string("res://scripts/menu/main_menu.gd").contains("_flag_wanted(\"lair\")")) and ok
	ok = _ok("a Hunt's results return to the lair, not the menu", HD.LAIR_SCENE == "res://scenes/lair.tscn" \
		and FileAccess.get_file_as_string("res://scripts/hunt/hunt_director.gd").contains("change_scene_to_file(LAIR_SCENE)")) and ok
	# ---- the lair
	Meta.data.sunmarks = 500
	var lair = load("res://scenes/lair.tscn").instantiate()
	tree.root.add_child(lair)
	await _frames(20)
	var p = lair.player
	ok = _ok("the lair builds: Sol (peaceful) on the floor, Nia, the stations, colliders (batched %d meshes -> %d)" % [lair.rooms.batched_from, lair.rooms.batched_to],
		p != null and p.peaceful and p.is_on_floor() and lair.set_.nia != null and lair.rooms.colliders.get_child_count() > 20 and lair.rooms.batched_to > 0) and ok
	ok = _ok("the sword stays on his back in the lair", p.sword_on_back()) and ok
	# the owner's music rule: the lair (the basement, before a Hunt) is one of the two places with music
	var au = tree.root.get_node("Audio")
	var mus: AudioStreamPlayer = au._music[au._music_cur]
	ok = _ok("music plays in the lair hub (context %s, cue %s, place %s)" % [au.context, au.cue, au.place],
		au.context == "menu" and au.cue == "menu" and mus.playing and mus.bus == &"Music" and mus.stream != null and mus.stream.resource_path.ends_with("menu_lair.ogg") and au.place == "lair") and ok
	# walking
	var start: Vector3 = p.global_position
	Input.action_press("move_forward")
	await _frames(40)
	Input.action_release("move_forward")
	var moved: float = p.global_position.distance_to(start)
	ok = _ok("Sol walks around the lair (%.1f m)" % moved, moved > 1.0 and p.global_position.y > -0.1) and ok
	ok = await load("res://tests/camera_checks.gd").new().lair(tree, p, check) and ok # round 5: the lens never in a wall
	# no combat
	Input.action_press("attack")
	await _frames(3)
	Input.action_release("attack")
	await _frames(20)
	ok = _ok("combat is off in the lair: attack swings nothing, the blade stays sheathed", p.swing_t <= 0.0 and p.move_name == "" and p.sword_on_back()) and ok
	# prompts and stations
	var prompts := true
	for id in Rooms.STATIONS:
		p.global_position = Rooms.STATIONS[id].pos + Vector3(0, 0.1, 0)
		await _frames(3)
		prompts = prompts and lair.near == id
	ok = _ok("each station shows its prompt when Sol walks up", prompts) and ok
	var opened := []
	for id in ["rack", "bench", "mirror", "table", "gate"]:
		p.global_position = Rooms.STATIONS[id].pos + Vector3(0, 0.1, 0)
		await _frames(2)
		lair.use_station(id)
		await _frames(2)
		if lair.panel.visible and lair.panel.kind == id and lair.cam.current and lair.station == id and not p.is_physics_processing():
			opened.append(id)
		lair.panel.close()
		await _frames(30)
	ok = _ok("every station opens its panel with the camera framing it %s" % [opened], opened.size() == 5 and p.is_physics_processing() and lair.station == "") and ok
	var talked: bool = lair.nia_talks == 0
	lair.use_station("nia")
	ok = _ok("talking to Nia plays a line", talked and lair.nia_talks == 1) and ok
	# the blade
	p.global_position = Rooms.STATIONS.rack.pos + Vector3(0, 0.1, 0)
	await _frames(2)
	lair.use_station("rack")
	await _frames(2)
	var marks0 := int(Meta.data.sunmarks)
	lair.panel._rack_pick("ronin_katana") # bought (50) and carried
	await _frames(5)
	var carried: bool = String(p.weapon_item.get("id", "")) == "ronin_katana" and p.sheath != null and p.sheath.mount_name == "hip"
	ok = _ok("choosing a blade at the rack changes what Sol carries (katana at the hip, %d -> %d Sunmarks; carrying %s at %s)" % [marks0, int(Meta.data.sunmarks), p.weapon_item.get("id", ""), p.sheath.mount_name if p.sheath else "-"],
		carried and Meta.data.start_blade == "ronin_katana" and int(Meta.data.sunmarks) == marks0 - 50 and lair.rooms.rack_root.get_child_count() >= 1) and ok
	lair.panel._rack_pick("marrow_silver")
	await _frames(3)
	ok = _ok("...and back to Marrow's Silver on his back", String(p.weapon_item.get("id", "")) == "marrow_silver" and p.sheath.mount_name == "back") and ok
	lair.panel.close()
	await _frames(20)
	# the wardrobe: every slot changes the stats and the look
	lair.use_station("mirror")
	await _frames(2)
	var picks := {"hat": "wide_brim", "scarf": "wolfhide_scarf", "coat": "hunter_duster", "shirt": "silver_mesh", "gloves": "silver_gloves", "pants": "runner_slacks", "boots": "courier_boots"}
	var good := []
	for slot in W.SLOTS:
		var id: String = picks[slot]
		var before := _look(p, slot)
		var stats0: Dictionary = lair.progression.stats.duplicate()
		lair.panel._slot(slot)
		lair.panel._wear(id) # bought with Sunmarks and worn
		await _frames(2)
		var after := _look(p, slot)
		var stat_changed := false
		for k in W.get_def(id).mods:
			stat_changed = stat_changed or not is_equal_approx(float(lair.progression.stats.get(k, 0.0)), float(stats0.get(k, 0.0)))
		if Meta.outfit()[slot] == id and after != before and stat_changed:
			good.append(slot)
		else:
			print("    wardrobe %s: worn %s, look %s -> %s, stats %s" % [slot, Meta.outfit()[slot], before, after, stat_changed])
	ok = _ok("equipping each clothing slot changes both the stats and the visual %s" % [good], good.size() == 7) and ok
	var mhp: float = p.max_hp
	ok = _ok("the outfit's health reaches Sol (max blood %.0f with the duster)" % mhp, mhp > 100.0) and ok
	var saved = JSON.parse_string(FileAccess.get_file_as_string(Meta.path))
	ok = _ok("owned clothes and the outfit are saved", saved is Dictionary and "hunter_duster" in saved.get("clothes", []) and saved.get("outfit", {}).get("coat", "") == "hunter_duster") and ok
	# selecting (highlighting) item B shows B: name and stats in the detail pane, the stats with it, and
	# Sol trying it on in the mirror; backing out puts back what he wears
	lair.panel._slot("hat")
	await _frames(2)
	var worn_hat: String = Meta.outfit().hat
	var b_id := "preacher_hat" if worn_hat != "preacher_hat" else "flat_cap"
	var b_row: Button = lair.panel.rows.get(b_id)
	var hat_before := _hat_sig(p)
	if b_row != null:
		b_row.grab_focus()
	await _frames(3)
	var bd := W.get_def(b_id)
	var shows_b: bool = lair.panel.detail.text.contains(String(bd.name)) and lair.panel.detail.text.contains(W.mods_line(b_id)) \
		and lair.panel.stats_head.text.contains(String(bd.name).to_upper()) and lair.panel.selected == b_id
	var tried_on: bool = _hat_sig(p) != hat_before and Meta.outfit().hat == worn_hat
	var worn_marked: bool = lair.panel.rows.get(worn_hat) != null and lair.panel.rows[worn_hat].text.begins_with("[WORN]")
	# the mouse: hovering item C focuses it (one highlight) and the pane follows
	var c_id := "undertaker_bowler" if b_id != "undertaker_bowler" else "flat_cap"
	lair.panel.rows[c_id].mouse_entered.emit()
	await _frames(2)
	var hover_follows: bool = lair.panel.selected == c_id and lair.panel.detail.text.contains(String(W.get_def(c_id).name)) and lair.panel.rows[c_id].has_focus()
	lair.panel.close()
	await _frames(2)
	var reverted: bool = _hat_sig(p) == hat_before and Meta.outfit().hat == worn_hat
	ok = _ok("wardrobe: selecting %s shows its name and stats in the detail pane, Sol tries it on, the worn %s stays marked; hover follows; Back reverts (%s %s %s %s %s)" % [b_id, worn_hat, shows_b, tried_on, worn_marked, hover_follows, reverted],
		shows_b and tried_on and worn_marked and hover_follows and reverted) and ok
	lair.panel.close()
	await _frames(20)
	# the budget, from the walking camera at several spots and from every station framing
	var worst := {"draws": 0, "tris": 0, "lights": 0}
	var spots := [[lair.SPAWN, 0.0], [Vector3(1.0, 0.2, -0.6), 0.0], [Vector3(2.2, 0.2, -1.6), PI * 0.8 + PI], [Vector3(-1.2, 0.2, -4.5), 0.0], [Vector3(1.8, 0.2, -2.2), PI]]
	for sp in spots:
		p.global_position = sp[0]
		p.cam_yaw = sp[1]
		await _frames(4)
		_worst(worst, FB.estimate(lair, p.camera.global_transform, 75.0, 80.0))
	for id in lair.SHOTS:
		var sh: Array = lair.SHOTS[id]
		_worst(worst, FB.estimate(lair, Transform3D(Basis.looking_at(sh[1] - sh[0], Vector3.UP), sh[0]), sh[2], 80.0))
	ok = _ok("the lair stays within the web budget (worst %d draws / %d tris / %d lights; budget %d / %d)" % [worst.draws, worst.tris, worst.lights, DRAW_BUDGET, TRI_BUDGET],
		worst.draws <= DRAW_BUDGET and worst.tris <= TRI_BUDGET and worst.lights <= 8) and ok
	# Begin the Hunt: the cutscene (cutscene/hunt_cutscene.gd), then the seed the briefing showed goes to the Hunt
	ok = await _cutscene_checks(lair, p, HD, worst) and ok
	lair.queue_free()
	await tree.process_frame
	HD.requested = false
	return ok


## The Begin the Hunt cutscene: it plays on Begin the Hunt, each beat drives Sol (crouch + IK on the
## laces, the jacket, the shades from hand to face, the walk out), it ends in black and hands over to
## the Hunt (whose drop-in follows); Skip works after 0.5 s; the Options toggle off goes straight on.
func _cutscene_checks(lair, p, HD, worst: Dictionary) -> bool:
	var ok := true
	var HC = load("res://scripts/cutscene/hunt_cutscene.gd")
	var St = load("res://scripts/settings.gd")
	var keep_setting: bool = St.hunt_cutscene
	St.hunt_cutscene = true
	HC.force = 0
	ok = _ok("the cutscene is on by default and follows the Options toggle (test flags skip it)", HC.wanted() and FileAccess.get_file_as_string("res://scripts/menu/options_panel.gd").contains("Play the Begin the Hunt cutscene")
		and FileAccess.get_file_as_string("res://scripts/cutscene/hunt_cutscene.gd").contains("mm.test_flags()")) and ok
	p.global_position = Rooms.STATIONS.table.pos + Vector3(0, 0.1, 0)
	await _frames(2)
	lair.use_station("table")
	await _frames(2)
	lair.hold_load = true # the checks stop short of loading main.tscn
	lair.begin_hunt()
	var hc = lair.cutscene
	var cs = hc.cs if hc != null else null
	var started: bool = cs != null and cs.playing and cs.camera.current and lair.left == false and not lair.panel.visible and HD.requested
	await _frames(20)
	var ik = hc.ik if hc != null else null
	var b1: bool = started and hc.beat == 1 and p.crouched and ik != null and float(ik.arms.L.weight) > 0.0 and ik.solves > 0 and cs.bars_visible()
	ok = _ok("Begin the Hunt plays the cutscene: letterbox, the cutscene camera, beat 1 Sol crouched with both hands on his laces (IK weight %.2f, %d solves)" % [float(ik.arms.L.weight) if ik else 0.0, ik.solves if ik else 0], b1) and ok
	var cams_ok := true
	for tt in [6.9, 8.0, 11.0, 12.0, 12.6, 16.0, 18.4, 21.0, 24.0, 26.0]:
		cs.t = tt
		await _frames(3)
		match tt:
			8.0: cams_ok = cams_ok and hc.beat == 2 and not p.crouched and float(ik.arms.R.weight) > 0.5
			12.0: cams_ok = cams_ok and hc.beat == 3 and (hc.glasses == null or (hc.shades.visible and hc.shades_k >= 0.0))
			12.6: cams_ok = cams_ok and (hc.glasses == null or (hc.glasses.visible and not hc.shades.visible))
			16.0: cams_ok = cams_ok and hc.beat == 4
		_worst(worst, FB.estimate(lair, cs.camera.global_transform, cs.camera.fov, 80.0))
		if not cams_ok:
			print("    cutscene at %.1f: beat %d crouched %s R %.2f shades %s" % [tt, hc.beat, p.crouched, float(ik.arms.R.weight), hc.shades_k])
	ok = _ok("beats 2-4: he stands and works the lapels, the shades travel from his hand to his face and stay on, Nia's line", cams_ok) and ok
	cs.t = 18.0
	var at0: Vector3 = p.global_position
	await _frames(40)
	var walked: float = p.global_position.distance_to(at0)
	ok = _ok("beat 5: he walks out (%.2f m, velocity %.2f) toward the subway gate" % [walked, p.velocity.length()], hc.beat >= 5 and walked > 0.05 and p.velocity.length() > 0.5) and ok
	ok = _ok("the cutscene's shots stay within the lair budget (worst %d draws / %d tris / %d lights)" % [worst.draws, worst.tris, worst.lights],
		worst.draws <= DRAW_BUDGET and worst.tris <= TRI_BUDGET and worst.lights <= 8) and ok
	cs.t = cs.length - 0.02
	await _frames(4)
	await _frames(4)
	var ended: bool = cs.done and not cs.skipped and lair.left and cs.fade_alpha() > 0.95 and lair.load_requested
	_kill_tweens()
	ok = _ok("the cutscene ends in black and hands over to the Hunt (seed %d, drop-in next)" % HD.next_seed, ended and HD.requested and HD.next_seed == lair.hunt_seed) and ok
	# close-up framing (round 5 Group L), on a fresh run (the beats only go forward): play beat 3's
	# close-up through in real time (Sol's stand and lean follow real time, so a jump in cs.t would
	# leave his head where the shot never sees it)
	var Face = load("res://scripts/face_anim.gd")
	lair.cutscene.queue_free()
	lair.cutscene = null
	lair.leaving = false
	lair.left = false
	p.global_position = Rooms.STATIONS.table.pos + Vector3(0, 0.1, 0)
	await _frames(2)
	lair.use_station("table")
	await _frames(2)
	lair.begin_hunt()
	cs = lair.cutscene.cs
	await _frames(20)
	for tt in [6.9, 8.0]:
		cs.t = tt
		await _frames(3)
	cs.t = 9.6
	var frame_ok := true
	var samples := 0
	var guard := 0
	while cs.t < 13.5 and guard < 3000:
		await tree.process_frame
		guard += 1
		if guard % 6 != 0 or cs.t < 10.15:
			continue
		var fp: Dictionary = Face.points_of(p.model_root, "sol")
		var fr: Dictionary = cs.face_frame(fp.eye, fp.top, fp.chin)
		var good: bool = fr.get("in", false) and float(fr.eye.y) > 0.18 and float(fr.eye.y) < 0.47
		samples += 1
		if not good and frame_ok:
			print("    framing at %.2f: %s" % [cs.t, str(fr)])
		frame_ok = frame_ok and good
	frame_ok = frame_ok and samples >= 5
	ok = _ok("close-up framing: through the beat-3 close-up Sol's head (crown to chin) stays in frame and his eyes sit on the upper third (%d samples)" % samples, frame_ok) and ok
	_kill_tweens()
	# Skip: not before 0.5 s, then Esc / Enter / Space / pad A / Start
	lair.cutscene.queue_free()
	lair.leaving = false
	lair.left = false
	lair.begin_hunt()
	cs = lair.cutscene.cs
	await _frames(1)
	_key(KEY_ESCAPE)
	await _frames(1)
	var early: bool = cs.playing and not cs.skipped
	cs.t = 3.0
	_key(KEY_SPACE)
	await _frames(2)
	var skipped: bool = cs.done and cs.skipped and lair.left
	_kill_tweens()
	var pad_ok := true
	for btn in [JOY_BUTTON_A, JOY_BUTTON_START]:
		lair.cutscene.queue_free()
		lair.leaving = false
		lair.left = false
		lair.begin_hunt()
		var c2 = lair.cutscene.cs
		c2.t = 1.0
		var ev := InputEventJoypadButton.new()
		ev.button_index = btn
		ev.pressed = true
		Input.parse_input_event(ev)
		await _frames(2)
		ev = ev.duplicate()
		ev.pressed = false
		Input.parse_input_event(ev)
		pad_ok = pad_ok and c2.skipped and lair.left
		_kill_tweens()
	ok = _ok("Skip: ignored in the first 0.5 s, then Space (and pad A / Start) skips straight to the Hunt", early and skipped and pad_ok) and ok
	# the toggle off: straight to the fade and the drop-in
	lair.cutscene.queue_free()
	lair.cutscene = null
	lair.leaving = false
	lair.left = false
	St.hunt_cutscene = false
	lair.begin_hunt()
	lair.load_requested = false
	var straight: bool = lair.cutscene == null and lair.left and HD.requested and HD.next_seed == lair.hunt_seed
	_kill_tweens()
	HD.next_seed = -1
	St.hunt_cutscene = keep_setting
	HC.force = 0
	ok = _ok("with the Options toggle off, Begin the Hunt goes straight to the Hunt (no cutscene)", straight) and ok
	return ok


func _key(k: int) -> void:
	var ev := InputEventKey.new()
	ev.keycode = k
	ev.pressed = true
	Input.parse_input_event(ev)
	ev = ev.duplicate()
	ev.pressed = false
	Input.parse_input_event(ev)


func _kill_tweens() -> void:
	for t in tree.get_processed_tweens():
		t.kill()


func _worst(w: Dictionary, e: Dictionary) -> void:
	w.draws = maxi(w.draws, int(e.draws))
	w.tris = maxi(w.tris, int(e.tris))
	w.lights = maxi(w.lights, int(e.get("lights", 0)))


## Which hat Sol's model shows right now (the outfit last applied to the model).
static func _hat_sig(p) -> String:
	var m: Node = p.model_root
	return String(m.get_meta("outfit", {}).get("hat", "")) + ":" + str(m.find_child("OutfitHat", true, false).get_child_count()) if m != null else ""


## A short signature of what a slot looks like on Sol's model right now.
static func _look(p, slot: String) -> String:
	var m: Node = p.model_root
	if m == null:
		return ""
	match slot:
		"hat":
			return str(m.find_child("OutfitHat", true, false).get_child_count())
		"scarf":
			return str(m.find_child("OutfitScarf", true, false).get_child_count())
		"coat":
			var c := m.find_child("Coat", true, false) as MeshInstance3D
			var mat = c.material_override
			return str(mat.get_shader_parameter("tint")) if mat is ShaderMaterial else str(mat.albedo_color if mat != null else "")
		"gloves":
			var h := m.find_child("HandR", true, false).get_node("HandMesh") as MeshInstance3D
			return str(h.material_override.get_shader_parameter("tint")) if h.material_override is ShaderMaterial else "bare"
		_:
			var b := m.find_child("Body", true, false) as MeshInstance3D
			if not (b.material_override is ShaderMaterial):
				return "stock"
			var i := ["shirt", "pants", "boots"].find(slot)
			return "%s %s" % [b.material_override.get_shader_parameter("col%d" % (i + 1)), b.material_override.get_shader_parameter("amt")[i]]
	return ""
