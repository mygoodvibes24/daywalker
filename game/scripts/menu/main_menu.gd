extends Node
## The main menu (res://scenes/main_menu.tscn, the project's main scene): the live lair
## set behind (lair_menu_set.tscn), the title and menu in the dark left third, and the
## Controls / Options screens. Start fades out into the playable lair (scenes/lair.tscn,
## scripts/lair/lair_hub.gd): Sol walks his basement, picks his loadout at its stations and
## begins the Hunt from there. ?autohunt / --autohunt (and ?bench) still go straight into a
## Hunt: the game loads on a thread with a "Loading..." indicator (synchronously on the web),
## then hands over to main.tscn with main.gd's `started_once` set. ?lair / --lair opens the lair
## at once.
##
## Save slots (save_slots.gd): Continue loads the most recently played slot straight into the lair
## (hidden when there is no save), New Game starts fresh in the first empty slot (or asks which full
## slot to overwrite), Load Game lists the slots (slot_panel.gd) with Load and Delete. Any test flag
## (?autohunt, ?shorthunt, ?lair, ?bench...) plays in the throwaway test slot, never a real one.

const MS = preload("res://scripts/menu/menu_style.gd")
const S = preload("res://scripts/ui/ui_style.gd")
const OptionsPanel = preload("res://scripts/menu/options_panel.gd")
const ControlsPanel = preload("res://scripts/menu/controls_panel.gd")
const MainScript = preload("res://scripts/main.gd")
const HubPanel = preload("res://scripts/hunt/hub_panel.gd") # the old menu hub (kept for the lair's fallback / tests)
const HuntMeta = preload("res://scripts/hunt/hunt_meta.gd")
const SaveSlots = preload("res://scripts/save_slots.gd")
const SlotPanel = preload("res://scripts/menu/slot_panel.gd")
const GAME_SCENE := "res://scenes/main.tscn"
const LAIR_SCENE := "res://scenes/lair.tscn"
var target_scene := GAME_SCENE # what the fade-out loads: the lair (Start) or a Hunt (?autohunt)

var ui: CanvasLayer
var menu_box: Control # the title + buttons column
var buttons: Array[Button] = []
var touch_button: Button # "Touch controls (phone): Off" (Settings.touch_controls)
var options: Control
var controls: Control
var hub: Control # the old hub panel (tests): loadout, record, "Begin the Hunt"
var slots: Control # Load Game / New Game overwrite (slot_panel.gd)
var continue_button: Button
var load_button: Button
var new_button: Button
var fade: ColorRect
var loading: Label
var hint: Label
var using_pad := false
var state := "menu" # menu, hub, slots, options, controls, loading
var load_threaded := false
var last_focus: Control
var load_t := 0.0
var cont_note: Label
var slot_mode := "load"


func _ready() -> void:
	get_tree().paused = false
	Engine.time_scale = 1.0
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	if resume_hunt_after_reload():
		return
	SaveSlots.test_mode = test_flags()
	SaveSlots.ensure_migrated() # the single save from before slots becomes slot 1
	_build_ui()
	_refresh_menu()
	_first_button().grab_focus.call_deferred()
	HuntMeta.return_to_hub = false # (a Hunt's results go to the lair scene now)
	Audio.set_music("menu"); Dialogue.start_menu_banter() # AUDIO HOOK (starts after the first click on the web)
	var tw := create_tween()
	tw.tween_property(fade, "color:a", 0.0, 1.6).set_trans(Tween.TRANS_SINE)
	if not _autohunt_done and _autohunt_wanted(): # ?autohunt (web) / --autohunt: straight into a Hunt (CI render check), once per page load
		_autohunt_done = true
		SaveSlots.activate(SaveSlots.TEST)
		_begin_hunt.call_deferred()
	elif not _autohunt_done and _flag_wanted("lair"): # ?lair / --lair: straight into the playable lair
		_autohunt_done = true
		SaveSlots.activate(SaveSlots.TEST)
		_enter_lair.call_deferred()


static var _autohunt_done := false


