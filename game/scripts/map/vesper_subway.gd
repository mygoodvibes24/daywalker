extends "res://scripts/map/under_kit.gd"
## Velvet Mile Station on the Vesper Line: the owner's "at the Vesper Line you should be able to go
## down stairs into an underground subway area". A real stair opens in the Mile's median (where the
## Descent's subway drop point was) and goes down north into the station, built here in code:
##
##   station head   railings, two green globe lamps and the enamel VESPER LINE sign (street level,
##                  city.gd batches: build_street, from velvet.gd's VELVET UNDER HOOK)
##   the stair      x 148.75..151.25, z -49.5 (street) -> -57 (y -4.2), tiled, brass handrails
##   ticket hall    x 141..159, z -68..-57: white subway tile with a maroon band, a chequered floor,
##                  a turnstile line (two of them broken open) and a smashed token booth
##   the platform   x 129.6..141, z -68..-26: iron columns, girders, flickering fluorescent tubes,
##                  graffiti, puddles, benches, VELVET MILE in the tile; a vampire nest (four and a
##                  Courtier) sleeps on it, with a coffin and two crates to loot
##   the tracks     x 123..129.6 (y -5.4): ballast, sleepers, rails, a dead third rail; tunnel mouths
##                  at both ends fade to black; a derelict car (x 126.4..129.4, z -50..-34) stands
##                  at the platform with two doors open: walk in one and out the other
##
## Budget (web): everything merges into one mesh per material and band (about 20 meshes), lit by the
## baked vertex light, five omni lights, no shadows. While Sol is down here the street is off.

const FLOOR := -4.2
const CEIL := -0.8
const TRACK_Y := -5.4
const TOP_Y := 0.1
const STAIR_X0 := 148.75
const STAIR_X1 := 151.25
const STAIR_TOP_Z := -49.5
const STAIR_BOT_Z := -57.0
const OPENING := Rect2(148.6, -55.2, 2.8, 5.7) # the hole in the street over the stair
const HALL := Rect2(141.0, -68.0, 18.0, 11.0)
const PLAT := Rect2(129.6, -68.0, 11.4, 42.0)
const TRACK := Rect2(123.0, -68.0, 6.6, 42.0)
const CAR := Rect2(126.4, -50.0, 3.0, 16.0)
const ZONE := Rect2(122.5, -71.5, 37.5, 49.0)
const STREET := Vector3(150.0, 0.1, -45.5) # ?subway drops Sol here, facing the stair
const PLATFORM_SPOT := Vector3(136.0, FLOOR, -45.0)
const DOOR_Z := [-46.0, -38.0] # the car's open doors (centres), 1.4 m wide, on the platform side
const TILE := Color(0.86, 0.84, 0.76)
const BAND := Color(0.42, 0.06, 0.08)

var flicker_mat: StandardMaterial3D
var tube_mat: StandardMaterial3D


func _init() -> void:
	key = "vesper"
	zone = ZONE
	cam_arm = 3.0
	ambient = Color(0.3, 0.32, 0.34)
	set_meta("title", "THE VESPER LINE NEST")


# ================================================================ street level (city batches)
static func build_street(c) -> void:
	c.ck = c._chunk_of(150.0, -52.0)
	var iron = c._b("iron")
	var metal = c._b("metal")
	var op := OPENING
	var y := TOP_Y
	var dark := Color(0.06, 0.09, 0.07)
	# railings round three sides of the opening (the south end is the way in)
	var runs := [[Vector3(op.position.x - 0.05, y, op.end.y), Vector3(op.position.x - 0.05, y, op.position.y), Vector3(-1, 0, 0)],
		[Vector3(op.end.x + 0.05, y, op.position.y), Vector3(op.end.x + 0.05, y, op.end.y), Vector3(1, 0, 0)],
		[Vector3(op.position.x - 0.05, y, op.position.y - 0.05), Vector3(op.end.x + 0.05, y, op.position.y - 0.05), Vector3(0, 0, -1)]]
	for r in runs:
		var a: Vector3 = r[0]
		var b: Vector3 = r[1]
		var n: Vector3 = r[2]
		var L := a.distance_to(b)
		iron.quad(a, a + Vector3(0, 1.0, 0), b + Vector3(0, 1.0, 0), b, n, Color.WHITE, Vector2(0, 0), Vector2(L * 0.5, 0.5))
		c.beam(metal, a + Vector3(0, 1.04, 0), b + Vector3(0, 1.04, 0), 0.07, 0.07, dark)
		c.beam(metal, a + Vector3(0, 0.03, 0), b + Vector3(0, 0.03, 0), 0.09, 0.09, dark)
		var k := int(L / 1.2)
		for q in k + 1:
			c.beam(metal, a.lerp(b, float(q) / k), a.lerp(b, float(q) / k) + Vector3(0, 1.05, 0), 0.06, 0.06, dark)
	c.box_collider(Vector3(op.position.x - 0.05, 0.55, op.get_center().y), Vector3(0.12, 1.1, op.size.y))
	c.box_collider(Vector3(op.end.x + 0.05, 0.55, op.get_center().y), Vector3(0.12, 1.1, op.size.y))
	c.box_collider(Vector3(op.get_center().x, 0.55, op.position.y - 0.05), Vector3(op.size.x + 0.2, 1.1, 0.12))
	# the globe lamp posts at the mouth and the sign gantry at the far end
	for sx in [op.position.x - 0.05, op.end.x + 0.05]:
		c.cyl(metal, Vector3(sx, y, op.end.y), 0.07, 0.06, 2.6, 8, dark)
		c.cyl(metal, Vector3(sx, y, op.end.y), 0.14, 0.1, 0.4, 8, dark)
		c.post_collider(Vector3(sx, 0, op.end.y), 0.12, 2.8)
		c.halo_xfs.append(Transform3D(Basis().scaled(Vector3(1.3, 1.3, 1.3)), Vector3(sx, 2.85, op.end.y)))
	for sx in [op.position.x - 0.05, op.end.x + 0.05]:
		c.cyl(metal, Vector3(sx, y, op.position.y - 0.05), 0.06, 0.05, 3.0, 8, dark)
	c.box(metal, Vector3(op.get_center().x, 2.75, op.position.y - 0.05), Vector3(op.size.x + 0.5, 0.62, 0.08), Color(0.03, 0.08, 0.05))
	c.box(metal, Vector3(op.get_center().x, 2.42, op.position.y - 0.02), Vector3(op.size.x + 0.5, 0.04, 0.08), Color(0.6, 0.55, 0.3))
	c.box(metal, Vector3(op.get_center().x, 3.08, op.position.y - 0.02), Vector3(op.size.x + 0.5, 0.04, 0.08), Color(0.6, 0.55, 0.3))
	var globe := StandardMaterial3D.new()
	globe.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	globe.albedo_color = Color(0.45, 1.4, 0.75)
	var gm := MultiMesh.new()
	gm.transform_format = MultiMesh.TRANSFORM_3D
	var sm := SphereMesh.new()
	sm.radius = 0.2
	sm.height = 0.4
	sm.radial_segments = 12
	sm.rings = 6
	gm.mesh = sm
	gm.instance_count = 2
	gm.set_instance_transform(0, Transform3D(Basis(), Vector3(op.position.x - 0.05, 2.82, op.end.y)))
	gm.set_instance_transform(1, Transform3D(Basis(), Vector3(op.end.x + 0.05, 2.82, op.end.y)))
	var gmi := MultiMeshInstance3D.new()
	gmi.name = "VesperGlobes"
	gmi.multimesh = gm
	gmi.material_override = globe
	gmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	gmi.visibility_range_end = 120.0
	c.add_child(gmi)
	for face in [1.0, -1.0]:
		var sign := Label3D.new()
		sign.text = "VESPER LINE"
		sign.font_size = 64
		sign.pixel_size = 0.0068
		sign.modulate = Color(0.75, 1.0, 0.82)
		sign.outline_size = 0
		sign.shaded = false
		sign.visibility_range_end = 90.0
		sign.transform = Transform3D(Basis(Vector3.UP, 0.0 if face > 0 else PI), Vector3(op.get_center().x, 2.76, op.position.y - 0.05 + 0.05 * face))
		c.add_child(sign)
	c.add_anchor(Vector3(150, 0, -44.0), "landmark")


