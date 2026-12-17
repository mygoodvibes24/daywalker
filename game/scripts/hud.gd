extends CanvasLayer
## On-screen HUD (round 5, Group O "HUD diet", Nightreign bar: minimal and readable):
##  - top left, no word labels: the blood bar (with a trailing damage chip, quarter ticks and the
##    Frenzy timer ring round its drop icon), the slim stamina bar, the Frenzy meter (hunger, with
##    notches at Hungry and Nightborn) and the dash charges as diamond pips. Each bar has its own
##    icon, height and texture, so they read apart under any colour-blind palette. Hovering the bars
##    shows the numbers (and the Coat lists them).
##  - one small message line at the top centre: everything that used to be a big centre banner or a
##    pop-up is queued there, one at a time, with a short fade. A large banner is kept only for the
##    rare beats (night falls, a boss falls, the Hunt ends).
##  - the contextual prompt ("[E]  OPEN THE CRATE") with button glyphs (ui/glyphs.gd), and the key-hint
##    strip, which follows Settings.hint_mode: Always / First Hunt / Off.

const S = preload("res://scripts/ui/ui_style.gd")
const Glyphs = preload("res://scripts/ui/glyphs.gd")
const GlyphLabel = preload("res://scripts/ui/glyph_label.gd")
const HuntMeta = preload("res://scripts/hunt/hunt_meta.gd")

var main
var root: Control
var status: Control # the bars, drawn by _draw_status
var clock_label: Label
var info_label: Label
var prompt_label # GlyphLabel
var announce_label: Label # the large banner (rare beats only)
var banner_sub: Label
var message_label: Label # the one small top-centre line
var help_label # GlyphLabel: the key-hint strip and the one-shot tips
var vignette: ColorRect
var frenzy_tint: ColorRect
var start_overlay: Control
var over_panel: Control
var over_label: Label
var click_label: Label
var announce_t := 0.0 # the banner's time left (hunt_story's night card waits for it)
var damage_t := 0.0
var tip_t := 0.0
var tips_seen := {}
var lock_label: Label # desktop web: "Click to take the hunt" while the pointer isn't locked
var started := false
var using_pad := false # prompts name pad buttons (follows ui/glyphs.gd: the last device, or the override)
var debug_label: Label # ?debug / --debug: camera, player and draw-call overlay (R2-A, W1)
# the message line
var messages: Array[String] = [] # waiting their turn
var message_now := ""
var message_t := 0.0
var message_len := 0.0
var shown_log: Array[String] = [] # smoke test: every line shown, oldest first (capped)
var boss_names_dropped := 0 # smoke test: boss-name lines the boss bar already carries
var banners := 0 # smoke test: how many large banners were shown
# the bars
var _lag_hp := -1.0
var _frenzy_max := 8.0
var _status_sig := ""

const MSG_FADE_IN := 0.15
const MSG_FADE_OUT := 0.35
const MSG_QUEUE_MAX := 5
const BANNER_S := 3.2

## The key-hint strip, in glyph tokens (ui/glyphs.gd).
const KEYS_HELP := "[WASD] move   [Shift] sprint   [Space] jump   [LMB] combo (hold: charged)   [RMB] dash   [C] parry   [F] kick   [Q] lock-on
[V] Weapon Art   [X] crouch   [Alt] walk   [M] map   [Tab] the Coat   [1] [2] quick-use   [Esc] pause"
const PAD_HELP := "[LS] move   [LT] sprint   [A] jump   [X] / [RT] combo (hold: charged)   [B] dash   [L3] parry   [R3] lock-on
[D-up] Weapon Art   [D-right] kick   [D-down] crouch   [Back] map   [Start] the Coat   [LB] [RB] quick-use"
const ROAM_KEYS := "   [F] drink   [T] rain" # free roam (debug) only
const ROAM_PAD := "   [LB] drink"
## one-shot tips, shown the first time the action becomes possible: [keyboard, pad]
const TIPS := {
	"bite": ["[E]  bite the staggered enemy: blood, and Tithe", "[Y]  bite the staggered enemy: blood, and Tithe"],
	"rank": ["A rank awaits: rest at a chapel to rise", "A rank awaits: rest at a chapel to rise"],
}
## Announcements that keep the large banner: night falls, a boss (or the rival) falls, the Hunt ends.
const BIG_STARTS := ["NIGHTFALL", "FULL MOON", "THE FINAL NIGHT", "YOU FALL", "THE HUNT IS OVER", "RIVAL DEFEATED"]
const BIG_ENDS := [" FALLS", " IS ASH"]

