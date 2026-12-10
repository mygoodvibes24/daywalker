extends RefCounted
## Round 5, Group O (the HUD diet): the key-hint strip turns off after the first Hunt, the button
## glyphs follow the last device (and the Options override), the message line queues, the large
## banner is kept for the rare beats. `run()` on the free-roam main; `run_hunt()` once a night's boss
## is up (the boss's name drawn once) and `run_map()` for the parchment map's draw budget.

const Glyphs = preload("res://scripts/ui/glyphs.gd")
const HuntMeta = preload("res://scripts/hunt/hunt_meta.gd")

var tree: SceneTree
var check: Callable


func _ok(name: String, cond: bool) -> bool:
	return check.call(name, cond)


func _frames(n: int) -> void:
	for i in n:
		await tree.process_frame


## Press and release (a held Shift or pad A would leak into the movement checks after this file).
func _event(ev: InputEvent) -> void:
	Input.parse_input_event(ev)
	Input.flush_buffered_events()
	await _frames(1)
	var up := ev.duplicate()
	up.pressed = false
	Input.parse_input_event(up)
	Input.flush_buffered_events()
	await _frames(2)


func run(t: SceneTree, main, chk: Callable) -> bool:
	tree = t
	check = chk
	var ok := true
	var st := tree.root.get_node("Settings")
	var hud = main.hud
	# --- the key-hint strip: First Hunt (the default) shows it until a Hunt is booked
	var mode0: int = st.hint_mode
	HuntMeta.ensure()
	var hunts0: int = int(HuntMeta.data.get("hunts", 0))
	st.hint_mode = 1
	HuntMeta.data.hunts = 0
	var before: bool = hud.hints_active()
	HuntMeta.data.hunts = 1
	var after: bool = hud.hints_active()
	hud.tip_t = 0.0
	await _frames(2)
	var hidden: bool = not hud.help_label.visible
	st.hint_mode = 0
	var always: bool = hud.hints_active()
	st.hint_mode = 2
	var off: bool = not hud.hints_active()
	ok = _ok("hints: First Hunt shows the key strip before the first Hunt (%s) and turns it off after (%s, strip hidden %s); Always %s, Off %s" % [before, not after, hidden, always, off],
		before and not after and hidden and always and off) and ok
	ok = _ok("hints: the Options row offers Always / First Hunt / Off, default First Hunt", st.HINT_MODES == ["Always", "First Hunt", "Off"] and int(st.defaults.get("hint_mode", -1)) == 1) and ok
	st.hint_mode = mode0
	HuntMeta.data.hunts = hunts0
	# --- glyphs: a pad press switches the prompts to pad icons, a key brings the keycaps back
	var icons0: int = st.button_icons
	st.button_icons = 0
	var k := InputEventKey.new()
	k.physical_keycode = KEY_F10
	k.keycode = KEY_F10
	k.pressed = true
	await _event(k)
	var kb: bool = Glyphs.style() == "kb" and not hud.using_pad
	var jb := InputEventJoypadButton.new()
	jb.button_index = JOY_BUTTON_MISC1 # bound to nothing
	jb.device = 0
	jb.pressed = true
	await _event(jb)
	var pad: bool = Glyphs.style() in ["xbox", "ps"] and hud.using_pad
	var help_pad: bool = String(hud.help_label.text).contains("[LS]")
	await _event(k)
	var back: bool = Glyphs.style() == "kb" and not hud.using_pad and String(hud.help_label.text).contains("[WASD]")
	ok = _ok("glyphs: keyboard %s, pad press -> pad icons %s (strip names pad buttons %s), key -> keycaps again %s" % [kb, pad, help_pad, back], kb and pad and help_pad and back) and ok
	ok = _ok("glyphs: the pad family comes from its name (DualSense -> ps, Xbox -> xbox, Steam Deck -> xbox)",
		Glyphs.kind_for_name("DualSense Wireless Controller") == "ps" and Glyphs.kind_for_name("PS4 Controller") == "ps"
		and Glyphs.kind_for_name("Xbox Series X Controller") == "xbox" and Glyphs.kind_for_name("Steam Deck") == "xbox") and ok
	st.set_value("button_icons", 2)
	var forced_ps: bool = Glyphs.style() == "ps" and Glyphs.resolve("A")[1] == "cross" and Glyphs.resolve("RB")[1] == "R1"
	st.set_value("button_icons", 1)
	var forced_x: bool = Glyphs.style() == "xbox" and Glyphs.resolve("Y")[1] == "Y" and Glyphs.resolve("LT")[1] == "LT"
	st.set_value("button_icons", 3)
	var forced_kb: bool = Glyphs.style() == "kb" and Glyphs.resolve("X")[0] == "key"
	st.set_value("button_icons", icons0)
	ok = _ok("glyphs: Options override Xbox %s / PlayStation %s / Keyboard %s" % [forced_x, forced_ps, forced_kb], forced_x and forced_ps and forced_kb) and ok
	var parts: Array = Glyphs.parse("[E]  OPEN THE CRATE")
	ok = _ok("glyphs: prompts parse their bracket tokens (%s)" % str(parts), parts.size() == 2 and parts[0] is Dictionary and parts[0].g == "E") and ok
	# --- the message line: queued, one at a time, with a fade; big banners only for rare beats
	hud.messages.clear()
	hud.message_t = 0.0
	hud.message_now = ""
	var b0: int = hud.banners
	var log0: int = hud.shown_log.size()
	hud.popup("FIRST LINE")
	hud.popup("SECOND LINE")
	hud.popup("SECOND LINE") # a repeat of the last queued line: skipped
	hud.announce("SUNRISE\nVampires burn.\nCoffins are full again.")
	var queued := 0
	for q in hud.messages:
		if q in ["FIRST LINE", "SECOND LINE"] or String(q).begins_with("SUNRISE"):
			queued += 1
	await _frames(3)
	var first_up: bool = hud.shown_log.has("FIRST LINE")
	var until := Time.get_ticks_msec() + 12000
	while hud.message_now != "SUNRISE  ·  Vampires burn.  ·  Coffins are full again." and Time.get_ticks_msec() < until:
		await tree.process_frame
	var order: Array = []
	for q in hud.shown_log.slice(log0):
		if q in ["FIRST LINE", "SECOND LINE"] or String(q).begins_with("SUNRISE"):
			order.append(q)
	ok = _ok("message line: queues %d lines, shows them one at a time in order %s, joins multi-line text, no banner (%d)" % [queued, str(order), hud.banners - b0],
		queued == 3 and first_up and order.size() >= 3 and order[0] == "FIRST LINE" and order[1] == "SECOND LINE" and String(order[2]).begins_with("SUNRISE  ·") and hud.banners == b0) and ok
	ok = _ok("message line: sits at the top of the screen, single line (top %.0f px, %s)" % [hud.message_label.offset_top, hud.message_label.get_parent() == hud.root],
		hud.message_label.offset_top < 160.0 and not String(hud.message_label.text).contains("\n")) and ok
	hud.announce("NIGHTFALL\nThe Velvet Court awakens")
	ok = _ok("message line: night falls keeps the large banner (%d)" % (hud.banners - b0), hud.banners == b0 + 1 and hud.announce_label.text == "NIGHTFALL") and ok
	hud.announce_t = 0.0
	hud.messages.clear()
	# --- owner: the phone touch controls toggle (off by default, persisted, pad / keys untouched)
	var touch = tree.root.get_node_or_null("Touch")
	var t0: bool = st.touch_controls
	st.set_value("touch_controls", true)
	await _frames(1)
	var on_ok: bool = touch != null and touch.enabled
	var cf := ConfigFile.new()
	var saved: bool = cf.load(st.PATH) == OK and bool(cf.get_value("controls", "touch_controls", false))
	st.set_value("touch_controls", false)
	await _frames(1)
	var off_ok: bool = touch != null and not touch.enabled and not touch.pad.visible and Input.emulate_mouse_from_touch
	ok = _ok("touch toggle: On shows the touch layer (%s, saved %s), Off hides it (%s); default Off (%s)" % [on_ok, saved, off_ok, not bool(st.defaults.get("touch_controls", true))],
		on_ok and saved and off_ok and not bool(st.defaults.get("touch_controls", true))) and ok
	st.set_value("touch_controls", t0)
	# --- bars without labels
	var words := 0
	for l in hud.root.find_children("*", "Label", true, false):
		var tx := String((l as Label).text).to_upper()
		if l == hud.info_label or l == hud.message_label:
			continue # free roam's debug tallies (hidden in a Hunt) and the message line
		if (l as Label).is_visible_in_tree() and (tx.contains("BLOOD") or tx.contains("HUNGER") or tx.contains("DASH")):
			words += 1
	ok = _ok("bars: no word labels on the field HUD (%d), the numbers on hover (%s)" % [words, hud.status.tooltip_text.split("\n")[0]],
		words == 0 and String(hud.status.tooltip_text).begins_with("Blood")) and ok
	return ok


