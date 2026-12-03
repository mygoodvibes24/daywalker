extends CanvasLayer
## The Hunt's HUD layer (on top of hud.gd): compass strip, "DAY 1 — The Curfew falls in
## 2:10", revive charges (drop icons, no words), the boss health bar (the one place the boss's
## name shows), the POI prompt with button glyphs, the blood-fog tint when Sol stands outside the
## Curfew, and a fade for the Final Night crossing. The tallies live on the map (round 5, U1).

const S = preload("res://scripts/ui/ui_style.gd")
const Compass = preload("res://scripts/ui/compass.gd")
const GlyphLabel = preload("res://scripts/ui/glyph_label.gd")

var director: HuntDirector
var main: Main
var root: Control
var compass: Control
var phase: Label
var revives: Control # one drop per revive left, top right
var prompt # GlyphLabel
var tint: ColorRect
var fade: ColorRect
var boss_box: Control
var boss_name: Label
var boss_bar: ProgressBar
var boss_lag: ProgressBar
var map_hint # GlyphLabel


func _ready() -> void:
	add_to_group("hud_fade") # SETTINGS HOOK: HUD opacity / high contrast (settings.gd)
	layer = 5
	root = Control.new()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(root)
	tint = ColorRect.new()
	tint.set_anchors_preset(Control.PRESET_FULL_RECT)
	tint.mouse_filter = Control.MOUSE_FILTER_IGNORE
	tint.color = Color(0.55, 0.0, 0.02, 0.0)
	root.add_child(tint)

	compass = Compass.new()
	compass.director = director
	compass.main = main
	compass.anchor_left = 0.5
	compass.anchor_right = 0.5
	compass.offset_left = -260 # round 5: narrower, clear of the bars top left
	compass.offset_right = 260
	compass.offset_top = 8
	compass.offset_bottom = 52
	root.add_child(compass)

	phase = S.label("", 17, Color(1.0, 0.86, 0.8), 5)
	phase.add_theme_font_override("font", S.serif())
	phase.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	phase.anchor_left = 0.5
	phase.anchor_right = 0.5
	phase.offset_left = -400
	phase.offset_right = 400
	phase.offset_top = 72 # under the compass's bearing label
	phase.offset_bottom = 96
	phase.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(phase)

	revives = Control.new()
	revives.anchor_left = 1.0
	revives.anchor_right = 1.0
	revives.offset_left = -200
	revives.offset_right = -24
	revives.offset_top = 18
	revives.offset_bottom = 42
	revives.mouse_filter = Control.MOUSE_FILTER_PASS
	revives.draw.connect(_draw_revives)
	root.add_child(revives)

	prompt = GlyphLabel.new()
	prompt.font_size = 18
	prompt.color = Color(1.0, 0.86, 0.6)
	prompt.align = HORIZONTAL_ALIGNMENT_CENTER
	prompt.anchor_left = 0.0
	prompt.anchor_right = 1.0
	prompt.anchor_top = 0.8
	prompt.anchor_bottom = 0.8
	prompt.offset_top = -24
	prompt.offset_bottom = 24
	root.add_child(prompt)

	# the boss bar
	boss_box = VBoxContainer.new()
	boss_box.anchor_left = 0.5
	boss_box.anchor_right = 0.5
	boss_box.anchor_top = 1.0
	boss_box.anchor_bottom = 1.0
	boss_box.offset_left = -330
	boss_box.offset_right = 330
	boss_box.offset_top = -78
	boss_box.offset_bottom = -34
	boss_box.add_theme_constant_override("separation", 2)
	boss_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(boss_box)
	boss_name = S.title("", 20, Color(1.0, 0.86, 0.76)) # the boss's name: shown here and nowhere else on the HUD
	boss_name.name = "BossName"
	boss_box.add_child(boss_name)
	var stack := Control.new()
	stack.custom_minimum_size = Vector2(660, 10)
	boss_box.add_child(stack)
	boss_lag = _bar(Color(0.95, 0.75, 0.4, 0.8), Color(0, 0, 0, 0.7))
	stack.add_child(boss_lag)
	boss_bar = _bar(Color(0.72, 0.03, 0.06), Color(0, 0, 0, 0))
	stack.add_child(boss_bar)
	boss_box.visible = false

	map_hint = GlyphLabel.new()
	map_hint.text = "[M] map"
	map_hint.font_size = 12
	map_hint.color = Color(0.8, 0.75, 0.7, 0.8)
	map_hint.outline = 3
	map_hint.align = HORIZONTAL_ALIGNMENT_RIGHT
	map_hint.anchor_left = 0.5
	map_hint.anchor_right = 0.5
	map_hint.offset_left = 110
	map_hint.offset_right = 260
	map_hint.offset_top = 52
	map_hint.offset_bottom = 72
	root.add_child(map_hint)

	fade = ColorRect.new()
	fade.set_anchors_preset(Control.PRESET_FULL_RECT)
	fade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	fade.color = Color(0.25, 0.0, 0.02, 0.0)
	root.add_child(fade)


