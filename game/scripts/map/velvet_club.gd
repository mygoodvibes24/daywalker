extends "res://scripts/map/under_kit.gd"
## Sanguine: the owner's "a nightclub you can go in, with people dancing ... in the Velvet Mile".
## An Art Deco block on the Mile's east frontage (map cell 8,-2) under the fan-shaped neon marquee of
## concept 03, with brass stanchions and velvet ropes at the door; the club itself is below the street:
##
##   the lobby       street level inside the block: red carpet, curtains, a coat check, a chandelier,
##                   and the grand stair going down (z -33.4..-30.6, x 167.8 -> 175.6, y 0.1 -> -4.2)
##   the dance floor x 175.6..198, z -42..-20 (y -4.2): an LED floor, a raised DJ booth with an LED
##                   wall, two moving spot heads with visible beams, a strobe (soft pulse under
##                   Settings.reduce_flashing), haze, the bar with its back bar, red velvet booths, a
##                   crystal chandelier and a mirror ball; a crowd of dancers (map/club_crowd.gd)
##   the VIP stair   x 191.5..194.5, down from the dance floor's south wall to the den (y -7)
##   the blood den   x 179..198, z -12..0 (concept 09): gothic arches and ribs, red velvet booths,
##                   chandeliers, IV stands with blood bags, cages, a chained pillar, a blood basin,
##                   candles, haze; where the Court feeds (three and a Courtier), with two caches
##
## The club's loop (124 BPM, four to the floor) is synthesised here in code (no new asset, no
## credits) and plays from the DJ booth as a world sound (the SFX bus, positional: not score, the
## owner's no-music-in-the-street rule): full on the floor, a muffled thump through the walls from
## the lobby and the street. Audio.club keeps the street's ambience and rain out while Sol is inside.
## When fighting starts the disguised vampires on the floor show themselves, the crowd runs for the door and the music cuts.

const Crowd = preload("res://scripts/map/club_crowd.gd")

const LOT := Rect2(166.0, -34.0, 8.0, 8.0)
const DOOR := Vector3(166.0, 0.0, -30.0)
const DOOR_HALF := 1.2
const TOP_Y := 0.1
const LOBBY_CEIL := 4.0
const FLOOR := -4.2
const CEIL := -0.7
const DEN_Y := -7.0
const DEN_CEIL := -2.4
const STAIR_Z0 := -33.4
const STAIR_Z1 := -30.6
const STAIR_TOP_X := 167.8
const STAIR_BOT_X := 175.6
const STAIR_OPEN := Rect2(167.8, -33.4, 5.8, 2.8) # its west edge is the top step: the way on
const HALL := Rect2(175.6, -42.0, 22.4, 22.0)
const DANCE := Rect2(179.5, -37.0, 11.5, 12.0)
const VIP_X0 := 191.5
const VIP_X1 := 194.5
const VIP_TOP_Z := -20.0
const VIP_BOT_Z := -12.0
const DEN := Rect2(179.0, -12.0, 19.0, 12.0)
const ZONE := Rect2(166.2, -42.5, 32.3, 43.0)
const STREET := Vector3(162.0, 0.1, -30.0) # ?club drops Sol here, facing the door
const DJ := Vector3(195.6, FLOOR + 0.6, -31.0)

var crowd: Node3D
var spots: Array = [] # [SpotLight3D, beam MeshInstance3D, phase]
var strobe: OmniLight3D
var strobe_mat: StandardMaterial3D
var led_mat: ShaderMaterial
var screen_mat: ShaderMaterial
var music: AudioStreamPlayer3D
var fight := false # fighting has started in the club (the crowd fled)
var den_entered := false
var reveal_count := 0
var _rain_hid := false
var _rain_was := true


func _init() -> void:
	key = "club"
	zone = ZONE
	cam_arm = 3.3
	ambient = Color(0.3, 0.22, 0.24)
	set_meta("title", "SANGUINE'S BLOOD DEN")


# ================================================================ street level (city batches)
## The block: a stone Art Deco front with stepped piers and neon fins, the doorway, two statues on
## plinths, and the sidewalk round the lot (velvet.gd adds the fan marquee and the ropes).
static func build_street(c) -> void:
	var l := LOT
	c.ck = c._chunk_of(l.get_center().x, l.get_center().y)
	var st = c._b("stone")
	var sc := Color(0.62, 0.55, 0.52)
	var H := 14.0
	var x0 := l.position.x
	var x1 := l.end.x
	var z0 := l.position.y
	var z1 := l.end.y
	var dz0 := DOOR.z - DOOR_HALF
	var dz1 := DOOR.z + DOOR_HALF
	var dtop := 3.6
	# the sidewalk ring round the lot (the lot itself is the club's lobby floor)
	var g := 20.0
	var cx := l.get_center().x
	var cz := l.get_center().y
	var w0: float = cx - g * 0.5 + c.ROAD_HALF
	var w1: float = cx + g * 0.5 - c.ROAD_HALF
	var v0: float = cz - g * 0.5 + c.ROAD_HALF
	var v1: float = cz + g * 0.5 - c.ROAD_HALF
	var wc := Color(1, 1, 1)
	var kc := Color(0.62, 0.6, 0.57)
	c._slab(w0, v0, w1, z0, "sidewalk", wc, kc)
	c._slab(w0, z1, w1, v1, "sidewalk", wc, kc)
	c._slab(w0, z0, x0, z1, "sidewalk", wc, kc)
	c._slab(x1, z0, w1, z1, "sidewalk", wc, kc)
	# walls (outside faces): the front in three pieces round the door, three plain sides
	c.box(st, Vector3(x0 + 0.2, H * 0.5, (z0 + dz0) * 0.5), Vector3(0.4, H, dz0 - z0), sc, Basis.IDENTITY, 8)
	c.box(st, Vector3(x0 + 0.2, H * 0.5, (dz1 + z1) * 0.5), Vector3(0.4, H, z1 - dz1), sc, Basis.IDENTITY, 8)
	c.box(st, Vector3(x0 + 0.2, (dtop + H) * 0.5, DOOR.z), Vector3(0.4, H - dtop, dz1 - dz0), sc, Basis.IDENTITY, 0)
	c.box(st, Vector3((x0 + x1) * 0.5, H * 0.5, z0 + 0.2), Vector3(x1 - x0, H, 0.4), sc, Basis.IDENTITY, 8)
	c.box(st, Vector3((x0 + x1) * 0.5, H * 0.5, z1 - 0.2), Vector3(x1 - x0, H, 0.4), sc, Basis.IDENTITY, 8)
	c.box(st, Vector3(x1 - 0.2, H * 0.5, (z0 + z1) * 0.5), Vector3(0.4, H, z1 - z0), sc, Basis.IDENTITY, 8)
	c.box(st, Vector3((x0 + x1) * 0.5, H - 0.1, (z0 + z1) * 0.5), Vector3(x1 - x0, 0.2, z1 - z0), sc * Color(0.6, 0.6, 0.6), Basis.IDENTITY, 8)
	# the stepped Deco crown and the fluted piers on the front
	for k in 3:
		var inset := 0.6 + k * 0.9
		c.box(st, Vector3((x0 + x1) * 0.5 + 0.4 * k, H + 0.8 + k * 1.6, (z0 + z1) * 0.5), Vector3(x1 - x0 - inset * 2.0, 1.6, z1 - z0 - inset * 2.0), sc * Color(1.04, 1.02, 1.0), Basis.IDENTITY, 8)
	for pz in [z0 + 0.6, dz0 - 0.5, dz1 + 0.5, z1 - 0.6]:
		c.box(st, Vector3(x0 - 0.15, (H + 2.0) * 0.5, pz), Vector3(0.5, H + 2.0, 0.7), sc * Color(1.08, 1.06, 1.04), Basis.IDENTITY, 8)
	# crimson neon fins up the inner piers, and the tall arched window over the door (lit red)
	var neon = c._b("neon")
	var k0: int = neon.v.size()
	for pz in [dz0 - 0.5, dz1 + 0.5]:
		c.beam(neon, Vector3(x0 - 0.42, 4.8, pz), Vector3(x0 - 0.42, H + 1.6, pz), 0.1, 0.1, Color.WHITE)
	c.beam(neon, Vector3(x0 - 0.42, H + 1.6, dz0 - 0.5), Vector3(x0 - 0.42, H + 1.6, dz1 + 0.5), 0.1, 0.1, Color.WHITE)
	for q in range(k0, neon.v.size()):
		neon.t[q] = c.neon_uv(0)
	var uv: Array = c.shop_uv(2)
	c._b("shop").quad(Vector3(x0 - 0.02, 6.2, dz1), Vector3(x0 - 0.02, 11.5, dz1), Vector3(x0 - 0.02, 11.5, dz0), Vector3(x0 - 0.02, 6.2, dz0), Vector3(-1, 0, 0), Color.WHITE, uv[0], uv[1])
	# red velvet curtains drawn back inside the doorway
	var p = c._b("paint")
	for s in [-1.0, 1.0]:
		var za: float = DOOR.z + s * DOOR_HALF
		var zb: float = DOOR.z + s * (DOOR_HALF - 0.55)
		p.quad(Vector3(x0 + 0.42, 0.1, za), Vector3(x0 + 0.42, dtop, za), Vector3(x0 + 0.42, dtop, zb), Vector3(x0 + 0.42, 0.1, zb), Vector3(-1, 0, 0), Color(0.5, 0.02, 0.05))
	# two bronze statues on plinths flanking the door (concept 03)
	for s in [-1.0, 1.0]:
		var bp := Vector3(x0 - 0.9, 0.1, DOOR.z + s * 2.9)
		c.box(st, bp + Vector3(0, 0.55, 0), Vector3(0.9, 1.1, 0.9), sc * Color(0.85, 0.85, 0.85))
		c._statue(c._b("metal"), bp + Vector3(0, 1.1, 0), 2.0, Color(0.3, 0.22, 0.12))
		c.box_collider(bp + Vector3(0, 1.0, 0), Vector3(0.9, 2.0, 0.9))
	var sign := Label3D.new()
	sign.text = "SANGUINE"
	sign.font_size = 140
	sign.pixel_size = 0.0085
	sign.modulate = Color(1.0, 0.3, 0.6)
	sign.outline_size = 0
	sign.shaded = false
	sign.visibility_range_end = 140.0
	sign.transform = Transform3D(Basis(Vector3.UP, -PI * 0.5), Vector3(x0 - 0.5, 7.2, DOOR.z))
	c.add_child(sign)
	# colliders: the walls (the doorway open), the block above the lobby
	c.box_collider(Vector3(x0 + 0.2, H * 0.5, (z0 + dz0) * 0.5), Vector3(0.4, H, dz0 - z0))
	c.box_collider(Vector3(x0 + 0.2, H * 0.5, (dz1 + z1) * 0.5), Vector3(0.4, H, z1 - dz1))
	c.box_collider(Vector3(x0 + 0.2, (dtop + H) * 0.5, DOOR.z), Vector3(0.4, H - dtop, dz1 - dz0))
	c.box_collider(Vector3((x0 + x1) * 0.5, H * 0.5, z0 + 0.2), Vector3(x1 - x0, H, 0.4))
	c.box_collider(Vector3((x0 + x1) * 0.5, H * 0.5, z1 - 0.2), Vector3(x1 - x0, H, 0.4))
	c.box_collider(Vector3(x1 - 0.2, H * 0.5, (z0 + z1) * 0.5), Vector3(0.4, H, z1 - z0))
	c.box_collider(Vector3((x0 + x1) * 0.5, (LOBBY_CEIL + H) * 0.5 + 0.2, (z0 + z1) * 0.5), Vector3(x1 - x0, H - LOBBY_CEIL, z1 - z0))
	c.lots.append(l)
	c.add_anchor(Vector3(x0 - 4.0, 0, DOOR.z), "landmark")


