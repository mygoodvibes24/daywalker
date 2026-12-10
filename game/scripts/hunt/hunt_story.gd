extends CanvasLayer
## The Hunt's story framing (critic R1, S1): why Sol is out there and who he's hunting.
##  - the INTRO, before the first Hunt only: a title card, then Nia's briefing from the
##    Undercroft over a slow night flyover of Port Vesper (voiced, subtitled by Dialogue, with
##    a case-file caption per beat). Skippable with attack / jump / interact / Esc / a tap.
##  - a NIGHT CARD at the start of each day (and at the Final Night's dusk): tonight's boss,
##    and why. Non-blocking; fades by itself.
##  - the results EPILOGUE line (epilogue(), read by ui/results_screen.gd).
##  - STORY (the campaign, docs/CAMPAIGN_TREATMENT.md): the act's staged scenes (story/
##    story_scenes.gd: the cold open before the first briefing, Night 1's dawn aftermath, Act I's
##    Final Night dusk), the act's night-card "why", Nia's dawn lead, Sol's retort to a boss and
##    the act's epilogue (story/campaign.gd). While a scene plays the Hunt holds (holds_run()).
## hunt_director.gd owns when these happen; this file only draws and sequences them.

const S = preload("res://scripts/ui/ui_style.gd")
const MS = preload("res://scripts/menu/menu_style.gd")
const Campaign = preload("res://scripts/story/campaign.gd")
const StoryScenes = preload("res://scripts/story/story_scenes.gd")
static var seen_path := "user://slots/test/story.cfg" # save_slots.gd points it at the slot in play

## [voice line id (data/dialogue.json), caption title, caption body]
const BRIEFING := [
	["intro_brief_1", "THE ACCORD IS BROKEN", "Two hundred years of peace. Then Wren Hollow's husband turns up bitten,\nand a duke of the Velvet Court turns up torn apart by claws."],
	["intro_brief_2", "BOTH SIDES BLAME YOU", "Your scent was at both scenes. The Court and the Pack agree on one thing."],
	["curfew_broadcast", "THE RED CURFEW", "Count Lucien seals the city at dusk. Each night the blood-fog closes,\nand whatever is inside it hunts."],
	["intro_brief_3", "THREE NIGHTS", "Survive the Curfew. Cut down whoever they send.\nFind out who is framing you."],
]

## Tests and screenshots: force the intro (or never show it).
static var force_intro := false
static var never_intro := false
## Tests / screenshots: the campaign's staged scenes and comms (1 always, -1 never, 0 not in
## headless runs or test flags).
static var force_story := 0
var scene # story_scenes.gd while one plays
var scenes_played: Array[String] = [] # tests

var director: HuntDirector
var main: Main
var playing := false
var _done: Callable
var _root: Control
var _dim: ColorRect
var _title_box: Control
var _caption: VBoxContainer
var _cap_title: Label
var _cap_body: Label
var _comms: PanelContainer
var _bars: Array[ColorRect] = []
var _step := -1
var _step_t := 0.0
var _step_len := 0.0
var _t := 0.0
var _cam: Camera3D
var _saved_tod := 0.3
var _card: PanelContainer
var _card_tw: Tween
var _card_line: Label # QA3 #5: the card collapses to this one line under the phase line
const CARD_FULL_S := 4.0 # seconds the full card stays up before it collapses
const CARD_LINE_S := 24.0 # then the one-line reminder lingers this long


func _ready() -> void:
	layer = 35
	process_mode = Node.PROCESS_MODE_ALWAYS
	_root = Control.new()
	_root.set_anchors_preset(Control.PRESET_FULL_RECT)
	_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_root)


# ---------------------------------------------------------------- the intro
## True the first time (per save), unless a test / CI / headless run.
static func intro_wanted(short: bool) -> bool:
	if force_intro:
		return true
	if never_intro or short or DisplayServer.get_name() == "headless" or "--nointro" in OS.get_cmdline_user_args():
		return false
	var mm = load("res://scripts/menu/main_menu.gd")
	if mm != null and mm.has_method("_autohunt_wanted") and mm._autohunt_wanted():
		return false # the CI web render check wants gameplay on screen
	var cf := ConfigFile.new()
	return cf.load(seen_path) != OK or not cf.get_value("story", "intro_seen", false)