## Web: the lair's Begin the Hunt reloads the page so the Hunt starts with a fresh memory
## (lair_hub.gd _load_game; the iPhone crash). The new page lands here first: straight into
## main.tscn with the slot and seed the lair stored, before the menu builds anything.
func resume_hunt_after_reload() -> bool:
	if not OS.has_feature("web"):
		return false
	var info := str(JavaScriptBridge.eval("sessionStorage.getItem('dw_hunt') || ''", true))
	if info == "" or info == "null":
		return false
	JavaScriptBridge.eval("sessionStorage.removeItem('dw_hunt')")
	var parts := info.split("|")
	if parts.size() < 3 or parts[0] == "":
		return false
	_autohunt_done = true # the URL's test flags already had their turn on the page before
	SaveSlots.test_mode = parts[2] == "1"
	SaveSlots.activate(parts[0])
	HuntDirector.requested = true
	HuntDirector.next_seed = int(parts[1])
	MainScript.started_once = true
	print("Daywalker: HUNT_AFTER_RELOAD ", parts[0])
	get_tree().change_scene_to_file.call_deferred(GAME_SCENE)
	return true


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


## Any test flag on the URL / command line: the game plays in the throwaway test slot.
static func test_flags() -> bool:
	if _autohunt_wanted():
		return true
	for f in ["lair", "shorthunt", "hunt", "freeroam", "bench", "undercroft"]:
		if _flag_wanted(f):
			return true
	return false


## Flags that imply a Hunt on their own (QA3 #11, QA4 #7): each landmark's test drop.
const HUNT_FLAGS := ["autohunt", "bench", "undercroft", "manor", "subway", "club", "office", "clocktower"]


static func _autohunt_wanted() -> bool:
	for f in HUNT_FLAGS:
		if f != "bench" and ("--" + f) in OS.get_cmdline_user_args():
			return true
	if not OS.has_feature("web"):
		return false
	var q := str(JavaScriptBridge.eval("window.location.search", true)).trim_prefix("?")
	for part in q.split("&", false):
		if part.split("=")[0] in HUNT_FLAGS: # PERF: ?bench runs the benchmark Hunt; ?undercroft, ?manor, ?club... imply a Hunt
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
	var entries := [["Continue", _continue], ["Load Game", _show.bind("slots")], ["New Game", _new_game],
		["Controls", _show.bind("controls")], ["Options", _show.bind("options")]]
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
	continue_button = buttons[0]
	load_button = buttons[1]
	new_button = buttons[2]
	# owner: phone touch controls on / off (off by default; mouse, keyboard and pad always work)
	touch_button = MS.item(_touch_label(), 20)
	touch_button.name = "TouchToggle"
	touch_button.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	touch_button.pressed.connect(toggle_touch)
	menu_box.add_child(touch_button)
	Settings.changed.connect(_on_touch_setting)
	# the latest save under Continue, in small type
	cont_note = S.label("", 15, MS.BONE_DIM, 3)
	cont_note.offset_left = 0
	menu_box.add_child(cont_note)
	menu_box.move_child(cont_note, continue_button.get_index() + 1)
	cont_note.add_theme_constant_override("line_spacing", -4)

	hint = S.label(_hint_text(false), 14, MS.BONE_DIM, 3)
	hint.anchor_top = 1.0
	hint.anchor_bottom = 1.0
	hint.offset_left = 98
	hint.offset_top = -46
	root.add_child(hint)

	for which in ["options", "controls", "hub", "slots"]:
		var center := CenterContainer.new()
		center.set_anchors_preset(Control.PRESET_FULL_RECT)
		center.visible = false
		root.add_child(center)
		var p: PanelContainer
		match which:
			"options": p = OptionsPanel.new()
			"controls": p = ControlsPanel.new()
			"slots": p = SlotPanel.new()
			_: p = HubPanel.new()
		center.add_child(p)
		p.back.connect(_back)
		if which == "options":
			options = center
		elif which == "controls":
			controls = center
		elif which == "slots":
			slots = center
			p.load_slot.connect(_load_slot)
			p.new_slot.connect(_start_new)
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


# ---------------------------------------------------------------- save slots
## Continue / Load Game / New Game follow what is on disk: Continue (and the note under it) only with
## a save, Load Game greyed out without one. Up / down wraps through the visible, enabled entries.
func _refresh_menu() -> void:
	var latest := SaveSlots.latest()
	continue_button.visible = latest != ""
	cont_note.visible = latest != ""
	if latest != "":
		var s := SaveSlots.summary(latest)
		cont_note.text = "        %s  ·  %d Hunt%s  ·  %s" % [s.label, int(s.hunts), "" if int(s.hunts) == 1 else "s", SaveSlots.format_date(s.last_played)]
	load_button.disabled = not SaveSlots.any_save()
	# QA4 #18: a click on the greyed Load Game no longer takes the highlight (focus)
	load_button.focus_mode = Control.FOCUS_NONE if load_button.disabled else Control.FOCUS_ALL
	load_button.mouse_default_cursor_shape = Control.CURSOR_ARROW if load_button.disabled else Control.CURSOR_POINTING_HAND
	var live: Array[Button] = []
	for b in buttons:
		if b.visible and not b.disabled:
			live.append(b)
	for i in live.size():
		live[i].focus_neighbor_top = live[posmod(i - 1, live.size())].get_path()
		live[i].focus_neighbor_bottom = live[(i + 1) % live.size()].get_path()
		live[i].focus_neighbor_left = live[i].get_path()
		live[i].focus_neighbor_right = live[i].get_path()