# ================================================================ textures
static var _tex := {}


## White glazed subway tile: 4 x 8 bevelled bricks with grout and grime towards the floor.
static func tile_tex() -> ImageTexture:
	if _tex.has("tile"):
		return _tex.tile
	var S := 128
	var img := Image.create(S, S, false, Image.FORMAT_RGB8)
	var r := RandomNumberGenerator.new()
	r.seed = 1904
	var bw := S / 4
	var bh := S / 8
	var shade := []
	for k in 64:
		shade.append(r.randf_range(0.86, 1.0))
	for y in S:
		var row := y / bh
		var off := (bw / 2) if row % 2 == 1 else 0
		for x in S:
			var xx := (x + off) % S
			var col := xx / bw
			var lx := xx % bw
			var ly := y % bh
			var v: float = shade[(row * 4 + col) % 64]
			if lx < 2 or ly < 2:
				img.set_pixel(x, y, Color(0.42, 0.4, 0.36))
				continue
			var edge := minf(minf(lx - 2, bw - 1 - lx), minf(ly - 2, bh - 1 - ly))
			var bev := 1.0 if edge > 2 else 0.86 + 0.05 * edge
			var spec := 1.06 if ly < 5 and lx > 4 and lx < 12 else 1.0
			var g := v * bev * spec * (0.97 + 0.03 * r.randf())
			img.set_pixel(x, y, Color(g, g * 0.985, g * 0.94))
	img.generate_mipmaps()
	_tex.tile = ImageTexture.create_from_image(img)
	return _tex.tile


## A chequered tile floor (black and cream, worn).
static func floor_tex() -> ImageTexture:
	if _tex.has("floor"):
		return _tex.floor
	var S := 128
	var img := Image.create(S, S, false, Image.FORMAT_RGB8)
	var nz := FastNoiseLite.new()
	nz.frequency = 0.05
	nz.seed = 9
	var q := S / 4
	for y in S:
		for x in S:
			var dark := ((x / q) + (y / q)) % 2 == 0
			var g := 0.16 if dark else 0.8
			var w := 0.85 + 0.15 * nz.get_noise_2d(x, y)
			if x % q < 1 or y % q < 1:
				g = 0.35
			var v := g * w
			img.set_pixel(x, y, Color(v, v * 0.97, v * 0.92))
	img.generate_mipmaps()
	_tex.floor = ImageTexture.create_from_image(img)
	return _tex.floor


## Spray-paint tags (alpha): fat outlined strokes in neon colours on transparent.
static func graffiti_tex() -> ImageTexture:
	if _tex.has("graffiti"):
		return _tex.graffiti
	var W := 256
	var H := 128
	var img := Image.create(W, H, false, Image.FORMAT_RGBA8)
	img.fill(Color(0, 0, 0, 0))
	var r := RandomNumberGenerator.new()
	r.seed = 666
	var cols := [Color(0.95, 0.15, 0.55), Color(0.2, 0.85, 0.95), Color(0.98, 0.85, 0.2), Color(0.6, 0.95, 0.3), Color(0.95, 0.35, 0.1), Color(0.85, 0.85, 0.9)]
	for tag in 7:
		var cx := r.randf_range(20, W - 20)
		var cy := r.randf_range(20, H - 20)
		var col: Color = cols[r.randi() % cols.size()]
		var rad := r.randf_range(3.0, 6.0)
		var a := r.randf() * TAU
		var p := Vector2(cx, cy)
		for pass_i in 2:
			var pp := p
			var aa := a
			var rr := RandomNumberGenerator.new()
			rr.seed = tag * 31 + 5
			for step in 70:
				aa += rr.randf_range(-0.7, 0.7)
				pp += Vector2(cos(aa), sin(aa) * 0.6) * 2.2
				pp.x = clampf(pp.x, 8, W - 8)
				pp.y = clampf(pp.y, 8, H - 8)
				var R := rad + (2.0 if pass_i == 0 else 0.0)
				for oy in range(-int(R), int(R) + 1):
					for ox in range(-int(R), int(R) + 1):
						if ox * ox + oy * oy > R * R:
							continue
						var x := int(pp.x) + ox
						var y := int(pp.y) + oy
						if x < 0 or y < 0 or x >= W or y >= H:
							continue
						img.set_pixel(x, y, Color(0.02, 0.02, 0.03, 0.95) if pass_i == 0 else Color(col.r, col.g, col.b, 0.92))
	img.generate_mipmaps()
	_tex.graffiti = ImageTexture.create_from_image(img)
	return _tex.graffiti


# ================================================================ build
func build() -> void:
	_materials()
	_plan_bake()
	hollow(ZONE, [OPENING])
	_stair()
	_hall()
	_platform()
	_tracks()
	_car()
	_tunnel_mouths()
	_nest()
	_lights()
	make_env(Color(0.05, 0.06, 0.065), 0.022, Color(0.4, 0.44, 0.46), 0.7, 1.5)


func _materials() -> void:
	surf_tex("tile", tile_tex(), 1.2, Color.WHITE, 0.45)
	surf_tex("floor", floor_tex(), 2.4, Color.WHITE, 0.35)
	surf("concrete", "weathered_concrete", 3.0, Color(0.75, 0.74, 0.72), 0.85)
	surf("ballast", "cracked_asphalt", 2.0, Color(0.42, 0.38, 0.34), 0.95)
	surf("brick", "brick", 2.5, Color(0.6, 0.5, 0.45), 0.8)
	surf("metal", "", 1.0, Color.WHITE, 0.45, 0.6)
	surf("paint", "", 1.0, Color.WHITE, 0.6, 0.15)
	surf("wood", "wood_planks", 1.5, Color(0.6, 0.5, 0.42), 0.7)
	var gr: StandardMaterial3D = surf_tex("graffiti", graffiti_tex(), 1.0, Color.WHITE, 0.6, 0.0, true)
	gr.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR
	gr.alpha_scissor_threshold = 0.5
	var glass: StandardMaterial3D = surf("glass", "", 1.0, Color(0.25, 0.32, 0.32, 0.45), 0.05, 0.3)
	glass.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	var pud: StandardMaterial3D = surf("puddle", "", 1.0, Color(0.02, 0.025, 0.03, 0.85), 0.03, 0.2)
	pud.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	tube_mat = glow("tube", Color(0.82, 0.95, 1.0), 3.2)
	flicker_mat = glow("tube_flicker", Color(0.82, 0.95, 1.0), 3.2)
	glow("green", Color(0.2, 1.0, 0.45), 2.5)
	glow("red", Color(1.0, 0.08, 0.05), 3.0)
	glow("candle", Color(1.0, 0.6, 0.25), 3.0)
	var fade := StandardMaterial3D.new()
	fade.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	fade.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	fade.vertex_color_use_as_albedo = true
	fade.albedo_color = Color(0, 0, 0, 1)
	fade.set_meta("unlit", true)
	fade.set_meta("tile", 1.0)
	mats["fade"] = fade
	glow("void", Color(0, 0, 0), 0.0)


