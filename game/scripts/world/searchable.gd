class_name Searchables
extends Node3D
## RE-STYLE INTERACTION (owner backlog #1, the Requiem bar): searchable furniture in the interiors.
## Drawers, cabinets, lockers, wardrobes, desks, footlockers, medicine cabinets, safes and
## strongboxes whose doors, drawers and lids animate open while Sol reaches in with his left hand
## (sol_draw_ik.gd, as the pill gesture does), a soft light inside, a creak, and what's in them goes
## straight into the Coat (Tithe flies to him as motes). Locks:
##   ""        open
##   "pick"    a simple lock: one Lockpick from the Coat (item_db.gd "lockpick"), used up
##   "key:ID"  a key found in another container of the same building (contents "key:ID")
##   "code"    a safe / strongbox dial: the building's 3-4 digit code is on a note nearby (code_ui.gd)
##   "sealed"  warped shut: needs the pry bar, found from the second night on (has_pry_bar)
## Readable notes lie on tables and floors (note_ui.gd), and two whetstones per Hunt route hone Sol's
## blade (player.gd edge). Searched furniture stays searched: the door left ajar, the glint gone.
##
## Budget: every building is three MultiMeshes (wood boxes, metal boxes, additive glow quads) and one
## StaticBody3D, all of it built from one unit box mesh with per-instance size, tint and baked light
## (INSTANCE_CUSTOM), so the furniture costs three draws per building and no real lights. Opening
## moves a handful of instance transforms for half a second. Placement data: world/search_spots.gd.
##
## Hooks: main.gd builds this before the navmesh bake (SEARCH HOOK) and asks ui_open() in
## menu_open(); player.gd reads edge / borrowed weapons; the smoke test (tests/search_checks.gd)
## drives open(), try_code() and the rest directly.

const Spots = preload("res://scripts/world/search_spots.gd")
const ItemDB = preload("res://scripts/items/item_db.gd")
const MKit = preload("res://scripts/map/manor_kit.gd")
const HFx = preload("res://scripts/hunt/hunt_fx.gd")
const NoteUI = preload("res://scripts/ui/note_ui.gd")
const CodeUI = preload("res://scripts/ui/code_ui.gd")
const NotesData = preload("res://scripts/story/notes_data.gd") # STORY: the campaign's notes and codes
const Campaign = preload("res://scripts/story/campaign.gd")

const REACH := 1.25 # flat metres from the container's front point
const OPEN_TIME := 0.5 # the door / drawer / lid swing
const TAKE_AT := 0.62 # seconds after the press the contents are taken
const DRAW_RANGE := 42.0
const CYCLE := 1.25 # the whole open beat (Sol is rooted for ~0.55 s of it)

const FURN_SHADER := """
shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx, cull_back;
// Searchable furniture: one unit box per instance. INSTANCE_CUSTOM.xyz is the box size (m), .w the
// baked light where it stands; COLOR the tint. The grain is mapped in the box's own frame, so it
// stays on a door as it swings.
uniform sampler2D grain : source_color, filter_linear_mipmap, repeat_enable;
uniform float metal = 0.0;
uniform float rough = 0.7;
uniform float tex_amt = 1.0;
uniform float amb = 0.32;
varying vec3 lp;
varying vec3 ln;
varying float lit;
void vertex() {
	lp = VERTEX * INSTANCE_CUSTOM.xyz;
	ln = abs(NORMAL);
	lit = INSTANCE_CUSTOM.w;
}
void fragment() {
	vec3 w = ln / max(ln.x + ln.y + ln.z, 0.001);
	vec3 t = texture(grain, lp.zy * 1.3).rgb * w.x + texture(grain, lp.xz * 1.3).rgb * w.y + texture(grain, lp.xy * vec2(1.3, 0.45)).rgb * w.z;
	vec3 a = COLOR.rgb * mix(vec3(1.0), t * 1.6, tex_amt);
	ALBEDO = a;
	METALLIC = metal;
	ROUGHNESS = rough;
	EMISSION = a * amb * lit;
}
"""
const GLOW_SHADER := """
shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_disabled, shadows_disabled;
// The soft light inside an opened container (a big quad: its light fills the opening, square to it,
// brighter low where it pools, never a round disc) and the faint glint on one not yet searched (a
// small quad: a star that catches the light now and then, RE-style). The instance's size tells them
// apart (the MultiMesh instance transform is in MODEL_MATRIX).
varying float small;
varying float ph;
void vertex() {
	small = step(length(MODEL_MATRIX[0].xyz), 0.3);
	ph = fract(dot(MODEL_MATRIX[3].xyz, vec3(0.37, 0.11, 0.71)));
}
void fragment() {
	vec2 d = UV * 2.0 - 1.0;
	if (small > 0.5) {
		float t = fract(TIME * 0.4 + ph);
		float pulse = smoothstep(0.0, 0.06, t) * (1.0 - smoothstep(0.06, 0.3, t));
		float ax = abs(d.x); float ay = abs(d.y);
		float rays = exp(-ax * 30.0) * max(1.0 - ay, 0.0) + exp(-ay * 30.0) * max(1.0 - ax, 0.0);
		float l2 = dot(d, d);
		float a = exp(-l2 * 40.0) * (0.35 + pulse) + rays * pulse * 0.9 + exp(-l2 * 8.0) * 0.08;
		ALBEDO = COLOR.rgb * a * COLOR.a * 1.6;
	} else {
		vec2 e = max(abs(d) - vec2(0.5, 0.45), vec2(0.0));
		float box = 1.0 - clamp(length(e) / 0.5, 0.0, 1.0);
		box *= box;
		float low = 0.65 + 0.35 * UV.y; // light pools low in the opening
		ALBEDO = COLOR.rgb * box * low * COLOR.a * 0.75;
	}
}
"""

const NAMES := {"drawers": "Chest of Drawers", "cabinet": "Cabinet", "locker": "Locker", "wardrobe": "Wardrobe", "desk": "Desk",
	"footlocker": "Footlocker", "medicine": "Medicine Cabinet", "safe": "Safe", "strongbox": "Strongbox", "toolchest": "Tool Chest"}

var main
var buildings: Array = [] # {id, name, group, mm_w, mm_m, mm_g, body, code, frame}
var containers: Array = [] # see _add_container
var notes: Array = [] # {id, building, pos (world), glint (glow idx), read, b}
var whetstones: Array = [] # {pos (world), front, b, wheel parts, used}
var keys := {} # key id -> true (run-scoped)
var has_pry_bar := false
var read_notes := {} # note id -> true
var prompt := ""
var target = null # the container / note / whetstone in reach
var busy := {} # the container being opened: {c, t}
var opened_count := 0
var last_taken: Array = [] # what the last container gave (tests): ["blood_tablet", "tithe:30", ...]
var last_taken_n: Dictionary = {} # tests: item id -> how many the last container gave (a roll can give 2)
var note_ui: CanvasLayer
var code_ui: CanvasLayer
var _reach_ik: Node
var _reach_t := 0.0
var _reach_at := Vector3.ZERO
var _creaks: Array = []
var _sfx: AudioStreamPlayer3D
var _anim: Array = [] # containers animating: {c, t, from, to, dur}
var _hone := {} # a whetstone in use: {w, t}
var rng := RandomNumberGenerator.new()
var budget_draws := 0
# Enemy weapons on the ground (a vampire or thrall dropped it): {kind "weapon", node, pos, w, t}
const DROPS := [
	{"id": "foundry_cleaver", "name": "cleaver", "dmg": 34.0, "swings": 6},
	{"id": "dock_machete", "name": "machete", "dmg": 28.0, "swings": 8},
	{"id": "railspike_hammer", "name": "pipe", "dmg": 31.0, "swings": 6},
]
const DROP_CHANCE := 0.16
const DROP_LIFE := 30.0
var drops: Array = []
var drop_count := 0
var budget_instances := 0

static var _box: BoxMesh
static var _quad: QuadMesh
static var _mat_w: ShaderMaterial
static var _mat_m: ShaderMaterial
static var _mat_g: ShaderMaterial


static func build_into(m) -> Node3D:
	var s = load("res://scripts/world/searchable.gd").new()
	s.name = "Searchables"
	s.main = m
	m.add_child(s)
	s.build()
	return s


func build() -> void:
	rng.randomize()
	process_physics_priority = 12 # after loot.gd and the manor (both write loot.prompt_text first)
	if main.get("hunt") != null and main.player != null and main.player.get("edge") != null:
		main.player.edge = clampf(float(load("res://scripts/hunt/hunt_meta.gd").ensure().get("edge", 1.0)), 0.0, 1.0)
	_edge_meter.call_deferred() # (the HUD is made after the bake)
	_shared()
	for bd in Spots.BUILDINGS:
		_build_building(bd)
	note_ui = NoteUI.new()
	note_ui.name = "NoteUI"
	add_child(note_ui)
	code_ui = CodeUI.new()
	code_ui.name = "CodeUI"
	add_child(code_ui)
	code_ui.solved.connect(_on_code_solved)


