extends Node
## The main menu (res://scenes/main_menu.tscn, the project's main scene): the live lair
## set behind (lair_menu_set.tscn), the title and menu in the dark left third, and the
## Controls / Options screens. Start fades out into the playable lair (scenes/lair.tscn,
## scripts/lair/lair_hub.gd): Sol walks his basement, picks his loadout at its stations and
## begins the Hunt from there. ?autohunt / --autohunt (and ?bench) still go straight into a
## Hunt: the game loads on a thread with a "Loading..." indicator (synchronously on the web),
## then hands over to main.tscn with main.gd's `started_once` set. ?lair / --lair opens the lair
## at once.

const MS = preload("res://scripts/menu/menu_style.gd")
const S = preload("res://scripts/ui/ui_style.gd")
const OptionsPanel = preload("res://scripts/menu/options_panel.gd")
const ControlsPanel = preload("res://scripts/menu/controls_panel.gd")
const MainScript = preload("res://scripts/main.gd")
const HubPanel = preload("res://scripts/hunt/hub_panel.gd") # the old menu hub (kept for the lair's fallback / tests)
const HuntMeta = preload("res://scripts/hunt/hunt_meta.gd")
const GAME_SCENE := "res://scenes/main.tscn"
const LAIR_SCENE := "res://scenes/lair.tscn"
var target_scene := GAME_SCENE # what the fade-out loads: the lair (Start) or a Hunt (?autohunt)

var ui: CanvasLayer
var menu_box: Control # the title + buttons column
var buttons: Array[Button] = []
var options: Control
var controls: Control
var hub: Control # Start -> the Undercroft: loadout, record, "Begin the Hunt"
var fade: ColorRect
var loading: Label
var hint: Label
var using_pad := false
var state := "menu" # menu, hub, options, controls, loading
var load_threaded := false
var last_focus: Control
var load_t := 0.0


func _ready() -> void:
	get_tree().paused = false
	Engine.time_scale = 1.0
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	_build_ui()
	buttons[0].grab_focus.call_deferred()
	HuntMeta.return_to_hub = false # (a Hunt's results go to the lair scene now)
	Audio.set_music("menu"); Dialogue.start_menu_banter() # AUDIO HOOK (starts after the first click on the web)
	var tw := create_tween()
	tw.tween_property(fade, "color:a", 0.0, 1.6).set_trans(Tween.TRANS_SINE)
	if not _autohunt_done and _autohunt_wanted(): # ?autohunt (web) / --autohunt: straight into a Hunt (CI render check), once per page load
		_autohunt_done = true
		_begin_hunt.call_deferred()
	elif not _autohunt_done and _flag_wanted("lair"): # ?lair / --lair: straight into the playable lair
		_autohunt_done = true
		_enter_lair.call_deferred()


static var _autohunt_done := false


static func _flag_wanted(flag: String) -> bool:
	if ("--" + flag) in OS.get_cmdline_user_args():
		return true
	if not OS.has_feature("web"):
		return false
	var q := str(JavaScriptBridge.eval("window.location.search", true)).trim_prefix("?")
	for part in q.split("&", false):
		if part.split("=")[0] == flag:
			return true
	return false


static func _autohunt_wanted() -> bool:
	if "--autohunt" in OS.get_cmdline_user_args() or "--undercroft" in OS.get_cmdline_user_args():
		return true
	if not OS.has_feature("web"):
		return false
	var q := str(JavaScriptBridge.eval("window.location.search", true)).trim_prefix("?")
	for part in q.split("&", false):
		if part.split("=")[0] in ["autohunt", "bench", "undercroft"]: # PERF: ?bench runs the benchmark Hunt; ?undercroft implies a Hunt (QA3 #11)
			return true
	return false


