extends CanvasLayer
## The Hunt map (M / pad Back): Port Vesper drawn from city.gd's layout data — building
## footprints, the plaza — with every POI (cleared ones struck through), the Red Curfew now
## and where it closes next, tonight's arena, the Lost Tithe and Sol's arrow.
## It doesn't pause: the night keeps coming while you read it.
##
## Frame budget (QA3 #8: the map was the most expensive frame, 341-542 draws): the map is opaque
## and the 3D world behind it isn't rendered at all while it is open (viewport disable_3d), and
## everything that rarely changes (the frame, the legend, the districts, lots, landmarks, POIs
## and micro-POIs) is baked once into a texture; only the Curfew, the Lost Tithe, Sol's arrow and
## the title are drawn live.
##
## Round 5 (Group O / U4): an aged parchment map. The sheet is a generated paper texture (noise
## blotches, a burnt edge), streets and trails are ink lines, footprints a sepia wash, districts named
## in the house serif, the landmarks you steer by (manor, subway stations, the club, the night-watch
## office, the clock tower, the Undercroft) as small ink drawings, a compass rose, and a fog of war
## over the parts of the city Sol hasn't walked yet this Hunt (a 48x48 mask, one texture draw).

const Icons = preload("res://scripts/ui/poi_icons.gd")
const S = preload("res://scripts/ui/ui_style.gd")
const Glyphs = preload("res://scripts/ui/glyphs.gd")
const CityScript = preload("res://scripts/city.gd")
const MapLayout = preload("res://scripts/map/map_layout.gd")
const WORLD := MapLayout.HALF # half-extent shown (MAP HOOK: the large map's bounds)

var director: HuntDirector
var main: Main
var panel: Control
var frame: Control # clips the map drawing to its square
var canvas: Control # the map itself
var deco: Control # the live title
var font: Font
var bake_vp: SubViewport # the static layer, rendered once per change
var bake_deco: Control # frame + legend, drawn into bake_vp
var bake_map: Control # districts, lots, landmarks, POIs, drawn into bake_vp
var baked: TextureRect
var _bake_key := ""
var bakes := 0 # smoke test: how often the static layer was re-rendered
var world_hidden := false # smoke test: the 3D world is off while the map is up
var live_draw_us := 0 # smoke test: the last live-layer draw, microseconds
var bake_draw_us := 0 # smoke test: the last static-layer draw, microseconds
var spaced: FontVariation # the serif, letter-spaced, for district names
var fog_img: Image # 48x48: alpha = unexplored
var fog_tex: ImageTexture
var _fog_dirty := false
var _fog_t := 0.0
static var _paper: ImageTexture

const FOG_N := 48
const INK := Color(0.2, 0.12, 0.07)
const INK_SOFT := Color(0.2, 0.12, 0.07, 0.55)
const PAPER := Color(0.86, 0.77, 0.6)
const SEPIA := Color(0.55, 0.4, 0.27)
const CRIMSON_INK := Color(0.6, 0.05, 0.05)
## Extra landmarks drawn in ink (the requested set; MapLayout.LANDMARKS has the rest): [name, pos, icon]
const INK_SITES := [
	["Belle Rive", Vector3(185, 0, -174), "manor"],
	["Sanguine", Vector3(170, 0, -30), "club"],
	["Night-watch office", Vector3(3.6, 0, 96), "office"],
	["The Undercroft", Vector3(0, 0, 6), "undercroft"],
]


func _ready() -> void:
	layer = 20
	_bind()
	panel = Control.new()
	panel.set_anchors_preset(Control.PRESET_FULL_RECT)
	panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(panel)
	var dim := ColorRect.new()
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	dim.color = Color(0.05, 0.035, 0.028, 1.0) # opaque (the world behind is switched off): a dark desk
	dim.mouse_filter = Control.MOUSE_FILTER_IGNORE
	panel.add_child(dim)
	bake_vp = SubViewport.new()
	bake_vp.transparent_bg = true
	bake_vp.disable_3d = true
	bake_vp.render_target_update_mode = SubViewport.UPDATE_DISABLED
	bake_vp.size = Vector2i(16, 16)
	panel.add_child(bake_vp)
	bake_deco = Control.new()
	bake_deco.mouse_filter = Control.MOUSE_FILTER_IGNORE
	bake_deco.draw.connect(_draw_deco_static)
	bake_vp.add_child(bake_deco)
	bake_map = Control.new()
	bake_map.clip_contents = true
	bake_map.mouse_filter = Control.MOUSE_FILTER_IGNORE
	bake_map.draw.connect(_draw_map_static)
	bake_vp.add_child(bake_map)
	baked = TextureRect.new()
	baked.set_anchors_preset(Control.PRESET_FULL_RECT)
	baked.mouse_filter = Control.MOUSE_FILTER_IGNORE
	baked.texture = bake_vp.get_texture()
	panel.add_child(baked)
	deco = Control.new()
	deco.set_anchors_preset(Control.PRESET_FULL_RECT)
	deco.mouse_filter = Control.MOUSE_FILTER_IGNORE
	deco.draw.connect(_draw_deco)
	panel.add_child(deco)
	frame = Control.new()
	frame.clip_contents = true
	frame.mouse_filter = Control.MOUSE_FILTER_IGNORE
	panel.add_child(frame)
	canvas = Control.new()
	canvas.set_anchors_preset(Control.PRESET_FULL_RECT)
	canvas.mouse_filter = Control.MOUSE_FILTER_IGNORE
	canvas.draw.connect(_draw_map)
	frame.add_child(canvas)
	font = S.serif()
	spaced = FontVariation.new()
	spaced.base_font = S.serif_bold()
	spaced.spacing_glyph = 3
	fog_img = Image.create(FOG_N, FOG_N, false, Image.FORMAT_RGBA8)
	fog_img.fill(Color(PAPER.r * 0.92, PAPER.g * 0.9, PAPER.b * 0.86, 0.6))
	fog_tex = ImageTexture.create_from_image(fog_img)
	panel.visible = false