const BLOOD_COL := Color(0.72, 0.04, 0.07)
const STAMINA_COL := Color(0.86, 0.8, 0.62)
const FRENZY_LOW := Color(0.4, 0.12, 0.5)
const FRENZY_HIGH := Color(0.95, 0.1, 0.14)


func _ready() -> void:
	add_to_group("hud_fade") # SETTINGS HOOK: HUD opacity / high contrast (settings.gd)
	Glyphs.refresh()
	using_pad = Glyphs.pad_icons()
	root = Control.new()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(root)

	vignette = _rect(Color(0.7, 0.0, 0.0, 0.0))
	frenzy_tint = _rect(Color(0.5, 0.0, 0.05, 0.0))
	var qh = preload("res://scripts/ui/quick_hud.gd").new() # the quick-use slots with stack counts (VFX round)
	qh.main = main
	root.add_child(qh)

	status = Control.new()
	status.position = Vector2(22, 18)
	status.size = Vector2(440, 74)
	status.mouse_filter = Control.MOUSE_FILTER_PASS # hover: the numbers as a tooltip
	status.draw.connect(_draw_status)
	root.add_child(status)

	clock_label = _label("", 18, Color(0.92, 0.88, 0.84))
	_pin(clock_label, 1.0, 0.0, Rect2(-344, 16, 320, 26))
	clock_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	clock_label.add_theme_font_override("font", S.serif())
	root.add_child(clock_label)
	info_label = _label("", 13, Color(0.78, 0.74, 0.7))
	_pin(info_label, 1.0, 0.0, Rect2(-344, 44, 320, 60))
	info_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	root.add_child(info_label)

	prompt_label = GlyphLabel.new()
	prompt_label.font_size = 18
	prompt_label.color = Color(1.0, 0.86, 0.72)
	prompt_label.align = HORIZONTAL_ALIGNMENT_CENTER
	prompt_label.anchor_left = 0.0
	prompt_label.anchor_right = 1.0
	prompt_label.anchor_top = 0.76
	prompt_label.anchor_bottom = 0.76
	prompt_label.offset_top = -30
	prompt_label.offset_bottom = 30
	root.add_child(prompt_label)

	# the large banner, for the rare beats
	announce_label = _centered(40, Color(1, 0.9, 0.84))
	announce_label.add_theme_font_override("font", S.serif_bold())
	announce_label.add_theme_color_override("font_outline_color", Color(0.12, 0.0, 0.01, 0.9))
	announce_label.anchor_top = 0.2
	announce_label.anchor_bottom = 0.2
	announce_label.offset_top = -30
	announce_label.offset_bottom = 30
	announce_label.modulate.a = 0.0
	banner_sub = _label("", 17, Color(0.88, 0.82, 0.76))
	banner_sub.add_theme_font_override("font", S.serif())
	banner_sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	banner_sub.anchor_right = 1.0
	banner_sub.offset_top = 46
	banner_sub.offset_bottom = 72
	announce_label.add_child(banner_sub)

	# the one small message line, top centre
	message_label = _label("", 18, Color(0.96, 0.9, 0.82))
	message_label.name = "MessageLine"
	message_label.add_theme_font_override("font", S.serif())
	message_label.add_theme_constant_override("outline_size", 5)
	message_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	message_label.anchor_left = 0.5
	message_label.anchor_right = 0.5
	message_label.offset_left = -420
	message_label.offset_right = 420
	message_label.offset_top = 112
	message_label.offset_bottom = 138
	message_label.modulate.a = 0.0
	root.add_child(message_label)

	help_label = GlyphLabel.new()
	help_label.font_size = 13
	help_label.color = Color(0.86, 0.82, 0.78, 0.85)
	help_label.outline = 4
	help_label.valign = VERTICAL_ALIGNMENT_BOTTOM
	root.add_child(help_label)
	_pin(help_label, 0.0, 1.0, Rect2(24, -66, 1000, 56))
	_refresh_help()

	lock_label = _centered(20, Color(1, 0.85, 0.75))
	lock_label.text = "CLICK TO TAKE THE HUNT"
	lock_label.anchor_top = 0.5
	lock_label.anchor_bottom = 0.5
	lock_label.visible = false

	if "--debug" in OS.get_cmdline_user_args() or (main != null and main._url_flag("debug")):
		debug_label = _label("", 13, Color(0.6, 1.0, 0.6))
		_pin(debug_label, 0.0, 0.0, Rect2(24, 230, 700, 140))
		root.add_child(debug_label)

	start_overlay = _build_start()
	over_panel = ColorRect.new()
	(over_panel as ColorRect).color = Color(0, 0, 0, 0.7)
	over_panel.set_anchors_preset(Control.PRESET_FULL_RECT)
	over_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	over_panel.visible = false
	root.add_child(over_panel)
	over_label = _centered(36, Color(1, 0.3, 0.3))
	over_label.reparent(over_panel)
	over_label.anchor_top = 0.4
	over_label.anchor_bottom = 0.4