# ================================================================ build
func build() -> void:
	_materials()
	_plan_bake()
	hollow(ZONE, [LOT])
	_lobby()
	_stair()
	_hall()
	_dj_and_lights()
	_bar_and_booths()
	_vip_stair()
	_den()
	_people()
	_music_player()
	make_env(Color(0.1, 0.035, 0.06), 0.028, Color(0.42, 0.28, 0.3), 0.7, 1.5)


func _materials() -> void:
	surf("marble", "limestone", 2.5, Color(0.22, 0.18, 0.19), 0.12, 0.0, 0.4)
	surf("stone", "limestone", 3.0, Color(0.5, 0.45, 0.43), 0.6)
	surf("brick", "brick", 2.5, Color(0.45, 0.3, 0.28), 0.8)
	surf("plaster", "stucco", 3.0, Color(0.55, 0.22, 0.22), 0.75)
	surf("velvet", "", 1.0, Color(0.75, 0.06, 0.1), 0.9, 0.0)
	surf("gold", "", 1.0, Color(0.85, 0.62, 0.25), 0.3, 0.9)
	surf("dark", "", 1.0, Color(0.06, 0.05, 0.06), 0.5, 0.2)
	surf("wood", "wood_planks", 1.5, Color(0.35, 0.18, 0.12), 0.35)
	surf("iron", "", 1.0, Color(0.08, 0.07, 0.07), 0.5, 0.7)
	surf("carpet", "", 1.0, Color(0.4, 0.03, 0.05), 0.95)
	glow("neon_red", Color(1.0, 0.05, 0.12), 3.5)
	glow("neon_pink", Color(1.0, 0.15, 0.6), 3.5)
	glow("crystal", Color(1.0, 0.82, 0.6), 3.0)
	glow("candle", Color(1.0, 0.6, 0.25), 3.0)
	glow("blood", Color(0.9, 0.02, 0.03), 1.8)
	glow("bottles", Color(1.0, 0.55, 0.2), 1.6)
	strobe_mat = glow("strobe", Color(1, 1, 1), 0.4)
	var sh := Shader.new()
	sh.code = LED_SHADER
	led_mat = ShaderMaterial.new()
	led_mat.shader = sh
	led_mat.set_meta("unlit", true)
	led_mat.set_meta("tile", 1.0)
	mats["led"] = led_mat
	screen_mat = ShaderMaterial.new()
	screen_mat.shader = sh
	screen_mat.set_shader_parameter("mode", 1.0)
	screen_mat.set_meta("unlit", true)
	screen_mat.set_meta("tile", 1.0)
	mats["screen"] = screen_mat
	additive("beam", Color(1, 1, 1))
	additive("haze", Color(0.5, 0.18, 0.28), soft_tex(64, true))


const LED_SHADER := """
shader_type spatial;
render_mode unshaded, cull_disabled;
uniform float calm = 0.0;
uniform float mode = 0.0;
uniform float bpm = 124.0;
float h21(vec2 p) { return fract(sin(dot(p, vec2(12.9898, 78.233))) * 43758.5453); }
void fragment() {
	float beat = TIME * bpm / 60.0;
	vec3 col;
	if (mode < 0.5) {
		vec2 g = floor(UV * 12.0);
		vec2 f = fract(UV * 12.0);
		float h = h21(g);
		float on = step(0.55, fract(h + floor(beat) * 0.37));
		float slow = 0.5 + 0.5 * sin(TIME * 0.5 + h * 6.28);
		float lvl = mix(on * (1.0 - fract(beat) * 0.6), slow * 0.7, calm);
		col = mix(vec3(1.0, 0.04, 0.35), vec3(0.15, 0.25, 1.0), step(0.5, fract(h * 3.7 + floor(beat * 0.25) * 0.21)));
		float edge = smoothstep(0.0, 0.08, f.x) * smoothstep(0.0, 0.08, f.y) * smoothstep(1.0, 0.92, f.x) * smoothstep(1.0, 0.92, f.y);
		col *= (0.12 + 1.5 * lvl) * edge;
	} else {
		float x = floor(UV.x * 24.0);
		float lvl = mix(0.3 + 0.7 * fract(sin(x * 3.1 + floor(beat * 2.0) * 1.7) * 91.3), 0.5 + 0.3 * sin(TIME * 0.7 + x), calm);
		float bar = step(1.0 - UV.y, lvl) * step(0.15, fract(UV.x * 24.0));
		col = mix(vec3(1.0, 0.05, 0.3), vec3(1.0, 0.7, 0.2), 1.0 - UV.y) * bar * 1.4 + vec3(0.08, 0.0, 0.03);
	}
	ALBEDO = col;
}
"""


func _plan_bake() -> void:
	var warm := Color(1.0, 0.55, 0.35)
	var red := Color(1.0, 0.12, 0.12)
	var pink := Color(1.0, 0.2, 0.55)
	bake.append([Vector3(170.0, 3.2, -30.0), warm * 0.9, 6.0]) # lobby chandelier
	bake.append([Vector3(171.5, -1.5, -32.0), warm * 0.5, 5.0]) # stair
	bake.append([Vector3(185.5, -1.6, -31.0), warm * 0.55, 9.0]) # chandelier
	bake.append([Vector3(185.0, FLOOR + 0.2, -31.0), pink * 0.6, 7.0]) # the LED floor's spill
	bake.append([Vector3(186.0, FLOOR + 1.5, -40.5), Color(1.0, 0.6, 0.3) * 0.6, 7.0]) # the back bar
	bake.append([Vector3(196.5, FLOOR + 2.0, -31.0), pink * 0.7, 6.0]) # the LED wall
	for x in [179.5, 184.0, 188.5]:
		bake.append([Vector3(x, FLOOR + 1.0, -21.6), red * 0.55, 3.5]) # booth candles
	bake.append([Vector3(193.0, -3.0, -16.0), red * 0.8, 6.0]) # the VIP stair
	bake.append([Vector3(184.0, DEN_CEIL - 0.8, -6.0), warm * 0.65, 7.0]) # den chandeliers
	bake.append([Vector3(193.0, DEN_CEIL - 0.8, -6.0), warm * 0.55, 7.0])
	bake.append([Vector3(196.5, DEN_Y + 1.0, -6.0), red * 0.9, 6.0]) # the cages' red
	bake.append([Vector3(180.5, DEN_Y + 1.2, -9.0), red * 0.7, 4.5]) # IV bags