static func _shared() -> void:
	if _box != null:
		return
	_box = BoxMesh.new()
	_box.size = Vector3.ONE
	_quad = QuadMesh.new()
	_quad.size = Vector2.ONE
	var sh := Shader.new()
	sh.code = FURN_SHADER
	var lib: Array = MKit.lib("wood_planks")
	_mat_w = ShaderMaterial.new()
	_mat_w.shader = sh
	if lib[0] != null:
		_mat_w.set_shader_parameter("grain", lib[0])
	_mat_m = ShaderMaterial.new()
	_mat_m.shader = sh
	if lib[0] != null:
		_mat_m.set_shader_parameter("grain", lib[0])
	_mat_m.set_shader_parameter("metal", 0.75)
	_mat_m.set_shader_parameter("rough", 0.38)
	_mat_m.set_shader_parameter("tex_amt", 0.18)
	_mat_m.set_shader_parameter("amb", 0.22)
	var gs := Shader.new()
	gs.code = GLOW_SHADER
	_mat_g = ShaderMaterial.new()
	_mat_g.shader = gs


# ================================================================ furniture shapes
## The boxes of one piece, in its own frame (origin on the floor at its centre, front = +Z):
## {size, parts: [[centre, size, colour, "w"|"m", hinge index (-1 static)]], hinges: [{xf, kind, open, ajar}],
##  glow: Transform3D (the light inside), hint: Vector3 (the glint), handle: Vector3 (the hand's goal),
##  token: [centre, hinge] (what's inside, shown until taken)}
static func shape(type: String) -> Dictionary:
	var P: Array = []
	var H: Array = []
	var wood := Color(0.36, 0.22, 0.14)
	var dark := Color(0.2, 0.12, 0.08)
	var brass := Color(0.75, 0.55, 0.25)
	var steel := Color(0.42, 0.45, 0.43)
	var out := {}
	match type:
		"drawers":
			var w := 0.9
			var h := 0.85
			var d := 0.45
			_carcass(P, w, h, d, wood, 0.08)
			for k in 2:
				var y := 0.2 + k * 0.24
				P.append([Vector3(0, y, d * 0.5 - 0.01), Vector3(w - 0.07, 0.21, 0.03), wood * 1.15, "w", -1])
				P.append([Vector3(0, y, d * 0.5 + 0.02), Vector3(0.18, 0.025, 0.025), brass, "m", -1])
			H.append({"xf": Transform3D(Basis(), Vector3(0, 0.68, d * 0.5 - 0.01)), "kind": "slide", "open": 0.3, "ajar": 0.12})
			_drawer(P, 0, w - 0.07, 0.21, d - 0.08, wood * 1.15, brass)
			out = {"size": Vector3(w, h, d), "glow": Transform3D(Basis(Vector3.RIGHT, -PI * 0.5), Vector3(0, 0.66, 0.1)), "hint": Vector3(0, 0.68, d * 0.5 + 0.04),
				"handle": Vector3(0, 0.68, d * 0.5 + 0.05), "token": [Vector3(0.1, -0.06, -0.17), 0]}
		"desk":
			var w := 1.3
			var d := 0.65
			P.append([Vector3(0, 0.745, 0), Vector3(w, 0.03, d), wood, "w", -1])
			for z in [-0.28, 0.28]:
				P.append([Vector3(-w * 0.5 + 0.05, 0.365, z), Vector3(0.05, 0.73, 0.05), dark, "w", -1])
			P.append([Vector3(-0.12, 0.47, -d * 0.5 + 0.03), Vector3(0.95, 0.46, 0.02), dark, "w", -1])
			P.append([Vector3(0.41, 0.365, 0), Vector3(0.44, 0.73, d - 0.04), dark, "w", -1])
			P.append([Vector3(0.41, 0.24, d * 0.5 - 0.01), Vector3(0.4, 0.34, 0.02), wood * 1.1, "w", -1])
			P.append([Vector3(0.41, 0.28, d * 0.5 + 0.01), Vector3(0.12, 0.02, 0.02), brass, "m", -1])
			H.append({"xf": Transform3D(Basis(), Vector3(0.41, 0.6, d * 0.5 - 0.01)), "kind": "slide", "open": 0.32, "ajar": 0.14})
			_drawer(P, 0, 0.4, 0.17, d - 0.1, wood * 1.1, brass)
			out = {"size": Vector3(w, 0.76, d), "glow": Transform3D(Basis(Vector3.RIGHT, -PI * 0.5), Vector3(0.41, 0.58, 0.1)), "hint": Vector3(0.41, 0.6, d * 0.5 + 0.03),
				"handle": Vector3(0.41, 0.6, d * 0.5 + 0.04), "token": [Vector3(-0.05, -0.04, -0.2), 0]}
		"cabinet", "wardrobe":
			var big := type == "wardrobe"
			var w := 1.1 if big else 0.8
			var h := 2.0 if big else 1.8
			var d := 0.6 if big else 0.45
			var col := Color(0.28, 0.17, 0.11) if big else Color(0.42, 0.4, 0.33)
			_carcass(P, w, h, d, col, 0.1)
			P.append([Vector3(0, h * 0.5, -0.01), Vector3(w - 0.08, 0.02, d - 0.06), col * 0.8, "w", -1]) # the shelf
			if big:
				P.append([Vector3(0, h - 0.02, 0), Vector3(w + 0.08, 0.06, d + 0.06), col * 1.1, "w", -1])
				P.append([Vector3(0, h - 0.3, 0), Vector3(w - 0.1, 0.02, 0.02), steel, "m", -1])
			var dh := h - 0.14
			for side in [-1.0, 1.0]:
				var hi := H.size()
				H.append({"xf": Transform3D(Basis(), Vector3(side * w * 0.5, 0.1, d * 0.5)), "kind": "door_l" if side < 0.0 else "door_r",
					"open": 1.75, "ajar": 0.75 if side < 0.0 else 0.35})
				var dw := w * 0.5 - 0.005
				P.append([Vector3(-side * dw * 0.5, dh * 0.5, 0), Vector3(dw, dh, 0.03), col * 1.15, "w", hi])
				P.append([Vector3(-side * dw * 0.5, dh * 0.5, 0.017), Vector3(dw - 0.1, dh - 0.16, 0.006), col * 0.9, "w", hi])
				P.append([Vector3(-side * (dw - 0.06), dh * 0.5, 0.03), Vector3(0.02, 0.16, 0.025), brass, "m", hi])
			out = {"size": Vector3(w, h, d), "glow": Transform3D(Basis(), Vector3(0, h * 0.62, -d * 0.25)), "hint": Vector3(0, h * 0.5, d * 0.5 + 0.04),
				"handle": Vector3(-0.06, h * 0.5, d * 0.5 + 0.05), "token": [Vector3(0.08, h * 0.5 + 0.06, -0.05), -1]}
		"locker":
			var w := 0.5
			var h := 1.85
			var d := 0.5
			var col := Color(0.3, 0.36, 0.33)
			_carcass(P, w, h, d, col, 0.06, "m")
			P.append([Vector3(0, 1.45, -0.01), Vector3(w - 0.06, 0.02, d - 0.06), col * 0.8, "m", -1])
			H.append({"xf": Transform3D(Basis(), Vector3(-w * 0.5, 0.06, d * 0.5)), "kind": "door_l", "open": 1.9, "ajar": 0.9})
			var dh := h - 0.1
			P.append([Vector3(w * 0.5, dh * 0.5, 0), Vector3(w - 0.01, dh, 0.025), col * 1.1, "m", 0])
			for k in 3:
				P.append([Vector3(w * 0.5, dh - 0.25 - k * 0.06, 0.014), Vector3(0.3, 0.018, 0.008), col * 0.5, "m", 0])
			P.append([Vector3(w - 0.07, dh * 0.5, 0.025), Vector3(0.03, 0.12, 0.03), steel * 1.3, "m", 0])
			out = {"size": Vector3(w, h, d), "glow": Transform3D(Basis(), Vector3(0, 1.1, -d * 0.25)), "hint": Vector3(w * 0.5 - 0.07, 0.93, d * 0.5 + 0.04),
				"handle": Vector3(w * 0.5 - 0.07, 0.95, d * 0.5 + 0.05), "token": [Vector3(0.0, 1.47, -0.05), -1]}
		"footlocker", "toolchest":
			var tool := type == "toolchest"
			var w := 0.85 if not tool else 0.7
			var h := 0.42 if not tool else 0.36
			var d := 0.45 if not tool else 0.4
			var col := Color(0.24, 0.27, 0.16) if not tool else Color(0.5, 0.12, 0.08)
			var mt := "w" if not tool else "m"
			P.append([Vector3(0, h * 0.5 - 0.02, 0), Vector3(w, h - 0.04, d), col, mt, -1])
			P.append([Vector3(0, h * 0.5, d * 0.5 + 0.005), Vector3(w + 0.01, 0.03, 0.012), steel * 0.6, "m", -1])
			H.append({"xf": Transform3D(Basis(), Vector3(0, h - 0.04, -d * 0.5)), "kind": "lid", "open": 1.85, "ajar": 1.3})
			P.append([Vector3(0, 0.025, d * 0.5), Vector3(w + 0.02, 0.05, d + 0.02), col * 1.1, mt, 0])
			for x in [-w * 0.5 + 0.03, w * 0.5 - 0.03]:
				P.append([Vector3(x, 0.027, d * 0.5), Vector3(0.05, 0.056, d + 0.03), steel * 0.7, "m", 0])
			P.append([Vector3(0, -0.04, d + 0.012), Vector3(0.08, 0.09, 0.02), brass, "m", 0])
			out = {"size": Vector3(w, h, d), "glow": Transform3D(Basis(Vector3.RIGHT, -PI * 0.5), Vector3(0, h - 0.06, 0)), "hint": Vector3(0, h - 0.08, d * 0.5 + 0.03),
				"handle": Vector3(0, h - 0.04, d * 0.5 + 0.04), "token": [Vector3(0.12, h - 0.14, 0.02), -1]}
		"medicine":
			var y0 := 1.2
			var w := 0.5
			var h := 0.62
			var d := 0.16
			var col := Color(0.82, 0.82, 0.78)
			P.append([Vector3(0, y0 + h * 0.5, -d * 0.5 + 0.01), Vector3(w, h, 0.02), col * 0.8, "m", -1])
			for x in [-w * 0.5 + 0.01, w * 0.5 - 0.01]:
				P.append([Vector3(x, y0 + h * 0.5, 0), Vector3(0.02, h, d), col, "m", -1])
			for y in [y0 + 0.01, y0 + h - 0.01, y0 + h * 0.5]:
				P.append([Vector3(0, y, 0), Vector3(w, 0.02, d), col, "m", -1])
			H.append({"xf": Transform3D(Basis(), Vector3(-w * 0.5, y0, d * 0.5)), "kind": "door_l", "open": 1.7, "ajar": 0.8})
			P.append([Vector3(w * 0.5, h * 0.5, 0), Vector3(w, h, 0.02), col, "m", 0])
			P.append([Vector3(w * 0.5, h * 0.5, 0.011), Vector3(w - 0.07, h - 0.08, 0.004), Color(0.55, 0.6, 0.62), "m", 0])
			out = {"size": Vector3(w, y0 + h, d), "glow": Transform3D(Basis(), Vector3(0, y0 + h * 0.5, -d * 0.2)), "hint": Vector3(w * 0.4, y0 + h * 0.5, d * 0.5 + 0.03),
				"handle": Vector3(w * 0.4, y0 + h * 0.5, d * 0.5 + 0.04), "token": [Vector3(-0.08, y0 + h * 0.5 + 0.05, -0.02), -1], "wall": true}
		"safe":
			var w := 0.62
			var h := 0.78
			var d := 0.6
			var col := Color(0.12, 0.13, 0.13)
			_carcass(P, w, h, d, col, 0.06, "m", 0.06)
			H.append({"xf": Transform3D(Basis(), Vector3(-w * 0.5 + 0.03, 0.09, d * 0.5)), "kind": "door_l", "open": 1.7, "ajar": 1.05})
			var dw := w - 0.06
			var dh := h - 0.15
			P.append([Vector3(dw * 0.5, dh * 0.5, 0), Vector3(dw, dh, 0.07), col * 1.3, "m", 0])
			P.append([Vector3(dw * 0.5, dh * 0.58, 0.045), Vector3(0.13, 0.13, 0.03), brass, "m", 0])
			P.append([Vector3(dw * 0.5, dh * 0.58, 0.065), Vector3(0.03, 0.03, 0.02), col, "m", 0])
			P.append([Vector3(dw - 0.08, dh * 0.38, 0.05), Vector3(0.025, 0.14, 0.035), steel * 1.4, "m", 0])
			P.append([Vector3(0, 0.035, 0), Vector3(w + 0.04, 0.07, d + 0.04), col * 0.7, "m", -1])
			out = {"size": Vector3(w, h, d), "glow": Transform3D(Basis(), Vector3(0, h * 0.5, -d * 0.2)), "hint": Vector3(0.0, 0.09 + dh * 0.58, d * 0.5 + 0.09),
				"handle": Vector3(0.0, 0.09 + dh * 0.58, d * 0.5 + 0.1), "token": [Vector3(0.05, 0.2, -0.05), -1]}
		"strongbox":
			var w := 0.6
			var h := 0.34
			var d := 0.42
			var col := Color(0.1, 0.1, 0.11)
			P.append([Vector3(0, h * 0.5 - 0.025, 0), Vector3(w, h - 0.05, d), col, "m", -1])
			P.append([Vector3(0.17, 0.17, d * 0.5 + 0.01), Vector3(0.12, 0.09, 0.02), brass, "m", -1])
			for k in 3:
				P.append([Vector3(0.13 + k * 0.04, 0.17, d * 0.5 + 0.022), Vector3(0.025, 0.025, 0.01), col * 2.0, "m", -1])
			H.append({"xf": Transform3D(Basis(), Vector3(0, h - 0.05, -d * 0.5)), "kind": "lid", "open": 1.8, "ajar": 1.2})
			P.append([Vector3(0, 0.025, d * 0.5), Vector3(w + 0.02, 0.05, d + 0.02), col * 1.4, "m", 0])
			P.append([Vector3(-0.15, -0.03, d + 0.012), Vector3(0.07, 0.07, 0.02), brass, "m", 0])
			out = {"size": Vector3(w, h, d), "glow": Transform3D(Basis(Vector3.RIGHT, -PI * 0.5), Vector3(0, h - 0.07, 0)), "hint": Vector3(0.17, 0.17, d * 0.5 + 0.04),
				"handle": Vector3(-0.1, h - 0.05, d * 0.5 + 0.04), "token": [Vector3(0.0, h - 0.15, 0.0), -1]}
		"whetstone":
			var col := Color(0.3, 0.2, 0.12)
			for x in [-0.28, 0.28]:
				for z in [-0.15, 0.15]:
					P.append([Vector3(x, 0.32, z), Vector3(0.05, 0.64, 0.05), col, "w", -1])
			P.append([Vector3(0, 0.62, 0), Vector3(0.66, 0.05, 0.36), col * 1.2, "w", -1])
			P.append([Vector3(0, 0.12, 0), Vector3(0.6, 0.04, 0.04), col, "w", -1])
			H.append({"xf": Transform3D(Basis(), Vector3(0, 0.95, 0)), "kind": "spin", "open": TAU, "ajar": 0.0})
			for k in 4:
				P.append([Vector3.ZERO, Vector3(0.09, 0.52, 0.52), Color(0.48, 0.47, 0.44), "w", 0, k * PI / 8.0])
			P.append([Vector3.ZERO, Vector3(0.36, 0.04, 0.04), Color(0.5, 0.5, 0.5), "m", 0])
			out = {"size": Vector3(0.7, 1.2, 0.4), "glow": Transform3D(), "hint": Vector3(0, 1.0, 0.2), "handle": Vector3(0.12, 0.98, 0.18)}
	out["parts"] = P
	out["hinges"] = H
	return out