func _build_start() -> Control:
	var panel := ColorRect.new()
	panel.color = Color(0, 0, 0, 0.82)
	panel.set_anchors_preset(Control.PRESET_FULL_RECT)
	panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(panel)
	var title := _centered(64, Color(0.85, 0.05, 0.1))
	title.text = "DAYWALKER"
	title.reparent(panel)
	title.anchor_top = 0.3
	title.anchor_bottom = 0.3
	var sub := _centered(26, Color(0.9, 0.9, 0.9))
	sub.text = "BLOOD AND MOON"
	sub.reparent(panel)
	sub.anchor_top = 0.41
	sub.anchor_bottom = 0.41
	var story := _centered(17, Color(0.75, 0.75, 0.75))
	story.text = "Port Vesper. Someone is framing you for murders on both sides.\nThe Velvet Court hunts by night. The Hollow Pack turns under the moon.\nSurvive. Feed. Don't lose yourself."
	story.reparent(panel)
	story.anchor_top = 0.55
	story.anchor_bottom = 0.55
	var click := _centered(24, Color(1, 0.4, 0.4))
	click_label = click
	click.text = "TAP TO HUNT" if _touch() else "CLICK TO HUNT  (or press A on a controller)"
	click.reparent(panel)
	click.anchor_top = 0.75
	click.anchor_bottom = 0.75
	return panel


func _pin(c: Control, ax: float, ay: float, r: Rect2) -> void:
	c.anchor_left = ax
	c.anchor_right = ax
	c.anchor_top = ay
	c.anchor_bottom = ay
	c.offset_left = r.position.x
	c.offset_top = r.position.y
	c.offset_right = r.position.x + r.size.x
	c.offset_bottom = r.position.y + r.size.y


func _rect(c: Color) -> ColorRect:
	var r := ColorRect.new()
	r.color = c
	r.set_anchors_preset(Control.PRESET_FULL_RECT)
	r.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(r)
	return r


func _label(text: String, size: int, color: Color) -> Label:
	var l := Label.new()
	l.text = text
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", color)
	l.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.9))
	l.add_theme_constant_override("outline_size", 6)
	return l


func _centered(size: int, color: Color) -> Label:
	var l := _label("", size, color)
	l.anchor_left = 0.0
	l.anchor_right = 1.0
	l.offset_top = -60
	l.offset_bottom = 60
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	root.add_child(l)
	return l


# ---------------------------------------------------------------- messages
## Callers' big announcements: the rare beats keep a large banner, the rest go to the message line.
func announce(text: String) -> void:
	var lines := text.split("\n", false)
	if lines.is_empty():
		return
	var head := lines[0].strip_edges()
	var big := false
	for s in BIG_STARTS:
		if head.begins_with(s):
			big = true
	for e in BIG_ENDS:
		if head.ends_with(e) and not head.contains("CURFEW"):
			big = true
	if big:
		banner(head, lines[1] if lines.size() > 1 else "")
	else:
		message(text)