# ---------------------------------------------------------------- the lobby (street level)
func _lobby() -> void:
	var x0 := LOT.position.x + 0.4
	var x1 := LOT.end.x - 0.4
	var z0 := LOT.position.y + 0.4
	var z1 := LOT.end.y - 0.4
	var y := TOP_Y
	var CityScript = load("res://scripts/city.gd")
	for r in CityScript.rect_minus(Rect2(LOT.position.x, z0, LOT.size.x, z1 - z0), [STAIR_OPEN]):
		G("marble", "near").quad(Vector3(r[0], y, r[3]), Vector3(r[0], y, r[1]), Vector3(r[2], y, r[1]), Vector3(r[2], y, r[3]), Vector3.UP, Color(0.9, 0.85, 0.85))
		col_box(Vector3((r[0] + r[2]) * 0.5, y - 0.25, (r[1] + r[3]) * 0.5), Vector3(r[2] - r[0], 0.5, r[3] - r[1]))
	# the red carpet from the door to the stair
	G("carpet", "near").quad(Vector3(LOT.position.x, y + 0.006, DOOR.z + 0.8), Vector3(LOT.position.x, y + 0.006, DOOR.z - 0.8), Vector3(170.5, y + 0.006, DOOR.z - 0.8), Vector3(170.5, y + 0.006, DOOR.z + 0.8), Vector3.UP)
	# inside faces of the walls (plaster above a dark wainscot), the ceiling with a gold cove
	var walls := [[Vector3(x0, y, z1), Vector3(x0, y, DOOR.z + DOOR_HALF), Vector3(1, 0, 0)], [Vector3(x0, y, DOOR.z - DOOR_HALF), Vector3(x0, y, z0), Vector3(1, 0, 0)],
		[Vector3(x0, y, z0), Vector3(x1, y, z0), Vector3(0, 0, 1)], [Vector3(x1, y, z0), Vector3(x1, y, z1), Vector3(-1, 0, 0)], [Vector3(x1, y, z1), Vector3(x0, y, z1), Vector3(0, 0, -1)]]
	for w in walls:
		var a: Vector3 = w[0]
		var b: Vector3 = w[1]
		G("wood", "near").quad(a, a + Vector3(0, 1.1, 0), b + Vector3(0, 1.1, 0), b, w[2], Color(0.7, 0.6, 0.55))
		G("plaster", "near").quad(a + Vector3(0, 1.1, 0), a + Vector3(0, LOBBY_CEIL - y, 0), b + Vector3(0, LOBBY_CEIL - y, 0), b + Vector3(0, 1.1, 0), w[2])
		G("gold", "near").beam(a + Vector3(0, 1.12, 0) + (w[2] as Vector3) * 0.02, b + Vector3(0, 1.12, 0) + (w[2] as Vector3) * 0.02, 0.05, 0.05)
	G("plaster", "near").quad(Vector3(x0, LOBBY_CEIL, z0), Vector3(x0, LOBBY_CEIL, z1), Vector3(x1, LOBBY_CEIL, z1), Vector3(x1, LOBBY_CEIL, z0), Vector3.DOWN, Color(0.5, 0.4, 0.4))
	# the door's reveal, the coat check (south side), velvet drapes, a small chandelier
	G("dark", "near").quad(Vector3(LOT.position.x, y, DOOR.z - DOOR_HALF), Vector3(LOT.position.x, 3.6, DOOR.z - DOOR_HALF), Vector3(x0, 3.6, DOOR.z - DOOR_HALF), Vector3(x0, y, DOOR.z - DOOR_HALF), Vector3(0, 0, 1))
	G("dark", "near").quad(Vector3(x0, y, DOOR.z + DOOR_HALF), Vector3(x0, 3.6, DOOR.z + DOOR_HALF), Vector3(LOT.position.x, 3.6, DOOR.z + DOOR_HALF), Vector3(LOT.position.x, y, DOOR.z + DOOR_HALF), Vector3(0, 0, -1))
	G("wood", "near").box(Vector3(170.8, y + 0.55, z1 - 0.9), Vector3(3.6, 1.1, 0.6), Color(0.6, 0.45, 0.4), 8)
	G("gold", "near").box(Vector3(170.8, y + 1.12, z1 - 0.9), Vector3(3.7, 0.04, 0.7), Color.WHITE, 8)
	col_box(Vector3(170.8, y + 0.55, z1 - 0.9), Vector3(3.6, 1.1, 0.6))
	for k in 8:
		G("velvet", "near").box(Vector3(169.4 + k * 0.4, y + 2.0, z1 - 0.12), Vector3(0.3, 1.1, 0.04), Color(0.2 + 0.1 * (k % 3), 0.15, 0.15), 32)
	_drape(Vector3(x1 - 0.05, y, z1 - 0.2), Vector3(x1 - 0.05, y, z1 - 2.2), LOBBY_CEIL - y - 0.1, Vector3(-1, 0, 0), "near")
	_chandelier(Vector3(170.0, LOBBY_CEIL - 0.05, -29.4), 0.55, 0.9, "near")
	add_light(root_near, Vector3(170.0, 3.1, -29.4), Color(1.0, 0.65, 0.4), 1.4, 7.0)
	# brass rails round the stair opening (the stair side towards the lobby)
	var o := STAIR_OPEN
	G("gold", "near").beam(Vector3(o.position.x + 1.2, y + 1.0, o.end.y + 0.05), Vector3(o.end.x, y + 1.0, o.end.y + 0.05), 0.06, 0.06)
	for k in range(1, 6):
		G("gold", "near").cyl(Vector3(o.position.x + k * 1.2, y, o.end.y + 0.05), 0.025, 0.025, 1.0, 6)
	col_box(Vector3(o.get_center().x + 0.6, y + 0.55, o.end.y + 0.05), Vector3(o.size.x - 1.2, 1.1, 0.1))
	_sign("SANGUINE", Vector3(x1 - 0.06, 3.1, -29.8), Vector3(-1, 0, 0), 0.006, Color(1.0, 0.3, 0.6), root_near)


func _drape(a: Vector3, b: Vector3, h: float, n: Vector3, band := "deep") -> void:
	var L := a.distance_to(b)
	var k := maxi(2, int(L / 0.3))
	var dir := (b - a) / L
	for q in k:
		var p0 := a + dir * (L * q / k)
		var p1 := a + dir * (L * (q + 1) / k)
		var off := n * (0.08 if q % 2 == 0 else 0.0)
		var off1 := n * (0.0 if q % 2 == 0 else 0.08)
		var fn := (n + dir * (0.6 if q % 2 == 0 else -0.6)).normalized()
		G("velvet", band).quad(p0 + off, p0 + off + Vector3(0, h, 0), p1 + off1 + Vector3(0, h, 0), p1 + off1, fn)


func _chandelier(top: Vector3, r: float, drop: float, band := "deep") -> void:
	G("gold", band).beam(top, top - Vector3(0, drop * 0.5, 0), 0.03, 0.03)
	var c := top - Vector3(0, drop * 0.5, 0)
	for tier in 3:
		var rr := r * (1.0 - tier * 0.28)
		var y := c - Vector3(0, tier * drop * 0.22, 0)
		var k := 10 - tier * 2
		for s in k:
			var a0 := TAU * s / k
			var a1 := TAU * (s + 1) / k
			G("gold", band).beam(y + Vector3(cos(a0), 0, sin(a0)) * rr, y + Vector3(cos(a1), 0, sin(a1)) * rr, 0.025, 0.025)
			var p := y + Vector3(cos(a0), 0, sin(a0)) * rr
			G("crystal", band).box(p - Vector3(0, 0.12, 0), Vector3(0.035, 0.2, 0.035), Color.WHITE, 0)
			G("candle", band).sphere(p + Vector3(0, 0.05, 0), 0.03, 2, 5)
	G("crystal", band).sphere(c - Vector3(0, drop * 0.6, 0), r * 0.18, 3, 6)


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


# ---------------------------------------------------------------- the grand stair
func _stair() -> void:
	var n := 26
	var run := STAIR_BOT_X - STAIR_TOP_X
	var rise := TOP_Y - FLOOR
	var zc := (STAIR_Z0 + STAIR_Z1) * 0.5
	var w := STAIR_Z1 - STAIR_Z0
	for s in n:
		var xa := STAIR_BOT_X - run * (s + 1) / n
		var xb := STAIR_BOT_X - run * s / n
		var ytop := FLOOR + rise * (s + 1) / n
		G("marble", "near").box(Vector3((xa + xb) * 0.5, (ytop + FLOOR - 0.3) * 0.5, zc), Vector3(xb - xa, ytop - FLOOR + 0.3, w), Color(0.8, 0.75, 0.75), 8 | 16 | 32, 1.0)
		G("carpet", "near").box(Vector3((xa + xb) * 0.5, ytop + 0.005, zc), Vector3(xb - xa, 0.012, w - 0.8), Color.WHITE, 8)
	col_ramp(Vector3(STAIR_BOT_X, FLOOR, zc), Vector3(STAIR_TOP_X, TOP_Y, zc), w)
	# side walls (velvet-red plaster) from below the steps up to the lobby floor / the ceiling
	for side in [[STAIR_Z0, Vector3(0, 0, 1)], [STAIR_Z1, Vector3(0, 0, -1)]]:
		var z: float = side[0]
		var nn: Vector3 = side[1]
		var k := 6
		for q in k:
			var xa := STAIR_TOP_X + run * q / k
			var xb := STAIR_TOP_X + run * (q + 1) / k
			var ya := TOP_Y - rise * (q + 1) / k - 0.3
			var top := TOP_Y if xb <= STAIR_OPEN.end.x + 0.01 else CEIL
			if z == STAIR_Z1 and xb <= STAIR_OPEN.end.x + 0.01:
				top = TOP_Y - 0.02
			G("plaster", "near").quad(Vector3(xa, ya, z), Vector3(xa, top, z), Vector3(xb, top, z), Vector3(xb, ya, z), nn)
		G("gold", "near").beam(Vector3(STAIR_TOP_X, TOP_Y + 0.9, z + nn.z * 0.08), Vector3(STAIR_BOT_X, FLOOR + 0.9, z + nn.z * 0.08), 0.05, 0.05)
		col_box(Vector3((STAIR_TOP_X + STAIR_BOT_X) * 0.5, (TOP_Y + FLOOR) * 0.5 + 0.6, z - nn.z * 0.15), Vector3(run + 0.6, rise + 3.0, 0.3))
	# the ceiling over the lower flight (under the lobby's east wall and the street)
	var x_open := STAIR_OPEN.end.x
	G("plaster", "near").quad(Vector3(x_open, CEIL, STAIR_Z1), Vector3(x_open, CEIL, STAIR_Z0), Vector3(STAIR_BOT_X, CEIL, STAIR_Z0), Vector3(STAIR_BOT_X, CEIL, STAIR_Z1), Vector3.DOWN, Color(0.5, 0.4, 0.4))
	G("plaster", "near").quad(Vector3(x_open, CEIL, STAIR_Z1), Vector3(x_open, TOP_Y, STAIR_Z1), Vector3(x_open, TOP_Y, STAIR_Z0), Vector3(x_open, CEIL, STAIR_Z0), Vector3(-1, 0, 0), Color(0.5, 0.4, 0.4))
	col_box(Vector3(x_open + 0.2, (CEIL + TOP_Y) * 0.5, (STAIR_Z0 + STAIR_Z1) * 0.5), Vector3(0.4, TOP_Y - CEIL, w))
	# a neon arrow down over the stair
	G("neon_pink", "near").beam(Vector3(174.2, -1.0, zc - 0.6), Vector3(175.0, -1.0, zc), 0.05, 0.05)
	G("neon_pink", "near").beam(Vector3(174.2, -1.0, zc + 0.6), Vector3(175.0, -1.0, zc), 0.05, 0.05)


