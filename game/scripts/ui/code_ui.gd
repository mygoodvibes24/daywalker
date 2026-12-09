extends CanvasLayer
## The combination dial of a safe / strongbox (world/searchable.gd "code" locks): three or four brass
## number wheels in a dark iron plate. Works with everything:
##   keyboard  A / D or Left / Right pick a wheel, W / S or Up / Down turn it, 0-9 type a digit
##             (and step on), Enter / E / Space try it, Esc / Tab back away
##   mouse     click the upper / lower half of a wheel (or scroll over it), click the handle to try
##   pad       D-pad / left stick pick and turn, A or Y try, B backs away
## A wrong code rattles the plate; the right one emits `solved` and closes.

signal solved(container, code: String)

const S = preload("res://scripts/ui/ui_style.gd")
const BRASS := Color(0.86, 0.66, 0.32)
const IRON := Color(0.08, 0.075, 0.07, 0.98)

var container = null
var digits: Array[int] = []
var sel := 0
var wheels: Array = [] # [Panel, Label above, Label digit, Label below]
var plate: PanelContainer
var row: HBoxContainer
var handle: Button
var hint: Label
var open_ms := 0
var shake_t := 0.0
var _stick_t := 0.0
var tries := 0 # wrong tries this opening (tests)


func _ready() -> void:
	layer = 61
	process_mode = Node.PROCESS_MODE_ALWAYS
	visible = false
	var bd := ColorRect.new()
	bd.color = Color(0, 0, 0, 0.55)
	bd.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(bd)
	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(center)
	plate = PanelContainer.new()
	plate.add_theme_stylebox_override("panel", S.box(IRON, BRASS * Color(1, 1, 1, 0.7), 2, 6, 26))
	center.add_child(plate)
	var col := VBoxContainer.new()
	col.alignment = BoxContainer.ALIGNMENT_CENTER
	col.add_theme_constant_override("separation", 16)
	plate.add_child(col)
	row = HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_theme_constant_override("separation", 14)
	col.add_child(row)
	handle = Button.new()
	handle.text = "TURN THE HANDLE"
	handle.add_theme_font_override("font", S.serif_bold())
	handle.add_theme_font_size_override("font_size", 22)
	handle.add_theme_color_override("font_color", BRASS)
	handle.add_theme_stylebox_override("normal", S.box(Color(0.14, 0.11, 0.08), BRASS * Color(1, 1, 1, 0.5), 1, 4, 10))
	handle.add_theme_stylebox_override("hover", S.box(Color(0.22, 0.16, 0.09), BRASS, 1, 4, 10))
	handle.add_theme_stylebox_override("pressed", S.box(Color(0.3, 0.2, 0.1), BRASS, 1, 4, 10))
	handle.add_theme_stylebox_override("focus", S.box(Color(0.22, 0.16, 0.09), BRASS, 1, 4, 10))
	handle.focus_mode = Control.FOCUS_NONE
	handle.pressed.connect(submit)
	col.add_child(handle)
	hint = Label.new()
	hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	hint.add_theme_font_override("font", S.serif())
	hint.add_theme_font_size_override("font_size", 16)
	hint.add_theme_color_override("font_color", S.TEXT_DIM)
	col.add_child(hint)


func open_for(c, n: int) -> void:
	container = c
	for w in wheels:
		(w[0] as Control).queue_free()
	wheels.clear()
	digits.clear()
	for i in n:
		digits.append(0)
		wheels.append(_wheel(i))
	sel = 0
	tries = 0
	visible = true
	open_ms = Time.get_ticks_msec()
	get_tree().paused = true
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	var pad := false
	var m = get_tree().current_scene
	if m != null and m.get("hud") != null:
		pad = m.hud.using_pad
	hint.text = "D-pad: choose and turn   ·   A: try   ·   B: back" if pad else "Arrows / WASD or click the wheels   ·   0-9 type   ·   Enter: try   ·   Esc: back"
	_refresh()


func _wheel(i: int) -> Array:
	var p := Panel.new()
	p.custom_minimum_size = Vector2(78, 150)
	p.mouse_filter = Control.MOUSE_FILTER_STOP
	p.gui_input.connect(_wheel_input.bind(i))
	row.add_child(p)
	var up := _num(18, Vector2(0, 8))
	var mid := _num(54, Vector2(0, 42))
	var dn := _num(18, Vector2(0, 112))
	for l in [up, mid, dn]:
		p.add_child(l)
	return [p, up, mid, dn]


func _num(size: int, at: Vector2) -> Label:
	var l := Label.new()
	l.position = at
	l.size = Vector2(78, size + 12)
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.add_theme_font_override("font", S.serif_bold())
	l.add_theme_font_size_override("font_size", size)
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return l