## The light pools baked into the vertex colours: under every tube, the booth, the emergency lamps.
var tubes: Array = [] # [p0, p1, flicker?]


func _plan_bake() -> void:
	var cool := Color(0.85, 0.95, 1.0)
	# the stair: two tubes on the ceiling
	tubes.append([Vector3(150, -0.75, -53.6), Vector3(150, -0.75, -51.8), false])
	tubes.append([Vector3(150, -0.95, -56.3), Vector3(150, -0.95, -55.4), false])
	# the hall: a grid of tubes, one dead, one flickering
	for x in [145.0, 151.0, 156.0]:
		for z in [-65.0, -60.0]:
			tubes.append([Vector3(x - 1.0, CEIL - 0.25, z), Vector3(x + 1.0, CEIL - 0.25, z), x == 156.0 and z == -65.0])
	# the platform: a line down the middle, every 6 m (some flicker, one dead)
	var k := 0
	for z in range(-65, -27, 6):
		k += 1
		if k == 4:
			continue # dead tube: a dark patch over the nest
		tubes.append([Vector3(135.3, CEIL - 0.35, z - 1.0), Vector3(135.3, CEIL - 0.35, z + 1.0), k % 3 == 0])
	for t in tubes:
		var mid: Vector3 = (t[0] + t[1]) * 0.5
		bake.append([mid + Vector3(0, -0.3, 0), cool * (0.85 if not t[2] else 0.6), 6.0])
	bake.append([Vector3(156.0, FLOOR + 1.8, -62.5), Color(0.9, 0.75, 0.45) * 0.7, 4.0]) # the booth's lamp
	bake.append([Vector3(126.3, TRACK_Y + 2.5, -66.5), Color(0.15, 0.7, 0.3) * 0.8, 5.0]) # tunnel signals
	bake.append([Vector3(126.3, TRACK_Y + 2.5, -27.5), Color(0.8, 0.12, 0.08) * 0.8, 5.0])
	bake.append([Vector3(136.0, FLOOR + 0.6, -40.5), Color(1.0, 0.45, 0.2) * 0.6, 3.5]) # the nest's candles
	bake.append([Vector3(127.9, FLOOR + 2.0, -42.0), Color(0.55, 0.62, 0.62) * 0.55, 4.0]) # the car's one tube


# ---------------------------------------------------------------- the stair
func _stair() -> void:
	var n := 24
	var run := STAIR_TOP_Z - STAIR_BOT_Z # 7.5 (z rises going up: south)
	var rise := TOP_Y - FLOOR
	var conc := Color(0.62, 0.6, 0.57)
	for s in n:
		var z0 := STAIR_BOT_Z + run * s / n
		var z1 := STAIR_BOT_Z + run * (s + 1) / n
		var ytop := FLOOR + rise * (s + 1) / n
		G("concrete", "near").box(Vector3(150, (ytop + FLOOR - 0.3) * 0.5, (z0 + z1) * 0.5), Vector3(STAIR_X1 - STAIR_X0 + 0.3, ytop - FLOOR + 0.3, z1 - z0), conc, 8 | 1 | 2, 1.0)
		G("metal", "near").box(Vector3(150, ytop + 0.01, z0 + 0.04), Vector3(STAIR_X1 - STAIR_X0, 0.02, 0.06), Color(0.5, 0.45, 0.3), 8)
	col_ramp(Vector3(150, FLOOR, STAIR_BOT_Z), Vector3(150, 0.0, STAIR_TOP_Z), STAIR_X1 - STAIR_X0) # the street walks at 0
	# tiled side walls from the steps up to the street (or the ceiling) and brass handrails
	for sx in [-1.0, 1.0]:
		var x: float = OPENING.position.x if sx < 0 else OPENING.end.x
		var nrm := Vector3(-sx, 0, 0)
		var steps := 8
		for q in steps:
			var za := STAIR_BOT_Z + run * q / steps
			var zb := STAIR_BOT_Z + run * (q + 1) / steps
			var ya := FLOOR + rise * q / steps - 0.2
			var top := TOP_Y if zb > OPENING.position.y else CEIL
			_tiled_wall(Vector3(x, ya, za), Vector3(x, ya, zb), top, nrm, "near")
		var h0 := Vector3(x - sx * 0.08, FLOOR + 0.9, STAIR_BOT_Z)
		var h1 := Vector3(x - sx * 0.08, TOP_Y + 0.9, STAIR_TOP_Z)
		G("metal", "near").beam(h0, h1, 0.06, 0.06, Color(0.75, 0.58, 0.25))
		col_box(Vector3(x + sx * 0.15, (FLOOR + TOP_Y) * 0.5 + 0.5, (STAIR_BOT_Z + STAIR_TOP_Z) * 0.5), Vector3(0.3, rise + 2.5, run + 0.4))
	# the ceiling over the lower flight, and the headwall where the street opening ends
	G("concrete", "near").quad(Vector3(OPENING.position.x, CEIL, STAIR_BOT_Z), Vector3(OPENING.position.x, CEIL, OPENING.position.y), Vector3(OPENING.end.x, CEIL, OPENING.position.y), Vector3(OPENING.end.x, CEIL, STAIR_BOT_Z), Vector3.DOWN, Color(0.5, 0.5, 0.5))
	G("concrete", "near").quad(Vector3(OPENING.position.x, CEIL, OPENING.position.y), Vector3(OPENING.position.x, TOP_Y, OPENING.position.y), Vector3(OPENING.end.x, TOP_Y, OPENING.position.y), Vector3(OPENING.end.x, CEIL, OPENING.position.y), Vector3(0, 0, 1), Color(0.55, 0.55, 0.55))
	# a sign over the stair foot
	_sign("VESPER LINE  ·  ALL TRAINS", Vector3(150, CEIL - 0.45, -56.9), Vector3(0, 0, 1), 0.006, Color(0.85, 0.95, 0.9), root_near)


## A tiled wall from a to b (bottom edge), up to y `top`, with the maroon band at 1.3 m.
func _tiled_wall(a: Vector3, b: Vector3, top: float, nrm: Vector3, band := "deep") -> void:
	var g := G("tile", band)
	var yb := a.y
	var y1 := minf(FLOOR + 1.2, top) if yb < FLOOR + 1.2 else yb
	if y1 > yb:
		g.quad(Vector3(a.x, yb, a.z), Vector3(a.x, y1, a.z), Vector3(b.x, y1, b.z), Vector3(b.x, yb, b.z), nrm, TILE * Color(0.9, 0.9, 0.86))
	var y2 := minf(y1 + 0.25, top)
	if y2 > y1:
		g.quad(Vector3(a.x, y1, a.z), Vector3(a.x, y2, a.z), Vector3(b.x, y2, b.z), Vector3(b.x, y1, b.z), nrm, BAND)
	if top > y2:
		g.quad(Vector3(a.x, y2, a.z), Vector3(a.x, top, a.z), Vector3(b.x, top, b.z), Vector3(b.x, y2, b.z), nrm, TILE)