static func _bind() -> void:
	if InputMap.has_action("hunt_map"):
		return
	InputMap.add_action("hunt_map")
	var k := InputEventKey.new()
	k.physical_keycode = KEY_M
	InputMap.action_add_event("hunt_map", k)
	for jb in [JOY_BUTTON_BACK, JOY_BUTTON_TOUCHPAD]:
		var b := InputEventJoypadButton.new()
		b.button_index = jb
		b.device = -1
		InputMap.action_add_event("hunt_map", b)


func is_open() -> bool:
	return panel.visible


func open() -> void:
	panel.visible = true
	_redraw_t = 0.0
	_world(false)
	_refresh()


func close() -> void:
	if panel != null:
		panel.visible = false
	_world(true)


## The opaque map covers the whole screen, so the 3D world (city, sky, enemies, shadows) is not
## rendered under it at all; the simulation keeps running.
func _world(on: bool) -> void:
	if not is_inside_tree():
		return
	var vp := get_viewport()
	if on and world_hidden:
		vp.disable_3d = false
		world_hidden = false
	elif not on and not world_hidden:
		vp.disable_3d = true
		world_hidden = true


func _exit_tree() -> void:
	_world(true) # never leave the next scene without its 3D


func toggle() -> void:
	if panel.visible:
		close()
	else:
		open()


func _input(event: InputEvent) -> void:
	if not event.is_action_pressed("hunt_map"):
		return
	if main == null or not main.started or main.game_over or main.menu_open() or get_tree().paused:
		return
	if director == null or director.state in ["idle", "over"]:
		return
	get_viewport().set_input_as_handled() # pad Back is the map in a Hunt, not the rain toggle
	toggle()


var _redraw_t := 0.0


## PERF: the map redraws 10 times a second while open (it drew every frame). Twice a second, open
## or not, the fog of war lifts round Sol.
func _process(delta: float) -> void:
	_fog_t -= delta
	if _fog_t <= 0.0:
		_fog_t = 0.5
		_reveal()
	if panel.visible:
		_redraw_t -= delta / maxf(Engine.time_scale, 0.01)
		if _redraw_t > 0.0:
			return
		_redraw_t = 0.1
		_refresh()


## Clears the fog in a circle (about 40 m) round Sol.
func _reveal() -> void:
	if main == null or main.player == null or director == null or director.state in ["idle", "over"]:
		return
	var p: Vector3 = main.player.global_position
	var cell := WORLD * 2.0 / FOG_N
	var cx := (p.x + WORLD) / cell
	var cz := (p.z + WORLD) / cell
	var rr := 40.0 / cell
	for j in range(maxi(int(cz - rr), 0), mini(int(cz + rr) + 1, FOG_N)):
		for i in range(maxi(int(cx - rr), 0), mini(int(cx + rr) + 1, FOG_N)):
			var d := Vector2(i + 0.5 - cx, j + 0.5 - cz).length() / rr
			if d > 1.0:
				continue
			var c := fog_img.get_pixel(i, j)
			var a := minf(c.a, clampf((d - 0.6) / 0.4, 0.0, 1.0) * 0.6)
			if a < c.a - 0.01:
				c.a = a
				fog_img.set_pixel(i, j, c)
				_fog_dirty = true


## How much of the city has been walked (smoke test).
func explored() -> float:
	var n := 0
	for j in FOG_N:
		for i in FOG_N:
			if fog_img.get_pixel(i, j).a < 0.3:
				n += 1
	return float(n) / (FOG_N * FOG_N)