# ---------------------------------------------------------------- the dance floor hall
func _hall() -> void:
	var h := HALL
	var x0 := h.position.x
	var x1 := h.end.x
	var z0 := h.position.y
	var z1 := h.end.y
	var CityScript = load("res://scripts/city.gd")
	# the floor: dark marble round the LED floor, which is its own quad (the shader)
	for r in CityScript.rect_minus(h, [DANCE]):
		G("marble").quad(Vector3(r[0], FLOOR, r[3]), Vector3(r[0], FLOOR, r[1]), Vector3(r[2], FLOOR, r[1]), Vector3(r[2], FLOOR, r[3]), Vector3.UP)
	var d := DANCE
	G("led").quad(Vector3(d.position.x, FLOOR + 0.01, d.end.y), Vector3(d.position.x, FLOOR + 0.01, d.position.y), Vector3(d.end.x, FLOOR + 0.01, d.position.y), Vector3(d.end.x, FLOOR + 0.01, d.end.y), Vector3.UP, Color.WHITE, 0.0, Vector2(0, 0), Vector2(1, 1))
	G("gold").box(Vector3(d.get_center().x, FLOOR + 0.02, d.position.y), Vector3(d.size.x + 0.2, 0.04, 0.1), Color.WHITE, 8)
	G("gold").box(Vector3(d.get_center().x, FLOOR + 0.02, d.end.y), Vector3(d.size.x + 0.2, 0.04, 0.1), Color.WHITE, 8)
	G("gold").box(Vector3(d.position.x, FLOOR + 0.02, d.get_center().y), Vector3(0.1, 0.04, d.size.y), Color.WHITE, 8)
	G("gold").box(Vector3(d.end.x, FLOOR + 0.02, d.get_center().y), Vector3(0.1, 0.04, d.size.y), Color.WHITE, 8)
	col_box(Vector3(h.get_center().x, FLOOR - 0.25, h.get_center().y), Vector3(h.size.x, 0.5, h.size.y))
	# ceiling (black, gold ribs) and its collider
	G("dark").quad(Vector3(x0, CEIL, z0), Vector3(x0, CEIL, z1), Vector3(x1, CEIL, z1), Vector3(x1, CEIL, z0), Vector3.DOWN, Color(0.6, 0.6, 0.6))
	col_box(Vector3(h.get_center().x, CEIL + 0.2, h.get_center().y), Vector3(h.size.x, 0.4, h.size.y))
	for k in 5:
		var xx := x0 + 2.0 + k * 4.6
		G("gold").box(Vector3(xx, CEIL - 0.1, h.get_center().y), Vector3(0.12, 0.2, h.size.y), Color(0.7, 0.7, 0.7), 4)
	# walls: velvet drapes in bays between gold pilasters over a dark wainscot; the stair mouth
	# (west, z -33.4..-30.6) and the VIP stair mouth (south, x 191.5..194.5) left open
	_hall_wall(Vector3(x0, FLOOR, z1), Vector3(x0, FLOOR, STAIR_Z1), Vector3(1, 0, 0))
	_hall_wall(Vector3(x0, FLOOR, STAIR_Z0), Vector3(x0, FLOOR, z0), Vector3(1, 0, 0))
	_hall_wall(Vector3(x0, FLOOR, z0), Vector3(x1, FLOOR, z0), Vector3(0, 0, 1))
	_hall_wall(Vector3(x1, FLOOR, z0), Vector3(x1, FLOOR, z1), Vector3(-1, 0, 0))
	_hall_wall(Vector3(x1, FLOOR, z1), Vector3(VIP_X1, FLOOR, z1), Vector3(0, 0, -1))
	_hall_wall(Vector3(VIP_X0, FLOOR, z1), Vector3(x0, FLOOR, z1), Vector3(0, 0, -1))
	G("dark").quad(Vector3(x0, CEIL - 0.6, STAIR_Z1), Vector3(x0, CEIL, STAIR_Z1), Vector3(x0, CEIL, STAIR_Z0), Vector3(x0, CEIL - 0.6, STAIR_Z0), Vector3(1, 0, 0))
	col_box(Vector3(x0 - 0.2, -2.5, (z1 + STAIR_Z1) * 0.5), Vector3(0.4, 4.5, z1 - STAIR_Z1))
	col_box(Vector3(x0 - 0.2, -2.5, (STAIR_Z0 + z0) * 0.5), Vector3(0.4, 4.5, STAIR_Z0 - z0))
	col_box(Vector3(h.get_center().x, -2.5, z0 - 0.2), Vector3(h.size.x + 0.8, 4.5, 0.4))
	col_box(Vector3(x1 + 0.2, -2.5, h.get_center().y), Vector3(0.4, 4.5, h.size.y))
	col_box(Vector3((VIP_X1 + x1) * 0.5, -2.5, z1 + 0.2), Vector3(x1 - VIP_X1, 4.5, 0.4))
	col_box(Vector3((x0 + VIP_X0) * 0.5, -2.5, z1 + 0.2), Vector3(VIP_X0 - x0, 4.5, 0.4))
	# the chandelier over the floor and a mirror ball
	_chandelier(Vector3(185.2, CEIL, -31.0), 1.1, 1.6)
	G("gold").beam(Vector3(185.2, CEIL, -35.5), Vector3(185.2, CEIL - 0.6, -35.5), 0.02, 0.02)
	G("crystal").sphere(Vector3(185.2, CEIL - 0.9, -35.5), 0.32, 5, 10, Color(0.55, 0.55, 0.6))
	# haze: soft veils in the air over the floor
	for k in 4:
		var hp := Vector3(181.0 + k * 3.3, FLOOR + 1.6, -31.0 + sin(k * 2.3) * 3.0)
		var a := k * 0.8
		var rt := Vector3(cos(a), 0, sin(a))
		G("haze").quad(hp - rt * 3.5 - Vector3(0, 1.4, 0), hp - rt * 3.5 + Vector3(0, 1.6, 0), hp + rt * 3.5 + Vector3(0, 1.6, 0), hp + rt * 3.5 - Vector3(0, 1.4, 0), Vector3(-rt.z, 0, rt.x), Color(1, 1, 1, 0.55), 0.0, Vector2(0, 0), Vector2(1, 1))
	add_light(root_deep, Vector3(185.2, CEIL - 1.2, -31.0), Color(1.0, 0.6, 0.4), 1.2, 9.0, "breathe")


func _hall_wall(a: Vector3, b: Vector3, n: Vector3) -> void:
	var L := a.distance_to(b)
	if L < 0.05:
		return
	var dir := (b - a) / L
	G("wood").quad(a, a + Vector3(0, 1.0, 0), b + Vector3(0, 1.0, 0), b, n, Color(0.5, 0.4, 0.38))
	G("gold").beam(a + Vector3(0, 1.02, 0) + n * 0.03, b + Vector3(0, 1.02, 0) + n * 0.03, 0.05, 0.05)
	G("plaster").quad(a + Vector3(0, CEIL - FLOOR - 0.6, 0), a + Vector3(0, CEIL - FLOOR, 0), b + Vector3(0, CEIL - FLOOR, 0), b + Vector3(0, CEIL - FLOOR - 0.6, 0), n)
	_drape(a + Vector3(0, 1.05, 0) + n * 0.02, b + Vector3(0, 1.05, 0) + n * 0.02, CEIL - FLOOR - 1.65, n)
	var k := int(L / 3.2)
	for q in range(1, k + 1):
		var p := a + dir * (L * q / (k + 1))
		G("gold").box(p + n * 0.12 + Vector3(0, (CEIL - FLOOR) * 0.5, 0), Vector3(0.22, CEIL - FLOOR, 0.22), Color(0.8, 0.8, 0.8), 8 | 4)
		G("neon_red").box(p + n * 0.25 + Vector3(0, (CEIL - FLOOR) * 0.5 + 0.2, 0), Vector3(0.05, CEIL - FLOOR - 1.8, 0.05), Color.WHITE, 0)