func _sign(text: String, pos: Vector3, nrm: Vector3, px: float, col: Color, parent: Node3D) -> Label3D:
	var l := Label3D.new()
	l.text = text
	l.font_size = 64
	l.pixel_size = px
	l.modulate = col
	l.outline_size = 0
	l.shaded = false
	l.transform = Transform3D(Basis(Vector3.UP, atan2(nrm.x, nrm.z)), pos)
	parent.add_child(l)
	return l


# ---------------------------------------------------------------- the ticket hall
func _hall() -> void:
	var h := HALL
	var x0 := h.position.x
	var x1 := h.end.x
	var z0 := h.position.y
	var z1 := h.end.y
	G("floor").quad(Vector3(x0, FLOOR, z1), Vector3(x0, FLOOR, z0), Vector3(x1, FLOOR, z0), Vector3(x1, FLOOR, z1), Vector3.UP)
	G("concrete").quad(Vector3(x0, CEIL, z0), Vector3(x0, CEIL, z1), Vector3(x1, CEIL, z1), Vector3(x1, CEIL, z0), Vector3.DOWN, Color(0.55, 0.55, 0.55))
	col_box(Vector3(h.get_center().x, FLOOR - 0.25, h.get_center().y), Vector3(h.size.x, 0.5, h.size.y))
	col_box(Vector3(h.get_center().x, CEIL + 0.2, h.get_center().y), Vector3(h.size.x, 0.4, h.size.y))
	# walls: north, east, south (with the stair's mouth); the west side opens onto the platform
	_tiled_wall(Vector3(x1, FLOOR, z0), Vector3(x0, FLOOR, z0), CEIL, Vector3(0, 0, 1))
	_tiled_wall(Vector3(x1, FLOOR, z1), Vector3(x1, FLOOR, z0), CEIL, Vector3(-1, 0, 0))
	_tiled_wall(Vector3(x0, FLOOR, z1), Vector3(OPENING.position.x, FLOOR, z1), CEIL, Vector3(0, 0, -1), "near")
	_tiled_wall(Vector3(OPENING.end.x, FLOOR, z1), Vector3(x1, FLOOR, z1), CEIL, Vector3(0, 0, -1), "near")
	col_box(Vector3(h.get_center().x, -2.5, z0 - 0.2), Vector3(h.size.x + 1.0, 4.0, 0.4))
	col_box(Vector3(x1 + 0.2, -2.5, h.get_center().y), Vector3(0.4, 4.0, h.size.y))
	col_box(Vector3((x0 + OPENING.position.x) * 0.5, -2.5, z1 + 0.2), Vector3(OPENING.position.x - x0, 4.0, 0.4))
	col_box(Vector3((OPENING.end.x + x1) * 0.5, -2.5, z1 + 0.2), Vector3(x1 - OPENING.end.x, 4.0, 0.4))
	# tubes
	for t in tubes:
		if t[0].x > 140.5 or t[0].z > -57.5:
			_tube(t[0], t[1], t[2], "near" if t[0].z > -57.5 else "deep")
	# the turnstile line (x 145): cabinets every 2 m; gaps 2 and 4 are open (an arm torn off, the
	# emergency gate swung back), the rest barred
	var tx := 145.0
	var gz := [-67.0, -65.0, -63.0, -61.0, -59.0, -57.4]
	var paint := Color(0.28, 0.3, 0.3)
	for k in gz.size():
		var z: float = gz[k]
		G("metal").box(Vector3(tx, FLOOR + 0.5, z), Vector3(1.0, 1.0, 0.3), paint, 8)
		G("metal").box(Vector3(tx, FLOOR + 1.02, z), Vector3(1.04, 0.05, 0.34), Color(0.6, 0.6, 0.58), 8)
		G("green").box(Vector3(tx - 0.2, FLOOR + 1.06, z), Vector3(0.08, 0.02, 0.08), Color.WHITE)
		col_box(Vector3(tx, FLOOR + 0.5, z), Vector3(1.0, 1.0, 0.3))
		if k == gz.size() - 1:
			break
		var mid := (z + float(gz[k + 1])) * 0.5
		var open := k == 1 or k == 3
		if k == 3:
			# the emergency gate, swung back against the next cabinet
			G("metal").box(Vector3(tx - 0.7, FLOOR + 0.55, mid + 0.6), Vector3(1.3, 0.04, 0.05), paint, 0, 1.0, Basis(Vector3.UP, 1.2))
			G("metal").box(Vector3(tx - 0.7, FLOOR + 0.95, mid + 0.6), Vector3(1.3, 0.04, 0.05), paint, 0, 1.0, Basis(Vector3.UP, 1.2))
			continue
		# the tripod arms
		for a in 3:
			var ang := TAU * a / 3.0 + (0.6 if k == 1 else 0.0)
			var dir := Vector3(0, sin(ang), cos(ang))
			if k == 1 and a == 0:
				dir = Vector3(0.3, -0.95, 0.1) # torn and hanging
			G("metal").beam(Vector3(tx, FLOOR + 0.85, z + 0.17), Vector3(tx, FLOOR + 0.85, z + 0.17) + dir * 0.55 + Vector3(0, 0, 0.0), 0.04, 0.04, Color(0.7, 0.7, 0.68))
		if not open:
			col_box(Vector3(tx, FLOOR + 0.6, mid), Vector3(0.2, 1.2, 1.7))
	# the token booth (east side): low walls, smashed glass, a dead lamp; one pane still standing
	var bc := Vector3(156.0, FLOOR, -62.5)
	var bs := Vector2(3.4, 4.0)
	G("paint").box(bc + Vector3(0, 0.55, 0), Vector3(bs.x, 1.1, bs.y), Color(0.32, 0.12, 0.1), 8 | 4)
	G("wood").box(bc + Vector3(0, 1.12, 0), Vector3(bs.x + 0.1, 0.06, bs.y + 0.1), Color(0.5, 0.4, 0.3), 8)
	G("paint").box(bc + Vector3(0, 2.62, 0), Vector3(bs.x + 0.2, 0.25, bs.y + 0.2), Color(0.32, 0.12, 0.1), 0)
	for cx in [-1.0, 1.0]:
		for cz in [-1.0, 1.0]:
			G("metal").box(bc + Vector3(cx * bs.x * 0.5, 1.85, cz * bs.y * 0.5), Vector3(0.08, 1.5, 0.08), Color(0.6, 0.5, 0.3), 0)
	G("glass").quad(bc + Vector3(-bs.x * 0.5, 1.15, 0.4), bc + Vector3(-bs.x * 0.5, 2.5, 0.4), bc + Vector3(-bs.x * 0.5, 2.5, -1.9), bc + Vector3(-bs.x * 0.5, 1.15, -1.9), Vector3(-1, 0, 0))
	# shards on the floor in front of it
	for i in 9:
		var p := bc + Vector3(-bs.x * 0.5 - rng.randf_range(0.2, 1.6), 0.012, rng.randf_range(-1.6, 1.6))
		G("glass").quad(p, p + Vector3(0.12, 0, 0.18), p + Vector3(0.25, 0, 0.05), p + Vector3(0.1, 0, -0.08), Vector3.UP)
	_sign("TOKENS", bc + Vector3(-bs.x * 0.5 - 0.02, 2.62, 0), Vector3(-1, 0, 0), 0.005, Color(1.0, 0.85, 0.55), root_deep)
	col_box(bc + Vector3(0, 1.3, 0), Vector3(bs.x, 2.6, bs.y))
	# a route map board on the north wall and a few posters, graffiti and a puddle
	G("paint").box(Vector3(151.0, FLOOR + 2.0, z0 + 0.06), Vector3(3.2, 1.6, 0.06), Color(0.82, 0.78, 0.66), 32)
	for k in 5:
		G("red").box(Vector3(149.8 + k * 0.6, FLOOR + 2.0 + sin(k) * 0.2, z0 + 0.1), Vector3(0.1, 0.1, 0.02), Color.WHITE)
	_sign("VESPER LINE", Vector3(151.0, FLOOR + 2.6, z0 + 0.11), Vector3(0, 0, 1), 0.004, Color(0.15, 0.1, 0.1), root_deep).shaded = true
	_graffiti(Vector3(x1 - 0.02, FLOOR + 0.4, -66.0), Vector3(-1, 0, 0), 3.2, 1.6, 0.0)
	_graffiti(Vector3(143.5, FLOOR + 0.3, z0 + 0.02), Vector3(0, 0, 1), 2.6, 1.3, 0.5)
	_puddle(Vector3(149.5, FLOOR, -62.0), 1.6)
	_puddle(Vector3(152.5, FLOOR, -58.5), 1.0)
	add_cache(Vector3(157.6, FLOOR, -67.1), PI * 0.5, false, root_deep)