## A large banner (night falls, a boss falls): a serif title and one quiet line under it.
func banner(title: String, sub := "") -> void:
	announce_label.text = title
	banner_sub.text = sub
	announce_t = BANNER_S
	banners += 1


## Small feedback ("+40 BLOOD", "CACHE OPENED"): the message line.
func popup(text: String) -> void:
	message(text)


## Queue one line for the small top-centre message line. Multi-line text joins with a dot; the
## boss's name is dropped (the boss bar carries it); a repeat of the line on screen or last queued
## is skipped.
func message(text: String) -> void:
	var parts := PackedStringArray()
	for l in text.split("\n", false):
		var s := l.strip_edges()
		if s != "":
			parts.append(s)
	if parts.is_empty():
		return
	if _is_boss_name(parts[0]):
		boss_names_dropped += 1
		parts.remove_at(0)
		if parts.is_empty():
			return
	if parts[0].begins_with("DAY ") and parts[0].length() <= 6:
		return # "DAY 2": the phase line under the compass already says it
	var line := "  ·  ".join(parts)
	if line == message_now or (not messages.is_empty() and messages[-1] == line):
		return
	messages.append(line)
	while messages.size() > MSG_QUEUE_MAX:
		messages.remove_at(0)


func _is_boss_name(s: String) -> bool:
	var h = main.get("hunt") if main != null else null
	if h == null:
		return false
	for b in [h.get("boss"), h.get("engaged_boss")]:
		if b != null and is_instance_valid(b) and String(b.get("boss_name")).to_upper() == s.to_upper():
			return true
	return false


func _update_messages(dt: float) -> void:
	if message_t > 0.0:
		message_t -= dt * (1.6 if not messages.is_empty() else 1.0) # a waiting line hurries this one
		var age := message_len - message_t
		message_label.modulate.a = clampf(minf(age / MSG_FADE_IN, message_t / MSG_FADE_OUT), 0.0, 1.0)
		if message_t <= 0.0:
			message_now = ""
			message_label.text = ""
	elif not messages.is_empty() and not _card_up():
		message_now = messages.pop_front()
		message_label.text = message_now
		message_len = clampf(1.4 + message_now.length() * 0.03, 1.6, 3.0)
		message_t = message_len
		message_label.modulate.a = 0.0
		shown_log.append(message_now)
		if shown_log.size() > 40:
			shown_log.remove_at(0)
	# under the compass and phase line in a Hunt; near the top in free roam
	var hunt_hud: bool = main != null and main.get("hunt") != null
	message_label.offset_top = 124.0 if hunt_hud else 40.0
	message_label.offset_bottom = message_label.offset_top + 26.0


## The night card (hunt_story.gd) holds the message line while it is fully up.
func _card_up() -> bool:
	for n in get_tree().get_nodes_in_group("night_card"):
		if n is CanvasItem and (n as CanvasItem).is_visible_in_tree() and (n as CanvasItem).modulate.a > 0.2:
			return true
	return false


func on_damage() -> void:
	damage_t = 0.4


func show_game_over() -> void:
	over_panel.visible = true
	over_label.text = "YOU FELL IN PORT VESPER\nKills: %d     Nights survived: %d\n\n[R] / START  Rise again" % [main.kills, main.night_count]


func _unhandled_input(event: InputEvent) -> void:
	_sync_device()
	if not started and (event is InputEventKey or event is InputEventMouseButton or event is InputEventJoypadButton or event is InputEventScreenTouch) and event.is_pressed():
		get_viewport().set_input_as_handled()
		Audio.unlock() # AUDIO HOOK: the first click unlocks web audio
		main.start_game()


## Follows the glyph style (the last device used, or the Options override).
func _sync_device() -> void:
	var pad := Glyphs.pad_icons()
	if pad != using_pad:
		using_pad = pad
		_refresh_help()
		click_label.text = "PRESS A TO HUNT" if pad else ("TAP TO HUNT" if _touch() else "CLICK TO HUNT  (or press A on a controller)")
		tip_t = 0.0


