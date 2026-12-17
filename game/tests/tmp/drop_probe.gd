extends SceneTree
func _initialize() -> void:
	load("res://scripts/progression.gd").save_path = "user://dp_save.json"
	load("res://scripts/hunt/hunt_director.gd").force_freeroam = true
	if "--phone" in OS.get_cmdline_user_args():
		load("res://scripts/prewarm.gd").force_phone = true
	var main = load("res://scenes/main.tscn").instantiate()
	root.add_child(main)
	await process_frame
	main.start_game()
	for i in 10: await physics_frame
	var IDB = load("res://scripts/items/item_db.gd")
	var WV = load("res://scripts/items/weapon_visual.gd")
	var at: Vector3 = main.player.global_position + Vector3(0, 0, 2)
	var ids := []
	for id in IDB.ITEMS if IDB.get("ITEMS") != null else []:
		ids.append(id)
	print("ITEM keys: ", ids.size())
	for id in ids:
		var d = IDB.get_def(id)
		if d.kind != "blade": continue
		for rep in 2:
			var inst0 = IDB.make(id)
			var t9 := Time.get_ticks_usec()
			var wv = WV.build(inst0, 0.014, true)
			var t8 := Time.get_ticks_usec()
			var sw = WV.sword_for(inst0) if not WV.is_procedural(inst0) else ""
			var path = WV.SWORD_DIR + "sol_sword_%s.scn" % sw
			var t7 := Time.get_ticks_usec()
			var node = (load(path) as PackedScene).instantiate() if sw != "" and ResourceLoader.exists(path) else null
			var t6 := Time.get_ticks_usec()
			var HG = load("res://scripts/sol_hand_grip.gd")
			if node != null: HG.fit_weapon(node)
			var t5 := Time.get_ticks_usec()
			print("  build %.2f  inst %.2f  fit %.2f" % [(t8-t9)/1000.0, (t6-t7)/1000.0, (t5-t6)/1000.0])
			var t := Time.get_ticks_usec()
			var inst = IDB.make(id)
			var e = main.loot.spawn_item(inst, at)
			var u := (Time.get_ticks_usec() - t) / 1000.0
			print("DROP %s proc=%s #%d %.2f ms" % [id, WV.is_procedural(inst), rep, u])
			await process_frame
	var S = main.search
	for w in S.DROPS:
		for rep in 2:
			var t := Time.get_ticks_usec()
			S.drop_weapon(at, w)
			print("SEARCHDROP %s #%d %.2f ms" % [w.id, rep, (Time.get_ticks_usec() - t) / 1000.0])
			await process_frame
	quit(0)