## A box carcass: top, sides, back and a plinth (the front stays open for the doors / drawers).
static func _carcass(P: Array, w: float, h: float, d: float, col: Color, plinth: float, mt := "w", wall := 0.03) -> void:
	P.append([Vector3(0, h - wall * 0.5, 0), Vector3(w, wall, d), col, mt, -1])
	for x in [-w * 0.5 + wall * 0.5, w * 0.5 - wall * 0.5]:
		P.append([Vector3(x, h * 0.5, 0), Vector3(wall, h, d), col * 0.92, mt, -1])
	P.append([Vector3(0, h * 0.5, -d * 0.5 + wall * 0.5), Vector3(w - wall * 2.0, h, wall), col * 0.6, mt, -1])
	P.append([Vector3(0, plinth * 0.5, 0.0), Vector3(w - wall * 2.0, plinth, d - 0.02), col * 0.7, mt, -1])


## A drawer on hinge `hi` (a slide): its front with a pull, and a shallow box behind it.
static func _drawer(P: Array, hi: int, w: float, h: float, d: float, col: Color, brass: Color) -> void:
	P.append([Vector3(0, 0, 0), Vector3(w, h, 0.03), col, "w", hi])
	P.append([Vector3(0, 0, 0.025), Vector3(0.18, 0.025, 0.025), brass, "m", hi])
	P.append([Vector3(0, -h * 0.4, -d * 0.5), Vector3(w - 0.06, 0.015, d), col * 0.7, "w", hi])
	for x in [-w * 0.5 + 0.035, w * 0.5 - 0.035]:
		P.append([Vector3(x, -h * 0.2, -d * 0.5), Vector3(0.015, h * 0.55, d), col * 0.75, "w", hi])
	P.append([Vector3(0, -h * 0.2, -d + 0.01), Vector3(w - 0.06, h * 0.55, 0.015), col * 0.75, "w", hi])