func _process(delta: float) -> void:
	var real_dt := delta / maxf(Engine.time_scale, 0.01)
	var p = main.player
	start_overlay.visible = not started
	_sync_device()
	_update_status(p, real_dt)
	# PERF: the text lines are formatted 10 times a second, not every frame
	_text_t -= real_dt
	if _text_t <= 0.0:
		_text_t = 0.1
		_update_texts(p)

	announce_t = maxf(announce_t - real_dt, 0.0)
	announce_label.modulate.a = clampf(minf(announce_t, (BANNER_S - announce_t) * 4.0), 0.0, 1.0)
	_update_messages(real_dt)
	damage_t = maxf(damage_t - real_dt, 0.0)
	var low := clampf(1.0 - p.hp / 35.0, 0.0, 1.0) * 0.18
	# VFX round: the hit's read is the kit's red EDGE pulse (vfx_kit.gd); the flat tint is only a hint now
	vignette.color.a = maxf(damage_t * 0.15 * Settings.flash_scale(), low) # SETTINGS HOOK: reduced flashing
	frenzy_tint.color.a = lerpf(frenzy_tint.color.a, 0.08 if p.frenzy_t > 0.0 else 0.0, 6.0 * real_dt) # the veins carry it
	# a full-screen rect at alpha 0 still blends every pixel (and splits the HUD's 2D batches)
	vignette.visible = vignette.color.a > 0.002
	frenzy_tint.visible = frenzy_tint.color.a > 0.002
	if debug_label != null:
		_update_debug()
	if started:
		_update_hints(real_dt)
	lock_label.visible = OS.has_feature("web") and started and not _touch() and not using_pad \
		and Input.mouse_mode != Input.MOUSE_MODE_CAPTURED and not get_tree().paused and not main.game_over and not main.menu_open()


var _text_t := 0.0


func _update_texts(p) -> void:
	var phase := "Day" if main.is_day() else ("Full moon" if main.is_full_moon() else "Night")
	clock_label.text = "%s  %s" % [phase, main.clock_text()]
	info_label.text = "Kills %d   ·   Nights %d   ·   Blood bank %d / %d" % [main.kills, main.night_count, main.lair_stock, main.LAIR_MAX]
	var t: String = p.prompt_text
	if main.progression != null: # PROGRESSION HOOK
		var lp: String = main.loot.prompt_text
		t = lp if t == "" else (t + ("\n" + lp if lp != "" else ""))
	prompt_label.text = t
	status.tooltip_text = "Blood  %d / %d\nStamina  %d / %d\nFrenzy  %d / 100%s\nDash  %d / %d" % [roundi(p.hp), roundi(p.max_hp),
		roundi(p.stamina), roundi(p.max_stamina()), roundi(p.hunger), ("  (%.0f s)" % p.frenzy_t) if p.frenzy_t > 0.0 else "",
		int(p.dash_charges), int(p.MAX_DASH)]
	if main.progression != null:
		status.tooltip_text += "\nRank  %d   ·   Tithe  %d" % [main.progression.level, main.progression.tithe]


# ---------------------------------------------------------------- the bars
func blood_len(p) -> float:
	var room := get_viewport().get_visible_rect().size.x * 0.5 - 260.0 - 70.0 # clear of the compass (hunt_hud.gd)
	return clampf(260.0 * p.max_hp / 100.0, 200.0, clampf(room, 200.0, 420.0)) # ranks and shrines lengthen it


