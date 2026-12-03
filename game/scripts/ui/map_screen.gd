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

const Icons = preload("res://scripts/ui/poi_icons.gd")
const S = preload("res://scripts/ui/ui_style.gd")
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


func _ready() -> void:
	layer = 20
	_bind()
	panel = Control.new()
	panel.set_anchors_preset(Control.PRESET_FULL_RECT)
	panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(panel)
	var dim := ColorRect.new()
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	dim.color = Color(0.025, 0.018, 0.02, 1.0) # opaque: the world behind is switched off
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
	font = canvas.get_theme_default_font()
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


## PERF: the map redraws 10 times a second while open (it drew every frame).
func _process(delta: float) -> void:
	if panel.visible:
		_redraw_t -= delta / maxf(Engine.time_scale, 0.01)
		if _redraw_t > 0.0:
			return
		_redraw_t = 0.1
		_refresh()


func _refresh() -> void:
	_layout()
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
	var k := "%d,%d,%d" % [int(panel.size.x), int(panel.size.y), int(_side)]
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
	_side = maxf(minf(vs.y - 120.0, vs.x - 380.0), 200.0)
	_tl = Vector2(vs.x * 0.5 - 90.0, vs.y * 0.5 + 10.0) - Vector2(_side, _side) * 0.5
	frame.position = _tl
	frame.size = Vector2(_side, _side)


func _draw_deco() -> void:
	deco.draw_string(font, Vector2(_tl.x, _tl.y - 22), "PORT VESPER  ·  " + director.phase_label(), HORIZONTAL_ALIGNMENT_LEFT, _side + 300, 18, S.GOLD)


func _draw_deco_static() -> void:
	var tl := _tl
	var side := _side
	bake_deco.draw_rect(Rect2(tl - Vector2(10, 10), Vector2(side, side) + Vector2(20, 20)), Color(0.05, 0.035, 0.035, 0.96))
	bake_deco.draw_rect(Rect2(tl - Vector2(10, 10), Vector2(side, side) + Vector2(20, 20)), S.GOLD_DIM, false, 1.5)
	_legend(Vector2(tl.x + side + 30.0, tl.y))