# ---------------------------------------------------------------- the DJ booth and the lights
func _dj_and_lights() -> void:
	var b := DJ
	G("dark").box(Vector3(196.3, FLOOR + 0.3, b.z), Vector3(3.4, 0.6, 6.0), Color(0.8, 0.8, 0.8), 8)
	G("gold").box(Vector3(194.6, FLOOR + 0.6, b.z), Vector3(0.06, 0.04, 6.0), Color.WHITE, 8)
	col_box(Vector3(196.3, FLOOR + 0.3, b.z), Vector3(3.4, 0.6, 6.0))
	G("dark").box(Vector3(195.0, FLOOR + 1.1, b.z), Vector3(0.7, 1.0, 2.6), Color(0.6, 0.6, 0.6), 8)
	G("neon_pink").box(Vector3(194.64, FLOOR + 1.1, b.z), Vector3(0.02, 0.05, 2.6), Color.WHITE, 0)
	G("crystal").box(Vector3(195.0, FLOOR + 1.61, b.z - 0.6), Vector3(0.4, 0.02, 0.4), Color(0.3, 0.3, 0.5), 8)
	G("crystal").box(Vector3(195.0, FLOOR + 1.61, b.z + 0.6), Vector3(0.4, 0.02, 0.4), Color(0.3, 0.3, 0.5), 8)
	col_box(Vector3(195.0, FLOOR + 1.1, b.z), Vector3(0.7, 1.0, 2.6))
	# the LED wall behind him and the strobe bar over it
	G("screen").quad(Vector3(197.95, FLOOR + 0.8, b.z + 3.5), Vector3(197.95, CEIL - 0.3, b.z + 3.5), Vector3(197.95, CEIL - 0.3, b.z - 3.5), Vector3(197.95, FLOOR + 0.8, b.z - 3.5), Vector3(-1, 0, 0), Color.WHITE, 0.0, Vector2(0, 0), Vector2(1, 1))
	G("strobe").box(Vector3(197.6, CEIL - 0.15, b.z), Vector3(0.2, 0.12, 4.0), Color.WHITE, 0)
	strobe = add_light(root_deep, Vector3(194.0, CEIL - 0.4, b.z), Color(0.95, 0.95, 1.0), 0.0, 14.0, "strobe")
	# two moving spot heads on the ceiling, each with a visible beam cone
	for k in 2:
		var hp := Vector3(181.5 + k * 8.0, CEIL - 0.25, -31.0 + (k * 2 - 1) * 2.0)
		G("dark").box(hp + Vector3(0, 0.1, 0), Vector3(0.4, 0.2, 0.4), Color.WHITE, 0)
		# PERF (lag round): the head (a pivot) carries the light and the beam cone, so the light can be
		# switched off by the light budget while the beam keeps sweeping
		var head := Node3D.new()
		head.name = "SpotHead%d" % k
		head.position = hp
		root_deep.add_child(head)
		var sp := SpotLight3D.new()
		sp.light_color = Color(1.0, 0.1, 0.55) if k == 0 else Color(0.2, 0.45, 1.0)
		sp.light_energy = 7.0
		sp.spot_range = 9.0
		sp.spot_angle = 16.0
		sp.spot_attenuation = 0.8
		sp.shadow_enabled = false
		head.add_child(sp)
		var cone := MeshInstance3D.new()
		cone.mesh = _cone_mesh(3.6, 1.05)
		var cm := (mats["beam"] as StandardMaterial3D).duplicate() as StandardMaterial3D
		cm.albedo_color = Color(sp.light_color.r, sp.light_color.g, sp.light_color.b, 0.22)
		cone.material_override = cm
		cone.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		head.add_child(cone)
		spots.append([sp, cone, k * 2.1, head])
		budget_meshes += 1


## PERF (lag round): the light budget here: the two moving heads weigh most on the floor (their
## beams and the colour they throw are the room), the strobe goes by itself (tick_room).
func pick_lights() -> int:
	var cam: Camera3D = main.player.camera if main != null and main.player != null else null
	if cam == null:
		return 0
	var entries: Array = []
	for L in lights:
		if L[0] != strobe:
			entries.append([L[0], L[1], 1.0])
	if not fight:
		for s in spots:
			entries.append([s[0], 2.0, 1.2])
	return LightBudget.pick(entries, cam.global_position, maxi(LightBudget.cap() - (1 if strobe.visible else 0), 1))


func light_count() -> int:
	return LightBudget.count_on(lights) + LightBudget.count_on(spots.map(func(s): return s[0]))


## A cone along -Z (a spot's forward), alpha fading from the lens to the floor.
func _cone_mesh(length: float, radius: float) -> ArrayMesh:
	var v := PackedVector3Array()
	var cl := PackedColorArray()
	var idx := PackedInt32Array()
	var k := 12
	for s in k + 1:
		var a := TAU * s / k
		v.append(Vector3(cos(a) * 0.08, sin(a) * 0.08, 0))
		cl.append(Color(1, 1, 1, 1))
		v.append(Vector3(cos(a) * radius, sin(a) * radius, -length))
		cl.append(Color(1, 1, 1, 0))
	for s in k:
		var i := s * 2
		idx.append_array([i, i + 1, i + 2, i + 1, i + 3, i + 2])
	var arr := []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = v
	arr[Mesh.ARRAY_COLOR] = cl
	arr[Mesh.ARRAY_INDEX] = idx
	var m := ArrayMesh.new()
	m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	return m


# ---------------------------------------------------------------- the bar and the booths
func _bar_and_booths() -> void:
	var z0 := HALL.position.y
	# the bar (north wall): counter, brass foot rail, stools, the back bar glowing with bottles
	G("wood").box(Vector3(186.0, FLOOR + 0.55, z0 + 2.0), Vector3(13.0, 1.1, 0.8), Color(0.55, 0.3, 0.25), 8)
	G("marble").box(Vector3(186.0, FLOOR + 1.13, z0 + 2.0), Vector3(13.2, 0.06, 1.0), Color(1.4, 1.3, 1.3), 8)
	G("gold").beam(Vector3(179.5, FLOOR + 0.2, z0 + 2.5), Vector3(192.5, FLOOR + 0.2, z0 + 2.5), 0.04, 0.04)
	col_box(Vector3(186.0, FLOOR + 0.55, z0 + 2.0), Vector3(13.0, 1.1, 0.8))
	G("dark").box(Vector3(186.0, FLOOR + 1.5, z0 + 0.35), Vector3(13.0, 3.0, 0.5), Color(0.8, 0.8, 0.8), 8)
	for row in 3:
		G("gold").box(Vector3(186.0, FLOOR + 1.3 + row * 0.55, z0 + 0.62), Vector3(12.6, 0.03, 0.2), Color.WHITE, 8)
		for i in 26:
			var bx := 180.0 + i * 0.47 + (row % 2) * 0.2
			G("bottles").box(Vector3(bx, FLOOR + 1.45 + row * 0.55, z0 + 0.62), Vector3(0.08, 0.26 + 0.06 * ((i + row) % 3), 0.08), Color(1.0, 0.5 + 0.3 * ((i * 7) % 5) / 5.0, 0.4) * 0.9, 8)
	G("neon_red").box(Vector3(186.0, FLOOR + 3.0, z0 + 0.62), Vector3(12.6, 0.04, 0.04), Color.WHITE, 0)
	for i in 7:
		var sp := Vector3(180.5 + i * 1.8, FLOOR, z0 + 3.1)
		G("gold").cyl(sp, 0.03, 0.03, 0.75, 6)
		G("velvet").cyl(sp + Vector3(0, 0.75, 0), 0.2, 0.2, 0.08, 8, Color.WHITE, true)
	add_light(root_deep, Vector3(186.0, FLOOR + 2.4, z0 + 2.2), Color(1.0, 0.55, 0.3), 0.8, 6.0)
	# three red velvet booths along the south wall (curved backs as facets), tables with candles
	for bx in [179.5, 184.0, 188.5]:
		_booth(Vector3(bx, FLOOR, HALL.end.y - 1.4), PI, 1.5)


## A U-shaped velvet booth opening towards `yaw` (0 = +z), with a round table and a candle.
func _booth(c: Vector3, yaw: float, r: float, band := "deep") -> void:
	var b := Basis(Vector3.UP, yaw)
	var k := 7
	for s in k:
		var a0 := PI * 0.05 + PI * 0.9 * s / k + PI
		var a1 := PI * 0.05 + PI * 0.9 * (s + 1) / k + PI
		var am := (a0 + a1) * 0.5
		var dm := b * Vector3(cos(am), 0, sin(am))
		var seg := 2.0 * r * sin((a1 - a0) * 0.5)
		var bb := Basis(Vector3.UP, atan2(dm.x, dm.z))
		G("velvet", band).box(c + dm * r + Vector3(0, 0.6, 0), Vector3(seg + 0.05, 1.2, 0.3), Color(0.9, 0.9, 0.9), 8, 0.5, bb)
		G("velvet", band).box(c + dm * (r - 0.4) + Vector3(0, 0.22, 0), Vector3(seg + 0.05, 0.44, 0.55), Color(0.75, 0.75, 0.75), 8, 0.5, bb)
		col_box(c + dm * (r - 0.15) + Vector3(0, 0.5, 0), Vector3(seg + 0.05, 1.0, 0.8), bb)
		G("gold", band).box(c + dm * (r + 0.0) + Vector3(0, 1.21, 0), Vector3(seg + 0.05, 0.03, 0.32), Color.WHITE, 8, 0.5, bb)
	G("gold", band).cyl(c, 0.05, 0.05, 0.72, 6)
	G("marble", band).cyl(c + Vector3(0, 0.72, 0), 0.5, 0.5, 0.04, 12, Color(1.3, 1.2, 1.2), true)
	G("candle", band).cyl(c + Vector3(0, 0.76, 0), 0.04, 0.04, 0.1, 6, Color.WHITE, true)
	col_box(c + Vector3(0, 0.38, 0), Vector3(0.9, 0.76, 0.9))