static func mark_seen() -> void:
	var cf := ConfigFile.new()
	cf.load(seen_path)
	cf.set_value("story", "intro_seen", true)
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(seen_path.get_base_dir())) # save slots: the slot folder may be new
	cf.save(seen_path)


func play_intro(done: Callable) -> void:
	_done = done
	if story_on() and Campaign.act() == 1:
		# STORY: Act I opens cold, at St. Roch; then the title and Nia's briefing
		play_scene("cold_open", Vector3.ZERO, func(_skipped: bool): _intro_body())
		return
	_intro_body()


func _intro_body() -> void:
	playing = true
	_t = 0.0
	_step = -1
	_build_intro()
	_hud_visible(false)
	# a night flyover of the city while Nia talks
	_saved_tod = main.time_of_day
	main.time_of_day = 0.96
	_cam = Camera3D.new()
	_cam.fov = 55.0
	director.add_child(_cam)
	_cam.current = true
	_fly(0.0)
	Dialogue.stop_all() # "Comms are up" waits for the Descent


func _build_intro() -> void:
	_dim = ColorRect.new()
	_dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	_dim.color = Color(0.0, 0.0, 0.0, 1.0)
	_dim.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.add_child(_dim)
	# letterbox bars
	for top in [true, false]:
		var bar := ColorRect.new()
		bar.color = Color(0, 0, 0, 1)
		bar.anchor_right = 1.0
		bar.anchor_top = 0.0 if top else 1.0
		bar.anchor_bottom = 0.0 if top else 1.0
		bar.offset_bottom = 64 if top else 0
		bar.offset_top = 0 if top else -64
		bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_root.add_child(bar)
	# the title card
	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.add_child(center)
	var tv := VBoxContainer.new()
	tv.add_theme_constant_override("separation", 18)
	center.add_child(tv)
	tv.add_child(MS.lockup(92))
	var place := S.label("PORT VESPER, LOUISIANA  ·  THE NIGHT THE ACCORD BROKE", 18, MS.BONE_DIM)
	tv.add_child(place)
	_title_box = center
	_title_box.modulate.a = 0.0
	# case-file captions, left
	_caption = VBoxContainer.new()
	_caption.add_theme_constant_override("separation", 8)
	_caption.anchor_left = 0.07
	_caption.anchor_top = 0.2
	_caption.anchor_right = 0.7
	_caption.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.add_child(_caption)
	var tag := S.label("CASE FILE  ·  THE UNDERCROFT", 14, S.GOLD_DIM)
	_caption.add_child(tag)
	_cap_title = S.title("", 46, MS.CRIMSON)
	_caption.add_child(_cap_title)
	var rule := ColorRect.new()
	rule.color = Color(MS.CRIMSON.r, MS.CRIMSON.g, MS.CRIMSON.b, 0.8)
	rule.custom_minimum_size = Vector2(220, 1)
	rule.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	_caption.add_child(rule)
	_cap_body = S.label("", 21, MS.BONE)
	_caption.add_child(_cap_body)
	_caption.modulate.a = 0.0
	# Nia's comms tag with a voice meter, bottom left
	_comms = S.panel(12)
	_comms.anchor_left = 0.0
	_comms.anchor_top = 1.0
	_comms.anchor_bottom = 1.0
	_comms.offset_left = 40
	_comms.offset_top = -170
	_comms.offset_bottom = -90
	_root.add_child(_comms)
	var ch := HBoxContainer.new()
	ch.add_theme_constant_override("separation", 14)
	_comms.add_child(ch)
	var meter := HBoxContainer.new()
	meter.add_theme_constant_override("separation", 3)
	for i in 9:
		var b := ColorRect.new()
		b.color = S.GOLD
		b.custom_minimum_size = Vector2(4, 4)
		b.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		meter.add_child(b)
		_bars.append(b)
	ch.add_child(meter)
	var who := VBoxContainer.new()
	who.add_theme_constant_override("separation", 0)
	ch.add_child(who)
	who.add_child(S.title("DR. NIA OKAFOR", 20, Color(0.44, 0.83, 0.78)))
	who.add_child(S.label("Undercroft comms  ·  secure line", 14, S.TEXT_DIM))
	_comms.modulate.a = 0.0
	var skip := S.label("Attack / Jump / Esc  —  skip", 14, S.TEXT_DIM)
	skip.anchor_left = 1.0
	skip.anchor_right = 1.0
	skip.anchor_top = 1.0
	skip.anchor_bottom = 1.0
	skip.offset_left = -300
	skip.offset_top = -52
	skip.offset_right = -30
	skip.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_root.add_child(skip)


