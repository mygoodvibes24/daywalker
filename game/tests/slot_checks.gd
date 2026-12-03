extends RefCounted
## Smoke checks for the save slots (scripts/save_slots.gd) and the main menu's Continue / Load Game /
## New Game (menu/main_menu.gd, menu/slot_panel.gd). Everything runs in a sandbox (SaveSlots.root and
## legacy_dir point at scratch folders), like SMOKE_SAVE: the player's real slots are never touched.

const SaveSlots = preload("res://scripts/save_slots.gd")
const Meta = preload("res://scripts/hunt/hunt_meta.gd")

var tree: SceneTree
var check: Callable


func _ok(name: String, cond: bool) -> bool:
	return check.call(name, cond)


func _write(path: String, text: String) -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(path.get_base_dir()))
	var f := FileAccess.open(path, FileAccess.WRITE)
	f.store_string(text)


func _rm_tree(dir: String) -> void:
	var g := ProjectSettings.globalize_path(dir)
	if not DirAccess.dir_exists_absolute(g):
		return
	var d := DirAccess.open(g)
	for sub in d.get_directories():
		_rm_tree(dir.path_join(sub))
	for f in d.get_files():
		DirAccess.remove_absolute(g.path_join(f))
	DirAccess.remove_absolute(g)


func _marks(id: String) -> int:
	var d = JSON.parse_string(FileAccess.get_file_as_string(SaveSlots.file_of(id, "hunt_meta.json")))
	return int(d.get("sunmarks", -1)) if d is Dictionary else -1


func _kill_tweens() -> void:
	for t in tree.get_processed_tweens():
		t.kill()