func _build_ui() -> void:
	ui = CanvasLayer.new()
	ui.name = "MenuUI"
	ui.layer = 10
	add_child(ui)
	var root := Control.new()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	ui.add_child(root)
	# darken the left third further so the text always reads, plus a soft bottom band
	var shade := TextureRect.new()
	shade.set_anchors_preset(Control.PRESET_FULL_RECT)
	shade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	shade.texture = _gradient([0.0, 0.3, 0.52], [Color(0, 0, 0, 0.78), Color(0, 0, 0, 0.5), Color(0, 0, 0, 0)], false)
	shade.stretch_mode = TextureRect.STRETCH_SCALE
	root.add_child(shade)
	var band := TextureRect.new()
	band.set_anchors_preset(Control.PRESET_FULL_RECT)
	band.mouse_filter = Control.MOUSE_FILTER_IGNORE
	band.texture = _gradient([0.0, 0.8, 1.0], [Color(0, 0, 0, 0), Color(0, 0, 0, 0), Color(0, 0, 0, 0.55)], true)
	band.stretch_mode = TextureRect.STRETCH_SCALE
	root.add_child(band)

	menu_box = VBoxContainer.new()
	menu_box.add_theme_constant_override("separation", 6)
	menu_box.anchor_left = 0.0
	menu_box.anchor_top = 0.5
	menu_box.anchor_bottom = 0.5
	menu_box.offset_left = 76
	menu_box.offset_top = -230
	menu_box.offset_bottom = 230
	menu_box.grow_vertical = Control.GROW_DIRECTION_BOTH
	root.add_child(menu_box)
	menu_box.add_child(MS.lockup(86))
	var gap := Control.new()
	gap.custom_minimum_size = Vector2(0, 46)
	menu_box.add_child(gap)
	var entries := [["Start", _enter_lair], ["Controls", _show.bind("controls")], ["Options", _show.bind("options")]]
	if not OS.has_feature("web"):
		entries.append(["Quit", func(): get_tree().quit()])
	for e in entries:
		var b := MS.item(e[0], 30)
		b.custom_minimum_size = Vector2(300, 0)
		b.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
		b.pressed.connect(e[1])
		b.focus_entered.connect(Audio.play.bind("ui_hover", -9.0, 0.05)); b.pressed.connect(Audio.play.bind("ui_click", -3.0, 0.0)) # AUDIO HOOK
		menu_box.add_child(b)
		buttons.append(b)
	for i in buttons.size(): # wrap around with up / down
		buttons[i].focus_neighbor_top = buttons[posmod(i - 1, buttons.size())].get_path()
		buttons[i].focus_neighbor_bottom = buttons[(i + 1) % buttons.size()].get_path()
		buttons[i].focus_neighbor_left = buttons[i].get_path()
		buttons[i].focus_neighbor_right = buttons[i].get_path()

	hint = S.label(_hint_text(false), 14, MS.BONE_DIM, 3)
	hint.anchor_top = 1.0
	hint.anchor_bottom = 1.0
	hint.offset_left = 98
	hint.offset_top = -46
	root.add_child(hint)

	for which in ["options", "controls", "hub"]:
		var center := CenterContainer.new()
		center.set_anchors_preset(Control.PRESET_FULL_RECT)
		center.visible = false
		root.add_child(center)
		var p: PanelContainer
		match which:
			"options": p = OptionsPanel.new()
			"controls": p = ControlsPanel.new()
			_: p = HubPanel.new()
		center.add_child(p)
		p.back.connect(_back)
		if which == "options":
			options = center
		elif which == "controls":
			controls = center
		else:
			hub = center
			p.begin.connect(_begin_hunt)

	loading = S.label("Loading...", 22, MS.BONE, 4)
	loading.add_theme_font_override("font", S.serif())
	loading.anchor_left = 1.0
	loading.anchor_right = 1.0
	loading.anchor_top = 1.0
	loading.anchor_bottom = 1.0
	loading.offset_left = -240
	loading.offset_top = -70
	loading.visible = false
	fade = ColorRect.new()
	fade.color = Color(0, 0, 0, 1)
	fade.set_anchors_preset(Control.PRESET_FULL_RECT)
	fade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(fade)
	root.add_child(loading) # above the fade


func _gradient(offsets: Array, colors: Array, vertical: bool) -> GradientTexture2D:
	var g := Gradient.new()
	g.offsets = PackedFloat32Array(offsets)
	g.colors = PackedColorArray(colors)
	var tex := GradientTexture2D.new()
	tex.gradient = g
	tex.width = 8 if vertical else 256
	tex.height = 256 if vertical else 8
	tex.fill_to = Vector2(0, 1) if vertical else Vector2(1, 0)
	return tex


# ---------------------------------------------------------------- screens
func _show(which: String) -> void:
	if state != "menu":
		return
	last_focus = get_viewport().gui_get_focus_owner()
	state = which
	Dialogue.stop_menu_banter() # AUDIO HOOK: no chatter over the settings screens
	menu_box.visible = false
	options.visible = which == "options"
	controls.visible = which == "controls"
	hub.visible = which == "hub"
	if which == "hub":
		hub.get_child(0).first_focus.grab_focus.call_deferred()
		Dialogue.play("hunt_hub") # AUDIO HOOK