func _tube(a: Vector3, b: Vector3, flick: bool, band := "deep") -> void:
	G("metal", band).beam(a + Vector3(0, 0.07, 0), b + Vector3(0, 0.07, 0), 0.22, 0.06, Color(0.35, 0.36, 0.35))
	G("tube_flicker" if flick else "tube", band).beam(a, b, 0.07, 0.07, Color.WHITE)
	# hanging wires up to the ceiling
	for p in [a, b]:
		G("metal", band).beam(p + Vector3(0, 0.08, 0), Vector3(p.x, CEIL, p.z), 0.015, 0.015, Color(0.1, 0.1, 0.1))


func _graffiti(p: Vector3, nrm: Vector3, w: float, h: float, u0: float) -> void:
	var rt := Vector3.UP.cross(nrm).normalized()
	G("graffiti").quad(p - rt * w * 0.5, p - rt * w * 0.5 + Vector3(0, h, 0), p + rt * w * 0.5 + Vector3(0, h, 0), p + rt * w * 0.5, nrm, Color.WHITE, 0.0, Vector2(u0, 0), Vector2(u0 + 0.5, 1))


func _puddle(c: Vector3, r: float) -> void:
	var g := G("puddle")
	var k := 10
	var ctr := g.vert(c + Vector3(0, 0.012, 0), Vector3.UP, Color(1, 1, 1, 1), Vector2.ZERO)
	var ring := []
	for s in k:
		var a := TAU * s / k
		var rr := r * (0.7 + 0.3 * sin(a * 3.0 + c.x))
		ring.append(g.vert(c + Vector3(cos(a) * rr, 0.012, sin(a) * rr * 0.7), Vector3.UP, Color(1, 1, 1, 0.0), Vector2.ZERO))
	for s in k:
		g.tri_i(ctr, ring[s], ring[(s + 1) % k], Vector3.UP)


# ---------------------------------------------------------------- the platform
func _platform() -> void:
	var p := PLAT
	var x0 := p.position.x
	var x1 := p.end.x
	var z0 := p.position.y
	var z1 := p.end.y
	G("floor").quad(Vector3(x0 + 0.5, FLOOR, z1), Vector3(x0 + 0.5, FLOOR, z0), Vector3(x1, FLOOR, z0), Vector3(x1, FLOOR, z1), Vector3.UP, Color(0.85, 0.85, 0.85))
	G("paint").quad(Vector3(x0, FLOOR + 0.004, z1), Vector3(x0, FLOOR + 0.004, z0), Vector3(x0 + 0.5, FLOOR + 0.004, z0), Vector3(x0 + 0.5, FLOOR + 0.004, z1), Vector3.UP, Color(0.85, 0.7, 0.12))
	G("concrete").quad(Vector3(x0, TRACK_Y, z1), Vector3(x0, FLOOR, z1), Vector3(x0, FLOOR, z0), Vector3(x0, TRACK_Y, z0), Vector3(-1, 0, 0), Color(0.45, 0.43, 0.4))
	col_box(Vector3(p.get_center().x, (FLOOR + TRACK_Y) * 0.5 - 0.2, p.get_center().y), Vector3(p.size.x, FLOOR - TRACK_Y + 0.4, p.size.y))
	# the ceiling over platform and tracks: girders across every 3 m
	var cx0 := TRACK.position.x
	G("concrete").quad(Vector3(cx0, CEIL, z0), Vector3(cx0, CEIL, z1), Vector3(x1, CEIL, z1), Vector3(x1, CEIL, z0), Vector3.DOWN, Color(0.42, 0.42, 0.42))
	col_box(Vector3((cx0 + x1) * 0.5, CEIL + 0.2, p.get_center().y), Vector3(x1 - cx0, 0.4, p.size.y))
	var z := z0 + 1.5
	while z < z1:
		G("metal").box(Vector3((cx0 + x1) * 0.5, CEIL - 0.18, z), Vector3(x1 - cx0, 0.36, 0.22), Color(0.12, 0.16, 0.14), 4)
		z += 3.0
	# the east wall (south of the hall), the end walls over the platform
	_tiled_wall(Vector3(x1, FLOOR, z1), Vector3(x1, FLOOR, HALL.end.y), CEIL, Vector3(-1, 0, 0))
	col_box(Vector3(x1 + 0.2, -2.5, (z1 + HALL.end.y) * 0.5), Vector3(0.4, 4.0, z1 - HALL.end.y))
	_tiled_wall(Vector3(x0, FLOOR, z0), Vector3(x1, FLOOR, z0), CEIL, Vector3(0, 0, 1))
	_tiled_wall(Vector3(x1, FLOOR, z1), Vector3(x0, FLOOR, z1), CEIL, Vector3(0, 0, -1))
	col_box(Vector3((x0 + HALL.end.x) * 0.5, -2.5, z0 - 0.2), Vector3(HALL.end.x - x0 + 1.0, 5.0, 0.4))
	col_box(Vector3(p.get_center().x, -2.5, z1 + 0.2), Vector3(p.size.x, 5.0, 0.4))
	# VELVET MILE in the tile, twice, and the iron columns down the middle
	for zz in [-52.0, -32.0]:
		G("paint").box(Vector3(x1 - 0.04, FLOOR + 2.2, zz), Vector3(0.05, 0.75, 4.6), Color(0.38, 0.06, 0.08), 2)
		_sign("VELVET MILE", Vector3(x1 - 0.08, FLOOR + 2.2, zz), Vector3(-1, 0, 0), 0.0085, Color(0.95, 0.88, 0.7), root_deep).shaded = true
	for cz in range(-63, -27, 6):
		var cp := Vector3(135.3, FLOOR, float(cz) + 0.5)
		G("metal").cyl(cp, 0.2, 0.2, CEIL - FLOOR, 10, Color(0.1, 0.16, 0.13))
		G("metal").cyl(cp, 0.3, 0.22, 0.3, 10, Color(0.1, 0.16, 0.13))
		G("metal").cyl(cp + Vector3(0, CEIL - FLOOR - 0.45, 0), 0.2, 0.36, 0.45, 10, Color(0.1, 0.16, 0.13))
		col_box(cp + Vector3(0, 1.6, 0), Vector3(0.45, 3.2, 0.45))
	for t in tubes:
		if t[0].x < 140.5 and t[0].z < -57.5:
			_tube(t[0], t[1], t[2])
	# benches against the wall, graffiti, posters, puddles
	for bz in [-34.0, -48.0, -28.5]:
		G("wood").box(Vector3(x1 - 0.5, FLOOR + 0.45, bz), Vector3(0.5, 0.06, 2.0), Color(0.55, 0.45, 0.35), 0)
		G("metal").box(Vector3(x1 - 0.5, FLOOR + 0.22, bz - 0.8), Vector3(0.4, 0.44, 0.06), Color(0.1, 0.1, 0.1), 0)
		G("metal").box(Vector3(x1 - 0.5, FLOOR + 0.22, bz + 0.8), Vector3(0.4, 0.44, 0.06), Color(0.1, 0.1, 0.1), 0)
		col_box(Vector3(x1 - 0.5, FLOOR + 0.25, bz), Vector3(0.6, 0.5, 2.0))
	_graffiti(Vector3(x1 - 0.02, FLOOR + 0.2, -42.0), Vector3(-1, 0, 0), 4.0, 2.0, 0.5)
	_graffiti(Vector3(x1 - 0.02, FLOOR + 0.5, -56.0), Vector3(-1, 0, 0), 3.0, 1.5, 0.0)
	_graffiti(Vector3(x0 + 2.0, FLOOR + 0.3, z1 - 0.02), Vector3(0, 0, -1), 3.0, 1.5, 0.25)
	for k in 6:
		var pz := -62.0 + k * 6.5
		G("paint").box(Vector3(x1 - 0.03, FLOOR + 1.6, pz + 3.0), Vector3(0.03, 1.2, 0.85), Color(0.5 + 0.3 * sin(k * 2.0), 0.25, 0.2 + 0.2 * cos(k)), 2)
	for pp in [Vector3(133.0, FLOOR, -58.0), Vector3(138.0, FLOOR, -36.0), Vector3(132.5, FLOOR, -30.0), Vector3(137.5, FLOOR, -64.0)]:
		_puddle(pp, rng.randf_range(0.8, 1.5))