## The baked layer: everything that only changes when a site is cleared or the layout moves.
func _draw_map_static() -> void:
	var cv := bake_map # draws below go to the baked layer
	var side := _side
	_scale = side / (WORLD * 2.0)
	_origin = Vector2(side, side) * 0.5
	var tl := Vector2.ZERO
	cv.draw_rect(Rect2(tl, Vector2(side, side)), Color(0.03, 0.05, 0.08)) # the river
	# districts in colour (MAP HOOK: drawn from map_layout.gd), the quay and the waterfront
	var play: Rect2 = MapLayout.PLAY
	for d in MapLayout.DISTRICTS:
		var poly := PackedVector2Array()
		for v: Vector2 in d.poly:
			var q := Vector2(clampf(v.x, MapLayout.QUAY_X, MapLayout.HALF), clampf(v.y, -MapLayout.HALF, MapLayout.RIVER_Z))
			poly.append(_w2m(Vector3(q.x, 0, q.y)))
		var col: Color = d.color
		cv.draw_colored_polygon(poly, Color(col.r * 0.22 + 0.06, col.g * 0.22 + 0.06, col.b * 0.22 + 0.06))
	cv.draw_rect(Rect2(_w2m(Vector3(play.position.x, 0, play.position.y)), play.size * _scale), Color(0.6, 0.55, 0.5, 0.25), false, 1.0)
	var pr: Rect2 = CityScript.PLAZA_RECT
	cv.draw_rect(Rect2(_w2m(Vector3(pr.position.x, 0, pr.position.y)), pr.size * _scale), Color(0.3, 0.27, 0.24))
	var lots: Array = main.city.lots if main.city != null and "lots" in main.city else []
	for r in lots:
		var rr: Rect2 = r
		cv.draw_rect(Rect2(_w2m(Vector3(rr.position.x, 0, rr.position.y)), rr.size * _scale), Color(0.34, 0.31, 0.3))
	cv.draw_circle(_w2m(Vector3.ZERO), 3.5 * _scale, Color(0.55, 0.1, 0.1))
	for d in MapLayout.DISTRICTS:
		var lp: Vector2 = _w2m(Vector3(d.label.x, 0, d.label.y))
		cv.draw_string(font, lp + Vector2(-90, 0), d.name, HORIZONTAL_ALIGNMENT_CENTER, 180, 13, (d.color as Color).lightened(0.25))
	for lm in MapLayout.LANDMARKS:
		_landmark_icon(_w2m(lm.pos), lm.icon)
	# POIs
	for poi in director.pois:
		Icons.draw(cv, poi.type, _w2m(poi.global_position), 9.0, poi.def.color, poi.cleared)
	for mp in director.micros: # micro-POIs: small diamonds, grey once taken
		if is_instance_valid(mp):
			var mc := _w2m(mp.global_position)
			var col: Color = Color(0.45, 0.45, 0.45) if mp.used else mp.def.color
			cv.draw_colored_polygon(PackedVector2Array([mc + Vector2(0, -5), mc + Vector2(4, 0), mc + Vector2(0, 5), mc + Vector2(-4, 0)]), col)
	Icons.draw(cv, "arena", _w2m(director.arena.pos), 13.0, Color(1.0, 0.12, 0.1))
	cv.draw_string(font, _w2m(director.arena.pos) + Vector2(-100, 30), director.arena.name.to_upper(), HORIZONTAL_ALIGNMENT_CENTER, 200, 13, Color(1, 0.6, 0.55))
	# deployment point
	var dp: Dictionary = director.deploy_point
	if not dp.is_empty():
		var c := _w2m(dp.pos)
		cv.draw_rect(Rect2(c - Vector2(4, 4), Vector2(8, 8)), Color(0.4, 1.0, 0.6), false, 2.0)


## The live layer: the Curfew, the Lost Tithe and Sol.
func _draw_map() -> void:
	var side := _side
	_scale = side / (WORLD * 2.0)
	_origin = Vector2(side, side) * 0.5
	var tl := Vector2.ZERO
	# the Curfew: the blood-fog beyond the current wall, the next wall dashed
	var ring = director.ring
	var rc := _w2m(ring.center)
	_shade_outside(rc, ring.radius * _scale, tl, side)
	canvas.draw_arc(rc, ring.radius * _scale, 0, TAU, 96, Color(1.0, 0.1, 0.1, 0.95), 3.0)
	var nr: float = director.next_ring_radius()
	if nr > 0.0:
		_dashed_circle(_w2m(director.arena.pos), nr * _scale, Color(1.0, 0.95, 0.9, 0.85))
	# Lost Tithe
	var dd: Dictionary = main.progression.death_drop
	if not dd.is_empty():
		var c := _w2m(Vector3(dd.pos[0], 0, dd.pos[2]))
		canvas.draw_circle(c, 6.0, Color(1, 0.1, 0.1))
		canvas.draw_circle(c, 3.0, Color(1, 0.8, 0.4))
	# Sol
	var p = main.player
	var pc := _w2m(p.global_position)
	var f := Vector2(sin(p.facing), cos(p.facing))
	var rt := Vector2(f.y, -f.x)
	canvas.draw_colored_polygon(PackedVector2Array([pc + f * 11.0, pc - f * 7.0 + rt * 7.0, pc - f * 3.0, pc - f * 7.0 - rt * 7.0]), Color(1, 1, 1))
	canvas.draw_polyline(PackedVector2Array([pc + f * 11.0, pc - f * 7.0 + rt * 7.0, pc - f * 3.0, pc - f * 7.0 - rt * 7.0, pc + f * 11.0]), Color(0, 0, 0), 1.5)