# ---------------------------------------------------------------- the VIP stair
func _vip_stair() -> void:
	var n := 16
	var run := VIP_BOT_Z - VIP_TOP_Z # +8
	var rise := FLOOR - DEN_Y # 2.8
	var xc := (VIP_X0 + VIP_X1) * 0.5
	var w := VIP_X1 - VIP_X0
	for s in n:
		var za := VIP_TOP_Z + run * s / n
		var zb := VIP_TOP_Z + run * (s + 1) / n
		var ytop := FLOOR - rise * (s + 1) / n + rise / n
		G("marble").box(Vector3(xc, (ytop + DEN_Y - 0.3) * 0.5, (za + zb) * 0.5), Vector3(w, ytop - DEN_Y + 0.3, zb - za), Color(0.7, 0.6, 0.6), 8 | 1 | 2, 1.0)
		G("neon_red").box(Vector3(xc, ytop + 0.01, za + 0.03), Vector3(w - 0.2, 0.015, 0.03), Color.WHITE, 8)
	col_ramp(Vector3(xc, DEN_Y, VIP_BOT_Z), Vector3(xc, FLOOR, VIP_TOP_Z), w)
	for side in [[VIP_X0, Vector3(1, 0, 0)], [VIP_X1, Vector3(-1, 0, 0)]]:
		var x: float = side[0]
		var nn: Vector3 = side[1]
		G("stone").quad(Vector3(x, DEN_Y, VIP_BOT_Z), Vector3(x, CEIL, VIP_BOT_Z), Vector3(x, CEIL, VIP_TOP_Z), Vector3(x, DEN_Y, VIP_TOP_Z), nn, Color(0.6, 0.4, 0.4))
		G("iron").beam(Vector3(x + nn.x * 0.1, FLOOR + 0.9, VIP_TOP_Z), Vector3(x + nn.x * 0.1, DEN_Y + 0.9, VIP_BOT_Z), 0.05, 0.05)
		col_box(Vector3(x - nn.x * 0.2, (CEIL + DEN_Y) * 0.5, (VIP_TOP_Z + VIP_BOT_Z) * 0.5), Vector3(0.4, CEIL - DEN_Y, run))
	G("dark").quad(Vector3(VIP_X0, CEIL, VIP_TOP_Z), Vector3(VIP_X0, CEIL, VIP_BOT_Z), Vector3(VIP_X1, CEIL, VIP_BOT_Z), Vector3(VIP_X1, CEIL, VIP_TOP_Z), Vector3.DOWN)
	col_box(Vector3(xc, CEIL + 0.2, (VIP_TOP_Z + VIP_BOT_Z) * 0.5), Vector3(w, 0.4, run))
	# the VIP sign over the mouth and velvet ropes along the top edge's sides
	G("neon_pink").box(Vector3(xc, CEIL - 0.45, VIP_TOP_Z + 0.05), Vector3(1.6, 0.05, 0.05), Color.WHITE, 0)
	_sign("V I P", Vector3(xc, CEIL - 0.85, VIP_TOP_Z - 0.03), Vector3(0, 0, -1), 0.012, Color(1.0, 0.2, 0.6), root_deep)
	for s in [-1.0, 1.0]:
		var p := Vector3(xc + s * (w * 0.5 + 0.6), FLOOR, VIP_TOP_Z - 0.4)
		G("gold").cyl(p, 0.15, 0.15, 0.05, 8)
		G("gold").cyl(p, 0.035, 0.035, 0.95, 6)
		G("velvet").beam(p + Vector3(0, 0.85, 0), p + Vector3(-s * 0.6, 0.7, -1.0), 0.05, 0.05)


# ---------------------------------------------------------------- the blood den
func _den() -> void:
	var d := DEN
	var x0 := d.position.x
	var x1 := d.end.x
	var z0 := d.position.y
	var z1 := d.end.y
	var y := DEN_Y
	G("stone").quad(Vector3(x0, y, z1), Vector3(x0, y, z0), Vector3(x1, y, z0), Vector3(x1, y, z1), Vector3.UP, Color(0.5, 0.42, 0.42))
	col_box(Vector3(d.get_center().x, y - 0.25, d.get_center().y), Vector3(d.size.x, 0.5, d.size.y))
	G("dark").quad(Vector3(x0, DEN_CEIL, z0), Vector3(x0, DEN_CEIL, z1), Vector3(x1, DEN_CEIL, z1), Vector3(x1, DEN_CEIL, z0), Vector3.DOWN, Color(0.5, 0.35, 0.35))
	col_box(Vector3(d.get_center().x, DEN_CEIL + 0.2, d.get_center().y), Vector3(d.size.x, 0.4, d.size.y))
	# rugs
	for r in [Rect2(181.0, -10.0, 6.0, 4.0), Rect2(188.0, -6.0, 5.0, 4.5), Rect2(181.5, -4.5, 5.0, 3.5)]:
		G("carpet").quad(Vector3(r.position.x, y + 0.008, r.end.y), Vector3(r.position.x, y + 0.008, r.position.y), Vector3(r.end.x, y + 0.008, r.position.y), Vector3(r.end.x, y + 0.008, r.end.y), Vector3.UP)
		G("gold").box(Vector3(r.get_center().x, y + 0.012, r.get_center().y), Vector3(r.size.x - 0.4, 0.004, r.size.y - 0.4), Color(0.6, 0.3, 0.2), 8 | 1 | 2 | 16 | 32)
	# walls: stone with a pointed arch every 3.5 m, red glow in the recesses; the north wall open at
	# the VIP stair
	_den_wall(Vector3(x0, y, z1), Vector3(x0, y, z0), Vector3(1, 0, 0))
	_den_wall(Vector3(x0, y, z0), Vector3(VIP_X0, y, z0), Vector3(0, 0, 1))
	_den_wall(Vector3(VIP_X1, y, z0), Vector3(x1, y, z0), Vector3(0, 0, 1))
	_den_wall(Vector3(x1, y, z0), Vector3(x1, y, z1), Vector3(-1, 0, 0))
	_den_wall(Vector3(x1, y, z1), Vector3(x0, y, z1), Vector3(0, 0, -1))
	G("stone").quad(Vector3(VIP_X0, CEIL, z0), Vector3(VIP_X0, DEN_CEIL, z0), Vector3(VIP_X1, DEN_CEIL, z0), Vector3(VIP_X1, CEIL, z0), Vector3(0, 0, 1))
	col_box(Vector3(x0 - 0.2, -4.5, d.get_center().y), Vector3(0.4, 5.0, d.size.y))
	col_box(Vector3(x1 + 0.2, -4.5, d.get_center().y), Vector3(0.4, 5.0, d.size.y))
	col_box(Vector3(d.get_center().x, -4.5, z1 + 0.2), Vector3(d.size.x, 5.0, 0.4))
	col_box(Vector3((x0 + VIP_X0) * 0.5, -4.5, z0 - 0.2), Vector3(VIP_X0 - x0, 5.0, 0.4))
	col_box(Vector3((VIP_X1 + x1) * 0.5, -4.5, z0 - 0.2), Vector3(x1 - VIP_X1, 5.0, 0.4))
	# ribs across the vault from two pillars, one with chains
	for pp in [Vector3(186.0, y, -6.0), Vector3(191.5, y, -6.0)]:
		G("stone").cyl(pp, 0.45, 0.4, DEN_CEIL - y, 10, Color(0.6, 0.55, 0.52))
		G("stone").cyl(pp, 0.6, 0.5, 0.4, 10, Color(0.55, 0.5, 0.48))
		col_box(pp + Vector3(0, 2.0, 0), Vector3(0.9, 4.0, 0.9))
		for cn in [Vector3(x0, DEN_CEIL, z0), Vector3(x1, DEN_CEIL, z0), Vector3(x0, DEN_CEIL, z1), Vector3(x1, DEN_CEIL, z1)]:
			G("stone").beam(pp + Vector3(0, DEN_CEIL - y - 0.05, 0), cn + Vector3(0, -0.05, 0), 0.25, 0.18, Color(0.5, 0.45, 0.42))
	var cp := Vector3(191.5, y, -6.0)
	for k in 4:
		var a := TAU * k / 4.0 + 0.4
		var p0 := cp + Vector3(cos(a) * 0.46, 2.6, sin(a) * 0.46)
		var p1 := cp + Vector3(cos(a) * 0.5, 1.2 + 0.2 * k, sin(a) * 0.5)
		for s in 6:
			G("iron").box(p0.lerp(p1, s / 6.0), Vector3(0.05, 0.12, 0.05), Color.WHITE, 0)
		G("iron").box(p1 - Vector3(0, 0.1, 0), Vector3(0.18, 0.18, 0.03), Color.WHITE, 0)
	G("iron").box(cp + Vector3(0, 2.6, 0), Vector3(1.0, 0.1, 1.0), Color.WHITE, 8)
	# chandeliers
	_chandelier(Vector3(184.0, DEN_CEIL, -6.0), 0.9, 1.3)
	_chandelier(Vector3(194.5, DEN_CEIL, -3.0), 0.7, 1.0)
	# booths
	_booth(Vector3(183.0, y, -1.6), PI, 1.5)
	_booth(Vector3(181.0, y, -8.5), PI * 0.5, 1.4)
	# IV stands with blood bags (west), cages (east), the blood basin, candles
	for k in 3:
		var ip := Vector3(179.8, y, -11.0 + k * 0.9)
		G("iron").cyl(ip, 0.02, 0.02, 1.9, 6)
		G("iron").beam(ip + Vector3(-0.15, 1.88, 0), ip + Vector3(0.15, 1.88, 0), 0.02, 0.02)
		G("blood").box(ip + Vector3(0.12, 1.62, 0), Vector3(0.14, 0.28, 0.05), Color.WHITE, 0)
		G("blood").beam(ip + Vector3(0.12, 1.48, 0), ip + Vector3(0.6, 0.7, 0.3), 0.01, 0.01)
	for k in 2:
		var cg := Vector3(196.6, y, -9.5 + k * 3.2)
		for s in 12:
			var a := TAU * s / 12.0
			G("iron").beam(cg + Vector3(cos(a) * 0.75, 0, sin(a) * 0.75), cg + Vector3(cos(a) * 0.75, 2.3, sin(a) * 0.75), 0.03, 0.03)
		G("iron").cyl(cg + Vector3(0, 2.3, 0), 0.8, 0.1, 0.6, 12)
		G("iron").cyl(cg, 0.8, 0.8, 0.08, 12)
		G("neon_red").sphere(cg + Vector3(0, 2.0, 0), 0.06, 2, 5)
		col_box(cg + Vector3(0, 1.2, 0), Vector3(1.6, 2.4, 1.6))
	var bp := Vector3(196.6, y, -1.6)
	G("stone").cyl(bp, 0.35, 0.3, 0.8, 10, Color(0.6, 0.55, 0.52))
	G("gold").cyl(bp + Vector3(0, 0.8, 0), 0.4, 0.7, 0.3, 12)
	G("blood").cyl(bp + Vector3(0, 1.06, 0), 0.62, 0.62, 0.01, 12, Color.WHITE, true)
	col_box(bp + Vector3(0, 0.55, 0), Vector3(1.3, 1.1, 1.3))
	for i in 14:
		var p := Vector3(rng.randf_range(x0 + 0.4, x1 - 0.4), y, z1 - 0.25 if i % 2 == 0 else z0 + 0.3)
		if i % 3 == 0:
			p = Vector3(x1 - 0.3, y, rng.randf_range(z0 + 0.5, z1 - 0.5))
		G("candle").cyl(p, 0.04, 0.04, 0.15 + 0.12 * (i % 3), 6, Color(0.9, 0.85, 0.75), true)
	for k in 3:
		var hp := Vector3(183.0 + k * 4.5, y + 1.0, -6.0 + sin(k) * 2.0)
		var rt := Vector3(cos(k * 1.3), 0, sin(k * 1.3))
		G("haze").quad(hp - rt * 3.0 - Vector3(0, 0.9, 0), hp - rt * 3.0 + Vector3(0, 1.2, 0), hp + rt * 3.0 + Vector3(0, 1.2, 0), hp + rt * 3.0 - Vector3(0, 0.9, 0), Vector3(-rt.z, 0, rt.x), Color(1, 0.7, 0.7, 0.6), 0.0, Vector2(0, 0), Vector2(1, 1))
	add_light(root_deep, Vector3(184.0, DEN_CEIL - 1.0, -6.0), Color(1.0, 0.55, 0.35), 1.2, 9.0, "breathe")
	add_light(root_deep, Vector3(195.5, y + 1.5, -5.0), Color(1.0, 0.1, 0.08), 1.6, 8.0, "breathe")
	add_light(root_deep, Vector3(193.0, -3.0, -16.0), Color(1.0, 0.15, 0.25), 1.0, 7.0)
	# the hoard
	add_cache(Vector3(188.5, y, -10.8), 0.0, true, root_deep)
	add_cache(Vector3(197.0, y, -11.2), PI * 0.5, false, root_deep)
	# the Court at table: three and a Courtier, feeding
	specs = [
		{"kind": 0, "pos": Vector3(183.0, y, -3.0), "yaw": PI, "group": "den"},
		{"kind": 0, "pos": Vector3(182.6, y, -8.5), "yaw": -PI * 0.5, "group": "den"},
		{"kind": 0, "pos": Vector3(195.0, y, -8.0), "yaw": PI * 0.5, "group": "den"},
		{"kind": 0, "pos": Vector3(189.0, y, -4.0), "yaw": PI, "group": "den", "elite": "courtier", "ename": "Lady Sabine of Sanguine"},
	]