# ---------------------------------------------------------------- the tracks
func _tracks() -> void:
	var t := TRACK
	var x0 := t.position.x
	var x1 := t.end.x
	var z0 := t.position.y - 3.0
	var z1 := t.end.y + 3.0
	G("ballast").quad(Vector3(x0, TRACK_Y, z1), Vector3(x0, TRACK_Y, z0), Vector3(x1, TRACK_Y, z0), Vector3(x1, TRACK_Y, z1), Vector3.UP)
	col_box(Vector3(t.get_center().x, TRACK_Y - 0.25, t.get_center().y), Vector3(t.size.x, 0.5, t.size.y + 6.0))
	G("brick").quad(Vector3(x0, TRACK_Y, z0), Vector3(x0, CEIL, z0), Vector3(x0, CEIL, z1), Vector3(x0, TRACK_Y, z1), Vector3(1, 0, 0), Color(0.55, 0.52, 0.5))
	col_box(Vector3(x0 - 0.2, -3.0, t.get_center().y), Vector3(0.4, 5.0, t.size.y + 6.0))
	var rx := 127.9
	var z := z0 + 0.3
	while z < z1:
		G("wood").box(Vector3(rx, TRACK_Y + 0.06, z), Vector3(2.4, 0.12, 0.24), Color(0.3, 0.24, 0.18), 8, 3.0)
		z += 0.75
	for g in [-0.72, 0.72]:
		G("metal").box(Vector3(rx + g, TRACK_Y + 0.2, (z0 + z1) * 0.5), Vector3(0.08, 0.16, z1 - z0), Color(0.5, 0.45, 0.4), 8, 4.0)
	G("metal").box(Vector3(rx - 1.6, TRACK_Y + 0.25, (z0 + z1) * 0.5), Vector3(0.12, 0.12, z1 - z0), Color(0.25, 0.2, 0.15), 8, 4.0)
	# a signal lamp at each tunnel mouth
	G("green").sphere(Vector3(124.0, TRACK_Y + 2.6, -67.2), 0.1)
	G("red").sphere(Vector3(124.0, TRACK_Y + 2.6, -26.8), 0.1)
	_puddle(Vector3(125.0, TRACK_Y, -55.0), 1.4)
	_puddle(Vector3(128.5, TRACK_Y, -30.0), 1.2)


## The tunnel mouths: the barrel goes on past the platform ends and fades to black (layered dark
## veils), a camera-only blocker keeps the lens out of the dark.
func _tunnel_mouths() -> void:
	var x0 := TRACK.position.x
	var x1 := TRACK.end.x
	for end in [[TRACK.position.y, -1.0], [TRACK.end.y, 1.0]]:
		var ze: float = end[0]
		var s: float = end[1]
		var zfar := ze + s * 3.2
		# side wall on the platform side of the recess (the brick wall continues on the far side)
		G("brick").quad(Vector3(x1, TRACK_Y, ze), Vector3(x1, CEIL, ze), Vector3(x1, CEIL, zfar), Vector3(x1, TRACK_Y, zfar), Vector3(-1, 0, 0), Color(0.4, 0.38, 0.36))
		col_box(Vector3(x1 + 0.2, -3.0, (ze + zfar) * 0.5), Vector3(0.4, 5.0, 3.4))
		for k in 4:
			var zz := ze + s * (0.6 + k * 0.7)
			var a := 0.35 + 0.2 * k
			var g := G("fade")
			var nrm := Vector3(0, 0, -s)
			g.quad(Vector3(x0, TRACK_Y, zz), Vector3(x0, CEIL, zz), Vector3(x1, CEIL, zz), Vector3(x1, TRACK_Y, zz), nrm, Color(0, 0, 0, a))
		G("void").quad(Vector3(x0, TRACK_Y, zfar), Vector3(x0, CEIL, zfar), Vector3(x1, CEIL, zfar), Vector3(x1, TRACK_Y, zfar), Vector3(0, 0, -s), Color.BLACK)
		col_box(Vector3((x0 + x1) * 0.5, -3.0, zfar + s * 0.2), Vector3(x1 - x0, 5.0, 0.4))
		cam_box(Vector3((x0 + x1) * 0.5, -3.0, ze + s * 1.6), Vector3(x1 - x0, 5.0, 3.0))
	# the camera also stays out of the track pit's low side under the platform lip
	cam_box(Vector3(TRACK.position.x + 0.3, -3.0, TRACK.get_center().y), Vector3(0.6, 5.0, TRACK.size.y))