static func lock_kind(lock: String) -> String:
	return lock.get_slice(":", 0)


# ================================================================ building
func _resolve(key: String) -> Node:
	if key == "" or main == null:
		return null
	match key:
		"manor":
			return main.city.find_child("BelleRive", true, false) if main.city != null else null
		"manor_interior":
			var mh = _resolve("manor")
			return mh.get("interior") if mh != null else null
		"office":
			return main.city.find_child("CemeteryOffice", true, false) if main.city != null else null
		"tower":
			return main.city.find_child("ClockTower", true, false) if main.city != null else null
		"subway":
			return main.get("subway")
		"subway_deep", "club_deep":
			var h = main.get(key.get_slice("_", 0))
			return h.get("root_deep") if h != null else null
		"club":
			return main.get("club")
		"depths":
			return main.get("depths")
		"depths_hall":
			var dh = main.get("depths")
			return dh.get("hall_root") if dh != null else null
		"city":
			return main.city
	return null


func _build_building(bd: Dictionary) -> void:
	var frame: Node3D = _resolve(String(bd.get("frame", "city"))) as Node3D
	if frame == null and String(bd.get("frame", "city")) != "city":
		return # that interior isn't in this build of the map
	var vis: Node3D = _resolve(String(bd.get("vis", ""))) as Node3D
	var b := {"id": bd.id, "name": bd.get("name", bd.id), "amb": float(bd.get("amb", 0.4)), "frame": frame, "bake": [], "code": ""}
	var hb = frame.get("bake") if frame != null else null
	if hb is Array:
		b.bake = hb
	var g := Node3D.new()
	g.name = "Search_" + String(bd.id)
	(vis if vis != null else self).add_child(g)
	if frame != null:
		g.global_transform = frame.global_transform
	b["group"] = g
	var body := StaticBody3D.new()
	body.name = "SearchCol_" + String(bd.id)
	body.collision_layer = 1
	body.collision_mask = 0
	add_child(body)
	if frame != null:
		body.global_transform = frame.global_transform
	b["body"] = body
	# the code: 3 or 4 digits, new each Hunt
	var digits := int(bd.get("code_len", 4))
	var code := ""
	for i in digits:
		code += str(rng.randi_range(0 if i > 0 else 1, 9))
	b.code = code
	# STORY: in the act whose notes give this safe's code, the campaign's code stands
	var camp := NotesData.code_for_building(String(bd.id), Campaign.act(), digits)
	if camp != "":
		b.code = camp
	# collect every box first (the MultiMeshes are sized once)
	var boxes_w: Array = []
	var boxes_m: Array = []
	var glows: Array = []
	var story_notes: Array = NotesData.for_building(String(bd.id), Campaign.act()) # STORY: this act's case notes
	var built: Array = []
	for s in bd.get("spots", []):
		var c := _add_container(b, s, boxes_w, boxes_m, glows)
		containers.append(c)
		built.append(c)
	_hide_story_notes(built, story_notes)
	for n in bd.get("notes", []):
		var pos: Vector3 = n[1]
		var yaw := deg_to_rad(float(n[2]))
		var xf := Transform3D(Basis(Vector3.UP, yaw), pos)
		var paper := Color(0.86, 0.82, 0.7) if not String(n[0]).begins_with("code") else Color(0.92, 0.88, 0.74)
		boxes_w.append([xf * Transform3D(Basis(Vector3.UP, 0.15), Vector3(0, 0.004, 0)), Vector3(0.21, 0.006, 0.28), paper, _bright(b, pos)])
		var gi := glows.size()
		glows.append([xf * Transform3D(Basis(Vector3.RIGHT, -PI * 0.5), Vector3(0, 0.02, 0)), Vector2(0.55, 0.55), Color(1.0, 0.85, 0.55, 0.22)])
		notes.append({"id": n[0], "b": b, "local": pos, "glint": gi, "read": false, "kind": "note"})
	for w in bd.get("whetstones", []):
		var spec := [ "whetstone", w[0], w[1], "", "" ]
		var c := _add_container(b, spec, boxes_w, boxes_m, glows)
		c["kind"] = "whetstone"
		whetstones.append(c)
	b["mm_w"] = _mmi(g, "Wood", _mat_w, boxes_w, true)
	b["mm_m"] = _mmi(g, "Metal", _mat_m, boxes_m, true)
	b["mm_g"] = _mmi(g, "Glow", _mat_g, glows, false)
	buildings.append(b)
	for c in containers + whetstones:
		if is_same(c.b, b):
			c["mm_w"] = b.mm_w
			c["mm_m"] = b.mm_m
			c["mm_g"] = b.mm_g


## One spot: [type, local pos, yaw (degrees), lock, contents]. Contents: "" (rolled when opened),
## or comma-separated tokens: "key:ID", "note:ID", "pry", "tier:minor|major|safe", "item:ID".
func _add_container(b: Dictionary, s: Array, boxes_w: Array, boxes_m: Array, glows: Array) -> Dictionary:
	var type: String = s[0]
	var pos: Vector3 = s[1]
	var yaw := deg_to_rad(float(s[2]))
	var sh := shape(type)
	var xf := Transform3D(Basis(Vector3.UP, yaw), pos)
	var bright := _bright(b, pos + Vector3(0, 1.0, 0))
	var c := {"type": type, "b": b, "xf": xf, "lock": String(s[3]) if s.size() > 3 else "", "contents": String(s[4]) if s.size() > 4 else "",
		"opened": false, "searched": false, "size": sh.size, "hinges": [], "parts": [], "kind": "container", "open_k": 0.0,
		"handle": sh.handle, "glow": -1, "hint": -1, "token": [], "wall": sh.get("wall", false)}
	for h in sh.hinges:
		c.hinges.append({"xf": h.xf, "kind": h.kind, "open": float(h.open), "ajar": float(h.ajar), "k": 0.0})
	for p in sh.parts:
		var hi: int = p[4]
		var roll: float = p[5] if p.size() > 5 else 0.0
		var local := Transform3D(Basis(Vector3.RIGHT, roll), p[0])
		var list: Array = boxes_w if p[3] == "w" else boxes_m
		var rest: Transform3D = local if hi < 0 else local # relative to the hinge for moving parts
		var world: Transform3D = xf * (rest if hi < 0 else (Transform3D(sh.hinges[hi].xf) * rest))
		var idx := list.size()
		list.append([world, p[1], p[2], bright])
		if hi >= 0:
			c.parts.append({"m": p[3], "idx": idx, "rest": rest, "hinge": hi, "size": p[1]})
	if sh.has("token"):
		var tk: Array = sh.token
		var hi: int = tk[1]
		var tl := Transform3D(Basis(), tk[0])
		var world: Transform3D = xf * (tl if hi < 0 else Transform3D(sh.hinges[hi].xf) * tl)
		var idx := boxes_w.size()
		var tcol := Color(0.55, 0.05, 0.05)
		if c.lock == "code":
			tcol = Color(0.8, 0.62, 0.25)
		boxes_w.append([world, Vector3(0.12, 0.06, 0.08), tcol, bright * 1.6])
		c.token = [idx, hi, tl, Vector3(0.12, 0.06, 0.08)]
	if type != "whetstone":
		c.glow = glows.size()
		glows.append([xf * sh.glow, Vector2(sh.size.x * 0.9, maxf(minf(sh.size.y, 0.9), 0.4)), Color(1.0, 0.72, 0.42, 0.0)])
		c.hint = glows.size()
		var hc := Color(1.0, 0.82, 0.5, 0.35)
		match lock_kind(c.lock):
			"pick", "key":
				hc = Color(1.0, 0.75, 0.4, 0.3)
			"code":
				hc = Color(0.95, 0.85, 0.5, 0.4)
			"sealed":
				hc = Color(0.6, 0.6, 0.7, 0.18)
		glows.append([xf * Transform3D(Basis(), sh.hint), Vector2(0.16, 0.16), hc])
	else:
		c.hint = glows.size()
		glows.append([xf * Transform3D(Basis(), sh.hint), Vector2(0.2, 0.2), Color(0.8, 0.85, 1.0, 0.3)])
	# the collider
	if not c.wall:
		var cs := CollisionShape3D.new()
		var bs := BoxShape3D.new()
		bs.size = sh.size
		cs.shape = bs
		cs.transform = xf * Transform3D(Basis(), Vector3(0, sh.size.y * 0.5, 0))
		b.body.add_child(cs)
	return c


