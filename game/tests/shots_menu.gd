extends SceneTree
## Screenshots of the main menu with save slots (Continue / Load Game / New Game) and the Load Game
## screen, on a sandbox of sample slots (never the real ones).
##   xvfb-run godot --rendering-method gl_compatibility --resolution 1280x720 -s res://tests/shots_menu.gd -- --out=DIR

const SaveSlots = preload("res://scripts/save_slots.gd")
var out := "user://shots_menu"


func _shot(name: String) -> void:
	await process_frame
	await process_frame
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(out + "/" + name + ".png")
	print("shot ", name)


func _slot(id: String, meta: Dictionary, played: float, ago: float) -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(SaveSlots.dir_of(id)))
	var f := FileAccess.open(SaveSlots.file_of(id, "hunt_meta.json"), FileAccess.WRITE)
	f.store_string(JSON.stringify(meta))
	f = null
	var now := Time.get_unix_time_from_system()
	SaveSlots._write_info(id, {"created": now - 86400.0 * 9.0, "last_played": now - ago, "time_played": played, "from": "slot1" if id == "auto" else ""})


func _initialize() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--out="):
			out = a.substr(6)
	DirAccess.make_dir_recursive_absolute(out)
	SaveSlots.root = "user://shots_menu_slots"
	SaveSlots.legacy_dir = "user://shots_menu_legacy"
	SaveSlots._wipe("slot1"); SaveSlots._wipe("slot2"); SaveSlots._wipe("slot3"); SaveSlots._wipe("auto")
	var mk := FileAccess.open(SaveSlots.root.path_join("migrated.cfg"), FileAccess.WRITE)
	if mk == null:
		DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(SaveSlots.root))
		mk = FileAccess.open(SaveSlots.root.path_join("migrated.cfg"), FileAccess.WRITE)
	mk.store_string("[slots]\nmigrated=true\n")
	mk = null
	var sz := root.get_visible_rect().size
	var tag := "%dx%d" % [int(sz.x), int(sz.y)]
	# no save yet: New Game first
	var m0 = load("res://scenes/main_menu.tscn").instantiate()
	root.add_child(m0)
	for i in 40: await process_frame
	await _shot("menu_nosave_" + tag)
	m0.queue_free()
	await process_frame
	_slot("slot1", {"hunts": 14, "wins": 3, "best_rank": 9, "sunmarks": 220, "start_blade": "ronin_katana",
		"outfit": {"coat": "hunter_duster", "hat": "wide_brim"}}, 3.0 * 3600.0 + 840.0, 1800.0)
	_slot("auto", {"hunts": 14, "wins": 3, "best_rank": 9, "sunmarks": 220, "start_blade": "ronin_katana",
		"outfit": {"coat": "hunter_duster", "hat": "wide_brim"}}, 3.0 * 3600.0 + 840.0, 1800.0)
	_slot("slot2", {"hunts": 2, "wins": 0, "best_rank": 4, "sunmarks": 40, "start_blade": "marrow_silver",
		"outfit": {"coat": "courier_coat"}}, 2400.0, 86400.0 * 3.0)
	var m = load("res://scenes/main_menu.tscn").instantiate()
	root.add_child(m)
	for i in 60: await process_frame
	await _shot("menu_slots_" + tag)
	m.debug_show("slots")
	for i in 10: await process_frame
	await _shot("menu_load_" + tag)
	var sp = m.slots.get_child(0)
	sp.ask_delete("slot2")
	for i in 4: await process_frame
	await _shot("menu_load_delete_" + tag)
	quit()