func _refresh() -> void:
	_layout()
	if _fog_dirty:
		_fog_dirty = false
		fog_tex.update(fog_img)
	var key := _static_key()
	if key != _bake_key:
		_bake_key = key
		bake_vp.size = Vector2i(maxi(int(panel.size.x), 16), maxi(int(panel.size.y), 16))
		bake_deco.size = panel.size
		bake_map.position = _tl
		bake_map.size = Vector2(_side, _side)
		bake_deco.queue_redraw()
		bake_map.queue_redraw()
		bake_vp.render_target_update_mode = SubViewport.UPDATE_ONCE
		bakes += 1
	canvas.queue_redraw()
	deco.queue_redraw()


## What the baked layer shows: the layout and every POI / micro-POI state.
func _static_key() -> String:
	var k := "%d,%d,%d,%s" % [int(panel.size.x), int(panel.size.y), int(_side), Glyphs.style()]
	if director != null:
		for poi in director.pois:
			k += "1" if poi.cleared else "0"
		k += "|"
		for mp in director.micros:
			k += "x" if not is_instance_valid(mp) else ("1" if mp.used else "0")
		k += "|" + String(director.arena.get("name", "")) + str(director.deploy_point.get("pos", ""))
	return k


# ---------------------------------------------------------------- drawing
var _origin := Vector2.ZERO
var _scale := 1.0


func _w2m(p: Vector3) -> Vector2:
	return _origin + Vector2(p.x, p.z) * _scale


var _side := 400.0
var _tl := Vector2.ZERO


func _layout() -> void:
	var vs := panel.size
	_side = maxf(minf(vs.y - 150.0, vs.x - 400.0), 200.0)
	_tl = Vector2(vs.x * 0.5 - 100.0, vs.y * 0.5 + 18.0) - Vector2(_side, _side) * 0.5
	frame.position = _tl
	frame.size = Vector2(_side, _side)


## The paper: a soft noise of fibres and stains, generated once (96x96, stretched with filtering).
static func paper() -> ImageTexture:
	if _paper != null:
		return _paper
	var n := FastNoiseLite.new()
	n.seed = 7
	n.frequency = 0.045
	n.fractal_octaves = 4
	var m := FastNoiseLite.new()
	m.seed = 21
	m.frequency = 0.012
	var img := Image.create(96, 96, false, Image.FORMAT_RGB8)
	for y in 96:
		for x in 96:
			var v := n.get_noise_2d(x, y) * 0.07 + m.get_noise_2d(x * 2.0, y * 2.0) * 0.08
			var e := minf(minf(x, 95 - x), minf(y, 95 - y)) / 12.0 # darker towards the edge
			var edge := clampf(1.0 - e, 0.0, 1.0)
			var c := PAPER * (1.0 + v - edge * edge * 0.28)
			c = c.lerp(Color(0.45, 0.3, 0.16), edge * edge * edge * 0.45) # a scorched rim
			img.set_pixel(x, y, Color(c.r, c.g, c.b))
	_paper = ImageTexture.create_from_image(img)
	return _paper


func _sheet_rect() -> Rect2:
	return Rect2(_tl - Vector2(34, 74), Vector2(_side + 330.0, _side + 108.0))


func _draw_deco() -> void:
	var sr := _sheet_rect()
	deco.draw_string(spaced, Vector2(_tl.x, sr.position.y + 34), "PORT VESPER", HORIZONTAL_ALIGNMENT_LEFT, -1, 24, INK)
	deco.draw_string(font, Vector2(_tl.x + 200, sr.position.y + 33), director.phase_label(), HORIZONTAL_ALIGNMENT_LEFT, _side + 80, 17, CRIMSON_INK)
	# the tallies (off the field HUD since round 5): rank, Tithe, bosses, sites, kills
	var cleared := 0
	var combat := 0
	for poi in director.pois:
		if poi.is_combat():
			combat += 1
			if poi.cleared:
				cleared += 1
	var t := "Bosses slain %d / 3     Sites cleared %d / %d     Kills %d" % [director.bosses_killed, cleared, combat, main.kills]
	if main.progression != null:
		t = "Rank %d     Tithe %d     " % [main.progression.level, main.progression.tithe] + t
	deco.draw_string(font, Vector2(_tl.x, sr.position.y + 60), t, HORIZONTAL_ALIGNMENT_LEFT, _side + 300, 15, Color(INK, 0.75))