# ---------------------------------------------------------------- the derelict car
func _car() -> void:
	var c := CAR
	var x0 := c.position.x
	var x1 := c.end.x
	var z0 := c.position.y
	var z1 := c.end.y
	var roof := FLOOR + 2.6
	var body := Color(0.32, 0.36, 0.34)
	var inside_c := Color(0.55, 0.52, 0.45)
	# underframe and bogies down to the rails
	G("metal").box(Vector3((x0 + x1) * 0.5, (TRACK_Y + 0.3 + FLOOR) * 0.5, (z0 + z1) * 0.5), Vector3(x1 - x0 - 0.4, FLOOR - TRACK_Y - 0.3, z1 - z0 - 1.0), Color(0.08, 0.08, 0.08), 8 | 4)
	for bz in [z0 + 2.5, z1 - 2.5]:
		G("metal").box(Vector3((x0 + x1) * 0.5, TRACK_Y + 0.5, bz), Vector3(1.9, 0.5, 2.4), Color(0.12, 0.1, 0.09), 8)
	# floor and its collider (level with the platform)
	G("wood").quad(Vector3(x0, FLOOR, z1), Vector3(x0, FLOOR, z0), Vector3(x1, FLOOR, z0), Vector3(x1, FLOOR, z1), Vector3.UP, Color(0.45, 0.38, 0.32))
	col_box(Vector3((x0 + x1) * 0.5, FLOOR - 0.3, (z0 + z1) * 0.5), Vector3(x1 - x0, 0.6, z1 - z0))
	# roof (outside and the ceiling inside) and its collider
	G("paint").box(Vector3((x0 + x1) * 0.5, roof + 0.12, (z0 + z1) * 0.5), Vector3(x1 - x0 + 0.1, 0.24, z1 - z0 + 0.1), body * Color(0.8, 0.8, 0.8), 8)
	G("paint").quad(Vector3(x0, roof, z0), Vector3(x0, roof, z1), Vector3(x1, roof, z1), Vector3(x1, roof, z0), Vector3.DOWN, inside_c)
	col_box(Vector3((x0 + x1) * 0.5, roof + 0.3, (z0 + z1) * 0.5), Vector3(x1 - x0, 0.6, z1 - z0))
	# ends
	for ze in [z0, z1]:
		var s := -1.0 if ze == z0 else 1.0
		G("paint").box(Vector3((x0 + x1) * 0.5, (FLOOR + roof) * 0.5, ze), Vector3(x1 - x0, roof - FLOOR, 0.12), body, 0)
		G("glass").quad(Vector3(x0 + 0.9, FLOOR + 1.3, ze + s * 0.07), Vector3(x0 + 0.9, FLOOR + 2.1, ze + s * 0.07), Vector3(x1 - 0.9, FLOOR + 2.1, ze + s * 0.07), Vector3(x1 - 0.9, FLOOR + 1.3, ze + s * 0.07), Vector3(0, 0, s))
		col_box(Vector3((x0 + x1) * 0.5, (FLOOR + roof) * 0.5, ze), Vector3(x1 - x0, roof - FLOOR, 0.2))
	# the sides: the west one whole, the east one (platform) with two open doors
	_car_side(x0, z0, z1, [], Vector3(-1, 0, 0), body, inside_c, roof)
	_car_side(x1, z0, z1, DOOR_Z, Vector3(1, 0, 0), body, inside_c, roof)
	# graffiti all along the outside
	for k in 4:
		var zz := z0 + 2.0 + k * 3.8
		_graffiti(Vector3(x0 - 0.08, FLOOR - 0.4, zz), Vector3(-1, 0, 0), 3.4, 1.8, (k % 2) * 0.5)
		if absf(zz - DOOR_Z[0]) > 2.0 and absf(zz - DOOR_Z[1]) > 2.0:
			_graffiti(Vector3(x1 + 0.08, FLOOR - 0.3, zz), Vector3(1, 0, 0), 2.6, 1.4, ((k + 1) % 2) * 0.5)
	# inside: a bench down each side (the east one broken by the doors), grab poles by the doors,
	# a strip light (one tube flickering, one dead), litter
	G("paint").box(Vector3(x0 + 0.3, FLOOR + 0.22, (z0 + z1) * 0.5), Vector3(0.5, 0.44, z1 - z0 - 0.4), Color(0.45, 0.12, 0.1), 8)
	col_box(Vector3(x0 + 0.3, FLOOR + 0.22, (z0 + z1) * 0.5), Vector3(0.5, 0.44, z1 - z0 - 0.4))
	var segs := [[z0 + 0.2, DOOR_Z[0] - 0.9], [DOOR_Z[0] + 0.9, DOOR_Z[1] - 0.9], [DOOR_Z[1] + 0.9, z1 - 0.2]]
	for sg in segs:
		G("paint").box(Vector3(x1 - 0.3, FLOOR + 0.22, (sg[0] + sg[1]) * 0.5), Vector3(0.45, 0.44, sg[1] - sg[0]), Color(0.45, 0.12, 0.1), 8)
		col_box(Vector3(x1 - 0.3, FLOOR + 0.22, (sg[0] + sg[1]) * 0.5), Vector3(0.45, 0.44, sg[1] - sg[0]))
	for dz in DOOR_Z:
		for s in [-0.85, 0.85]:
			G("metal").cyl(Vector3(x1 - 0.25, FLOOR, dz + s), 0.025, 0.025, roof - FLOOR, 6, Color(0.7, 0.7, 0.68))
	G("metal").beam(Vector3(x0 + 0.9, roof - 0.12, z0 + 0.4), Vector3(x0 + 0.9, roof - 0.12, z1 - 0.4), 0.03, 0.03, Color(0.6, 0.6, 0.58))
	G("metal").beam(Vector3(x1 - 0.9, roof - 0.12, z0 + 0.4), Vector3(x1 - 0.9, roof - 0.12, z1 - 0.4), 0.03, 0.03, Color(0.6, 0.6, 0.58))
	for k in 12:
		var zz := z0 + 1.0 + k * 1.2
		for xx in [x0 + 0.9, x1 - 0.9]:
			G("metal").beam(Vector3(xx, roof - 0.12, zz), Vector3(xx, roof - 0.4 - 0.15 * float(k % 3 == 0), zz), 0.02, 0.02, Color(0.75, 0.72, 0.6))
	G("tube_flicker").beam(Vector3((x0 + x1) * 0.5, roof - 0.06, z0 + 2.0), Vector3((x0 + x1) * 0.5, roof - 0.06, z0 + 7.5), 0.08, 0.05, Color.WHITE)
	G("metal").beam(Vector3((x0 + x1) * 0.5, roof - 0.04, z0 + 8.5), Vector3((x0 + x1) * 0.5, roof - 0.04, z1 - 1.5), 0.1, 0.05, Color(0.3, 0.3, 0.3))
	for i in 7:
		var p := Vector3(rng.randf_range(x0 + 0.8, x1 - 0.8), FLOOR + 0.01, rng.randf_range(z0 + 0.5, z1 - 0.5))
		G("paint").quad(p, p + Vector3(0.2, 0, 0.25), p + Vector3(0.35, 0, 0.0), p + Vector3(0.12, 0, -0.15), Vector3.UP, Color(0.6, 0.58, 0.5))
	add_cache(Vector3((x0 + x1) * 0.5 + 0.2, FLOOR, z1 - 0.9), 0.0, false, root_deep)