## While a night's boss fights: its name is drawn once (the boss bar), not in the phase line, a
## banner or the message line.
func run_hunt(t: SceneTree, m, chk: Callable) -> bool:
	tree = t
	check = chk
	var h = m.hunt
	var name: String = String(h.boss.boss_name).to_upper()
	await _frames(12)
	var shows := []
	for layer in [m.hud, h.hud, h.story]:
		for l in layer.find_children("*", "Label", true, false):
			var lab := l as Label
			if h.story._card != null and is_instance_valid(h.story._card) and h.story._card.is_ancestor_of(lab):
				continue # the night card (hunt_story.gd / Group K's name card) is the staged entrance
			if lab.is_visible_in_tree() and lab.modulate.a > 0.05 and String(lab.text).to_upper().contains(name):
				shows.append(String(lab.name))
	var queued := false
	for s in m.hud.messages:
		queued = queued or String(s).to_upper().contains(name)
	return _ok("the boss's name is drawn once on the HUD (%s), dropped from the message line (%d dropped, queued %s)" % [str(shows), m.hud.boss_names_dropped, queued],
		shows.size() <= 1 and (shows.is_empty() or shows[0] == "BossName") and not queued)
	# (Group K: the spawn no longer announces the name at all; the entrance's name card shows it once,
	# tests/boss_entrance_checks.gd, so nothing need be dropped)


## The parchment map: it bakes once and its live layer draws within budget.
func run_map(t: SceneTree, m, chk: Callable) -> bool:
	tree = t
	check = chk
	var ms = m.hunt.map_screen
	ms.open()
	await _frames(3)
	var b0: int = ms.bakes
	for i in 4:
		ms._refresh()
		await _frames(1)
	var rebakes: int = ms.bakes - b0
	ms.close()
	await _frames(1)
	return _ok("the parchment map draws within budget (bake %.1f ms once, live layer %.2f ms, %d re-bakes for 4 redraws, %.0f%% walked)" % [ms.bake_draw_us / 1000.0, ms.live_draw_us / 1000.0, rebakes, ms.explored() * 100.0],
		ms.bake_draw_us > 0 and ms.bake_draw_us < 80000 and ms.live_draw_us < 4000 and rebakes == 0 and ms.explored() > 0.0)