func _first_button() -> Button:
	for b in buttons:
		if b.visible and not b.disabled:
			return b
	return buttons[0]


## Continue: the most recently played slot, straight into the lair.
func _continue() -> void:
	var id := SaveSlots.latest()
	if state != "menu" or id == "":
		return
	SaveSlots.activate(id)
	_enter_lair()


## New Game: a fresh save in the first empty slot; with all three full, pick one to overwrite.
func _new_game() -> void:
	if state != "menu":
		return
	var id := SaveSlots.first_empty()
	if id == "":
		_show("slots_new")
		return
	_start_new(id)


func _start_new(id: String) -> void:
	SaveSlots.new_game(id)
	_go_lair_from_slots()


func _load_slot(id: String) -> void:
	if not SaveSlots.has_save(id):
		return
	SaveSlots.activate(id)
	_go_lair_from_slots()


func _go_lair_from_slots() -> void:
	if state == "slots":
		slots.visible = false
		state = "menu"
	_enter_lair()


# ---------------------------------------------------------------- screens
func _show(which: String) -> void:
	if state != "menu":
		return
	last_focus = get_viewport().gui_get_focus_owner()
	if which.begins_with("slots"):
		slot_mode = "new" if which == "slots_new" else "load"
		which = "slots"
	state = which
	Dialogue.stop_menu_banter() # AUDIO HOOK: no chatter over the settings screens
	menu_box.visible = false
	options.visible = which == "options"
	controls.visible = which == "controls"
	hub.visible = which == "hub"
	slots.visible = which == "slots"
	if which == "slots":
		var sp = slots.get_child(0)
		sp.open(slot_mode)
		sp.first_focus.grab_focus.call_deferred()
	if which == "hub":
		hub.get_child(0).first_focus.grab_focus.call_deferred()
		Dialogue.play("hunt_hub") # AUDIO HOOK


func _back() -> void:
	if state != "options" and state != "controls" and state != "hub" and state != "slots":
		return
	if state == "slots" and slots.get_child(0).handle_cancel():
		return # Esc / B leaves the confirm bar first
	state = "menu"
	Dialogue.start_menu_banter() # AUDIO HOOK
	options.visible = false
	controls.visible = false
	hub.visible = false
	slots.visible = false
	menu_box.visible = true
	_refresh_menu() # a Delete may have emptied the slots
	var f: Control = last_focus if is_instance_valid(last_focus) and last_focus.visible and not (last_focus is Button and last_focus.disabled) else _first_button()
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
		(_first_button() if state == "menu" else ({"options": options, "controls": controls, "hub": hub, "slots": slots}[state] as Control).get_child(0).first_focus).grab_focus()


# ---------------------------------------------------------------- start the game
## The hub's "Begin the Hunt" (its default focused button): main.tscn starts a Hunt
## (hunt_director.gd). main.tscn runs a Hunt however it's reached; free roam is debug-only.
func _begin_hunt() -> void:
	HuntDirector.requested = true
	hub.visible = false
	state = "menu"
	target_scene = GAME_SCENE
	_on_start()


## Into the lair (scenes/lair.tscn), where the loadout is chosen: after Continue / Load / New Game
## picked the slot (or ?lair, in the test slot).
func _enter_lair() -> void:
	if state != "menu":
		return
	if SaveSlots.active() == "":
		SaveSlots.activate(SaveSlots.TEST) # never a real slot without the player choosing one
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


func _on_touch_setting() -> void:
	if touch_button != null:
		touch_button.text = _touch_label()


func _touch_label() -> String:
	return "Touch controls (phone):  %s" % ("On" if Settings.touch_controls else "Off")


## Flips the persisted touch setting (Settings saves it; ?touch still forces the layer on).
func toggle_touch() -> void:
	Settings.set_value("touch_controls", not Settings.touch_controls)
	touch_button.text = _touch_label()
