extends RefCounted
## Button glyphs (round 5, Group O / U3): Xbox and PlayStation pad icons and keyboard keycaps,
## drawn as simple vector shapes and letters straight onto any CanvasItem (no textures, no logos).
##
## Prompts and hints write their buttons in brackets, Xbox-named for the pad: "[E] open",
## "[Y]  BITE", "[LB]/[RB] quick-use", "[D-up] Weapon Art". `draw_text()` lays such a line out,
## replacing every bracket token with its glyph in the current style:
##  - "kb":   every token is a keycap (or a mouse for LMB / RMB / MMB)
##  - "xbox": pad tokens are Xbox buttons (A / B / X / Y, LB / RB / LT / RT, LS / RS, View / Menu)
##  - "ps":   pad tokens are PlayStation buttons (Cross / Circle / Square / Triangle, L1 / R1 / L2 / R2)
## The style follows the last input device (settings.gd feeds `note_event()` from its _input), with
## the Options override "Button icons: Auto / Xbox / PlayStation / Keyboard" (Settings.button_icons).

const PAD_TOKENS := ["A", "B", "X", "Y", "LB", "RB", "LT", "RT", "L3", "R3", "LS", "RS", "BACK", "START",
	"VIEW", "MENU", "D-PAD", "D-UP", "D-DOWN", "D-LEFT", "D-RIGHT", "SELECT", "SHARE", "OPTIONS", "TOUCHPAD"]

static var last_pad := false # the last input came from a pad
static var pad_kind := "xbox" # "xbox" / "ps": from the last pad's name
static var revision := 0 # bumps whenever the style changes, so labels know to redraw
static var _style := ""


## "kb", "xbox" or "ps".
static func style() -> String:
	var mode := int(_setting())
	match mode:
		1: return "xbox"
		2: return "ps"
		3: return "kb"
	if last_pad:
		return pad_kind
	return "kb"


## True when prompts should name pad buttons (hud.using_pad follows this).
static func pad_icons() -> bool:
	return style() != "kb"


static func _setting() -> int:
	var st = Engine.get_main_loop().root.get_node_or_null("/root/Settings") if Engine.get_main_loop() != null else null
	if st != null:
		return int(st.get("button_icons"))
	return 0


## The pad family from its SDL / browser name.
static func kind_for_name(n: String) -> String:
	var s := n.to_lower()
	for k in ["playstation", "dualshock", "dualsense", "ps3", "ps4", "ps5", "sony", "wireless controller"]:
		if s.contains(k):
			return "ps"
	return "xbox" # Xbox, Steam Deck, Switch Pro and unknown pads read best with A / B / X / Y


## Feed every input event here (settings.gd does, for the whole game).
static func note_event(event: InputEvent) -> void:
	var pad := event is InputEventJoypadButton or (event is InputEventJoypadMotion and absf((event as InputEventJoypadMotion).axis_value) > 0.5)
	var kbm := event is InputEventKey or event is InputEventMouseButton or (event is InputEventMouseMotion and (event as InputEventMouseMotion).relative.length() > 6.0)
	if pad:
		var k := kind_for_name(Input.get_joy_name(event.device)) if event.device >= 0 else pad_kind
		if not last_pad or k != pad_kind:
			last_pad = true
			pad_kind = k
	elif kbm and last_pad:
		last_pad = false
	refresh()


## Recompute the style (after an event or a settings change); bumps `revision` when it changed.
static func refresh() -> void:
	var s := style()
	if s != _style:
		_style = s
		revision += 1


static func is_pad_token(t: String) -> bool:
	return t.to_upper() in PAD_TOKENS


# ---------------------------------------------------------------- text with glyphs
## Splits "a [E] b" into ["a ", {"g": "E"}, " b"].
static func parse(text: String) -> Array:
	var out: Array = []
	var i := 0
	while i < text.length():
		var o := text.find("[", i)
		if o < 0:
			out.append(text.substr(i))
			break
		var c := text.find("]", o + 1)
		if c < 0 or c - o > 18:
			out.append(text.substr(i, o + 1 - i))
			i = o + 1
			continue
		if o > i:
			out.append(text.substr(i, o - i))
		out.append({"g": text.substr(o + 1, c - o - 1)})
		i = c + 1
	return out