func _bar(fg: Color, bg: Color) -> ProgressBar:
	var b := ProgressBar.new()
	b.show_percentage = false
	b.set_anchors_preset(Control.PRESET_FULL_RECT)
	b.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var sb := StyleBoxFlat.new()
	sb.bg_color = bg
	sb.border_color = Color(0.85, 0.65, 0.4, 0.6) if bg.a > 0.0 else Color(0, 0, 0, 0)
	sb.set_border_width_all(1 if bg.a > 0.0 else 0)
	var sf := StyleBoxFlat.new()
	sf.bg_color = fg
	b.add_theme_stylebox_override("background", sb)
	b.add_theme_stylebox_override("fill", sf)
	b.max_value = 1.0
	b.step = 0.0
	return b


## The blood-mist crossing to the Final Night.
func fade_flash() -> void:
	fade.color.a = 1.0
	var tw := create_tween()
	tw.tween_interval(0.4)
	tw.tween_property(fade, "color:a", 0.0, 1.4)


func _process(delta: float) -> void:
	if director == null:
		return
	var real_dt := delta / maxf(Engine.time_scale, 0.01)
	var show: bool = director.state != "idle" and director.state != "over"
	root.visible = show
	if not show:
		return
	# PERF: the text lines are formatted 10 times a second, not every frame
	_text_t -= real_dt
	if _text_t <= 0.0:
		_text_t = 0.1
		_update_texts()
	tint.color.a = lerpf(tint.color.a, director.outside_amount * (0.32 + 0.08 * sin(Time.get_ticks_msec() * 0.008)), minf(8.0 * real_dt, 1.0))
	_boss_bar(real_dt)


var _text_t := 0.0


func _update_texts() -> void:
	var ph: String = director.phase_label()
	if director.state == "boss": # U5: the night only; the boss bar carries the name
		ph = ph.split("  —  ")[0]
	phase.text = ph
	if _revives_drawn != director.revives:
		_revives_drawn = director.revives
		revives.tooltip_text = "Revives left today: %d" % director.revives
		revives.queue_redraw()
	prompt.text = director.prompt
	map_hint.text = "[Back] map" if main.hud.using_pad else "[M] map"
	map_hint.visible = main.hud.using_pad or not main.hud._touch() # touch has its own MAP button


var _revives_drawn := -1


## One crimson drop per revive left, right-aligned; none left: a single hollow drop.
func _draw_revives() -> void:
	var n: int = director.revives if director != null else 0
	var w := revives.size.x
	var y := revives.size.y * 0.5
	if n <= 0:
		var c := Vector2(w - 8.0, y)
		revives.draw_arc(c + Vector2(0, 2), 5.5, 0, TAU, 16, Color(0.7, 0.6, 0.55, 0.7), 1.5, true)
		revives.draw_line(c + Vector2(-6, 7), c + Vector2(6, -5), Color(0.7, 0.6, 0.55, 0.7), 1.5)
		return
	for i in n:
		var c := Vector2(w - 8.0 - i * 16.0, y)
		var pts := PackedVector2Array([c + Vector2(0, -8)])
		for k in 9:
			var a := lerpf(-0.15 * PI, 1.15 * PI, k / 8.0)
			pts.append(c + Vector2(cos(a), sin(a)) * 5.5 + Vector2(0, 2))
		revives.draw_colored_polygon(pts, Color(0, 0, 0, 0.75))
		var inner := PackedVector2Array()
		for v in pts:
			inner.append(c + (v - c) * 0.75)
		revives.draw_colored_polygon(inner, Settings.cb(Color(0.85, 0.06, 0.1)))


func _boss_bar(real_dt: float) -> void:
	var b = director.boss if director.boss != null and is_instance_valid(director.boss) and not director.boss.dead else director.engaged_boss
	if b != null and is_instance_valid(b) and not b.dead and (b == director.boss or b.global_position.distance_to(main.player.global_position) < 45.0):
		boss_box.visible = true
		boss_name.text = b.boss_name
		_hide_markers_near(b.global_position)
		var f: float = clampf(b.hp / maxf(b.max_hp, 1.0), 0.0, 1.0)
		boss_bar.value = f
		boss_lag.value = maxf(f, move_toward(boss_lag.value, f, real_dt * 0.25))
	else:
		boss_box.visible = false
		boss_lag.value = 1.0
		_hide_markers_near(Vector3.INF)


var _hidden_markers: Array = []


## QA4 #10: while the boss bar carries the name, the site's floating 3D name over the fight (and
## clipped at the top of the screen) is hidden; it comes back when the bar goes.
func _hide_markers_near(at: Vector3) -> void:
	if at == Vector3.INF:
		if _hidden_markers.is_empty():
			return
		for m in _hidden_markers:
			if is_instance_valid(m):
				m.visible = true
		_hidden_markers.clear()
		return
	for poi in director.pois:
		var m = poi.get("marker")
		if m != null and is_instance_valid(m) and m.visible and poi.global_position.distance_to(at) < 45.0:
			m.visible = false
			_hidden_markers.append(m)