## One side of the car: panels below and above a window band, door gaps cut out.
func _car_side(x: float, z0: float, z1: float, doors: Array, n: Vector3, outc: Color, inc: Color, roof: float) -> void:
	var cuts := [z0]
	for dz in doors:
		cuts.append(float(dz) - 0.7)
		cuts.append(float(dz) + 0.7)
	cuts.append(z1)
	var k := 0
	while k < cuts.size() - 1:
		var za: float = cuts[k]
		var zb: float = cuts[k + 1]
		var ctr := Vector3(x, (FLOOR + roof) * 0.5, (za + zb) * 0.5)
		# panels (outside and inside), the window band as dark glass, some panes gone
		for band in [[FLOOR, FLOOR + 1.0], [FLOOR + 2.1, roof]]:
			G("paint").box(Vector3(x, (band[0] + band[1]) * 0.5, (za + zb) * 0.5), Vector3(0.1, band[1] - band[0], zb - za), outc, 0)
		var w := zb - za
		var panes := maxi(1, int(w / 1.4))
		for q in panes:
			var pa := za + w * q / panes + 0.08
			var pb := za + w * (q + 1) / panes - 0.08
			G("paint").box(Vector3(x, FLOOR + 1.55, pa - 0.04), Vector3(0.1, 1.1, 0.08), outc, 0)
			if (hash(int(pa * 10.0)) % 3) != 0:
				G("glass").quad(Vector3(x + n.x * 0.04, FLOOR + 1.0, pa), Vector3(x + n.x * 0.04, FLOOR + 2.1, pa), Vector3(x + n.x * 0.04, FLOOR + 2.1, pb), Vector3(x + n.x * 0.04, FLOOR + 1.0, pb), n)
		col_box(ctr, Vector3(0.14, roof - FLOOR, zb - za))
		k += 2
	# over each door: a header panel
	for dz in doors:
		G("paint").box(Vector3(x, (FLOOR + 2.15 + roof) * 0.5, dz), Vector3(0.1, roof - FLOOR - 2.15, 1.4), outc, 0)
		col_box(Vector3(x, (FLOOR + 2.2 + roof) * 0.5, dz), Vector3(0.14, roof - FLOOR - 2.2, 1.4))


# ---------------------------------------------------------------- the nest
func _nest() -> void:
	# soiled mattresses, a bloody blanket, candles, bags of blood hung off a column
	var c := Vector3(136.5, FLOOR, -40.5)
	for m in [[Vector3(-2.0, 0, -1.0), 0.3], [Vector3(1.6, 0, 1.4), -0.4], [Vector3(-0.6, 0, 2.6), 1.2]]:
		G("paint").box(c + m[0] + Vector3(0, 0.1, 0), Vector3(1.4, 0.2, 2.0), Color(0.42, 0.36, 0.3), 8, 1.0, Basis(Vector3.UP, m[1]))
		G("paint").box(c + m[0] + Vector3(0.1, 0.22, 0.2), Vector3(1.1, 0.04, 1.2), Color(0.35, 0.03, 0.04), 8, 1.0, Basis(Vector3.UP, m[1] + 0.3))
	for i in 9:
		var a := TAU * i / 9.0
		var p := c + Vector3(cos(a) * 3.2, 0, sin(a) * 2.8)
		G("paint").cyl(p, 0.04, 0.04, 0.12 + 0.1 * (i % 3), 6, Color(0.85, 0.78, 0.62))
		G("candle").sphere(p + Vector3(0, 0.16 + 0.1 * (i % 3), 0), 0.025, 2, 5)
	for k in 3:
		var bp := Vector3(135.3 + 0.35, FLOOR + 1.9 - k * 0.05, -44.5 + (k - 1) * 0.25)
		G("red").box(bp, Vector3(0.14, 0.26, 0.05), Color(0.5, 0.5, 0.5))
	G("paint").quad(c + Vector3(-3, 0.006, -2), c + Vector3(-3, 0.006, 2.5), c + Vector3(1.0, 0.006, 3.0), c + Vector3(1.5, 0.006, -1.5), Vector3.UP, Color(0.3, 0.02, 0.02))
	add_cache(Vector3(139.6, FLOOR, -37.5), PI, true, root_deep)
	# who sleeps here: four of the Court and a Courtier
	specs = [
		{"kind": 0, "pos": c + Vector3(-2.0, 0, -1.0), "yaw": 0.4},
		{"kind": 0, "pos": c + Vector3(1.8, 0, 1.0), "yaw": 2.6},
		{"kind": 0, "pos": c + Vector3(-1.0, 0, 3.4), "yaw": -1.0},
		{"kind": 0, "pos": Vector3(133.0, FLOOR, -55.0), "yaw": 1.5},
		{"kind": 0, "pos": c + Vector3(0.5, 0, -0.2), "yaw": 0.0, "elite": "courtier", "ename": "Courtier Mordaunt of the Line"},
	]


func _lights() -> void:
	var cool := Color(0.78, 0.9, 1.0)
	add_light(root_near, Vector3(150, -1.6, -55.0), cool, 0.9, 7.0)
	add_light(root_deep, Vector3(150, -1.6, -62.5), cool, 1.1, 10.0)
	add_light(root_deep, Vector3(155.5, -2.0, -64.5), cool, 0.8, 6.0, "flicker")
	add_light(root_deep, Vector3(135.5, -1.6, -55.0), cool, 1.2, 11.0)
	add_light(root_deep, Vector3(135.5, -1.6, -32.0), cool, 1.0, 10.0, "flicker")
	add_light(root_deep, Vector3(127.9, FLOOR + 2.2, -45.0), cool, 0.6, 6.0, "flicker")
	add_light(root_deep, Vector3(136.5, FLOOR + 0.6, -40.5), Color(1.0, 0.5, 0.25), 0.7, 4.5, "breathe")


# ================================================================ runtime
func floor_at(x: float, z: float) -> float:
	if x > STAIR_X0 - 0.3 and x < STAIR_X1 + 0.3 and z > STAIR_BOT_Z and z <= STAIR_TOP_Z + 0.5:
		return lerpf(FLOOR, TOP_Y, clampf((z - STAIR_BOT_Z) / (STAIR_TOP_Z - STAIR_BOT_Z), 0.0, 1.0))
	if x < PLAT.position.x:
		if CAR.has_point(Vector2(x, z)):
			return FLOOR
		return TRACK_Y
	return FLOOR


func near_entrance(pp: Vector3) -> bool:
	return Vector2(pp.x - 150.0, pp.z - (STAIR_TOP_Z - 3.0)).length() < 28.0


func tick_room(delta: float, pp: Vector3) -> void:
	super.tick_room(delta, pp)
	# the flickering tubes stutter together (one material), the rest hum steady
	var s := sin(_t * 31.0) + sin(_t * 5.3) + sin(_t * 0.9) * 0.8
	var e := 3.2 if s < 1.6 else (0.3 if s < 2.2 else 1.4)
	flicker_mat.albedo_color = Color(0.82, 0.95, 1.0) * e


func _on_enter(au) -> void:
	if au != null and au.has_method("set_crypt"):
		au.set_crypt(true) # the stone-room drone and drips, no street rain down here


func _on_exit(au) -> void:
	if au != null and au.has_method("set_crypt"):
		au.set_crypt(false)


func setup_poi(p) -> void:
	p.type = "vesper"
	p.display_name = "Vesper Line"
	p.def = {"label": "Vesper Line", "color": Color(0.35, 0.95, 0.6), "tithe": 90, "reward": 2, "day": [], "night": [],
		"blurb": "Down the station stair on the Mile: a nest on the dead platform, and what they hoard."}
	p.position = Vector3(150, 0, STAIR_TOP_Z - 2.0)


# ---------------------------------------------------------------- the test flag
var _flag_done := false


func _physics_process(_d: float) -> void:
	if _flag_done or main == null or not main.started:
		return
	if main.hunt != null and String(main.hunt.state) in ["idle", "deploy"]:
		return
	_flag_done = true
	if "--subway" in OS.get_cmdline_user_args() or main._url_flag("subway"):
		drop_sol_at_entrance()


## ?subway / --subway: Sol on the Mile at the station's mouth, facing down the stair.
func drop_sol_at_entrance() -> void:
	var p = main.player
	p.global_position = STREET + Vector3(0, 0.15, 0)
	p.velocity = Vector3.ZERO
	p.facing = PI
	p.cam_yaw = 0.0
	p.visual.rotation.y = PI
	p.has_safe = false