## Baked light at a building-local point: the building's ambient plus its light pools, if it has any.
func _bright(b: Dictionary, p: Vector3) -> float:
	var v: float = b.amb
	for L in b.bake:
		var lp: Vector3 = L[0]
		var r: float = float(L[2]) if L.size() > 2 else 4.0
		var dd := lp.distance_to(p)
		if dd < r:
			var col: Color = L[1]
			var k := 1.0 - dd / r
			v += (col.r + col.g + col.b) / 3.0 * k * k * 1.4
	return clampf(v, 0.15, 1.6)


func _mmi(g: Node3D, nm: String, mat: Material, list: Array, boxes: bool) -> MultiMeshInstance3D:
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = true
	mm.use_custom_data = boxes
	mm.mesh = _box if boxes else _quad
	mm.instance_count = list.size()
	for i in list.size():
		var e: Array = list[i]
		var xf: Transform3D = e[0]
		if boxes:
			var sz: Vector3 = e[1]
			mm.set_instance_transform(i, Transform3D(xf.basis * Basis.from_scale(sz), xf.origin))
			mm.set_instance_color(i, e[2])
			mm.set_instance_custom_data(i, Color(sz.x, sz.y, sz.z, float(e[3])))
		else:
			var sz2: Vector2 = e[1]
			mm.set_instance_transform(i, Transform3D(xf.basis * Basis.from_scale(Vector3(sz2.x, sz2.y, 1.0)), xf.origin))
			mm.set_instance_color(i, e[2])
	var mi := MultiMeshInstance3D.new()
	mi.name = nm
	mi.multimesh = mm
	mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.visibility_range_end = DRAW_RANGE
	mi.visibility_range_end_margin = 4.0
	g.add_child(mi)
	if list.size() > 0:
		budget_draws += 1
		budget_instances += list.size()
	return mi


# ================================================================ per frame
func ui_open() -> bool:
	return (note_ui != null and note_ui.visible) or (code_ui != null and code_ui.visible)


func world_pos(c: Dictionary, local: Vector3) -> Vector3:
	var g: Node3D = c.b.group
	return g.global_transform * (c.xf * local)


func front_point(c: Dictionary) -> Vector3:
	var sz: Vector3 = c.size
	return world_pos(c, Vector3(0, 0, sz.z * 0.5 + 0.55))


var _street_done := false
var street_log: Array = []


func _physics_process(delta: float) -> void:
	if not _street_done:
		_street_done = true
		_place_street()
	_tick_anim(delta)
	_tick_busy(delta)
	_tick_reach(delta)
	_tick_hone(delta)
	_tick_drops(delta)
	prompt = ""
	target = null
	if main == null or main.player == null or main.loot == null:
		return
	var p = main.player
	var pad: bool = main.hud != null and main.hud.using_pad
	p.no_jump = false if not p.peaceful else p.no_jump
	if p.dead or not main.started or p.peaceful or p.get("bite_ready") or main.menu_open() or ui_open() or not busy.is_empty() or not _hone.is_empty():
		return
	if main.loot.prompt_text != "":
		return
	var pp: Vector3 = p.global_position
	var best = null
	var bd := REACH
	for c in containers:
		if c.searched:
			continue
		var d := _reach_d(c, pp)
		if d < bd:
			bd = d
			best = c
	for w in whetstones:
		var d := _reach_d(w, pp)
		if d < bd:
			bd = d
			best = w
	for dw in drops:
		var dp: Vector3 = dw.pos
		var d := Vector2(dp.x - pp.x, dp.z - pp.z).length() - 0.2
		if d < bd and absf(dp.y - pp.y) < 1.3:
			bd = d
			best = dw
	for n in notes:
		var np: Vector3 = (n.b.group as Node3D).global_transform * (n.local as Vector3)
		var d := Vector2(np.x - pp.x, np.z - pp.z).length() - 0.35
		if d < bd and absf(np.y - pp.y) < 1.3:
			bd = d
			best = n
	if best == null:
		return
	target = best
	var key := "[Y]" if pad else "[E]"
	var text := _prompt_for(best)
	var actionable := not text.begins_with("~")
	prompt = (key + "  " + text) if actionable else text.substr(1)
	main.loot.prompt_text = prompt
	p.no_jump = pad and actionable # pad A opens it too (the RE habit), so it doesn't jump then
	var pressed := Input.is_action_just_pressed("interact") or (pad and Input.is_action_just_pressed("jump"))
	if pressed and actionable:
		use(best)


func _reach_d(c: Dictionary, pp: Vector3) -> float:
	var fp := front_point(c)
	if absf(fp.y - pp.y) > 1.3:
		return INF
	return Vector2(fp.x - pp.x, fp.z - pp.z).length()


## The prompt for a target. A leading "~" marks text with no action (it shows without the key).
func _prompt_for(t: Dictionary) -> String:
	match String(t.get("kind", "")):
		"note":
			return "Read"
		"weapon":
			return "Take the " + String(t.w.name)
		"whetstone":
			var p = main.player
			if p.get("edge") != null and float(p.edge) >= 0.995:
				return "~The edge is keen"
			return "Sharpen"
	var lk := lock_kind(t.lock)
	if t.opened:
		return "Search"
	match lk:
		"pick":
			var n := lockpicks()
			return "Pick the lock  ·  %d" % n if n > 0 else "~Locked  ·  a lockpick would do it"
		"key":
			return "Unlock" if keys.has(t.lock.get_slice(":", 1)) else "~Locked  ·  the key is somewhere in this building"
		"code":
			return "Enter the code"
		"sealed":
			return "Pry it open" if has_pry_bar else "~Warped shut  ·  it needs a pry bar"
	return "Open"


## Press [E] on a target (also the tests' entry point).
func use(t: Dictionary) -> bool:
	match String(t.get("kind", "")):
		"note":
			read_note(t)
			return true
		"weapon":
			return take_drop(t)
		"whetstone":
			return hone(t)
	if t.searched:
		return false
	var lk := lock_kind(t.lock)
	if not t.opened:
		match lk:
			"pick":
				if not use_lockpick():
					_deny(t)
					return false
				_sfx_at("pick", world_pos(t, t.handle))
			"key":
				if not keys.has(t.lock.get_slice(":", 1)):
					_deny(t)
					return false
			"code":
				code_ui.open_for(t, String(t.b.code).length())
				return false
			"sealed":
				if not has_pry_bar:
					_deny(t)
					return false
				_sfx_at("pry", world_pos(t, t.handle))
	open(t)
	return true


func _deny(t: Dictionary) -> void:
	_sfx_at("rattle", world_pos(t, t.handle))
	var c = t
	_anim.append({"c": c, "t": 0.0, "dur": 0.25, "rattle": true})


## Open a container now: Sol turns to it, reaches in, the door / drawer / lid swings, then the
## contents are taken.
func open(c: Dictionary) -> void:
	if c.opened and c.searched:
		return
	var p = main.player if main != null else null
	if p != null:
		var to: Vector3 = world_pos(c, Vector3.ZERO) - p.global_position
		if Vector2(to.x, to.z).length() > 0.05:
			p.facing = atan2(to.x, to.z)
		p.finisher_t = maxf(p.finisher_t, 0.55) # rooted for the reach
		p.swing_t = maxf(p.swing_t, 0.55)
		_reach(world_pos(c, c.handle))
	if not c.opened:
		c.opened = true
		_anim.append({"c": c, "t": 0.0, "dur": OPEN_TIME, "from": 0.0, "to": 1.0, "delay": 0.18})
		_sfx_at("metal" if c.type in ["locker", "safe", "strongbox", "medicine", "toolchest"] else "creak", world_pos(c, Vector3(0, c.size.y * 0.5, 0)))
		_set_glow(c, c.glow, 0.85)
		_set_glow(c, c.hint, 0.0)
	busy = {"c": c, "t": 0.0}


func _tick_busy(delta: float) -> void:
	if busy.is_empty():
		return
	busy.t += delta
	if busy.t >= TAKE_AT and not busy.get("taken", false):
		busy["taken"] = true
		_take(busy.c)
	if busy.t >= CYCLE:
		var c: Dictionary = busy.c
		busy = {}
		# settle to ajar, the inside light fades: searched
		_anim.append({"c": c, "t": 0.0, "dur": 0.8, "from": 1.0, "to": -1.0})