func _update_status(p, dt: float) -> void:
	if _lag_hp < 0.0 or p.hp > _lag_hp:
		_lag_hp = p.hp
	else:
		_lag_hp = move_toward(_lag_hp, p.hp, dt * maxf(p.max_hp * 0.35, 20.0) * (0.0 if damage_t > 0.15 else 1.0))
	if p.frenzy_t > _frenzy_max or p.frenzy_t <= 0.0:
		_frenzy_max = maxf(p.frenzy_t, 8.0)
	var sig := "%d|%d|%d|%d|%d|%d|%d|%d|%d|%d|%d|%d" % [roundi(p.hp * 4), roundi(_lag_hp * 2), roundi(p.max_hp), roundi(p.stamina * 2),
		roundi(p.max_stamina()), roundi(p.hunger * 2), roundi(p.frenzy_t * 20), roundi(p.dash_charges * 30), int(p.exhausted),
		int(main.daylight() > 0.3) + 2 * int(p.speed_boost_t > 0.0) + 4 * int(p.rage_t > 0.0) + 8 * int(bool(p.get("crouched"))), Settings.colorblind, int(Settings.high_contrast)]
	status.visible = started and not bool(p.get("peaceful"))
	if sig != _status_sig:
		_status_sig = sig
		status.queue_redraw()


func _draw_status() -> void:
	# PHONE FPS 4: recorded and drawn in layers (fills, then strokes): ~30 2D batches became ~3
	var c := Glyphs.Batch.new()
	_draw_status_to(c)
	c.flush(status)