## Width of a line with glyphs, at this font size.
static func line_width(font: Font, text: String, size: int, st := "") -> float:
	var w := 0.0
	for part in parse(text):
		if part is Dictionary:
			w += glyph_width(font, part.g, size, st) + 4.0
		else:
			w += font.get_string_size(part, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x
	return w


## Draws one line (no newlines) starting at `pos` (left, baseline). Returns the width used.
static func draw_text(ci, font: Font, pos: Vector2, text: String, size: int, col: Color, outline := 0, st := "") -> float:
	var x := pos.x
	for part in parse(text):
		if part is Dictionary:
			var gw := glyph_width(font, part.g, size, st)
			draw_glyph(ci, font, Vector2(x + 2.0 + gw * 0.5, pos.y - size * 0.36), part.g, size * 1.25, st, col.a)
			x += gw + 4.0
		else:
			if outline > 0:
				ci.draw_string_outline(font, Vector2(x, pos.y), part, HORIZONTAL_ALIGNMENT_LEFT, -1, size, outline, Color(0, 0, 0, 0.9 * col.a))
			ci.draw_string(font, Vector2(x, pos.y), part, HORIZONTAL_ALIGNMENT_LEFT, -1, size, col)
			x += font.get_string_size(part, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x
	return x - pos.x


# ---------------------------------------------------------------- one glyph
## How a token draws in a style: [shape, label].
static func resolve(token: String, st := "") -> Array:
	if st == "":
		st = style()
	var t := token.to_upper().strip_edges()
	if st != "kb" and is_pad_token(t):
		var ps := st == "ps"
		match t:
			"A": return ["face", "cross" if ps else "A"]
			"B": return ["face", "circle" if ps else "B"]
			"X": return ["face", "square" if ps else "X"]
			"Y": return ["face", "triangle" if ps else "Y"]
			"LB": return ["bumper", "L1" if ps else "LB"]
			"RB": return ["bumper", "R1" if ps else "RB"]
			"LT": return ["trigger", "L2" if ps else "LT"]
			"RT": return ["trigger", "R2" if ps else "RT"]
			"L3": return ["stick", "L3"]
			"R3": return ["stick", "R3"]
			"LS": return ["stick", "L"]
			"RS": return ["stick", "R"]
			"BACK", "VIEW", "SELECT", "SHARE": return ["system", "share" if ps else "view"]
			"START", "MENU", "OPTIONS": return ["system", "options" if ps else "menu"]
			"TOUCHPAD": return ["system", "touchpad" if ps else "view"]
			"D-PAD": return ["dpad", ""]
			"D-UP": return ["dpad", "up"]
			"D-DOWN": return ["dpad", "down"]
			"D-LEFT": return ["dpad", "left"]
			"D-RIGHT": return ["dpad", "right"]
	match t:
		"LMB": return ["mouse", "left"]
		"RMB": return ["mouse", "right"]
		"MMB": return ["mouse", "middle"]
		"MOUSE": return ["mouse", ""]
		"D-UP", "D-DOWN", "D-LEFT", "D-RIGHT", "D-PAD": return ["key", t.substr(2) if t != "D-PAD" else "D-PAD"]
	return ["key", token.strip_edges()]


static func glyph_width(font: Font, token: String, size: int, st := "") -> float:
	var r := resolve(token, st)
	var h := size * 1.25
	match r[0]:
		"face", "stick", "dpad", "mouse":
			return h
		"bumper", "trigger":
			return h * 1.35
		"system":
			return h * (1.4 if r[1] == "touchpad" else 1.0)
	var tw := font.get_string_size(r[1], HORIZONTAL_ALIGNMENT_LEFT, -1, int(size * 0.72)).x
	return maxf(h, tw + h * 0.55)


const XBOX_COL := {"A": Color(0.42, 0.78, 0.25), "B": Color(0.9, 0.25, 0.22), "X": Color(0.25, 0.55, 0.95), "Y": Color(0.95, 0.78, 0.2)}
const PS_COL := {"cross": Color(0.5, 0.65, 0.95), "circle": Color(0.95, 0.38, 0.4), "square": Color(0.88, 0.5, 0.8), "triangle": Color(0.3, 0.8, 0.7)}
const BODY := Color(0.07, 0.065, 0.07)
const RIM := Color(0.86, 0.82, 0.76)


## Draws one glyph centred on `c`, `h` pixels tall.
static func draw_glyph(ci, font: Font, c: Vector2, token: String, h: float, st := "", alpha := 1.0) -> void:
	var r := resolve(token, st)
	var shape: String = r[0]
	var lab: String = r[1]
	var rim := Color(RIM, alpha)
	var body := Color(BODY, 0.92 * alpha)
	var rad := h * 0.5
	match shape:
		"face":
			ci.draw_circle(c, rad, body)
			ci.draw_arc(c, rad - 0.75, 0, TAU, 28, rim, 1.5, true)
			var s := rad * 0.48
			match lab:
				"cross":
					var col := Color(PS_COL.cross, alpha)
					ci.draw_line(c + Vector2(-s, -s), c + Vector2(s, s), col, maxf(h * 0.11, 1.6), true)
					ci.draw_line(c + Vector2(s, -s), c + Vector2(-s, s), col, maxf(h * 0.11, 1.6), true)
				"circle":
					ci.draw_arc(c, s * 1.05, 0, TAU, 24, Color(PS_COL.circle, alpha), maxf(h * 0.1, 1.5), true)
				"square":
					var col2 := Color(PS_COL.square, alpha)
					ci.draw_rect(Rect2(c - Vector2(s, s) * 0.95, Vector2(s, s) * 1.9), col2, false, maxf(h * 0.1, 1.5))
				"triangle":
					var col3 := Color(PS_COL.triangle, alpha)
					var tri := PackedVector2Array([c + Vector2(0, -s * 1.1), c + Vector2(s * 1.05, s * 0.75), c + Vector2(-s * 1.05, s * 0.75), c + Vector2(0, -s * 1.1)])
					ci.draw_polyline(tri, col3, maxf(h * 0.1, 1.5), true)
				_:
					_centre_text(ci, font, c, lab, int(h * 0.62), Color(XBOX_COL.get(lab, Color.WHITE), alpha))
		"bumper":
			var w := h * 1.35
			var rr := Rect2(c - Vector2(w * 0.5, h * 0.36), Vector2(w, h * 0.72))
			_round_rect(ci, rr, h * 0.3, body, rim)
			_centre_text(ci, font, c, lab, int(h * 0.48), rim)
		"trigger":
			var w2 := h * 1.2
			var pts := PackedVector2Array([c + Vector2(-w2 * 0.5, h * 0.45), c + Vector2(-w2 * 0.5, -h * 0.1), c + Vector2(-w2 * 0.3, -h * 0.45),
				c + Vector2(w2 * 0.3, -h * 0.45), c + Vector2(w2 * 0.5, -h * 0.1), c + Vector2(w2 * 0.5, h * 0.45)])
			ci.draw_colored_polygon(pts, body)
			pts.append(pts[0])
			ci.draw_polyline(pts, rim, 1.5, true)
			_centre_text(ci, font, c + Vector2(0, h * 0.04), lab, int(h * 0.48), rim)
		"stick":
			ci.draw_circle(c, rad, body)
			ci.draw_arc(c, rad - 0.75, 0, TAU, 28, rim, 1.5, true)
			ci.draw_arc(c, rad * 0.62, 0, TAU, 24, Color(rim, 0.55 * alpha), 1.2, true)
			_centre_text(ci, font, c, lab, int(h * (0.42 if lab.length() > 1 else 0.55)), rim)
			if lab.length() > 1: # a click: a small press arrow under the stick
				ci.draw_colored_polygon(PackedVector2Array([c + Vector2(-3, rad + 1), c + Vector2(3, rad + 1), c + Vector2(0, rad + 4)]), rim)
		"dpad":
			var a := h * 0.18
			var l := h * 0.48
			var cross := [Rect2(c + Vector2(-a, -l), Vector2(a * 2, l * 2)), Rect2(c + Vector2(-l, -a), Vector2(l * 2, a * 2))]
			for rc in cross:
				ci.draw_rect((rc as Rect2).grow(1.2), rim)
			for rc in cross:
				ci.draw_rect(rc, body)
			var hi := Color(1.0, 0.92, 0.75, alpha)
			match lab:
				"up": ci.draw_rect(Rect2(c + Vector2(-a, -l), Vector2(a * 2, l - a)), hi)
				"down": ci.draw_rect(Rect2(c + Vector2(-a, a), Vector2(a * 2, l - a)), hi)
				"left": ci.draw_rect(Rect2(c + Vector2(-l, -a), Vector2(l - a, a * 2)), hi)
				"right": ci.draw_rect(Rect2(c + Vector2(a, -a), Vector2(l - a, a * 2)), hi)
		"system":
			if lab == "touchpad":
				_round_rect(ci, Rect2(c - Vector2(h * 0.7, h * 0.36), Vector2(h * 1.4, h * 0.72)), h * 0.12, body, rim)
				return
			ci.draw_circle(c, rad * 0.86, body)
			ci.draw_arc(c, rad * 0.86 - 0.75, 0, TAU, 24, rim, 1.4, true)
			var q := rad * 0.36
			match lab:
				"view": # two overlapping windows
					ci.draw_rect(Rect2(c + Vector2(-q, -q * 0.9), Vector2(q * 1.3, q * 1.1)), rim, false, 1.2)
					ci.draw_rect(Rect2(c + Vector2(-q * 0.3, -q * 0.2), Vector2(q * 1.3, q * 1.1)), rim, false, 1.2)
				"menu", "options": # three bars
					for k in 3:
						ci.draw_line(c + Vector2(-q, (k - 1) * q * 0.7), c + Vector2(q, (k - 1) * q * 0.7), rim, 1.4)
				"share": # three short uprights
					for k in 3:
						ci.draw_line(c + Vector2((k - 1) * q * 0.7, -q), c + Vector2((k - 1) * q * 0.7, q), rim, 1.4)
		"mouse":
			var mw := h * 0.62
			var mr := Rect2(c - Vector2(mw * 0.5, h * 0.5), Vector2(mw, h))
			_round_rect(ci, mr, mw * 0.45, body, rim)
			var hi2 := Color(0.95, 0.25, 0.22, alpha)
			match lab:
				"left": ci.draw_rect(Rect2(mr.position + Vector2(2.5, 3.0), Vector2(mw * 0.5 - 3.5, h * 0.36)), hi2)
				"right": ci.draw_rect(Rect2(mr.position + Vector2(mw * 0.5 + 1.0, 3.0), Vector2(mw * 0.5 - 3.5, h * 0.36)), hi2)
				"middle": ci.draw_rect(Rect2(c + Vector2(-1.5, -h * 0.36), Vector2(3, h * 0.24)), hi2)
			ci.draw_line(c + Vector2(0, -h * 0.5 + 2), c + Vector2(0, -h * 0.08), rim, 1.0)
			ci.draw_line(c + Vector2(-mw * 0.5 + 2, -h * 0.08), c + Vector2(mw * 0.5 - 2, -h * 0.08), rim, 1.0)
		_: # a keycap
			var fs := int(h * 0.58)
			var tw := font.get_string_size(lab, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
			var kw := maxf(h, tw + h * 0.55)
			var kr := Rect2(c - Vector2(kw * 0.5, h * 0.5), Vector2(kw, h))
			_round_rect(ci, kr, h * 0.16, body, rim)
			ci.draw_line(kr.position + Vector2(3, h - 2.5), kr.end - Vector2(3, 2.5), Color(rim, 0.4 * alpha), 1.0)
			_centre_text(ci, font, c + Vector2(0, -1), lab, fs, rim)


static func _centre_text(ci, font: Font, c: Vector2, t: String, fs: int, col: Color) -> void:
	var sz := font.get_string_size(t, HORIZONTAL_ALIGNMENT_LEFT, -1, fs)
	var asc := font.get_ascent(fs)
	var desc := font.get_descent(fs)
	ci.draw_string(font, Vector2(c.x - sz.x * 0.5, c.y + (asc - desc) * 0.5), t, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, col)


static var _boxes := {}


static func _round_rect(ci, r: Rect2, rad: float, fill: Color, line: Color) -> void:
	var key := "%s%s%d" % [fill.to_html(), line.to_html(), int(rad)]
	var sb: StyleBoxFlat = _boxes.get(key)
	if sb == null:
		sb = StyleBoxFlat.new()
		sb.bg_color = fill
		sb.border_color = line
		sb.set_border_width_all(1)
		sb.set_corner_radius_all(int(rad))
		sb.anti_aliasing = true
		if _boxes.size() > 64:
			_boxes.clear()
		_boxes[key] = sb
	ci.draw_style_box(sb, r)


# ---------------------------------------------------------------- batched drawing
## PHONE FPS 4: a recorder with the CanvasItem draw calls the glyph code uses. A line of glyphs drawn
## straight onto a CanvasItem alternated shapes, outline text and text (each a different texture or
## primitive), so every token broke the 2D batch: the key-hint strip alone was ~100 draw calls.
## Recorded here and flushed in layers (fills, strokes, text outlines, text by size), the same
## picture takes a handful. Order within a layer is kept, so overlapping shapes stack as before.
class Batch extends RefCounted:
	var fills: Array = []
	var textures: Array = []
	var strokes: Array = []
	var outlines: Array = []
	var texts := {} # font size -> [calls]
	# MOBILE MODE: rounded keycaps drawn square (a rect batches with its neighbours, a polygon doesn't)
	var square: bool = load("res://scripts/mobile_mode.gd").on()

	func draw_rect(r: Rect2, c: Color, filled := true, width := -1.0, aa := false) -> void:
		(fills if filled else strokes).append(["draw_rect", [r, c, filled, width, aa]])

	func draw_circle(p: Vector2, rad: float, c: Color) -> void:
		fills.append(["draw_circle", [p, rad, c]])

	func draw_colored_polygon(pts: PackedVector2Array, c: Color) -> void:
		fills.append(["draw_colored_polygon", [pts, c]])

	func draw_style_box(sb: StyleBox, r: Rect2) -> void:
		var flat := sb as StyleBoxFlat
		if flat != null and square:
			# a rounded, anti-aliased box is a polygon: its own draw call each. Square rects batch.
			fills.append(["draw_rect", [r, flat.bg_color, true, -1.0, false]])
			var w := float(flat.border_width_top)
			if w > 0.0 and flat.border_color.a > 0.0:
				var bc := flat.border_color
				fills.append(["draw_rect", [Rect2(r.position, Vector2(r.size.x, w)), bc, true, -1.0, false]])
				fills.append(["draw_rect", [Rect2(r.position + Vector2(0, r.size.y - w), Vector2(r.size.x, w)), bc, true, -1.0, false]])
				fills.append(["draw_rect", [Rect2(r.position + Vector2(0, w), Vector2(w, r.size.y - 2.0 * w)), bc, true, -1.0, false]])
				fills.append(["draw_rect", [Rect2(r.position + Vector2(r.size.x - w, w), Vector2(w, r.size.y - 2.0 * w)), bc, true, -1.0, false]])
			return
		fills.append(["draw_style_box", [sb, r]])

	func draw_texture_rect(tex: Texture2D, r: Rect2, tile: bool, mod := Color.WHITE, transpose := false) -> void:
		textures.append(["draw_texture_rect", [tex, r, tile, mod, transpose]])

	func draw_line(a: Vector2, b: Vector2, c: Color, width := -1.0, aa := false) -> void:
		strokes.append(["draw_line", [a, b, c, width, aa]])

	func draw_arc(p: Vector2, rad: float, a0: float, a1: float, n: int, c: Color, width := -1.0, aa := false) -> void:
		strokes.append(["draw_arc", [p, rad, a0, a1, n, c, width, aa]])

	func draw_polyline(pts: PackedVector2Array, c: Color, width := -1.0, aa := false) -> void:
		strokes.append(["draw_polyline", [pts, c, width, aa]])

	func draw_string_outline(font: Font, pos: Vector2, t: String, al: int, w: float, fs: int, size: int, c: Color) -> void:
		outlines.append(["draw_string_outline", [font, pos, t, al, w, fs, size, c]])

	func draw_string(font: Font, pos: Vector2, t: String, al: int, w: float, fs: int, c: Color) -> void:
		if not texts.has(fs):
			texts[fs] = []
		texts[fs].append(["draw_string", [font, pos, t, al, w, fs, c]])

	func flush(ci: CanvasItem) -> void:
		for list in [fills, textures, strokes, outlines]:
			for cmd in list:
				ci.callv(cmd[0], cmd[1])
		for fs in texts:
			for cmd in texts[fs]:
				ci.callv(cmd[0], cmd[1])
		fills.clear()
		textures.clear()
		strokes.clear()
		outlines.clear()
		texts.clear()