func run(t: SceneTree, c: Callable) -> bool:
	tree = t
	check = c
	var ok := true
	var Prog = load("res://scripts/progression.gd")
	var U = load("res://scripts/map/undercroft.gd")
	var Story = load("res://scripts/hunt/hunt_story.gd")
	var keep := [SaveSlots.root, SaveSlots.legacy_dir, SaveSlots.test_mode, SaveSlots.active(), Prog.save_path, Meta.path, U.record_path, Story.seen_path]
	SaveSlots.root = "user://smoke_slots"
	SaveSlots.legacy_dir = "user://smoke_legacy"
	SaveSlots.test_mode = false
	SaveSlots.deactivate()
	_rm_tree(SaveSlots.root)
	_rm_tree(SaveSlots.legacy_dir)
	# ---- the defaults never point at a real save
	var defaults_ok := true
	for pair in [["res://scripts/progression.gd", "user://slots/test/save.json"], ["res://scripts/hunt/hunt_meta.gd", "user://slots/test/hunt_meta.json"],
			["res://scripts/map/undercroft.gd", "user://slots/test/undercroft.json"], ["res://scripts/hunt/hunt_story.gd", "user://slots/test/story.cfg"]]:
		defaults_ok = defaults_ok and FileAccess.get_file_as_string(pair[0]).contains("\"" + pair[1] + "\"")
	ok = _ok("save paths default to the throwaway test slot (tools, tests and flags never write a real slot)", defaults_ok) and ok
	# ---- migration: the old single save becomes slot 1
	_write(SaveSlots.legacy_dir.path_join("save.json"), JSON.stringify({"version": 1, "level": 4, "tithe": 30, "vows": ["fleet"]}))
	_write(SaveSlots.legacy_dir.path_join("hunt_meta.json"), JSON.stringify({"version": 1, "sunmarks": 123, "hunts": 5, "wins": 1, "best_rank": 6,
		"blades": ["marrow_silver", "ronin_katana"], "start_blade": "ronin_katana", "outfit": {"coat": "hunter_duster"}, "clothes": ["hunter_duster"]}))
	_write(SaveSlots.legacy_dir.path_join("undercroft.json"), JSON.stringify({"rival_kills": 2}))
	var cf := ConfigFile.new()
	cf.set_value("story", "intro_seen", true)
	cf.save(SaveSlots.legacy_dir.path_join("story.cfg"))
	var migrated := SaveSlots.ensure_migrated()
	var s1 := SaveSlots.summary("slot1")
	var all_files := true
	for f in SaveSlots.FILES:
		all_files = all_files and FileAccess.file_exists(SaveSlots.file_of("slot1", f))
	ok = _ok("migration: the old single save moves into slot 1 (%s hunts, rank %s, %s, %s)" % [s1.get("hunts"), s1.get("best_rank"), s1.get("coat"), s1.get("blade")],
		migrated and all_files and s1.exists and int(s1.hunts) == 5 and int(s1.best_rank) == 6 and _marks("slot1") == 123
		and not SaveSlots.has_save("slot2") and FileAccess.file_exists(SaveSlots.legacy_dir.path_join("save.json"))) and ok
	ok = _ok("migration runs once (a second call changes nothing)", not SaveSlots.ensure_migrated()) and ok
	var old_info := SaveSlots.read_info("slot1")
	old_info["last_played"] = float(old_info.get("last_played", 0.0)) - 3600.0 # played an hour ago (not this same second)
	SaveSlots._write_info("slot1", old_info)
	SaveSlots.activate("slot1")
	var p_ok: bool = Prog.save_path == SaveSlots.file_of("slot1", "save.json") and Meta.path == SaveSlots.file_of("slot1", "hunt_meta.json") \
		and U.record_path == SaveSlots.file_of("slot1", "undercroft.json") and Story.seen_path == SaveSlots.file_of("slot1", "story.cfg")
	ok = _ok("activating slot 1 points progression, Hunt meta, records and story flags at it; the migrated data loads (%d Sunmarks, %s)" % [int(Meta.ensure().sunmarks), Meta.ensure().start_blade],
		p_ok and int(Meta.ensure().sunmarks) == 123 and String(Meta.ensure().start_blade) == "ronin_katana" and Meta.outfit().coat == "hunter_duster") and ok
	var pr = Prog.new()
	var p_loaded: bool = pr.load_save()
	ok = _ok("...and the progression save loads from slot 1 (rank %d)" % pr.level, p_loaded and pr.level == 4 and "fleet" in pr.vows) and ok
	pr.free()
	# ---- New Game doesn't touch the other slots
	var slot1_bytes := FileAccess.get_file_as_bytes(SaveSlots.file_of("slot1", "hunt_meta.json"))
	ok = _ok("New Game picks the first empty slot (%s)" % SaveSlots.first_empty(), SaveSlots.first_empty() == "slot2") and ok
	SaveSlots.new_game("slot2")
	ok = _ok("New Game starts fresh in slot 2 (%d Sunmarks, blade %s) and slot 1 is untouched" % [int(Meta.ensure().sunmarks), Meta.ensure().start_blade],
		SaveSlots.active() == "slot2" and int(Meta.ensure().sunmarks) == 0 and String(Meta.ensure().start_blade) == "marrow_silver"
		and FileAccess.get_file_as_bytes(SaveSlots.file_of("slot1", "hunt_meta.json")) == slot1_bytes and _marks("slot2") == 0) and ok
	# ---- each slot saves and loads on its own; the autosave copies the slot in play
	Meta.data.sunmarks = 50
	var auto_ok := SaveSlots.autosave()
	ok = _ok("autosave flushes the slot in play and copies it into the autosave (from %s, %d Sunmarks)" % [SaveSlots.read_info("auto").get("from", "-"), _marks("auto")],
		auto_ok and _marks("slot2") == 50 and _marks("auto") == 50 and SaveSlots.read_info("auto").get("from", "") == "slot2" and _marks("slot1") == 123) and ok
	ok = _ok("Continue prefers the manual slot over its own autosave (latest %s)" % SaveSlots.latest(), SaveSlots.latest() == "slot2") and ok
	SaveSlots.activate("slot1")
	var a := int(Meta.ensure().sunmarks)
	Meta.data.sunmarks = 140
	Meta.save_meta()
	SaveSlots.activate("slot2")
	var b := int(Meta.ensure().sunmarks)
	SaveSlots.activate("slot1")
	var a2 := int(Meta.ensure().sunmarks)
	ok = _ok("each slot saves and loads independently (slot 1 %d -> %d, slot 2 %d)" % [a, a2, b], a == 123 and a2 == 140 and b == 50) and ok
	# ---- Continue loads the latest slot (the main menu)
	var info := SaveSlots.read_info("slot1")
	info["last_played"] = Time.get_unix_time_from_system() + 100.0
	SaveSlots._write_info("slot1", info)
	SaveSlots.deactivate()
	var menu = load("res://scenes/main_menu.tscn").instantiate()
	tree.root.add_child(menu)
	for i in 4: await tree.process_frame
	var texts := []
	for btn in menu.buttons:
		if btn.visible:
			texts.append(btn.text)
	ok = _ok("main menu: Continue, Load Game and New Game %s" % [texts], texts.slice(0, 3) == ["Continue", "Load Game", "New Game"] and menu.continue_button.has_focus() == (menu.get_viewport().gui_get_focus_owner() == menu.continue_button)) and ok
	menu.debug_show("slots")
	await tree.process_frame
	await tree.process_frame
	var sp = menu.slots.get_child(0)
	var row_n: int = sp.rows.size()
	var h: float = sp.get_combined_minimum_size().y
	var focus_ok: bool = sp.rows.get("slot1") != null and sp.rows["slot1"].has_focus()
	ok = _ok("Load Game lists 3 slots + the autosave, the latest focused, and fits 720p (%d rows, %.0f px, latest %s)" % [row_n, h, sp.selected],
		row_n == 4 and h <= 700.0 and focus_ok and not sp.load_button.disabled) and ok
	sp.ask_delete("slot2")
	var asked: bool = sp.confirm_bar.visible and sp.confirm_no.has_focus() == (menu.get_viewport().gui_get_focus_owner() == sp.confirm_no)
	menu._back() # Esc: out of the confirm bar first
	var still: bool = SaveSlots.has_save("slot2") and menu.state == "slots" and not sp.confirm_bar.visible
	ok = _ok("Delete asks first; Esc cancels and keeps the slot", asked and still) and ok
	sp.ask_delete("slot2")
	sp._confirm()
	ok = _ok("Delete + confirm removes slot 2 (the list updates)", not SaveSlots.has_save("slot2") and not sp.rows.is_empty() and sp.mode == "load") and ok
	menu._back()
	menu._continue()
	var cont: bool = SaveSlots.active() == "slot1" and menu.target_scene == menu.LAIR_SCENE and menu.state == "loading"
	_kill_tweens()
	menu.queue_free()
	await tree.process_frame
	ok = _ok("Continue loads the latest slot (slot 1) straight into the lair", cont) and ok
	# ---- New Game with every slot full asks which to overwrite
	SaveSlots.new_game("slot2")
	SaveSlots.new_game("slot3")
	SaveSlots.deactivate()
	var menu2 = load("res://scenes/main_menu.tscn").instantiate()
	tree.root.add_child(menu2)
	for i in 3: await tree.process_frame
	menu2._new_game()
	await tree.process_frame
	var sp2 = menu2.slots.get_child(0)
	var asks: bool = menu2.state == "slots" and sp2.mode == "new" and sp2.rows.size() == 3
	sp2._activate("slot3")
	var confirm: bool = sp2.confirm_bar.visible and SaveSlots.active() == ""
	menu2._back()
	menu2._back()
	_kill_tweens()
	menu2.queue_free()
	await tree.process_frame
	ok = _ok("New Game with all three slots full asks which to overwrite (and asks again before overwriting)", asks and confirm and _marks("slot1") == 140) and ok
	# ---- the test flags never touch the real slots
	SaveSlots.test_mode = true
	var before1 := FileAccess.get_file_as_bytes(SaveSlots.file_of("slot1", "hunt_meta.json"))
	SaveSlots.activate("slot1")
	var played: String = SaveSlots.active()
	var copy_marks := int(Meta.ensure().sunmarks)
	Meta.data.sunmarks = 9999
	Meta.save_meta()
	SaveSlots.autosave()
	SaveSlots.new_game("slot1")
	var del := SaveSlots.delete("slot1")
	var same := FileAccess.get_file_as_bytes(SaveSlots.file_of("slot1", "hunt_meta.json")) == before1
	ok = _ok("test flags play a throwaway copy in the test slot (playing %s, %d Sunmarks); saves, autosave, New Game and Delete leave the real slots alone" % [played, copy_marks],
		played == SaveSlots.TEST and copy_marks == 140 and same and not del and SaveSlots.has_save("slot1") and _marks("auto") != 9999) and ok
	SaveSlots.test_mode = false
	ok = _ok("the main menu reads the test flags (autohunt, shorthunt, lair, bench) into test mode", FileAccess.get_file_as_string("res://scripts/menu/main_menu.gd").contains("SaveSlots.test_mode = test_flags()")) and ok
	var hub_src := FileAccess.get_file_as_string("res://scripts/lair/lair_hub.gd")
	ok = _ok("the lair autosaves when Sol comes home from a Hunt and on every purchase or change of kit",
		hub_src.contains("SaveSlots.autosave() # home from a Hunt") and hub_src.contains("SaveSlots.autosave() # every purchase")
		and FileAccess.get_file_as_string("res://scripts/lair/lair_panel.gd").contains("changed.emit(\"supplies\")")) and ok
	# ---- no save: Continue hidden, Load Game greyed out, New Game first
	_rm_tree(SaveSlots.root)
	_rm_tree(SaveSlots.legacy_dir)
	SaveSlots.deactivate()
	var menu3 = load("res://scenes/main_menu.tscn").instantiate()
	tree.root.add_child(menu3)
	for i in 3: await tree.process_frame
	ok = _ok("with no save, Continue is hidden, Load Game disabled and New Game takes the focus", not menu3.continue_button.visible and menu3.load_button.disabled and menu3._first_button() == menu3.new_button) and ok
	menu3.queue_free()
	await tree.process_frame
	# ---- restore
	_rm_tree(SaveSlots.root)
	_rm_tree(SaveSlots.legacy_dir)
	SaveSlots.root = keep[0]
	SaveSlots.legacy_dir = keep[1]
	SaveSlots.test_mode = keep[2]
	Engine.set_meta(SaveSlots.ENGINE_KEY, keep[3])
	Prog.save_path = keep[4]
	Meta.path = keep[5]
	Meta._loaded = false
	U.record_path = keep[6]
	Story.seen_path = keep[7]
	return ok