func _draw_deco_static() -> void:
	var tl := _tl
	var side := _side
	var sr := _sheet_rect()
	var dv := bake_deco
	dv.draw_rect(sr.grow(10), Color(0, 0, 0, 0.35)) # a shadow on the desk
	dv.draw_texture_rect(paper(), sr, false)
	# a double ink frame round the map
	dv.draw_rect(Rect2(tl - Vector2(6, 6), Vector2(side, side) + Vector2(12, 12)), INK, false, 2.0)
	dv.draw_rect(Rect2(tl - Vector2(10, 10), Vector2(side, side) + Vector2(20, 20)), INK_SOFT, false, 1.0)
	dv.draw_line(Vector2(tl.x, sr.position.y + 42), Vector2(sr.end.x - 30, sr.position.y + 42), INK_SOFT, 1.0)
	_legend(Vector2(tl.x + side + 34.0, tl.y))


## A wobbly ink line: the hand-drawn look, deterministic per segment.
func _ink_line(cv: CanvasItem, a: Vector2, b: Vector2, col: Color, w: float, wob := 1.2) -> void:
	var len := a.distance_to(b)
	var n := clampi(int(len / 14.0), 1, 24)
	var nrm := (b - a).orthogonal().normalized()
	var pts := PackedVector2Array([a])
	for i in range(1, n):
		var t := float(i) / n
		var h := sin(a.x * 0.37 + b.y * 0.21 + i * 2.3) * wob
		pts.append(a.lerp(b, t) + nrm * h)
	pts.append(b)
	cv.draw_polyline(pts, col, w, true)


func _ink_poly(cv: CanvasItem, poly: PackedVector2Array, col: Color, w: float) -> void:
	for i in poly.size():
		_ink_line(cv, poly[i], poly[(i + 1) % poly.size()], col, w, 1.6)


## The baked layer: everything that only changes when a site is cleared or the layout moves.
func _draw_map_static() -> void:
	var t0 := Time.get_ticks_usec()
	_draw_map_static_body()
	bake_draw_us = Time.get_ticks_usec() - t0