func _take(c: Dictionary) -> void:
	c.searched = true
	opened_count += 1
	last_taken.clear()
	last_taken_n.clear()
	var got: Array = []
	var tithe := 0
	var tokens: Array = []
	if String(c.contents) != "":
		tokens = String(c.contents).split(",", false)
	var tier := "minor"
	if c.type in ["wardrobe", "locker", "footlocker", "cabinet", "toolchest"]:
		tier = "major"
	if c.type in ["safe", "strongbox"]:
		tier = "safe"
	if c.type == "medicine":
		tier = "medicine"
	var rolled := false
	for tk in tokens:
		var k := String(tk).strip_edges()
		if k.begins_with("tier:"):
			tier = k.get_slice(":", 1)
			continue
		if k.begins_with("key:"):
			keys[k.get_slice(":", 1)] = true
			got.append("A small key")
			last_taken.append(k)
			continue
		if k.begins_with("note:"):
			var nid := k.get_slice(":", 1)
			last_taken.append(k)
			_open_note_later(nid, c.b)
			continue
		if k == "pry":
			if not has_pry_bar:
				has_pry_bar = true
				got.append("A pry bar")
				last_taken.append("pry")
			continue
		if k.begins_with("item:"):
			var inst := ItemDB.make(k.get_slice(":", 1), 0, int(k.get_slice(":", 2)) if k.get_slice_count(":") > 2 else 1)
			got.append(_give(inst, c))
			continue
		if k == "empty":
			rolled = true
	if not rolled:
		var r := roll_loot(tier)
		tithe = int(r.tithe)
		for inst in r.items:
			got.append(_give(inst, c))
	# the pry bar turns up from the second night on, in the first thing searched (if it isn't held yet)
	if not has_pry_bar and night_index() >= 1 and c.type != "medicine":
		has_pry_bar = true
		got.append("A pry bar")
		last_taken.append("pry")
	if tithe > 0 and main.loot != null:
		var mult: float = 1.0 + (main.progression.stat("tithe_mult") if main.progression != null else 0.0)
		var n := int(round(tithe * mult))
		main.loot.spawn_motes(world_pos(c, Vector3(0, minf(c.size.y, 1.0), 0.2)), n)
		got.append("%d Tithe" % n)
		last_taken.append("tithe:%d" % n)
	_hide_token(c)
	if got.is_empty():
		got.append("Nothing")
	Audio.play("loot_pickup", -6.0, 0.1) # AUDIO HOOK
	if main.hud != null:
		main.hud.popup("  ·  ".join(PackedStringArray(got)).to_upper())


func _give(inst: Dictionary, c: Dictionary) -> String:
	var nm := ItemDB.display_name(inst)
	if int(inst.get("n", 1)) > 1:
		nm += " x%d" % int(inst.n)
	last_taken.append(String(inst.id))
	last_taken_n[String(inst.id)] = int(last_taken_n.get(String(inst.id), 0)) + int(inst.get("n", 1))
	if main.inventory != null and main.inventory.add(inst):
		return nm
	if main.loot != null:
		main.loot.spawn_item(inst, front_point(c))
	return nm + " (on the floor: the Coat is full)"


## What a container holds by tier, scaled a little by the night. Blood Tablets are the common find;
## the Lockpick and the Dawn Flare are the "ammo" of this game.
func roll_loot(tier: String) -> Dictionary:
	var items: Array = []
	var tithe := 0
	var ni := night_index()
	match tier:
		"minor":
			var r := rng.randf()
			if r < 0.5:
				items.append(ItemDB.make("blood_tablet", 0, 1 + int(rng.randf() < 0.4)))
			elif r < 0.65:
				items.append(ItemDB.make("blood_vial", 0, 1))
			elif r < 0.78:
				items.append(ItemDB.make("lockpick", 0, 1))
			tithe = rng.randi_range(8, 22) + 4 * ni if rng.randf() < 0.6 or items.is_empty() else 0
		"medicine":
			items.append(ItemDB.make("blood_tablet", 0, 1 + int(rng.randf() < 0.5)))
			if rng.randf() < 0.3:
				items.append(ItemDB.make("blood_capsule", 0, 1))
		"major":
			tithe = rng.randi_range(18, 40) + 8 * ni
			var r := rng.randf()
			if r < 0.3:
				items.append(ItemDB.make("blood_tablet", 0, 2))
			elif r < 0.48:
				items.append(ItemDB.make("dawn_flare", 1, 1))
			elif r < 0.62:
				items.append(ItemDB.make("lockpick", 0, 1 + int(rng.randf() < 0.3)))
			elif r < 0.8:
				items.append(_random_find(ItemDB.UNCOMMON))
		"safe":
			tithe = rng.randi_range(70, 110) + 25 * ni
			items.append(_random_find(ItemDB.RARE if ni >= 1 or rng.randf() < 0.4 else ItemDB.UNCOMMON))
			items.append(ItemDB.make("blood_capsule", 0, 1))
	return {"tithe": tithe, "items": items}


func _random_find(min_r: int) -> Dictionary:
	if main != null and main.get("hunt") != null and main.hunt.has_method("random_item"):
		return main.hunt.random_item(min_r)
	var luck: float = main.progression.stat("loot_luck") if main != null and main.progression != null else 0.0
	var inst := ItemDB.random_item(rng, true, false, luck)
	return ItemDB.make(inst.id, maxi(int(inst.r), min_r), int(inst.get("n", 1)))


func night_index() -> int:
	if main == null:
		return 0
	if main.get("hunt") != null:
		return clampi(int(main.hunt.day), 0, 2)
	return clampi(int(main.night_count) / 2, 0, 2)


# ---------------------------------------------------------------- lockpicks
func lockpicks() -> int:
	var inv = main.inventory if main != null else null
	if inv == null:
		return 0
	var n := 0
	for s in inv.bag + inv.quick:
		if not s.is_empty() and s.id == "lockpick":
			n += int(s.n)
	return n


func use_lockpick() -> bool:
	var inv = main.inventory if main != null else null
	if inv == null:
		return false
	for arr in [inv.bag, inv.quick]:
		for i in arr.size():
			var s: Dictionary = arr[i]
			if not s.is_empty() and s.id == "lockpick":
				s.n = int(s.n) - 1
				if s.n <= 0:
					if arr == inv.bag:
						inv.bag.remove_at(i)
					else:
						inv.quick[i] = {}
				inv.changed.emit()
				return true
	return false


# ---------------------------------------------------------------- codes
func _on_code_solved(c, code: String) -> void:
	if try_code(c, code):
		open(c)


## Is this the container's code? (The building's code; the tests call this too.)
func try_code(c: Dictionary, code: String) -> bool:
	return code == String(c.b.code)


func code_of(building_id: String) -> String:
	for b in buildings:
		if b.id == building_id:
			return b.code
	return ""


# ---------------------------------------------------------------- notes
func note_text(id: String, b: Dictionary) -> Dictionary:
	var n: Dictionary = Spots.NOTES.get(id, {"title": "A note", "body": "The ink has run."})
	if id.begins_with("@"): # STORY: a campaign note (story/notes_data.gd)
		var cn := NotesData.note(id.substr(1))
		if not cn.is_empty():
			n = cn
	return {"title": n.title, "body": String(n.body).replace("{code}", String(b.code)).replace("{code_spaced}", " ".join(PackedStringArray(String(b.code).split(""))))}


func read_note(n: Dictionary) -> void:
	n.read = true
	read_notes[n.id] = true
	var t := note_text(n.id, n.b)
	note_ui.show_note(t.title, t.body)
	Audio.play("ui_click", -10.0, 0.1) # AUDIO HOOK: paper
	var mm: MultiMesh = (n.b.mm_g as MultiMeshInstance3D).multimesh
	var col := mm.get_instance_color(n.glint)
	col.a = 0.0
	mm.set_instance_color(n.glint, col)


## STORY: tuck the act's campaign notes into the building's containers ("note:@id"): openable ones
## first (no code, not sealed), one note each, spares doubled up on the last.
func _hide_story_notes(built: Array, ids: Array) -> void:
	if ids.is_empty() or built.is_empty():
		return
	var pool := built.filter(func(c): return String(c.lock) in ["", "pick"] or String(c.lock).begins_with("key:"))
	if pool.is_empty():
		pool = built
	for i in ids.size():
		var c: Dictionary = pool[mini(i, pool.size() - 1)]
		c.contents = ("note:@%s" % ids[i]) if String(c.contents) == "" else String(c.contents) + ",note:@" + String(ids[i])
		story_notes_placed.append(String(ids[i]))


var story_notes_placed: Array[String] = [] # tests: campaign notes tucked into containers


func _open_note_later(id: String, b: Dictionary) -> void:
	read_notes[id] = true
	var t := note_text(id, b)
	get_tree().create_timer(0.5, false).timeout.connect(func(): note_ui.show_note(t.title, t.body))


# ---------------------------------------------------------------- whetstones
## Hone Sol's blade at a whetstone: a short beat at the wheel (sparks, the grind), edge back to full.
func hone(w: Dictionary) -> bool:
	var p = main.player
	if p == null or p.get("edge") == null or float(p.edge) >= 0.995:
		return false
	var to: Vector3 = world_pos(w, Vector3.ZERO) - p.global_position
	p.facing = atan2(to.x, to.z)
	p.finisher_t = maxf(p.finisher_t, 1.1)
	p.swing_t = maxf(p.swing_t, 1.1)
	_reach(world_pos(w, w.handle))
	_hone = {"w": w, "t": 0.0}
	_anim.append({"c": w, "t": 0.0, "dur": 1.1, "from": 0.0, "to": 3.0})
	return true