func _process(delta: float) -> void:
	if _card != null and is_instance_valid(_card):
		_card.visible = not _card_hidden() # never through the map or a menu (QA2 #12)
		_fit_card()
	if _card_line != null and is_instance_valid(_card_line):
		_card_line.visible = not _card_hidden() and not _boss_bar_up() # round 5 (U5): the boss bar carries the name
	if not playing:
		return
	var dt := delta / maxf(Engine.time_scale, 0.01)
	_t += dt
	_fly(_t)
	# title: fade in, hold, fade out; the city fades up behind it
	if _step < 0:
		_title_box.modulate.a = clampf(_t / 0.8, 0.0, 1.0) * clampf((3.6 - _t) / 0.6, 0.0, 1.0)
		_dim.color.a = lerpf(1.0, 0.82, clampf(_t / 3.6, 0.0, 1.0))
		if _t >= 3.6:
			_next_step()
		return
	_dim.color.a = move_toward(_dim.color.a, 0.42, dt * 0.5)
	_comms.modulate.a = move_toward(_comms.modulate.a, 1.0, dt * 2.0)
	_step_t += dt
	_caption.modulate.a = clampf(_step_t / 0.5, 0.0, 1.0) * clampf((_step_len - _step_t) / 0.4, 0.15, 1.0)
	var speaking: bool = Dialogue.is_speaking() and Dialogue.current.get("speaker", "") == "nia"
	for i in _bars.size():
		var h := 4.0
		if speaking:
			h = 4.0 + 18.0 * absf(sin(_t * (9.0 + i * 1.7) + i)) * (0.5 + 0.5 * sin(_t * 3.1 + i * 0.6))
		_bars[i].custom_minimum_size.y = lerpf(_bars[i].custom_minimum_size.y, h, minf(dt * 18.0, 1.0))
	if _step_t >= _step_len:
		_next_step()


func _next_step() -> void:
	_step += 1
	_step_t = 0.0
	if _step >= BRIEFING.size():
		finish_intro()
		return
	var b: Array = BRIEFING[_step]
	_cap_title.text = b[1]
	_cap_body.text = b[2]
	var dur := 4.0
	if Dialogue.has_line(b[0]):
		dur = float(Dialogue.lines[b[0]].get("duration", 4.0))
		Dialogue.stop_all()
		Dialogue.play(b[0])
	_step_len = dur + 0.7


## The flyover: a slow arc high over the Old Quarter, the cathedral in frame.
func _fly(t: float) -> void:
	if _cam == null or not is_instance_valid(_cam):
		return
	var a := 0.6 + t * 0.035
	var r := 120.0 - t * 1.2
	var pos := Vector3(cos(a) * r, 46.0 - t * 0.6, sin(a) * r)
	_cam.global_position = pos
	_cam.look_at(Vector3(0, 6, 0), Vector3.UP)


