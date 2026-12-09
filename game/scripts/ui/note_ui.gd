extends CanvasLayer
## A readable note (world/searchable.gd): a sheet of aged paper in the middle of the screen, serif
## ink, a torn edge and a coffee ring, the world paused behind it. Any of E / Esc / Enter / Space,
## pad A / B / Y or a click puts it away. No captions beyond the note's own title.

const S = preload("res://scripts/ui/ui_style.gd")

const PAPER_SHADER := """
shader_type canvas_item;
// Aged paper: warm fibres, foxing spots, a darker edge, a coffee ring, ruled lines faint under the ink.
uniform vec4 base : source_color = vec4(0.86, 0.8, 0.66, 1.0);
float h(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453); }
float n(vec2 p) {
	vec2 i = floor(p); vec2 f = fract(p); f = f * f * (3.0 - 2.0 * f);
	return mix(mix(h(i), h(i + vec2(1, 0)), f.x), mix(h(i + vec2(0, 1)), h(i + vec2(1, 1)), f.x), f.y);
}
void fragment() {
	vec2 uv = UV;
	float fib = n(uv * vec2(260.0, 40.0)) * 0.05 + n(uv * 18.0) * 0.08;
	vec3 c = base.rgb * (0.92 + fib);
	// foxing
	float fx = smoothstep(0.82, 0.95, n(uv * 9.0 + 3.1));
	c = mix(c, c * vec3(0.78, 0.62, 0.45), fx * 0.5);
	// the edges brown and the torn top edge
	vec2 e = min(uv, 1.0 - uv);
	float edge = smoothstep(0.0, 0.07, min(e.x, e.y));
	c *= mix(0.62, 1.0, edge);
	float tear = 0.012 + 0.012 * n(vec2(uv.x * 40.0, 0.0));
	if (uv.y < tear) { discard; }
	// a coffee ring
	float r = length((uv - vec2(0.78, 0.82)) * vec2(1.0, 1.35));
	c = mix(c, c * vec3(0.7, 0.52, 0.36), smoothstep(0.012, 0.0, abs(r - 0.11)) * 0.45);
	// faint rules
	float rule = smoothstep(0.0015, 0.0, abs(fract(uv.y * 22.0) - 0.5) / 22.0) * step(0.14, uv.y);
	c = mix(c, vec3(0.45, 0.55, 0.7), rule * 0.12);
	COLOR = vec4(c, 1.0);
}
"""

var backdrop: ColorRect
var sheet: Control
var title_label: Label
var body_label: Label
var open_ms := 0


func _ready() -> void:
	layer = 60
	process_mode = Node.PROCESS_MODE_ALWAYS
	visible = false
	backdrop = ColorRect.new()
	backdrop.color = Color(0, 0, 0, 0.62)
	backdrop.set_anchors_preset(Control.PRESET_FULL_RECT)
	backdrop.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(backdrop)
	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(center)
	sheet = Control.new()
	sheet.custom_minimum_size = Vector2(520, 640)
	sheet.rotation = deg_to_rad(-1.2)
	sheet.pivot_offset = Vector2(260, 320)
	center.add_child(sheet)
	var shadow := ColorRect.new()
	shadow.color = Color(0, 0, 0, 0.45)
	shadow.position = Vector2(10, 12)
	shadow.size = Vector2(520, 640)
	sheet.add_child(shadow)
	var paper := ColorRect.new()
	paper.size = Vector2(520, 640)
	var sm := ShaderMaterial.new()
	var sh := Shader.new()
	sh.code = PAPER_SHADER
	sm.shader = sh
	paper.material = sm
	sheet.add_child(paper)
	var ink := Color(0.13, 0.09, 0.08)
	title_label = Label.new()
	title_label.position = Vector2(46, 46)
	title_label.size = Vector2(428, 50)
	title_label.add_theme_font_override("font", S.serif_bold())
	title_label.add_theme_font_size_override("font_size", 30)
	title_label.add_theme_color_override("font_color", ink)
	sheet.add_child(title_label)
	body_label = Label.new()
	body_label.position = Vector2(46, 104)
	body_label.size = Vector2(428, 500)
	body_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	body_label.add_theme_font_override("font", S.serif())
	body_label.add_theme_font_size_override("font_size", 22)
	body_label.add_theme_color_override("font_color", ink * Color(1, 1, 1, 0.92))
	body_label.add_theme_constant_override("line_spacing", 2)
	sheet.add_child(body_label)
	get_viewport().size_changed.connect(_fit)
	_fit()


## Keep the sheet inside small windows (phones, a docked browser).
func _fit() -> void:
	if sheet == null:
		return
	var vs := get_viewport().get_visible_rect().size
	var k := clampf(minf(vs.x / 600.0, vs.y / 720.0), 0.45, 1.25)
	sheet.scale = Vector2.ONE * k


func show_note(title: String, body: String) -> void:
	title_label.text = title
	body_label.text = body
	visible = true
	open_ms = Time.get_ticks_msec()
	get_tree().paused = true
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE


func close() -> void:
	if not visible:
		return
	visible = false
	get_tree().paused = false
	S.recapture_mouse()
	var m = get_tree().current_scene
	if m != null and m.get("player") != null:
		m.player.block_attack()


func _input(event: InputEvent) -> void:
	if not visible:
		return
	if Time.get_ticks_msec() - open_ms < 250:
		get_viewport().set_input_as_handled()
		return
	var done := event.is_action_pressed("ui_cancel") or event.is_action_pressed("interact") or event.is_action_pressed("ui_accept") \
		or event.is_action_pressed("jump") or event.is_action_pressed("inventory")
	if event is InputEventMouseButton and event.pressed:
		done = true
	if event is InputEventJoypadButton and event.pressed and event.button_index in [JOY_BUTTON_A, JOY_BUTTON_B, JOY_BUTTON_Y]:
		done = true
	if done:
		get_viewport().set_input_as_handled()
		close()