func _den_wall(a: Vector3, b: Vector3, n: Vector3) -> void:
	var L := a.distance_to(b)
	if L < 0.05:
		return
	var dir := (b - a) / L
	var hh := DEN_CEIL - DEN_Y
	G("stone").quad(a, a + Vector3(0, hh, 0), b + Vector3(0, hh, 0), b, n, Color(0.55, 0.45, 0.45))
	var k := int(L / 3.5)
	for q in k:
		var c := a + dir * (L * (q + 0.5) / k)
		var hw := 0.9
		var top := 3.6
		# the arch frame: two jambs and the pointed head as four stones
		G("stone").box(c - dir * hw + n * 0.12 + Vector3(0, 1.3, 0), Vector3(0.28, 2.6, 0.28) if absf(dir.x) < 0.5 else Vector3(0.28, 2.6, 0.28), Color(0.62, 0.55, 0.52), 8)
		G("stone").box(c + dir * hw + n * 0.12 + Vector3(0, 1.3, 0), Vector3(0.28, 2.6, 0.28), Color(0.62, 0.55, 0.52), 8)
		G("stone").beam(c - dir * hw + n * 0.12 + Vector3(0, 2.6, 0), c + n * 0.12 + Vector3(0, top, 0), 0.26, 0.26, Color(0.62, 0.55, 0.52), n)
		G("stone").beam(c + dir * hw + n * 0.12 + Vector3(0, 2.6, 0), c + n * 0.12 + Vector3(0, top, 0), 0.26, 0.26, Color(0.62, 0.55, 0.52), n)
		# the recess glows red
		G("neon_red").quad(c - dir * (hw - 0.2) + n * 0.03 + Vector3(0, 0.1, 0), c - dir * (hw - 0.2) + n * 0.03 + Vector3(0, 2.5, 0), c + dir * (hw - 0.2) + n * 0.03 + Vector3(0, 2.5, 0), c + dir * (hw - 0.2) + n * 0.03 + Vector3(0, 0.1, 0), n, Color(0.12, 0.01, 0.015))


# ---------------------------------------------------------------- the people
func _people() -> void:
	crowd = Crowd.new()
	crowd.name = "Crowd"
	crowd.club = self
	root_deep.add_child(crowd)
	var web := OS.has_feature("web") or Settings.quality <= 1
	var n := int(round(24.0 * clampf(Settings.crowd_density, 0.4, 1.0)))
	crowd.spawn(n, DANCE.grow(-0.6), FLOOR, DJ, 3, rng)
	crowd.web_tier = web
	if web:
		crowd.set_limit(web_dancers())
	crowd.add_figure(Vector3(196.0, FLOOR + 0.6, DJ.z), -PI * 0.5, "dj", rng)
	crowd.add_figure(Vector3(196.6, DEN_Y + 0.08, -9.5), PI * 0.5, "slump", rng)
	crowd.add_figure(Vector3(183.0, DEN_Y + 0.45, -0.9), PI, "slump", rng)
	crowd.exit_path = [Vector3(STAIR_BOT_X + 0.6, FLOOR, -32.0), Vector3(STAIR_BOT_X - 0.2, FLOOR, -32.0), Vector3(STAIR_TOP_X - 0.3, TOP_Y, -32.0),
		Vector3(167.0, TOP_Y, -30.2), Vector3(165.5, TOP_Y, -30.0), Vector3(162.5, TOP_Y, -30.0)]


const WEB_DANCERS := 14
## PERF (lag round): skinned dancers on the web per tier (Very Low, Low, Medium, High); each is a
## skinned mesh with its own skeleton pass and bone updates
const WEB_DANCERS_TIER := [7, 10, WEB_DANCERS, 18]


static func web_dancers() -> int:
	var t := int(Settings.tier)
	return WEB_DANCERS if t > 3 else int(WEB_DANCERS_TIER[clampi(t, 0, 3)])


# ================================================================ the music
## A 4-bar four-to-the-floor loop at 124 BPM, synthesised in chunks over a few frames the first time
## Sol comes near: kick on every beat, an open hat on the off-beat, a clap on 2 and 4, a dark minor
## bassline in eighths and a low detuned pad.
const RATE := 22050


func _music_player() -> void:
	music = AudioStreamPlayer3D.new()
	music.name = "ClubMusic"
	music.position = DJ + Vector3(0, 1.5, 0)
	music.bus = "SFX" # diegetic: the speakers in the room, not a score
	music.unit_size = 9.0
	music.max_distance = 55.0
	music.volume_db = -3.0
	music.attenuation_filter_cutoff_hz = 6000.0
	root_near.add_child(music)


static func loop_len() -> int:
	return int(RATE * 60.0 / BPM_ * 16.0)


const BPM_ := 124.0
const MUSIC_IN_DB := -3.0 # on the dance floor
const MUSIC_OUT_DB := -13.0 # through the walls: the lobby, the stair top, the street at the door


## Synthesise [from, to) samples into buf.
static func synth(buf: PackedFloat32Array, from: int, to: int) -> void:
	var spb := RATE * 60.0 / BPM_ # samples per beat
	var bass_notes := [55.0, 55.0, 65.41, 55.0, 49.0, 55.0, 61.74, 49.0] # A1 A1 C2 A1 G1 A1 B1 G1
	for i in range(from, to):
		var t := float(i) / RATE
		var bpos := float(i) / spb
		var beat := int(bpos)
		var fb := bpos - beat
		var tb := fb * spb / RATE # seconds since the beat
		# kick
		var kf := 45.0 + 85.0 * exp(-tb * 30.0)
		var s := 0.85 * sin(TAU * kf * tb) * exp(-tb * 7.0)
		# open hat on the off-beat (hashed noise)
		var off := fb - 0.5
		if off >= 0.0:
			var to_ := off * spb / RATE
			var nz := fmod(sin(float(i) * 12.9898) * 43758.5453, 1.0) * 2.0 - 1.0
			s += 0.16 * nz * exp(-to_ * 26.0)
		# clap on 2 and 4
		if beat % 2 == 1:
			var nz2 := fmod(sin(float(i) * 78.233) * 12345.678, 1.0) * 2.0 - 1.0
			s += 0.22 * nz2 * (exp(-tb * 18.0) + 0.5 * exp(-maxf(tb - 0.012, 0.0) * 30.0) * float(tb > 0.012))
		# bass in eighths (off-beat emphasis)
		var eighth := int(bpos * 2.0)
		var fe := bpos * 2.0 - eighth
		var f: float = bass_notes[(eighth / 2) % bass_notes.size()]
		var env := minf(fe * 20.0, 1.0) * exp(-fe * 2.5) * (1.0 if eighth % 2 == 1 else 0.55)
		var ph := fmod(t * f, 1.0)
		s += 0.22 * env * (ph * 2.0 - 1.0) * 0.6 + 0.2 * env * sin(TAU * f * t)
		# pad: A minor, slow swell over the loop
		var sw := 0.5 + 0.5 * sin(TAU * float(i) / (spb * 16.0))
		s += 0.045 * sw * (sin(TAU * 220.0 * t) + sin(TAU * 261.63 * 1.003 * t) + sin(TAU * 329.63 * 0.997 * t))
		buf[i] = clampf(s * 0.8, -1.0, 1.0)