## _input, not _unhandled_input (QA2 #3): the intro owns every press while it plays, so Esc skips
## it instead of opening the pause menu, and Tab / M can't open the Coat or the map underneath.
func _input(event: InputEvent) -> void:
	if scene != null and is_instance_valid(scene):
		# a staged scene owns every press: the skip keys skip it, nothing reaches the game
		if (event is InputEventKey or event is InputEventMouseButton or event is InputEventJoypadButton) and event.is_pressed() and not event.is_echo():
			get_viewport().set_input_as_handled()
			var k: bool = event is InputEventKey and (event as InputEventKey).physical_keycode in [KEY_ESCAPE, KEY_ENTER, KEY_KP_ENTER, KEY_SPACE]
			var b: bool = event is InputEventJoypadButton and (event as InputEventJoypadButton).button_index in [JOY_BUTTON_A, JOY_BUTTON_B, JOY_BUTTON_START]
			if k or b:
				scene.skip()
		return
	if not playing:
		return
	var press: bool = (event is InputEventKey or event is InputEventMouseButton or event is InputEventJoypadButton \
			or event is InputEventScreenTouch or event is InputEventAction) and event.is_pressed() and not event.is_echo()
	if not press:
		return
	get_viewport().set_input_as_handled()
	if _t < 0.6:
		return
	if event.is_action_pressed("attack") or event.is_action_pressed("jump") or event.is_action_pressed("interact") or event.is_action_pressed("ui_cancel") or event.is_action_pressed("ui_accept") \
			or (event is InputEventKey and (event as InputEventKey).physical_keycode == KEY_ESCAPE) or event is InputEventScreenTouch:
		finish_intro()


func finish_intro() -> void:
	if not playing:
		return
	playing = false
	mark_seen()
	Dialogue.stop_all()
	main.time_of_day = _saved_tod
	if _cam != null and is_instance_valid(_cam):
		_cam.queue_free()
	_cam = null
	var tw := create_tween()
	for n in _root.get_children():
		if n != _card:
			tw.parallel().tween_property(n, "modulate:a", 0.0, 0.5)
	tw.tween_callback(func():
		for n in _root.get_children():
			if n != _card:
				n.queue_free())
	_hud_visible(true)
	if _done.is_valid():
		_done.call()


func _hud_visible(on: bool) -> void:
	if main != null and main.hud != null:
		main.hud.visible = on
	if director != null and director.hud != null:
		director.hud.visible = on


# ---------------------------------------------------------------- the night card
## "NIGHT 1 · THE HOLLOW ALPHA" and why, for a few seconds: top centre under the compass and the
## phase line (QA2 #12: clear of the phone stick bottom-left and the touch buttons top-right). It
## waits for a HUD announcement ("DAY 1") to clear first, and hides while the map is open.
func night_card(heading: String, def: Dictionary, mod: Dictionary = {}) -> void:
	# STORY: the act's reason for tonight's hunter, and Nia's lead for the night
	var a := Campaign.act()
	def = def.duplicate()
	def["why"] = Campaign.why(a, String(def.get("id", "")), String(def.get("why", "")))
	var hn := 0
	if director != null:
		hn = 2 if director.state == "final_dusk" else int(director.day)
	if hn == 2 and a == 1 and story_on() and not Campaign.flag("a1_dusk_seen"):
		Campaign.set_flag("a1_dusk_seen")
		play_scene("dusk", Vector3.ZERO, func(_s: bool): _show_card(heading, def, mod, hn))
		return
	_show_card(heading, def, mod, hn)