## Small glyphs for the landmarks you steer by.
func _landmark_icon(c: Vector2, icon: String) -> void:
	var cv := bake_map
	var col := Color(1.0, 0.92, 0.75)
	match icon:
		"spire":
			for dx in [-4.0, 4.0]:
				cv.draw_colored_polygon(PackedVector2Array([c + Vector2(dx - 3, 6), c + Vector2(dx, -10), c + Vector2(dx + 3, 6)]), col)
		"crane":
			cv.draw_line(c + Vector2(-6, 8), c + Vector2(-6, -8), col, 2.0)
			cv.draw_line(c + Vector2(6, 8), c + Vector2(6, -8), col, 2.0)
			cv.draw_line(c + Vector2(-9, -8), c + Vector2(9, -8), col, 2.5)
			cv.draw_circle(c + Vector2(0, -11), 2.0, Color(1, 0.2, 0.15))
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
			cv.draw_circle(c + Vector2(0, -2), 2.5, Color(0.1, 0.1, 0.1))
		"dome":
			cv.draw_arc(c + Vector2(0, 2), 7.0, PI, TAU, 12, col, 2.5)
			cv.draw_line(c + Vector2(-8, 3), c + Vector2(8, 3), col, 2.0)
			cv.draw_line(c + Vector2(0, -5), c + Vector2(0, -10), col, 2.0)


func _shade_outside(c: Vector2, r: float, tl: Vector2, side: float) -> void:
	# cheap: a thick translucent ring band just outside the wall
	var band := side * 1.5
	canvas.draw_arc(c, r + band * 0.5, 0, TAU, 128, Color(0.6, 0.0, 0.02, 0.3), band)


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
	dv.draw_string(font, Vector2(at.x, y + 14), "LEGEND", HORIZONTAL_ALIGNMENT_LEFT, -1, 16, S.GOLD)
	y += 34
	var Cfg = load("res://scripts/hunt/hunt_config.gd")
	for t in Cfg.POI_TYPES:
		var d: Dictionary = Cfg.POI_TYPES[t]
		Icons.draw(dv, t, Vector2(at.x + 10, y), 9.0, d.color)
		dv.draw_string(font, Vector2(at.x + 28, y + 5), d.label, HORIZONTAL_ALIGNMENT_LEFT, -1, 15, S.TEXT)
		y += 28
	var mc := Vector2(at.x + 10, y)
	dv.draw_colored_polygon(PackedVector2Array([mc + Vector2(0, -6), mc + Vector2(5, 0), mc + Vector2(0, 6), mc + Vector2(-5, 0)]), Color(1.0, 0.78, 0.35))
	dv.draw_string(font, Vector2(at.x + 28, y + 5), "Cache, captive, fridge, shrine", HORIZONTAL_ALIGNMENT_LEFT, -1, 15, S.TEXT)
	y += 28
	Icons.draw(dv, "arena", Vector2(at.x + 10, y), 10.0, Color(1, 0.12, 0.1))
	dv.draw_string(font, Vector2(at.x + 28, y + 5), "Tonight's arena", HORIZONTAL_ALIGNMENT_LEFT, -1, 15, S.TEXT)
	y += 28
	dv.draw_arc(Vector2(at.x + 10, y), 8, 0, TAU, 24, Color(1, 0.1, 0.1), 2.5)
	dv.draw_string(font, Vector2(at.x + 28, y + 5), "The Red Curfew", HORIZONTAL_ALIGNMENT_LEFT, -1, 15, S.TEXT)
	y += 28
	_dashed_circle(Vector2(at.x + 10, y), 8, Color(1, 0.95, 0.9), dv)
	dv.draw_string(font, Vector2(at.x + 28, y + 5), "Where it closes next", HORIZONTAL_ALIGNMENT_LEFT, -1, 15, S.TEXT)
	y += 40
	dv.draw_string(font, Vector2(at.x, y), "[M] / [Back] close", HORIZONTAL_ALIGNMENT_LEFT, -1, 13, S.TEXT_DIM)
