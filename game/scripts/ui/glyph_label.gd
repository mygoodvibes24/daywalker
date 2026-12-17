extends Control
## A label that draws its bracket tokens as button glyphs (ui/glyphs.gd): "[E]  OPEN THE CRATE",
## "[LB]/[RB] quick-use". Multi-line text, left / centre / right aligned inside its rect. Redraws only
## when the text or the glyph style changes. `style` forces "kb" or a pad family ("pad" = the last
## pad's family); empty follows the player's last input.

const Glyphs = preload("res://scripts/ui/glyphs.gd")

var text := "":
	set(v):
		if v != text:
			text = v
			_fit()
			queue_redraw()
var font_size := 18
var color := Color(1, 1, 1)
var outline := 5
var align := HORIZONTAL_ALIGNMENT_LEFT
var valign := VERTICAL_ALIGNMENT_CENTER
var style := ""
var font: Font
var line_gap := 1.45
var _rev := -1
var source: Label # attach(): mirrors this label's text, drawn with glyphs over it


## Draws an existing Label's bracket tokens as glyphs: the label keeps its layout but its own text
## goes transparent, and this overlay (a child) mirrors the text every frame. Returns the overlay.
static func attach(l: Label, st := "") -> Control:
	var g = load("res://scripts/ui/glyph_label.gd").new()
	g.source = l
	g.style = st
	g.font = l.get_theme_font("font")
	g.font_size = l.get_theme_font_size("font_size")
	g.color = l.get_theme_color("font_color")
	g.outline = mini(l.get_theme_constant("outline_size"), 4)
	g.align = l.horizontal_alignment
	g.set_anchors_preset(Control.PRESET_FULL_RECT)
	l.add_theme_color_override("font_color", Color(0, 0, 0, 0))
	l.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0))
	l.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0))
	l.add_child(g)
	return g


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE


func _ready() -> void:
	if font == null:
		font = ThemeDB.fallback_font
	_fit()


func _style() -> String:
	if style == "pad": # a controller column: the forced family, else the last pad's
		var st := Glyphs.style()
		return st if st != "kb" else Glyphs.pad_kind
	return style


func _process(_d: float) -> void:
	if source != null and source.text != text:
		text = source.text
	if Glyphs.revision != _rev:
		_rev = Glyphs.revision
		_fit()
		queue_redraw()


## The minimum size containers lay this out at.
func _fit() -> void:
	if font == null:
		return
	var w := 0.0
	var lines := text.split("\n")
	for l in lines:
		w = maxf(w, Glyphs.line_width(font, l, font_size, _style()))
	if source != null:
		return # an overlay: the label it covers does the layout
	custom_minimum_size = Vector2(ceilf(w), ceilf(lines.size() * font_size * line_gap)) if text != "" else Vector2.ZERO


func _draw() -> void:
	if text == "" or font == null:
		return
	var lines := text.split("\n")
	var lh := font_size * line_gap
	var total := lines.size() * lh
	var y0 := 0.0
	match valign:
		VERTICAL_ALIGNMENT_CENTER: y0 = (size.y - total) * 0.5
		VERTICAL_ALIGNMENT_BOTTOM: y0 = size.y - total
	var st := _style()
	var batch := Glyphs.Batch.new() # drawn in layers: a few 2D batches, not several per token
	for i in lines.size():
		var w := Glyphs.line_width(font, lines[i], font_size, st)
		var x := 0.0
		match align:
			HORIZONTAL_ALIGNMENT_CENTER: x = (size.x - w) * 0.5
			HORIZONTAL_ALIGNMENT_RIGHT: x = size.x - w
		var base := y0 + i * lh + lh * 0.5 + font_size * 0.36
		Glyphs.draw_text(batch, font, Vector2(x, base), lines[i], font_size, color, outline, st)
	batch.flush(self)
