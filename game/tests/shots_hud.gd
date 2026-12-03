extends SceneTree
## Round 5 (Group O): the HUD diet, the glyphs, the message line and the parchment map, in a Hunt.
##   xvfb-run godot --rendering-method gl_compatibility --resolution 1280x720 -s res://tests/shots_hud.gd -- --out=DIR
## Writes DIR/<tag>_<w>.png: hud_kb, hud_xbox, hud_ps, message, banner, boss, map, controls_ps, options.

var out := "user://shots_hud"
var main
var w := 0


func _shot(tag: String) -> void:
	await process_frame
	await process_frame
	await RenderingServer.frame_post_draw
	var img := root.get_texture().get_image()
	img.save_png("%s/%s_%d.png" % [out, tag, img.get_width()])
	print("shot ", tag)


func _wait(n: int) -> void:
	for i in n:
		await physics_frame


func _pad_press(b: int) -> void:
	var ev := InputEventJoypadButton.new()
	ev.button_index = b
	ev.device = 0
	ev.pressed = true
	Input.parse_input_event(ev)
	await process_frame
	ev = ev.duplicate()
	ev.pressed = false
	Input.parse_input_event(ev)
	await process_frame


func _key(k: int) -> void:
	var ev := InputEventKey.new()
	ev.physical_keycode = k
	ev.keycode = k
	ev.pressed = true
	Input.parse_input_event(ev)
	await process_frame
	ev = ev.duplicate()
	ev.pressed = false
	Input.parse_input_event(ev)
	await process_frame


func _initialize() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--out="):
			out = a.substr(6)
	DirAccess.make_dir_recursive_absolute(out)
	w = root.size.x
	var Meta = load("res://scripts/hunt/hunt_meta.gd")
	Meta.path = "user://shots_hud_meta.json"
	Meta.reset_meta()
	load("res://scripts/progression.gd").save_path = "user://shots_hud_save.json"
	var HD = load("res://scripts/hunt/hunt_director.gd")
	HD.force_freeroam = false
	HD.requested = true
	HD.force_short = true
	HD.seed_override = 5
	load("res://scripts/main.gd").started_once = true
	main = load("res://scenes/main.tscn").instantiate()
	root.add_child(main)
	await process_frame
	await process_frame
	var h = main.hunt
	var p = main.player
	await _wait(30)
	h.deploy.finish()
	await _wait(240)
	main.time_of_day = 0.9
	p.hp = p.max_hp * 0.62
	p.hunger = 72.0
	p.stamina = p.max_stamina() * 0.55
	p.dash_charges = 1.6
	for k in 3:
		h.summon(0, p.global_position + p.global_transform.basis.z * -6.0)
	await _wait(40)
	main.hud.popup("SMUGGLER'S CACHE")
	main.hud.popup("BAGGED BLOOD  +50  ·  the hunger eases")
	await _wait(20)
	await _key(KEY_W)
	main.hud._text_t = 999.0
	main.hud.prompt_label.text = "[E]  OPEN THE CRATE"
	await _shot("hud_kb")
	await _pad_press(JOY_BUTTON_A)
	main.hud._text_t = 0.0
	await process_frame
	main.hud._text_t = 999.0
	main.hud.prompt_label.text = "[Y]  OPEN THE CRATE"
	await _wait(10)
	await _shot("hud_xbox")
	root.get_node("Settings").set_value("button_icons", 2)
	await _wait(10)
	await _shot("hud_ps")
	root.get_node("Settings").set_value("button_icons", 0)
	await _key(KEY_W)
	main.hud._text_t = 0.0
	main.hud.message("FRENZY\nThe beast is loose")
	await _wait(30)
	await _shot("message")
	main.hud.announce("NIGHTFALL\nThe nests wake. The Pack turns.")
	await _wait(40)
	await _shot("banner")
	main.hud.announce_t = 0.0
	p.hp = 1e9
	p.max_hp = 1e9
	h.debug_skip_to("boss")
	await _wait(200)
	p.max_hp = 140.0
	p.hp = 90.0
	await _wait(10)
	await _shot("boss")
	h.map_screen.open()
	await _wait(6)
	await _shot("map")
	h.map_screen.close()
	await _wait(4)
	# the Controls screen with PlayStation icons
	root.get_node("Settings").set_value("button_icons", 2)
	var menu = load("res://scenes/main_menu.tscn").instantiate()
	main.queue_free()
	await process_frame
	root.add_child(menu)
	await _wait(10)
	menu.debug_show("controls")
	await _wait(90)
	await _shot("controls_ps")
	root.get_node("Settings").set_value("button_icons", 0)
	await _wait(4)
	await _shot("controls_kb")
	quit()