func _draw_map_static_body() -> void:
	var cv := bake_map # draws below go to the baked layer
	var side := _side
	_scale = side / (WORLD * 2.0)
	_origin = Vector2(side, side) * 0.5
	var tl := Vector2.ZERO
	# the river: a blue-grey wash with ripple strokes
	cv.draw_rect(Rect2(tl, Vector2(side, side)), Color(0.3, 0.42, 0.48, 0.8))
	var rng := RandomNumberGenerator.new()
	rng.seed = 11
	var ripples := PackedVector2Array()
	for i in 90:
		var p := Vector2(rng.randf() * side, rng.randf() * side)
		ripples.append(p)
		ripples.append(p + Vector2(7, 0))
	cv.draw_multiline(ripples, Color(0.18, 0.24, 0.28, 0.35), 1.0)
	# districts (MAP HOOK: drawn from map_layout.gd): paper with a faint tint and an ink edge
	var play: Rect2 = MapLayout.PLAY
	for d in MapLayout.DISTRICTS:
		var poly := PackedVector2Array()
		for v: Vector2 in d.poly:
			var q := Vector2(clampf(v.x, MapLayout.QUAY_X, MapLayout.HALF), clampf(v.y, -MapLayout.HALF, MapLayout.RIVER_Z))
			poly.append(_w2m(Vector3(q.x, 0, q.y)))
		var col: Color = d.color
		cv.draw_colored_polygon(poly, Color(PAPER.lerp(col, 0.1), 1.0))
		_ink_poly(cv, poly, INK_SOFT, 1.0)
	# the quay and waterfront: a heavier ink shore
	var shore := PackedVector2Array([_w2m(Vector3(MapLayout.QUAY_X, 0, -WORLD)), _w2m(Vector3(MapLayout.QUAY_X, 0, MapLayout.RIVER_Z)), _w2m(Vector3(WORLD, 0, MapLayout.RIVER_Z))])
	_ink_line(cv, shore[0], shore[1], INK, 2.2, 1.0)
	_ink_line(cv, shore[1], shore[2], INK, 2.2, 1.0)
	_trees(cv)
	# streets: ink lines down every street segment (city.gd's grid), trails dashed, boardwalks dotted
	_streets(cv)
	for road in MapLayout.PINE_ROADS:
		for i in road.size() - 1:
			_dashed(cv, _w2m(road[i]), _w2m(road[i + 1]), INK_SOFT, 1.4, 5.0)
	for bw in MapLayout.BOARDWALKS:
		for i in bw.size() - 1:
			_dashed(cv, _w2m(bw[i]), _w2m(bw[i + 1]), Color(0.35, 0.22, 0.1, 0.8), 2.0, 2.0)
	cv.draw_circle(_w2m(MapLayout.LAKE.pos), MapLayout.LAKE.radius * _scale, Color(0.42, 0.5, 0.52, 0.55))
	cv.draw_arc(_w2m(MapLayout.LAKE.pos), MapLayout.LAKE.radius * _scale, 0, TAU, 32, INK_SOFT, 1.2, true)
	var pr: Rect2 = CityScript.PLAZA_RECT
	cv.draw_rect(Rect2(_w2m(Vector3(pr.position.x, 0, pr.position.y)), pr.size * _scale), Color(SEPIA, 0.18))
	cv.draw_rect(Rect2(_w2m(Vector3(pr.position.x, 0, pr.position.y)), pr.size * _scale), INK_SOFT, false, 1.0)
	# building footprints: a sepia wash, inked
	var lots: Array = main.city.lots if main.city != null and "lots" in main.city else []
	for r in lots:
		var rr: Rect2 = r
		var mr := Rect2(_w2m(Vector3(rr.position.x, 0, rr.position.y)), rr.size * _scale)
		cv.draw_rect(mr, Color(SEPIA, 0.45))
		cv.draw_rect(mr, Color(INK, 0.6), false, 1.0)
	cv.draw_rect(Rect2(_w2m(Vector3(play.position.x, 0, play.position.y)), play.size * _scale), Color(INK, 0.25), false, 1.0)
	# district names in the letter-spaced serif
	for d in MapLayout.DISTRICTS:
		var lp: Vector2 = _w2m(Vector3(d.label.x, 0, d.label.y))
		var fs := 13 if side > 520.0 else 11
		var w := spaced.get_string_size(d.name, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
		cv.draw_string_outline(spaced, lp - Vector2(w * 0.5, 0), d.name, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, 4, Color(PAPER, 0.85))
		cv.draw_string(spaced, lp - Vector2(w * 0.5, 0), d.name, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, Color(INK, 0.85))
	# the landmarks you steer by, in ink, with their names
	for lm in MapLayout.LANDMARKS:
		_landmark_icon(_w2m(lm.pos), lm.icon)
		_site_label(cv, _w2m(lm.pos) + Vector2(0, 21), lm.name)
	for site in INK_SITES:
		_landmark_icon(_w2m(site[1]), site[2])
		_site_label(cv, _w2m(site[1]) + Vector2(0, 21), site[0])
	for dp0 in MapLayout.DEPLOY_POINTS:
		if dp0.type == "subway":
			_landmark_icon(_w2m(dp0.pos), "subway")
			_site_label(cv, _w2m(dp0.pos) + Vector2(0, 20), dp0.name)
	_compass_rose(cv, Vector2(side - 46, side - 50), 26.0)
	# POIs
	for poi in director.pois:
		Icons.draw(cv, poi.type, _w2m(poi.global_position), 9.0, (poi.def.color as Color).darkened(0.15), poi.cleared)
	for mp in director.micros: # micro-POIs: small diamonds, grey once taken
		if is_instance_valid(mp):
			var mc := _w2m(mp.global_position)
			var col: Color = Color(0.45, 0.42, 0.38) if mp.used else (mp.def.color as Color).darkened(0.2)
			var dm := PackedVector2Array([mc + Vector2(0, -5), mc + Vector2(4, 0), mc + Vector2(0, 5), mc + Vector2(-4, 0)])
			cv.draw_colored_polygon(dm, col)
			dm.append(dm[0])
			cv.draw_polyline(dm, INK, 1.0, true)
	Icons.draw(cv, "arena", _w2m(director.arena.pos), 13.0, CRIMSON_INK.lightened(0.15))
	_site_label(cv, _w2m(director.arena.pos) + Vector2(0, 30), String(director.arena.name).capitalize(), CRIMSON_INK, 13)
	# deployment point
	var dp: Dictionary = director.deploy_point
	if not dp.is_empty():
		var c := _w2m(dp.pos)
		cv.draw_rect(Rect2(c - Vector2(4, 4), Vector2(8, 8)), Color(0.1, 0.35, 0.2), false, 2.0)


func _site_label(cv: CanvasItem, at: Vector2, t: String, col := INK, fs := 11) -> void:
	var w := font.get_string_size(t, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
	cv.draw_string_outline(font, at - Vector2(w * 0.5, 0), t, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, 3, Color(PAPER, 0.8))
	cv.draw_string(font, at - Vector2(w * 0.5, 0), t, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, col)


func _dashed(cv: CanvasItem, a: Vector2, b: Vector2, col: Color, w: float, dash: float) -> void:
	var len := a.distance_to(b)
	var n := maxi(int(len / (dash * 2.0)), 1)
	var pts := PackedVector2Array()
	for i in n:
		pts.append(a.lerp(b, float(i) / n))
		pts.append(a.lerp(b, (i + 0.5) / n))
	cv.draw_multiline(pts, col, w)


## Every street segment of city.gd's grid as an ink line (one batched multiline).
func _streets(cv: CanvasItem) -> void:
	var city = main.city if main != null else null
	if city == null or not ("street_cells" in city):
		return
	var g: float = MapLayout.GRID
	var segs := {}
	for cell: Vector2i in city.street_cells.keys():
		segs[Vector3i(cell.x, cell.y, 0)] = true
		segs[Vector3i(cell.x + 1, cell.y, 0)] = true
		segs[Vector3i(cell.y, cell.x, 1)] = true
		segs[Vector3i(cell.y + 1, cell.x, 1)] = true
	var pts := PackedVector2Array()
	for sk: Vector3i in segs.keys():
		if city.filled_segs.has(sk):
			continue
		var s := sk.x * g
		var g0 := sk.y * g
		var a := Vector3(s, 0, g0) if sk.z == 0 else Vector3(g0, 0, s)
		var b := Vector3(s, 0, g0 + g) if sk.z == 0 else Vector3(g0 + g, 0, s)
		pts.append(_w2m(a))
		pts.append(_w2m(b))
	if not pts.is_empty():
		cv.draw_multiline(pts, Color(INK, 0.5), 1.3)


## Little inked tree marks over the pines, reed tufts in the bayou, crosses in the cemetery
## (fixed seed, baked once).
func _trees(cv: CanvasItem) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 5
	var col := Color(0.24, 0.26, 0.14, 0.7)
	var tris := PackedVector2Array()
	for i in 260:
		var c := _w2m(Vector3(rng.randf_range(-70.0, 125.0), 0, rng.randf_range(-232.0, -74.0)))
		var s := 3.2
		tris.append(c + Vector2(-s, s))
		tris.append(c + Vector2(0, -s * 1.4))
		tris.append(c + Vector2(0, -s * 1.4))
		tris.append(c + Vector2(s, s))
	for i in 120:
		var c2 := _w2m(Vector3(rng.randf_range(128.0, 236.0), 0, rng.randf_range(-236.0, -64.0)))
		for k in 3:
			tris.append(c2)
			tris.append(c2 + Vector2((k - 1) * 2.2, -4.0))
	cv.draw_multiline(tris, col, 1.0)
	var crosses := PackedVector2Array()
	for i in 70:
		var c3 := _w2m(Vector3(rng.randf_range(-62.0, 62.0), 0, rng.randf_range(110.0, 215.0)))
		crosses.append(c3 + Vector2(0, -3))
		crosses.append(c3 + Vector2(0, 3))
		crosses.append(c3 + Vector2(-2, -1))
		crosses.append(c3 + Vector2(2, -1))
	cv.draw_multiline(crosses, Color(INK, 0.45), 1.0)


func _compass_rose(cv: CanvasItem, c: Vector2, r: float) -> void:
	cv.draw_arc(c, r * 0.72, 0, TAU, 32, INK_SOFT, 1.0, true)
	for i in 4:
		var a := TAU * i / 4.0 - PI / 2.0
		var v := Vector2.from_angle(a)
		var n := v.orthogonal() * r * 0.16
		var tip := c + v * r
		cv.draw_colored_polygon(PackedVector2Array([c + n, tip, c - n]), INK if i == 0 else Color(INK, 0.55))
	var w := spaced.get_string_size("N", HORIZONTAL_ALIGNMENT_LEFT, -1, 13).x
	cv.draw_string(spaced, c + Vector2(-w * 0.5, -r - 4), "N", HORIZONTAL_ALIGNMENT_LEFT, -1, 13, INK)


## The live layer: the fog of war, the Curfew, the Lost Tithe and Sol.
func _draw_map() -> void:
	var t0 := Time.get_ticks_usec()
	_draw_map_live()
	live_draw_us = Time.get_ticks_usec() - t0


func _draw_map_live() -> void:
	var side := _side
	_scale = side / (WORLD * 2.0)
	_origin = Vector2(side, side) * 0.5
	var tl := Vector2.ZERO
	canvas.draw_texture_rect(fog_tex, Rect2(tl, Vector2(side, side)), false)
	# the Curfew: the blood-fog beyond the current wall, the next wall dashed
	var ring = director.ring
	var rc := _w2m(ring.center)
	_shade_outside(rc, ring.radius * _scale, tl, side)
	canvas.draw_arc(rc, ring.radius * _scale, 0, TAU, 96, Color(0.7, 0.04, 0.04, 0.95), 3.0)
	var nr: float = director.next_ring_radius()
	if nr > 0.0:
		_dashed_circle(_w2m(director.arena.pos), nr * _scale, Color(0.25, 0.1, 0.06, 0.85))
	# Lost Tithe
	var dd: Dictionary = main.progression.death_drop
	if not dd.is_empty():
		var c := _w2m(Vector3(dd.pos[0], 0, dd.pos[2]))
		canvas.draw_circle(c, 6.0, Color(0.7, 0.05, 0.05))
		canvas.draw_circle(c, 3.0, Color(1, 0.8, 0.4))
	# Sol: a crimson arrow, inked, on a pale halo
	var p = main.player
	var pc := _w2m(p.global_position)
	var f := Vector2(sin(p.facing), cos(p.facing))
	var rt := Vector2(f.y, -f.x)
	var arrow := PackedVector2Array([pc + f * 16.0, pc - f * 9.0 + rt * 11.0, pc - f * 4.0, pc - f * 9.0 - rt * 11.0])
	# QA4 #15: a clear "you are here": a pale halo and a pulsing crimson ring round a larger arrow
	var pulse := fmod(Time.get_ticks_msec() / 1000.0, 1.2) / 1.2
	canvas.draw_circle(pc, 20.0, Color(1.0, 0.95, 0.85, 0.55))
	canvas.draw_arc(pc, 20.0 + pulse * 18.0, 0, TAU, 40, Color(0.75, 0.04, 0.06, 0.9 * (1.0 - pulse)), 3.0, true)
	canvas.draw_arc(pc, 20.0, 0, TAU, 40, Color(INK, 0.8), 1.5, true)
	canvas.draw_colored_polygon(arrow, Color(0.75, 0.04, 0.06))
	arrow.append(arrow[0])
	canvas.draw_polyline(arrow, INK, 1.8, true)


## Small ink drawings for the landmarks you steer by.
func _landmark_icon(c: Vector2, icon: String) -> void:
	var cv := bake_map
	var col := INK
	var paper_c := Color(PAPER, 0.9)
	cv.draw_circle(c, 11.0, Color(PAPER, 0.55))
	match icon:
		"spire":
			for dx in [-4.0, 4.0]:
				cv.draw_colored_polygon(PackedVector2Array([c + Vector2(dx - 3, 6), c + Vector2(dx, -10), c + Vector2(dx + 3, 6)]), col)
		"crane":
			cv.draw_line(c + Vector2(-6, 8), c + Vector2(-6, -8), col, 2.0)
			cv.draw_line(c + Vector2(6, 8), c + Vector2(6, -8), col, 2.0)
			cv.draw_line(c + Vector2(-9, -8), c + Vector2(9, -8), col, 2.5)
			cv.draw_circle(c + Vector2(0, -11), 2.0, CRIMSON_INK)
		"tower":
			cv.draw_rect(Rect2(c + Vector2(-5, -10), Vector2(10, 7)), col)
			cv.draw_line(c + Vector2(-4, -3), c + Vector2(-6, 8), col, 1.5)
			cv.draw_line(c + Vector2(4, -3), c + Vector2(6, 8), col, 1.5)
		"ruin":
			for k in 4:
				cv.draw_line(c + Vector2(-6 + k * 4, 7), c + Vector2(-6 + k * 4, -5 + (k % 2) * 3), col, 2.0)
			cv.draw_line(c + Vector2(-8, -6), c + Vector2(4, -6), col, 2.0)
		"clock":
			cv.draw_rect(Rect2(c + Vector2(-4, -6), Vector2(8, 14)), col)
			cv.draw_colored_polygon(PackedVector2Array([c + Vector2(-5, -6), c + Vector2(0, -12), c + Vector2(5, -6)]), col)
			cv.draw_circle(c + Vector2(0, -2), 2.5, paper_c)
		"dome":
			cv.draw_arc(c + Vector2(0, 2), 7.0, PI, TAU, 12, col, 2.5)
			cv.draw_line(c + Vector2(-8, 3), c + Vector2(8, 3), col, 2.0)
			cv.draw_line(c + Vector2(0, -5), c + Vector2(0, -10), col, 2.0)
		"manor": # a pediment on columns
			cv.draw_colored_polygon(PackedVector2Array([c + Vector2(-9, -3), c + Vector2(0, -10), c + Vector2(9, -3)]), col)
			for k in 4:
				cv.draw_line(c + Vector2(-6 + k * 4, -2), c + Vector2(-6 + k * 4, 6), col, 1.6)
			cv.draw_line(c + Vector2(-9, 7), c + Vector2(9, 7), col, 2.0)
		"club": # a fan marquee
			cv.draw_arc(c + Vector2(0, 4), 9.0, PI, TAU, 14, col, 2.0)
			for k in 5:
				var a := PI + PI * (k + 0.5) / 5.0
				cv.draw_line(c + Vector2(0, 4), c + Vector2(0, 4) + Vector2.from_angle(a) * 8.0, col, 1.2)
			cv.draw_line(c + Vector2(-9, 5), c + Vector2(9, 5), col, 2.0)
			cv.draw_circle(c + Vector2(0, 4), 2.0, CRIMSON_INK)
		"office": # a small gatehouse
			cv.draw_rect(Rect2(c + Vector2(-6, -2), Vector2(12, 9)), col, false, 1.6)
			cv.draw_colored_polygon(PackedVector2Array([c + Vector2(-8, -2), c + Vector2(0, -9), c + Vector2(8, -2)]), col)
			cv.draw_rect(Rect2(c + Vector2(-1.5, 2), Vector2(3, 5)), col)
		"undercroft": # an arch over a stair going down
			cv.draw_arc(c, 8.0, PI, TAU, 14, col, 2.2)
			cv.draw_line(c + Vector2(-8, 0), c + Vector2(-8, 8), col, 2.2)
			cv.draw_line(c + Vector2(8, 0), c + Vector2(8, 8), col, 2.2)
			for k in 3:
				cv.draw_line(c + Vector2(-5 + k * 1.5, 1 + k * 2.4), c + Vector2(5 - k * 1.5, 1 + k * 2.4), CRIMSON_INK, 1.4)
		"subway": # a ringed V for the Vesper Line (no real operator's mark)
			cv.draw_arc(c, 7.5, 0, TAU, 20, col, 1.8, true)
			cv.draw_polyline(PackedVector2Array([c + Vector2(-4, -4), c + Vector2(0, 4), c + Vector2(4, -4)]), col, 1.8, true)


func _shade_outside(c: Vector2, r: float, _tl0: Vector2, side: float) -> void:
	# cheap: a thick translucent ring band just outside the wall
	var band := side * 1.5
	canvas.draw_arc(c, r + band * 0.5, 0, TAU, 128, Color(0.55, 0.0, 0.02, 0.15), band)


func _dashed_circle(c: Vector2, r: float, col: Color, ci: CanvasItem = null) -> void:
	if ci == null:
		ci = canvas
	var n := 64 # one batched multiline, not 32 arcs
	var pts := PackedVector2Array()
	for i in n:
		if i % 2 == 0:
			for j in 4:
				pts.append(c + Vector2.from_angle(TAU * (i + j / 4.0) / n) * r)
				pts.append(c + Vector2.from_angle(TAU * (i + (j + 1) / 4.0) / n) * r)
	ci.draw_multiline(pts, col, 2.0)


func _legend(at: Vector2) -> void:
	var dv := bake_deco
	var y := at.y
	dv.draw_string(spaced, Vector2(at.x, y + 14), "LEGEND", HORIZONTAL_ALIGNMENT_LEFT, -1, 16, INK)
	y += 36
	var Cfg = load("res://scripts/hunt/hunt_config.gd")
	for t in Cfg.POI_TYPES:
		var d: Dictionary = Cfg.POI_TYPES[t]
		Icons.draw(dv, t, Vector2(at.x + 10, y), 9.0, (d.color as Color).darkened(0.15))
		dv.draw_string(font, Vector2(at.x + 28, y + 5), d.label, HORIZONTAL_ALIGNMENT_LEFT, -1, 16, INK)
		y += 28
	var mc := Vector2(at.x + 10, y)
	dv.draw_colored_polygon(PackedVector2Array([mc + Vector2(0, -6), mc + Vector2(5, 0), mc + Vector2(0, 6), mc + Vector2(-5, 0)]), Color(0.75, 0.5, 0.15))
	dv.draw_string(font, Vector2(at.x + 28, y + 5), "Cache, captive, fridge, shrine", HORIZONTAL_ALIGNMENT_LEFT, -1, 16, INK)
	y += 28
	Icons.draw(dv, "arena", Vector2(at.x + 10, y), 10.0, CRIMSON_INK.lightened(0.15))
	dv.draw_string(font, Vector2(at.x + 28, y + 5), "Tonight's arena", HORIZONTAL_ALIGNMENT_LEFT, -1, 16, INK)
	y += 28
	dv.draw_arc(Vector2(at.x + 10, y), 8, 0, TAU, 24, Color(0.7, 0.04, 0.04), 2.5)
	dv.draw_string(font, Vector2(at.x + 28, y + 5), "The Red Curfew", HORIZONTAL_ALIGNMENT_LEFT, -1, 16, INK)
	y += 28
	_dashed_circle(Vector2(at.x + 10, y), 8, Color(0.25, 0.1, 0.06), dv)
	dv.draw_string(font, Vector2(at.x + 28, y + 5), "Where it closes next", HORIZONTAL_ALIGNMENT_LEFT, -1, 16, INK)
	y += 28
	dv.draw_rect(Rect2(at.x + 2, y - 7, 16, 14), Color(PAPER * 0.92, 0.9))
	dv.draw_rect(Rect2(at.x + 2, y - 7, 16, 14), INK_SOFT, false, 1.0)
	dv.draw_string(font, Vector2(at.x + 28, y + 5), "Not yet walked", HORIZONTAL_ALIGNMENT_LEFT, -1, 16, INK)
	y += 44
	var close := ("[Back]" if Glyphs.pad_icons() else "[M]") + "  close"
	Glyphs.draw_text(dv, font, Vector2(at.x, y), close, 15, Color(INK, 0.8), 0)