func _show_card(heading: String, def: Dictionary, mod: Dictionary, hn: int) -> void:
	if story_on():
		var ids := Campaign.leads(Campaign.campaign_night(Campaign.act(), hn))
		if not ids.is_empty():
			get_tree().create_timer(6.5, true, false, true).timeout.connect(func():
				if scene == null and director != null and director.state != "over":
					for id in ids:
						Dialogue.play(id))
	if _card != null and is_instance_valid(_card):
		_card.queue_free()
	if _card_line != null and is_instance_valid(_card_line):
		_card_line.queue_free()
	_card = S.panel(14)
	_card.add_to_group("night_card") # hud.gd holds its message line while the card is up
	_card.anchor_left = 0.5
	_card.anchor_right = 0.5
	_card.anchor_top = 0.0
	_card.offset_left = -250
	_card.offset_right = 250
	_card.offset_top = 104 # under the compass (8-52) and the phase line (70)
	_card.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_card.custom_minimum_size = Vector2(500, 0)
	_card.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.add_child(_card)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 6)
	_card.add_child(v)
	v.add_child(S.label(heading, 15, S.GOLD))
	v.add_child(S.title(def.get("name", ""), 28, MS.CRIMSON_HI))
	v.add_child(S.label(def.get("title", ""), 16, S.TEXT_DIM))
	var r := ColorRect.new()
	r.color = Color(MS.CRIMSON.r, MS.CRIMSON.g, MS.CRIMSON.b, 0.7)
	r.custom_minimum_size = Vector2(160, 1)
	r.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	v.add_child(r)
	var why := S.label(def.get("why", ""), 16, MS.BONE)
	why.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	why.custom_minimum_size = Vector2(470, 0)
	v.add_child(why)
	if not mod.is_empty():
		# tonight's run modifier (hunt_config.gd NIGHT_MODIFIERS): its name, then what it changes
		var mr := ColorRect.new()
		mr.color = Color(MS.CRIMSON.r, MS.CRIMSON.g, MS.CRIMSON.b, 0.5)
		mr.custom_minimum_size = Vector2(470, 1)
		v.add_child(mr)
		var mn := S.title("◆  " + String(mod.get("name", "")), 22, mod.get("color", S.GOLD))
		mn.name = "Modifier"
		v.add_child(mn)
		var md := S.label(String(mod.get("desc", "")), 15, S.TEXT)
		md.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		md.custom_minimum_size = Vector2(470, 0)
		v.add_child(md)
	_card.modulate.a = 0.0
	# the collapsed form: one small line under the phase line, clear of Sol
	var line := String(def.get("name", ""))
	var hh := heading.split("·")[0].strip_edges()
	if hh != "":
		line = hh + "  ·  " + line
	if not mod.is_empty():
		line += "   ◆ " + String(mod.get("name", ""))
	_card_line = S.label(line, 15, MS.BONE, 4)
	_card_line.name = "CardLine"
	_card_line.anchor_left = 0.5
	_card_line.anchor_right = 0.5
	_card_line.offset_left = -400
	_card_line.offset_right = 400
	_card_line.offset_top = 98 # under the phase line (72-96)
	_card_line.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_card_line.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_card_line.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_card_line.modulate.a = 0.0
	_root.add_child(_card_line)
	if _card_tw != null and _card_tw.is_valid():
		_card_tw.kill()
	_card_tw = create_tween()
	var wait := 0.0
	if main != null and main.hud != null and main.hud.get("announce_t") != null:
		wait = float(main.hud.announce_t) # the centre announcement goes first
	if wait > 0.0:
		_card_tw.tween_interval(wait + 0.2)
	_card_tw.tween_property(_card, "modulate:a", 1.0, 0.5)
	_card_tw.tween_interval(CARD_FULL_S)
	_card_tw.tween_property(_card, "modulate:a", 0.0, 0.5)
	_card_tw.tween_property(_card_line, "modulate:a", 1.0, 0.4)
	_card_tw.tween_interval(CARD_LINE_S)
	_card_tw.tween_property(_card_line, "modulate:a", 0.0, 1.2)


## QA3 #5: the full card never reaches down to Sol (about 0.7 of the screen height in the follow
## camera): it shrinks on a short screen (a phone's 537 logical px) to end above 0.6 of it.
func _fit_card() -> void:
	var sz := _card.size
	if sz.y <= 1.0:
		return
	var vh := _root.size.y if _root.size.y > 0.0 else 720.0
	var k := clampf((vh * 0.6 - _card.offset_top) / sz.y, 0.6, 1.0)
	_card.pivot_offset = Vector2(sz.x * 0.5, 0.0)
	if not is_equal_approx(_card.scale.x, k):
		_card.scale = Vector2(k, k)


## Smoke test: the card has collapsed to its one line.
func card_collapsed() -> bool:
	return _card_line != null and is_instance_valid(_card_line) and _card_line.modulate.a > 0.5 \
		and (_card == null or not is_instance_valid(_card) or _card.modulate.a < 0.05)


func _boss_bar_up() -> bool:
	var hh = director.get("hud") if director != null else null
	return hh != null and hh.get("boss_box") != null and hh.boss_box.visible


func _card_hidden() -> bool:
	if scene != null:
		return true
	if director != null and director.get("map_screen") != null and director.map_screen.is_open():
		return true
	if director != null and director.get("state") == "boss" and director.get("boss") != null:
		return true # round 5 (critic R4 U5): in the boss fight the name card and the bar name the boss, once each
	return main != null and (main.menu_open() or (main.pause_menu != null and main.pause_menu.visible))