func _tick_hone(delta: float) -> void:
	if _hone.is_empty():
		return
	_hone.t += delta
	var w: Dictionary = _hone.w
	if int(_hone.t * 10.0) != int((_hone.t - delta) * 10.0) and main != null:
		HFx.puff(main, world_pos(w, w.handle) + Vector3(0, 0.05, 0), Color(1.0, 0.7, 0.3), 3, 0.05, 2.5)
		if int(_hone.t * 10.0) % 3 == 0:
			_sfx_at("grind", world_pos(w, w.handle))
	if _hone.t >= 1.1:
		_hone = {}
		var p = main.player
		if p != null and p.has_method("sharpen"):
			p.sharpen()
		if main.hud != null:
			main.hud.popup("THE EDGE IS KEEN AGAIN")


## The edge meter beside the quick-use slots (ui/edge_meter.gd), on the HUD's layer.
func _edge_meter() -> void:
	if main.hud == null or not main.hud is CanvasLayer:
		return
	var em = preload("res://scripts/ui/edge_meter.gd").new()
	em.name = "EdgeMeter"
	em.main = main
	main.hud.add_child(em)


# ---------------------------------------------------------------- enemy weapons
## main.on_enemy_killed: now and then a vampire or thrall (never a werewolf, never a boss) lets his
## weapon fall: a cleaver, a machete, a length of pipe, lying where he fell for DROP_LIFE s.
func on_enemy_killed(e: Node) -> void:
	if e == null or e.has_method("finish_open") or e.get("kind") == null or int(e.kind) != 0:
		return
	if rng.randf() >= DROP_CHANCE:
		return
	drop_weapon(e.global_position, DROPS[rng.randi() % DROPS.size()])


func drop_weapon(at: Vector3, w: Dictionary) -> Dictionary:
	var n := Node3D.new()
	n.name = "DroppedWeapon"
	add_child(n)
	var vis: Node3D = preload("res://scripts/items/weapon_visual.gd").build(ItemDB.make(String(w.id)), 0.014, true, false)
	n.add_child(vis)
	var flat := at + Vector3(rng.randf_range(-0.5, 0.5), 0.0, rng.randf_range(-0.5, 0.5))
	if main != null and main.is_inside_tree():
		var q := PhysicsRayQueryParameters3D.create(flat + Vector3(0, 1.2, 0), flat + Vector3(0, -3.0, 0), 1)
		var hit: Dictionary = main.get_world_3d().direct_space_state.intersect_ray(q)
		if not hit.is_empty():
			flat.y = hit.position.y
	n.global_position = flat + Vector3(0, 0.04, 0)
	# lying flat on the ground, the blade along a random heading
	n.rotation = Vector3(0.0, rng.randf() * TAU, 0.0)
	vis.rotation = Vector3(0.0, 0.0, PI * 0.5) # (weapon_visual.gd: blade along +Z, edge along Y)
	vis.position = Vector3(0.0, 0.02, -0.3)
	for mi in n.find_children("*", "GeometryInstance3D", true, false):
		(mi as GeometryInstance3D).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var d := {"kind": "weapon", "node": n, "pos": n.global_position, "w": w.duplicate(), "t": DROP_LIFE}
	drops.append(d)
	drop_count += 1
	return d


func take_drop(d: Dictionary) -> bool:
	var p = main.player if main != null else null
	if p == null or not p.has_method("take_borrowed"):
		return false
	drops.erase(d)
	if is_instance_valid(d.node):
		d.node.queue_free()
	p.take_borrowed(d.w)
	Audio.play_at("metal_ring", d.pos, -12.0, 0.2) # AUDIO HOOK
	return true


func _tick_drops(delta: float) -> void:
	for i in range(drops.size() - 1, -1, -1):
		var d: Dictionary = drops[i]
		d.t -= delta
		if d.t <= 0.0 or not is_instance_valid(d.node):
			if is_instance_valid(d.node):
				d.node.queue_free()
			drops.remove_at(i)


# ---------------------------------------------------------------- animation
func _tick_anim(delta: float) -> void:
	for i in range(_anim.size() - 1, -1, -1):
		var a: Dictionary = _anim[i]
		a.t += delta
		var c: Dictionary = a.c
		if a.get("rattle", false):
			var k: float = sin(a.t * 70.0) * (1.0 - a.t / a.dur) * 0.06
			_pose(c, k, true)
			if a.t >= a.dur:
				_pose(c, 0.0, true)
				_anim.remove_at(i)
			continue
		var t0: float = a.t - float(a.get("delay", 0.0))
		if t0 < 0.0:
			continue
		var f := clampf(t0 / float(a.dur), 0.0, 1.0)
		var to: float = a.to
		var from: float = a.from
		var k: float
		if to < 0.0: # settle from open to ajar
			k = lerpf(1.0, 0.0, f * f * (3.0 - 2.0 * f))
			_pose_ajar(c, k)
			_set_glow(c, c.glow, 0.85 * (1.0 - f))
		else:
			var e := 1.0 - pow(1.0 - f, 3.0)
			if c.type == "whetstone":
				e = f
			k = lerpf(from, to, e)
			_pose(c, k, false)
		if f >= 1.0:
			_anim.remove_at(i)


## Pose every hinge of a container at k (0 shut .. 1 open; a rattle uses k as a small jolt).
func _pose(c: Dictionary, k: float, rattle: bool) -> void:
	for hi in c.hinges.size():
		var h: Dictionary = c.hinges[hi]
		h.k = k
		_apply_hinge(c, hi, _hinge_xf(h, k, rattle))


## Between ajar (k 0) and wide open (k 1).
func _pose_ajar(c: Dictionary, k: float) -> void:
	for hi in c.hinges.size():
		var h: Dictionary = c.hinges[hi]
		var amt: float = lerpf(float(h.ajar), float(h.open), k)
		_apply_hinge(c, hi, _hinge_amount(h, amt))


func _hinge_xf(h: Dictionary, k: float, rattle: bool) -> Transform3D:
	if rattle:
		var j := k * (0.3 if h.kind == "slide" else 1.0)
		return _hinge_amount(h, j * 0.25)
	return _hinge_amount(h, float(h.open) * k)


func _hinge_amount(h: Dictionary, amt: float) -> Transform3D:
	var base: Transform3D = h.xf
	match String(h.kind):
		"slide":
			return Transform3D(base.basis, base.origin + base.basis * Vector3(0, 0, amt))
		"door_l":
			return base * Transform3D(Basis(Vector3.UP, -amt), Vector3.ZERO)
		"door_r":
			return base * Transform3D(Basis(Vector3.UP, amt), Vector3.ZERO)
		"lid":
			return base * Transform3D(Basis(Vector3.RIGHT, -amt), Vector3.ZERO)
		"spin":
			return base * Transform3D(Basis(Vector3.RIGHT, amt * TAU), Vector3.ZERO)
	return base


func _apply_hinge(c: Dictionary, hi: int, hx: Transform3D) -> void:
	var xf: Transform3D = c.xf
	for p in c.parts:
		if p.hinge != hi:
			continue
		var mmi: MultiMeshInstance3D = c.mm_w if p.m == "w" else c.mm_m
		var w: Transform3D = xf * hx * (p.rest as Transform3D)
		var sz: Vector3 = p.size
		mmi.multimesh.set_instance_transform(p.idx, Transform3D(w.basis * Basis.from_scale(sz), w.origin))
	if c.token.size() > 0 and int(c.token[1]) == hi and not c.get("token_gone", false):
		var tw: Transform3D = xf * hx * (c.token[2] as Transform3D)
		var tsz: Vector3 = c.token[3]
		(c.mm_w as MultiMeshInstance3D).multimesh.set_instance_transform(int(c.token[0]), Transform3D(tw.basis * Basis.from_scale(tsz), tw.origin))


func _hide_token(c: Dictionary) -> void:
	if c.token.size() == 0:
		return
	c["token_gone"] = true
	(c.mm_w as MultiMeshInstance3D).multimesh.set_instance_transform(int(c.token[0]), Transform3D(Basis.from_scale(Vector3.ONE * 0.0001), Vector3(0, -50, 0)))


func _set_glow(c: Dictionary, idx: int, a: float) -> void:
	if idx < 0:
		return
	var mm: MultiMesh = (c.mm_g as MultiMeshInstance3D).multimesh
	var col := mm.get_instance_color(idx)
	col.a = a
	mm.set_instance_color(idx, col)


# ---------------------------------------------------------------- the reach (left-arm IK)
func _reach(at: Vector3) -> void:
	var p = main.player if main != null else null
	if p == null or p.get("visual") == null:
		return
	if _reach_ik == null or not is_instance_valid(_reach_ik):
		var sk := (p.visual as Node).find_child("Skeleton3D", true, false) as Skeleton3D
		if sk == null:
			return
		_reach_ik = load("res://scripts/sol_draw_ik.gd").new()
		_reach_ik.name = "ReachIK"
		_reach_ik.upper_name = "LeftArm"
		_reach_ik.lower_name = "LeftForeArm"
		_reach_ik.hand_name = "LeftHand"
		_reach_ik.pole = Vector3(0.6, -0.6, -0.2) # the elbow out to his left and down
		sk.add_child(_reach_ik)
	_reach_at = at
	_reach_t = 0.0001