## PERF (lag round): the loop is synthesised in the background from the start of the night, in
## small slices inside a time budget per frame (it used to be 12000 samples a frame once Sol came
## near: 26-42 ms frames natively, ~100 ms on the web, for the first seconds in the club), and each
## slice is encoded to 16 bits as it's made (the old one-frame encode of the whole loop was a hitch
## of its own).
const MUSIC_BUDGET_US := 900
const MUSIC_SLICE := 512

var _mbuf := PackedFloat32Array() # members, not Dictionary values: a packed array taken out of a
var _mbytes := PackedByteArray() # Dictionary and written to is copied whole (copy on write)
var _mi := -1

func _music_tick(budget_us := MUSIC_BUDGET_US) -> void:
	if music.stream != null:
		return
	var n: int = loop_len()
	if _mi < 0:
		_mbuf.resize(n)
		_mbytes.resize(n * 2)
		_mi = 0
	var t0 := Time.get_ticks_usec()
	while _mi < n and Time.get_ticks_usec() - t0 < budget_us:
		var from := _mi
		_mi = mini(from + MUSIC_SLICE, n)
		synth(_mbuf, from, _mi)
		for i in range(from, _mi):
			_mbytes.encode_s16(i * 2, int(_mbuf[i] * 30000.0))
	if _mi >= n:
		var w := AudioStreamWAV.new()
		w.format = AudioStreamWAV.FORMAT_16_BITS
		w.mix_rate = RATE
		w.stereo = false
		w.data = _mbytes
		w.loop_mode = AudioStreamWAV.LOOP_FORWARD
		w.loop_begin = 0
		w.loop_end = n
		music.stream = w
		_mbuf = PackedFloat32Array()
		_mbytes = PackedByteArray()


## Finish the loop now (tests).
func finish_music() -> void:
	if music != null:
		_music_tick(1 << 40)


# ================================================================ runtime
func floor_at(x: float, z: float) -> float:
	if z > STAIR_Z0 - 0.3 and z < STAIR_Z1 + 0.3 and x < STAIR_BOT_X and x >= STAIR_TOP_X - 0.5:
		return lerpf(TOP_Y, FLOOR, clampf((x - STAIR_TOP_X) / (STAIR_BOT_X - STAIR_TOP_X), 0.0, 1.0))
	if LOT.has_point(Vector2(x, z)):
		return TOP_Y
	if x > VIP_X0 - 0.3 and x < VIP_X1 + 0.3 and z > VIP_TOP_Z and z < VIP_BOT_Z:
		return lerpf(FLOOR, DEN_Y, (z - VIP_TOP_Z) / (VIP_BOT_Z - VIP_TOP_Z))
	if z >= VIP_BOT_Z:
		return DEN_Y
	return FLOOR


func near_entrance(pp: Vector3) -> bool:
	return Vector2(pp.x - DOOR.x, pp.z - DOOR.z).length() < 30.0


func in_den(p: Vector3) -> bool:
	return p.y < FLOOR - 0.6 and p.z > VIP_TOP_Z + 2.0 and zone.has_point(Vector2(p.x, p.z))


func in_hall(p: Vector3) -> bool:
	return p.y < -1.6 and p.y > FLOOR - 0.8 and HALL.grow(0.5).has_point(Vector2(p.x, p.z))


func tick_room(delta: float, pp: Vector3) -> void:
	super.tick_room(delta, pp)
	if music != null:
		var want: bool = not fight and music.stream != null
		# on the floor it is loud and bright; from the lobby stair and the street it is the bass
		# through the walls (quieter, the highs gone)
		var on_floor: bool = inside and pp.y < -1.6
		music.attenuation_filter_cutoff_hz = move_toward(music.attenuation_filter_cutoff_hz, 6000.0 if on_floor else 700.0, delta * 12000.0)
		if want and not music.playing:
			music.volume_db = MUSIC_IN_DB if on_floor else MUSIC_OUT_DB
			music.play()
		elif want:
			music.volume_db = move_toward(music.volume_db, MUSIC_IN_DB if on_floor else MUSIC_OUT_DB, delta * 12.0)
		elif music.playing:
			music.volume_db = move_toward(music.volume_db, -60.0, delta * 40.0)
			if music.volume_db <= -59.0:
				music.stop()
				music.volume_db = MUSIC_IN_DB
	var calm: bool = Settings.reduce_flashing
	led_mat.set_shader_parameter("calm", 1.0 if calm else 0.0)
	screen_mat.set_shader_parameter("calm", 1.0 if calm else 0.0)
	if not root_deep.visible:
		return
	# the moving heads sweep, the strobe fires in bursts on the beat (a slow soft pulse instead under
	# reduce_flashing), all of it stops once the fight is on (the house lights: a dim red)
	for s in spots:
		var head: Node3D = s[3]
		var ph: float = s[2]
		head.rotation = Vector3(-PI * 0.5 + sin(_t * 0.7 + ph) * 0.55, sin(_t * 0.45 + ph * 1.7) * 0.8, 0.0)
		head.visible = not fight
	var beat := _t * BPM_ / 60.0
	var e := 0.0
	if not fight:
		if calm:
			e = 0.6 + 0.4 * sin(_t * 1.2)
			e *= 0.5
		else:
			var burst := fmod(beat, 16.0) >= 12.0 # the last bar of four
			e = (5.0 if fmod(beat * 4.0, 1.0) < 0.25 else 0.0) if burst else 0.0
	strobe.light_energy = e
	# PERF (lag round): the strobe is a real light only while it fires (an unlit light still costs a
	# pass over everything in its 14 m), and only from Medium up; the strobe bar flashes regardless
	strobe.visible = e > 0.02 and LightBudget.cap() >= 3
	strobe_mat.albedo_color = Color(1, 1, 1) * (0.3 + e * 1.2)


func _process(delta: float) -> void:
	super._process(delta)
	if music != null and music.stream == null:
		_music_tick()
	if main == null or main.player == null:
		return
	var p = main.player
	var pp: Vector3 = p.global_position
	var au := get_node_or_null("/root/Audio")
	if au != null and "club" in au:
		au.club = root_near.visible and (inside or LOT.grow(0.3).has_point(Vector2(pp.x, pp.z))) and not fight
	# no rain falling in the lobby (it has a roof)
	var rain: Node3D = main.atmo.rain if main.atmo != null else null
	if rain != null and not inside:
		var in_lobby := LOT.has_point(Vector2(pp.x, pp.z)) and pp.y > -1.6
		if in_lobby and not _rain_hid:
			_rain_was = rain.visible
			rain.visible = false
			_rain_hid = true
		elif not in_lobby and _rain_hid:
			rain.visible = _rain_was
			_rain_hid = false
	if fight or not inside:
		return
	# fighting starts: Sol swings on the floor, walks into the den, or something down here is roused
	var swung: bool = in_hall(pp) and float(p.get("swing_t") if p.get("swing_t") != null else 0.0) > 0.0
	if in_den(pp):
		den_entered = true
	if swung or den_entered or _any_roused():
		start_fight()


func _any_roused() -> bool:
	for m in members:
		if m.get("roused", false) and is_instance_valid(m.e) and not m.e.dead and m.e.global_position.y > FLOOR - 0.8:
			return true
	return false


## The disguised ones show themselves (real vampires where they danced), the crowd runs, the
## music cuts.
func start_fight() -> void:
	if fight:
		return
	fight = true
	if crowd != null:
		for r in crowd.panic():
			var s := {"kind": 0, "pos": r.pos, "yaw": r.yaw, "group": "floor"}
			specs.append(s)
			var e := _spawn_one(s)
			members.append({"spec": s, "e": e, "roused": true})
			reveal_count += 1
			HFxPuff(r.pos)
	if main.hud != null:
		main.hud.popup("THE COURT DROPS ITS MASKS")
	var au := get_node_or_null("/root/Audio")
	if au != null:
		au.play("vamp_hiss", 0.0)
	if den_entered:
		rouse_group("den")


func HFxPuff(pos: Vector3) -> void:
	var HFx = load("res://scripts/hunt/hunt_fx.gd")
	if HFx != null and HFx.has_method("puff"):
		HFx.puff(main, pos + Vector3(0, 1.0, 0), Color(0.35, 0.02, 0.05), 10, 0.16, 1.4)


func _on_enter(au) -> void:
	if au != null and "club" in au:
		au.club = true


func _on_exit(au) -> void:
	if au != null and "club" in au:
		au.club = false


func setup_poi(p) -> void:
	p.type = "club"
	p.display_name = "Sanguine"
	p.def = {"label": "Sanguine", "color": Color(1.0, 0.25, 0.6), "tithe": 120, "reward": 2, "day": [], "night": [],
		"blurb": "The Court's club on the Mile. Dance if you like; the VIP den downstairs is where they feed."}
	p.position = Vector3(DOOR.x - 2.0, 0, DOOR.z)


# ---------------------------------------------------------------- the test flag
var _flag_done := false


func _physics_process(_d: float) -> void:
	if _flag_done or main == null or not main.started:
		return
	if main.hunt != null and String(main.hunt.state) in ["idle", "deploy"]:
		return
	_flag_done = true
	if "--club" in OS.get_cmdline_user_args() or main._url_flag("club"):
		drop_sol_at_entrance()


## ?club / --club: Sol on the Mile's east sidewalk in front of Sanguine's door, facing it.
func drop_sol_at_entrance() -> void:
	var p = main.player
	p.global_position = STREET + Vector3(0, 0.15, 0)
	p.velocity = Vector3.ZERO
	p.facing = PI * 0.5
	p.cam_yaw = -PI * 0.5
	p.visual.rotation.y = PI * 0.5
	p.has_safe = false