func _draw_status_to(c) -> void:
	var p = main.player
	var x0 := 22.0 # bars start right of the icons
	var outline := Color(0, 0, 0, 0.85)
	var rim := Color(0.86, 0.74, 0.55, 0.55) if not Settings.high_contrast else Color(1, 1, 1, 0.95)
	# --- blood: a drop icon, the bar with a pale damage chip and quarter ticks
	var bl := blood_len(p)
	var blood := Settings.cb(BLOOD_COL)
	var by := 6.0
	var bh := 12.0
	_drop_icon(c, Vector2(9, by + bh * 0.5), 7.5, blood)
	if p.frenzy_t > 0.0: # the Frenzy timer ring round the drop
		var f: float = clampf(p.frenzy_t / _frenzy_max, 0.0, 1.0)
		c.draw_arc(Vector2(9, by + bh * 0.5), 11.0, -PI / 2.0, -PI / 2.0 + TAU * f, 28, Settings.cb(FRENZY_HIGH), 2.5, true)
	var r := Rect2(x0, by, bl, bh)
	c.draw_rect(r.grow(1.5), outline)
	c.draw_rect(r, Color(0.06, 0.02, 0.025, 0.8))
	var fhp: float = clampf(p.hp / maxf(p.max_hp, 1.0), 0.0, 1.0)
	var flag: float = clampf(_lag_hp / maxf(p.max_hp, 1.0), 0.0, 1.0)
	if flag > fhp:
		c.draw_rect(Rect2(x0 + bl * fhp, by, bl * (flag - fhp), bh), Color(0.95, 0.88, 0.8, 0.85))
	c.draw_rect(Rect2(x0, by, bl * fhp, bh), blood)
	c.draw_rect(Rect2(x0, by, bl * fhp, 3.0), Color(1, 1, 1, 0.16)) # a sheen along the top
	for k in range(1, 4):
		var tx := x0 + bl * k / 4.0
		c.draw_line(Vector2(tx, by + bh - 4.0), Vector2(tx, by + bh), Color(0, 0, 0, 0.6), 1.0)
	c.draw_rect(r, rim, false, 1.0)
	# --- stamina: thin and pale, right under; striped when exhausted
	var sl: float = 240.0 * p.max_stamina() / 100.0
	var sy := by + bh + 5.0
	var sh := 5.0
	var sr := Rect2(x0, sy, sl, sh)
	c.draw_rect(sr.grow(1.0), outline)
	var fs: float = clampf(p.stamina / maxf(p.max_stamina(), 1.0), 0.0, 1.0)
	var scol := STAMINA_COL if not p.exhausted else Settings.cb(Color(0.9, 0.35, 0.12))
	c.draw_rect(Rect2(x0, sy, sl * fs, sh), scol)
	if p.exhausted:
		var sx := x0
		while sx < x0 + sl * fs - 3.0:
			c.draw_line(Vector2(sx, sy + sh), Vector2(sx + 4.0, sy), Color(0, 0, 0, 0.55), 1.5)
			sx += 7.0
	# --- Frenzy meter: a fang icon, notches at Hungry (30) and Nightborn (60); full = Frenzy
	var fy := sy + sh + 7.0
	var fh := 6.0
	var fl := 180.0
	var fq: float = clampf(p.hunger / 100.0, 0.0, 1.0)
	var fcol: Color = FRENZY_LOW.lerp(Settings.cb(FRENZY_HIGH), fq)
	if p.frenzy_t > 0.0:
		fq = clampf(p.frenzy_t / _frenzy_max, 0.0, 1.0)
		fcol = Settings.cb(FRENZY_HIGH)
	_fang_icon(c, Vector2(9, fy + fh * 0.5), 6.0, fcol.lightened(0.25))
	var fr := Rect2(x0, fy, fl, fh)
	c.draw_rect(fr.grow(1.0), outline)
	c.draw_rect(fr, Color(0.05, 0.02, 0.04, 0.8))
	c.draw_rect(Rect2(x0, fy, fl * fq, fh), fcol)
	if p.hunger >= 60.0 or p.frenzy_t > 0.0:
		c.draw_rect(fr.grow(1.0), Color(fcol, 0.9), false, 1.0)
	for n in [0.3, 0.6]:
		c.draw_line(Vector2(x0 + fl * n, fy - 2.0), Vector2(x0 + fl * n, fy + fh + 2.0), Color(0.9, 0.85, 0.8, 0.7), 1.0)
	# --- dash pips: diamonds after the Frenzy meter, filling as they recharge
	var px := x0 + fl + 16.0
	var pyc := fy + fh * 0.5
	for i in int(p.MAX_DASH):
		var cc := Vector2(px + i * 15.0, pyc)
		var d := PackedVector2Array([cc + Vector2(0, -6), cc + Vector2(5, 0), cc + Vector2(0, 6), cc + Vector2(-5, 0)])
		var fill: float = clampf(p.dash_charges - i, 0.0, 1.0)
		c.draw_colored_polygon(d, Color(0, 0, 0, 0.6))
		if fill >= 1.0:
			c.draw_colored_polygon(d, Color(0.85, 0.9, 1.0))
		elif fill > 0.0: # recharging: a smaller diamond grows inside
			var g := 5.5 * fill
			c.draw_colored_polygon(PackedVector2Array([cc + Vector2(0, -g), cc + Vector2(g * 0.83, 0), cc + Vector2(0, g), cc + Vector2(-g * 0.83, 0)]), Color(0.55, 0.62, 0.75, 0.9))
		d.append(d[0])
		c.draw_polyline(d, Color(0.85, 0.9, 1.0, 0.8), 1.0, true)
	# --- state glyphs after the pips (no words): sun heals, speed, rage, crouched
	var gx := px + int(p.MAX_DASH) * 15.0 + 10.0
	if main.daylight() > 0.3:
		_sun_icon(c, Vector2(gx, pyc), 5.0)
		gx += 18.0
	if p.speed_boost_t > 0.0:
		for k in 2:
			c.draw_polyline(PackedVector2Array([Vector2(gx - 4 + k * 5, pyc - 5), Vector2(gx + k * 5, pyc), Vector2(gx - 4 + k * 5, pyc + 5)]), Color(0.6, 0.85, 1.0), 2.0)
		gx += 18.0
	if p.rage_t > 0.0:
		c.draw_colored_polygon(PackedVector2Array([Vector2(gx, pyc - 7), Vector2(gx + 5, pyc + 1), Vector2(gx + 2, pyc + 6), Vector2(gx - 2, pyc + 6), Vector2(gx - 5, pyc + 1)]), Settings.cb(Color(1.0, 0.35, 0.1)))
		gx += 18.0
	if bool(p.get("crouched")): # a half-closed eye: enemies notice you later
		c.draw_arc(Vector2(gx, pyc + 2), 6.0, PI, TAU, 12, Color(0.9, 0.84, 0.7), 1.6, true)
		c.draw_line(Vector2(gx - 6, pyc + 2), Vector2(gx + 6, pyc + 2), Color(0.9, 0.84, 0.7), 1.6)