func _back() -> void:
	if state != "options" and state != "controls" and state != "hub":
		return
	state = "menu"
	Dialogue.start_menu_banter() # AUDIO HOOK
	options.visible = false
	controls.visible = false
	hub.visible = false
	menu_box.visible = true
	var f: Control = last_focus if is_instance_valid(last_focus) else buttons[0]
	f.grab_focus.call_deferred()


## Screenshot / test helper: open a screen by name.
func debug_show(which: String) -> void:
	if which == "loading":
		_on_start()
	else:
		_show(which)


## The footer hint: keys / pad buttons, or a tap on a phone (QA2 #14: "Esc back" means nothing there).
func _hint_text(pad: bool) -> String:
	var t := get_node_or_null("/root/Touch")
	if not pad and t != null and t.enabled:
		return "Tap to select"
	return MS.hint(pad)


func _unhandled_input(event: InputEvent) -> void:
	var pad := event is InputEventJoypadButton or (event is InputEventJoypadMotion and absf((event as InputEventJoypadMotion).axis_value) > 0.5)
	if pad != using_pad and (pad or event is InputEventKey or event is InputEventMouseButton):
		using_pad = pad
		hint.text = _hint_text(pad)
	if state == "loading":
		return
	if event.is_action_pressed("ui_cancel"):
		get_viewport().set_input_as_handled()
		_back()
	elif get_viewport().gui_get_focus_owner() == null and (event.is_action_pressed("ui_down") or event.is_action_pressed("ui_up") or event.is_action_pressed("ui_accept")):
		# keyboard / pad wakes focus again after the mouse wandered off
		get_viewport().set_input_as_handled()
		(buttons[0] if state == "menu" else ({"options": options, "controls": controls, "hub": hub}[state] as Control).get_child(0).first_focus).grab_focus()


# ---------------------------------------------------------------- start the game
## The hub's "Begin the Hunt" (its default focused button): main.tscn starts a Hunt
## (hunt_director.gd). main.tscn runs a Hunt however it's reached; free roam is debug-only.
func _begin_hunt() -> void:
	HuntDirector.requested = true
	hub.visible = false
	state = "menu"
	target_scene = GAME_SCENE
	_on_start()


## Start: fade out and walk into the lair (scenes/lair.tscn), where the loadout is chosen.
func _enter_lair() -> void:
	if state != "menu":
		return
	target_scene = LAIR_SCENE
	_on_start()


func _on_start() -> void:
	if state == "loading":
		return
	state = "loading"
	Dialogue.stop_menu_banter(); Audio.set_music("", 1.2) # AUDIO HOOK
	for b in buttons:
		b.disabled = true
		b.release_focus()
	if target_scene == GAME_SCENE:
		MainScript.started_once = true # main.gd starts at once, no title overlay
	var tw := create_tween()
	tw.tween_property(fade, "color:a", 1.0, 0.9).set_trans(Tween.TRANS_SINE)
	tw.tween_callback(_begin_load)


func _begin_load() -> void:
	loading.visible = true
	# browsers may lack threads (no SharedArrayBuffer): load synchronously there
	load_threaded = not OS.has_feature("web") and OS.get_processor_count() > 1
	if load_threaded and ResourceLoader.load_threaded_request(target_scene, "PackedScene", true) == OK:
		return
	load_threaded = false
	# give the "Loading..." label one frame on screen before blocking
	await get_tree().process_frame
	await get_tree().process_frame
	_enter(load(target_scene) as PackedScene)


func _process(delta: float) -> void:
	if loading != null and loading.visible:
		load_t += delta
		loading.modulate.a = 0.55 + 0.45 * sin(load_t * 4.0)
		loading.text = "Loading" + ".".repeat(1 + int(load_t * 2.0) % 3)
	if state != "loading" or not load_threaded:
		return
	var st := ResourceLoader.load_threaded_get_status(target_scene)
	if st == ResourceLoader.THREAD_LOAD_LOADED:
		load_threaded = false
		_enter(ResourceLoader.load_threaded_get(target_scene) as PackedScene)
	elif st == ResourceLoader.THREAD_LOAD_FAILED or st == ResourceLoader.THREAD_LOAD_INVALID_RESOURCE:
		load_threaded = false
		_enter(load(target_scene) as PackedScene)


func _enter(scene: PackedScene) -> void:
	if scene == null:
		push_error("main menu: could not load " + target_scene)
		return
	get_tree().change_scene_to_packed(scene)