## The night card is held back while a night boss is up (tests).
func card_held_for_boss() -> bool:
	if director != null and director.get("state") == "boss" and director.get("boss") != null:
		return true
	return false


func card_text() -> String:
	if _card == null or not is_instance_valid(_card):
		return ""
	var out := []
	for l in _card.find_children("*", "Label", true, false):
		out.append((l as Label).text)
	if _card_line != null and is_instance_valid(_card_line):
		out.append(_card_line.text)
	return " | ".join(out)


# ---------------------------------------------------------------- the epilogue
## One line for the results screen, from how the Hunt went.
static func epilogue(s: Dictionary) -> String:
	if s.get("won", false) and Campaign.epilogue(int(s.get("act", 0))) != "":
		return Campaign.epilogue(int(s.act))
	if s.get("won", false):
		return "Three nights, three hunters, and the stitched thing at the Undercroft. Whoever framed Sol has run out of monsters to send. Not out of reasons."
	var fell: String = s.get("fell_to_epitaph", "")
	if fell != "":
		return fell
	match int(s.get("bosses", 0)):
		0:
			return "The Curfew closed on an empty street. Somewhere, someone is still wearing Sol's scent."
		1:
			return "One hunter down. The ones who sent it are already sending another."
		_:
			return "So close to the Final Night. Nia keeps the kettle warm, and the case file open."


# ---------------------------------------------------------------- STORY: the campaign's beats
## The campaign's scenes and comms play in a real game; headless runs and test flags skip them
## unless a test forces them (force_story).
static func story_on() -> bool:
	if force_story != 0:
		return force_story > 0
	if DisplayServer.get_name() == "headless" or "--nointro" in OS.get_cmdline_user_args():
		return false
	var mm = load("res://scripts/menu/main_menu.gd")
	return not (mm != null and mm.has_method("test_flags") and mm.test_flags())


## The Hunt holds (no timers, no Curfew, no spawns) while a staged scene plays.
func holds_run() -> bool:
	return scene != null and is_instance_valid(scene)


## Stage one of story_scenes.gd's scenes; `then(skipped)` runs once it has handed control back.
func play_scene(kind: String, at: Vector3, then: Callable) -> bool:
	var sc = StoryScenes.new()
	sc.name = "StoryScene_" + kind
	(director if director != null else self).add_child(sc)
	if not sc.setup(main, kind, at):
		sc.queue_free()
		then.call(true)
		return false
	scene = sc
	scenes_played.append(kind)
	_hud_visible(false)
	Dialogue.stop_all()
	sc.finished.connect(func(skipped: bool):
		scene = null
		sc.queue_free()
		_hud_visible(true)
		then.call(skipped))
	sc.play()
	return true


## hunt_director._spawn_boss, after the boss's own intro line: Sol's answer (queued behind it).
func on_boss_spawned(def: Dictionary, _b) -> void:
	if not story_on():
		return
	var id := Campaign.retort(Campaign.act(), String(def.get("id", "")))
	if id != "":
		Dialogue.play(id)


## hunt_director._on_boss_died: Night 1's aftermath (Act I, once per save) and the Final Night's
## reveal line.
func on_boss_died(day: int, _def: Dictionary, b) -> void:
	if not story_on() or Campaign.act() != 1:
		return
	if day >= 2:
		Dialogue.play("story_abom_reveal")
		return
	if day != 0 or Campaign.flag("a1_aftermath_seen"):
		return
	Campaign.set_flag("a1_aftermath_seen")
	var at: Vector3 = b.global_position if b != null and is_instance_valid(b) else main.player.global_position
	get_tree().create_timer(2.4, true, false, true).timeout.connect(func():
		if director != null and director.state == "victory" and scene == null:
			play_scene("aftermath", at, func(_s: bool): pass))


## hunt_director._end_run: a won Hunt closes the act. Returns the act that was played.
static func on_hunt_end(won: bool) -> int:
	return Campaign.on_hunt_end(won)