static func _drop_icon(c, at: Vector2, s: float, col: Color) -> void:
	var pts := PackedVector2Array([at + Vector2(0, -s * 1.15)])
	for i in 9:
		var a := lerpf(-0.15 * PI, 1.15 * PI, i / 8.0)
		pts.append(at + Vector2(cos(a), sin(a)) * s * 0.72 + Vector2(0, s * 0.25))
	c.draw_colored_polygon(pts, Color(0, 0, 0, 0.8))
	var inner := PackedVector2Array()
	for v in pts:
		inner.append(at + (v - at) * 0.78)
	c.draw_colored_polygon(inner, col)


static func _fang_icon(c, at: Vector2, s: float, col: Color) -> void:
	for dx in [-s * 0.5, s * 0.5]:
		c.draw_colored_polygon(PackedVector2Array([at + Vector2(dx - s * 0.42, -s * 0.8), at + Vector2(dx + s * 0.42, -s * 0.8), at + Vector2(dx, s)]), col)


static func _sun_icon(c, at: Vector2, s: float) -> void:
	var col := Color(1.0, 0.85, 0.45)
	c.draw_circle(at, s * 0.7, col)
	for i in 8:
		var v := Vector2.from_angle(TAU * i / 8.0)
		c.draw_line(at + v * s * 1.0, at + v * s * 1.5, col, 1.5)


func _update_debug() -> void:
	var cam := get_viewport().get_camera_3d()
	var p = main.player
	var t := "fps %d   draws %d   prims %dk   objs %d\n" % [Engine.get_frames_per_second(),
		RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME),
		RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME) / 1000,
		RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_OBJECTS_IN_FRAME)]
	if cam != null:
		t += "cam %s  %s  far %.0f\n" % [cam.get_path(), str(cam.global_position.snapped(Vector3.ONE * 0.1)), cam.far]
	else:
		t += "cam: none\n"
	t += "sol %s  vel %s" % [str(p.global_position.snapped(Vector3.ONE * 0.1)), str(p.velocity.snapped(Vector3.ONE * 0.1))]
	debug_label.text = t


## The touch layer (touch_controls.gd) is up: its buttons are labelled, so no key hints.
func _touch() -> bool:
	var t := get_node_or_null("/root/Touch")
	return t != null and t.enabled


func _refresh_help() -> void:
	var roam: bool = main != null and main.get("hunt") == null
	if tip_t > 0.0:
		return
	if using_pad:
		help_label.text = PAD_HELP + (ROAM_PAD if roam else "")
	else:
		help_label.text = KEYS_HELP + (ROAM_KEYS if roam else "")


## Whether the key-hint strip shows (Settings.hint_mode): Always; First Hunt = until the first Hunt
## is finished (HuntMeta's record); Off. Contextual prompts and one-shot tips don't depend on it.
func hints_active() -> bool:
	match Settings.hint_mode:
		0: return true
		2: return false
	HuntMeta.ensure()
	return int(HuntMeta.data.get("hunts", 0)) < 1


func _boss_bar_up() -> bool:
	var h = main.get("hunt")
	if h == null or h.get("hud") == null:
		return false
	var bb = h.hud.get("boss_box")
	return bb != null and bb.visible


## The key-hint strip (per hints_active) and one tip the first time something becomes possible
## (a bite, a rank).
func _update_hints(dt: float) -> void:
	if (_touch() and not using_pad) or Settings.hint_mode == 2: # SETTINGS HOOK: control hints off
		help_label.visible = false
		return
	if tip_t > 0.0:
		tip_t -= dt
		help_label.visible = true
		help_label.modulate.a = clampf(tip_t, 0.0, 1.0)
		if tip_t <= 0.0:
			_refresh_help()
		return
	var strip := hints_active() and not _boss_bar_up() # QA4 #10: never under the boss bar
	help_label.visible = strip
	help_label.modulate.a = 1.0
	if not strip:
		return # the tips are part of the learning strip too
	var p = main.player
	if p.get("bite_ready") and not tips_seen.has("bite"):
		_tip("bite")
	elif main.progression != null and main.get("hunt") != null and main.progression.can_level() and not tips_seen.has("rank"):
		_tip("rank")


func _tip(id: String) -> void:
	tips_seen[id] = true
	tip_t = 6.0
	help_label.text = TIPS[id][1 if using_pad else 0]