func _refresh() -> void:
	for i in wheels.size():
		var w: Array = wheels[i]
		var on := i == sel
		(w[0] as Panel).add_theme_stylebox_override("panel", S.box(Color(0.16, 0.12, 0.07) if on else Color(0.1, 0.085, 0.06), BRASS if on else BRASS * Color(1, 1, 1, 0.35), 2 if on else 1, 8))
		(w[1] as Label).text = "▲  %d" % ((digits[i] + 1) % 10)
		(w[2] as Label).text = str(digits[i])
		(w[3] as Label).text = "%d  ▼" % ((digits[i] + 9) % 10)
		(w[1] as Label).add_theme_color_override("font_color", BRASS * Color(1, 1, 1, 0.45))
		(w[3] as Label).add_theme_color_override("font_color", BRASS * Color(1, 1, 1, 0.45))
		(w[2] as Label).add_theme_color_override("font_color", BRASS if on else BRASS * Color(0.85, 0.85, 0.85))


func code() -> String:
	var s := ""
	for d in digits:
		s += str(d)
	return s


## Set the wheels directly (tests, and typing).
func set_code(s: String) -> void:
	for i in mini(s.length(), digits.size()):
		digits[i] = int(s[i])
	_refresh()


func turn(delta: int) -> void:
	digits[sel] = (digits[sel] + delta + 10) % 10
	Audio.play("ui_hover", -14.0, 0.15) # AUDIO HOOK: a detent clicks
	_refresh()


func pick(delta: int) -> void:
	sel = clampi(sel + delta, 0, digits.size() - 1)
	_refresh()


func submit() -> void:
	if not visible:
		return
	var s := searchables()
	if s != null and container != null and s.try_code(container, code()):
		Audio.play("manhole_clank", -10.0, 0.1) # AUDIO HOOK: the bolts draw back
		var c = container
		close()
		solved.emit(c, code())
	else:
		tries += 1
		shake_t = 0.35
		Audio.play("ui_click", -4.0, 0.2) # AUDIO HOOK: it won't turn


func searchables():
	return get_parent()


func close() -> void:
	if not visible:
		return
	visible = false
	get_tree().paused = false
	S.recapture_mouse()
	var m = get_tree().current_scene
	if m != null and m.get("player") != null:
		m.player.block_attack()


func _process(delta: float) -> void:
	if not visible:
		return
	if shake_t > 0.0:
		shake_t = maxf(shake_t - delta, 0.0)
		plate.position.x = sin(shake_t * 80.0) * 10.0 * shake_t / 0.35
	# the left stick picks and turns (with a repeat)
	_stick_t -= delta
	var v := Vector2(Input.get_joy_axis(0, JOY_AXIS_LEFT_X), Input.get_joy_axis(0, JOY_AXIS_LEFT_Y)) if Input.get_connected_joypads().size() > 0 else Vector2.ZERO
	if v.length() > 0.6 and _stick_t <= 0.0:
		_stick_t = 0.22
		if absf(v.x) > absf(v.y):
			pick(1 if v.x > 0.0 else -1)
		else:
			turn(1 if v.y < 0.0 else -1)
	elif v.length() < 0.3:
		_stick_t = 0.0


func _wheel_input(event: InputEvent, i: int) -> void:
	if not visible:
		return
	if event is InputEventMouseButton and event.pressed:
		sel = i
		var mb := event as InputEventMouseButton
		if mb.button_index == MOUSE_BUTTON_WHEEL_UP:
			turn(1)
		elif mb.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			turn(-1)
		elif mb.button_index == MOUSE_BUTTON_LEFT:
			turn(1 if mb.position.y < 75.0 else -1)
		get_viewport().set_input_as_handled()


func _input(event: InputEvent) -> void:
	if not visible:
		return
	if Time.get_ticks_msec() - open_ms < 200:
		if not event is InputEventMouseMotion:
			get_viewport().set_input_as_handled()
		return
	if event is InputEventKey and event.pressed:
		var k := (event as InputEventKey).physical_keycode
		var handled := true
		if k >= KEY_0 and k <= KEY_9:
			digits[sel] = k - KEY_0
			_refresh()
			pick(1)
		elif k >= KEY_KP_0 and k <= KEY_KP_9:
			digits[sel] = k - KEY_KP_0
			_refresh()
			pick(1)
		elif k in [KEY_A, KEY_LEFT]:
			pick(-1)
		elif k in [KEY_D, KEY_RIGHT]:
			pick(1)
		elif k in [KEY_W, KEY_UP]:
			turn(1)
		elif k in [KEY_S, KEY_DOWN]:
			turn(-1)
		elif k in [KEY_ENTER, KEY_KP_ENTER, KEY_E, KEY_SPACE]:
			submit()
		elif k in [KEY_ESCAPE, KEY_TAB, KEY_BACKSPACE]:
			close()
		else:
			handled = false
		if handled:
			get_viewport().set_input_as_handled()
		return
	if event is InputEventJoypadButton and event.pressed:
		match (event as InputEventJoypadButton).button_index:
			JOY_BUTTON_DPAD_LEFT:
				pick(-1)
			JOY_BUTTON_DPAD_RIGHT:
				pick(1)
			JOY_BUTTON_DPAD_UP:
				turn(1)
			JOY_BUTTON_DPAD_DOWN:
				turn(-1)
			JOY_BUTTON_A, JOY_BUTTON_Y:
				submit()
			JOY_BUTTON_B, JOY_BUTTON_START:
				close()
		get_viewport().set_input_as_handled()
		return
	if event is InputEventJoypadMotion:
		get_viewport().set_input_as_handled() # the stick is read in _process