func _tick_reach(delta: float) -> void:
	if _reach_ik == null or not is_instance_valid(_reach_ik):
		return
	if _reach_t <= 0.0:
		_reach_ik.weight = 0.0
		return
	_reach_t += delta
	var dur := 0.95
	var f := _reach_t / dur
	if f >= 1.0:
		_reach_t = 0.0
		_reach_ik.weight = 0.0
		return
	_reach_ik.weight = clampf(sin(PI * clampf(f * 1.1, 0.0, 1.0)) * 1.3, 0.0, 1.0)
	_reach_ik.target = Transform3D(Basis(), _reach_at)


# ---------------------------------------------------------------- sound
func _sfx_at(kind: String, at: Vector3) -> void:
	if main == null or not is_inside_tree():
		return
	if _sfx == null:
		_sfx = AudioStreamPlayer3D.new()
		_sfx.name = "SearchSfx"
		_sfx.bus = "SFX" if AudioServer.get_bus_index("SFX") >= 0 else "Master"
		_sfx.unit_size = 4.0
		_sfx.max_distance = 25.0
		add_child(_sfx)
		_creaks = [MKit.creak_sound(11), MKit.creak_sound(12), MKit.creak_sound(13)]
	match kind:
		"creak":
			_sfx.stream = _creaks.pick_random()
			_sfx.pitch_scale = randf_range(1.1, 1.45)
			_sfx.volume_db = -4.0
		"metal":
			Audio.play_at("manhole_clank", at, -16.0, 0.2) # AUDIO HOOK
			_sfx.stream = _creaks.pick_random()
			_sfx.pitch_scale = randf_range(1.7, 2.1)
			_sfx.volume_db = -10.0
		"pick", "rattle":
			Audio.play_at("ui_click", at, -6.0 if kind == "pick" else -9.0, 0.3) # AUDIO HOOK
			return
		"pry":
			Audio.play_at("kick_impact", at, -12.0, 0.2) # AUDIO HOOK
			_sfx.stream = _creaks.pick_random()
			_sfx.pitch_scale = 0.7
			_sfx.volume_db = -2.0
		"grind":
			Audio.play_at("metal_ring", at, -18.0, 0.3) # AUDIO HOOK
			return
	_sfx.global_position = at
	_sfx.play()


# ---------------------------------------------------------------- the street
## A few containers against alley and shop walls, found on the first physics frame (the walls are
## colliders by then): a road point, a ray to the nearest wall, the piece backed up to it facing out,
## kept only where its box and the spot in front of it are clear. Each is its own small building
## (three draws, faded out past DRAW_RANGE).
func _place_street() -> void:
	if main == null or main.city == null or not ("road_points" in main.city):
		return
	var space := get_world_3d().direct_space_state
	if space == null:
		return
	var Spawner = load("res://scripts/hunt/poi_spawner.gd")
	var pts: Array = Array(main.city.road_points)
	var r := RandomNumberGenerator.new()
	r.seed = 9157
	for k in range(pts.size() - 1, 0, -1):
		var j := r.randi_range(0, k)
		var tmp = pts[k]
		pts[k] = pts[j]
		pts[j] = tmp
	var placed: Array = []
	var avoid: Array = []
	if main.loot != null:
		for c in main.loot.caches:
			avoid.append(c.pos)
	street_log.append("pts %d" % pts.size())
	for p in pts:
		if placed.size() >= Spots.STREET_COUNT:
			break
		var q := Vector2(p.x, p.z)
		if q.length() < 30.0 or Spawner.in_keep_out(q) != "":
			continue
		var near := false
		for o in placed + avoid:
			if Vector2(o.x, o.z).distance_to(q) < 22.0:
				near = true
				break
		if near:
			continue
		var k := placed.size()
		var type: String = Spots.STREET_TYPES[k % Spots.STREET_TYPES.size()]
		var sz: Vector3 = shape(type).size
		var a0 := r.randi_range(0, 3)
		for a in 4:
			var dir := Vector3(1, 0, 0).rotated(Vector3.UP, (a0 + a) * PI * 0.5)
			var from: Vector3 = p + Vector3(0, 1.0, 0)
			var rq := PhysicsRayQueryParameters3D.create(from, from + dir * 9.0, 1)
			var hit := space.intersect_ray(rq)
			if hit.is_empty() or absf((hit.normal as Vector3).y) > 0.2:
				continue
			var n: Vector3 = hit.normal
			n.y = 0.0
			n = n.normalized()
			var pos: Vector3 = (hit.position as Vector3) + n * (sz.z * 0.5 + 0.04)
			pos.y = main.ground_y(pos.x, pos.z) if main.has_method("ground_y") else 0.0
			var yaw := atan2(n.x, n.z)
			var why := spot_report(pos, yaw, sz, space)
			street_log.append(why)
			if why != "":
				continue
			var lock: String = Spots.STREET_LOCKS[k % Spots.STREET_LOCKS.size()]
			var contents := "note:street_%d,tier:minor" % (k / 3 + 1) if k % 3 == 1 and k < 6 else ""
			_build_building({"id": "street_%d" % k, "name": "the street", "frame": "city", "amb": 0.5, "code_len": 3,
				"spots": [[type, pos, rad_to_deg(yaw), lock, contents]]})
			placed.append(pos)
			break


## Is a piece's box clear of every collider (bar the floor), with floor under it and room to stand
## in front? (Street placement; tests/search_checks.gd runs it on every authored spot too.)
func spot_clear(pos: Vector3, yaw: float, sz: Vector3, space: PhysicsDirectSpaceState3D, wall := false) -> bool:
	return spot_report(pos, yaw, sz, space, wall) == ""


## "" when the spot is good, else what's wrong with it.
func spot_report(pos: Vector3, yaw: float, sz: Vector3, space: PhysicsDirectSpaceState3D, wall := false) -> String:
	var basis := Basis(Vector3.UP, yaw)
	var ex: Array[RID] = []
	for b in buildings:
		ex.append((b.body as StaticBody3D).get_rid())
	if not wall:
		var qp := PhysicsShapeQueryParameters3D.new()
		var bs := BoxShape3D.new()
		bs.size = (sz - Vector3(0.06, 0.12, 0.06)).max(Vector3(0.05, 0.05, 0.05))
		qp.shape = bs
		qp.collision_mask = 1
		qp.transform = Transform3D(basis, pos + Vector3(0, sz.y * 0.5 + 0.06, 0))
		qp.exclude = ex
		var hits := space.intersect_shape(qp, 4)
		if not hits.is_empty():
			var names := []
			for h in hits:
				names.append(str(h.collider.name) if h.collider != null else "?")
			return "box hits " + ", ".join(names)
		var down := PhysicsRayQueryParameters3D.create(pos + Vector3(0, 0.4, 0), pos + Vector3(0, -0.3, 0), 1)
		down.exclude = ex
		var fh := space.intersect_ray(down)
		if fh.is_empty():
			return "no floor"
		if absf((fh.position as Vector3).y - pos.y) > 0.15:
			return "floor at %.2f" % (fh.position as Vector3).y
	var cap := CapsuleShape3D.new()
	cap.radius = 0.3
	cap.height = 1.5
	var qc := PhysicsShapeQueryParameters3D.new()
	qc.shape = cap
	qc.collision_mask = 1
	qc.exclude = ex
	var fp := pos + basis * Vector3(0, 0, sz.z * 0.5 + 0.55)
	if wall:
		fp.y = pos.y
	qc.transform = Transform3D(Basis(), fp + Vector3(0, 0.95, 0))
	var ch := space.intersect_shape(qc, 4)
	if not ch.is_empty():
		var names := []
		for h in ch:
			names.append(str(h.collider.name) if h.collider != null else "?")
		return "front blocked by " + ", ".join(names)
	return ""


## Every authored spot's report (tests/search_checks.gd).
func audit() -> Array:
	var space := get_world_3d().direct_space_state
	var out := []
	for c in containers + whetstones:
		if String(c.b.id).begins_with("street"):
			continue
		var g: Node3D = c.b.group
		var wxf: Transform3D = g.global_transform * (c.xf as Transform3D)
		var f := wxf.basis * Vector3(0, 0, 1)
		var rep := spot_report(wxf.origin, atan2(f.x, f.z), c.size, space, c.wall)
		out.append([String(c.b.id), String(c.type), wxf.origin, rep])
	return out


# ---------------------------------------------------------------- tests / tools
func find_container(building_id: String, type := "", lock := "") -> Dictionary:
	for c in containers:
		if String(c.b.id) == building_id and (type == "" or c.type == type) and (lock == "" or lock_kind(c.lock) == lock):
			return c
	return {}


func building(id: String) -> Dictionary:
	for b in buildings:
		if b.id == id:
			return b
	return {}
