extends RefCounted
## Belle Rive's kit (map/manor.gd): the materials, the procedural textures (torn damask
## wallpaper, the family portraits, book spines, dirty moonlit glass) and the primitive emitters
## that feed the Undercroft's baked-light mesh builder (undercroft.gd Geo) with rotated boxes,
## cylinders and explicit-UV quads. Everything is generated here; the only files read are the
## shared texture library (wood planks, stucco, limestone), so nothing new needs importing.

const UC = preload("res://scripts/map/undercroft.gd")

## Render layer of the interior (bit 11). The moon (the DirectionalLight) leaves it out, so the
## rooms are lit only by their candles, the baked light and the shafts through the holes.
const LAYER := 1 << 10


# ---------------------------------------------------------------- shaders
## The rooms: library albedo (optionally under torn wallpaper), rising damp toward the floor, the
## baked candle/moon light from the vertex colour as emission, and most of the sky's ambient
## taken away (AO) so the house reads dark between its lights.
const ROOM_SHADER := """
shader_type spatial;
render_mode blend_mix, cull_back, diffuse_burley, specular_schlick_ggx;
uniform sampler2D albedo_tex : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D normal_tex : hint_normal, filter_linear_mipmap, repeat_enable;
uniform sampler2D rough_tex : hint_default_white, filter_linear_mipmap, repeat_enable;
uniform sampler2D paper_tex : source_color, filter_linear_mipmap, repeat_enable;
uniform float paper = 0.0;
uniform float paper_scale = 1.1;
uniform vec4 tint : source_color = vec4(1.0);
uniform float uv_scale = 0.5;
uniform float baked = 1.0;
uniform float wet = 0.2;
uniform float albedo_mul = 0.6;
uniform float ambient_ao = 0.22;
uniform float damp = 0.0;
uniform float house_y = 0.0;
uniform float explicit_uv = 0.0;
varying vec3 wp;
void vertex() { wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz; }
float h2(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453); }
float vn(vec2 p) {
	vec2 i = floor(p); vec2 f = fract(p); f = f * f * (3.0 - 2.0 * f);
	return mix(mix(h2(i), h2(i + vec2(1, 0)), f.x), mix(h2(i + vec2(0, 1)), h2(i + vec2(1, 1)), f.x), f.y);
}
void fragment() {
	vec2 uv = explicit_uv > 0.5 ? UV : UV * uv_scale;
	vec3 a = texture(albedo_tex, uv).rgb * tint.rgb;
	if (paper > 0.0) {
		vec4 p = texture(paper_tex, UV * paper_scale);
		a = mix(a, p.rgb, p.a * paper);
	}
	// rising damp: darker and greener toward the floor of each storey, in uneven tide marks
	float ly = wp.y - house_y;
	float above = ly - (ly > 6.0 ? 6.2 : 1.05);
	float line = damp * (0.7 + 0.6 * vn(wp.xz * 1.7 + wp.y * 0.3));
	float d = 1.0 - smoothstep(0.0, max(line, 0.01), above);
	a = mix(a, a * vec3(0.38, 0.42, 0.34), d * step(0.01, damp));
	ALBEDO = a * albedo_mul;
	NORMAL_MAP = texture(normal_tex, uv).rgb;
	ROUGHNESS = mix(texture(rough_tex, uv).r, 0.2, wet);
	SPECULAR = 0.45;
	AO = ambient_ao;
	AO_LIGHT_AFFECT = 0.0;
	EMISSION = a * COLOR.rgb * baked;
}
"""

## The generated facade with doorways cut into it: the model's own textures, and every fragment
## inside a cut box (house-local metres; ragged edges from value noise) discarded, in the colour
## and the shadow pass alike.
const FACADE_SHADER := """
shader_type spatial;
render_mode blend_mix, cull_back, diffuse_burley, specular_schlick_ggx;
uniform sampler2D albedo_tex : source_color, filter_linear_mipmap_anisotropic;
uniform sampler2D normal_tex : hint_normal, filter_linear_mipmap;
uniform sampler2D orm_tex : hint_default_white, filter_linear_mipmap;
uniform vec4 albedo_col : source_color = vec4(1.0);
uniform float has_normal = 0.0;
uniform float has_orm = 0.0;
uniform float rough = 0.85;
uniform mat4 to_local;
uniform vec3 cut_min[6];
uniform vec3 cut_max[6];
uniform float cut_rag[6];
uniform int cuts = 0;
varying vec3 lp;
void vertex() { lp = (to_local * MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz; }
float h3(vec3 p) { return fract(sin(dot(p, vec3(12.9898, 78.233, 37.719))) * 43758.5453); }
float vn3(vec3 p) {
	vec3 i = floor(p); vec3 f = fract(p); f = f * f * (3.0 - 2.0 * f);
	float a = mix(mix(h3(i), h3(i + vec3(1, 0, 0)), f.x), mix(h3(i + vec3(0, 1, 0)), h3(i + vec3(1, 1, 0)), f.x), f.y);
	float b = mix(mix(h3(i + vec3(0, 0, 1)), h3(i + vec3(1, 0, 1)), f.x), mix(h3(i + vec3(0, 1, 1)), h3(i + vec3(1, 1, 1)), f.x), f.y);
	return mix(a, b, f.z);
}
void fragment() {
	for (int i = 0; i < 6; i++) {
		if (i >= cuts) { break; }
		float r = cut_rag[i] * (vn3(lp * 2.7) * 1.4 - 0.4);
		vec3 mn = cut_min[i] - vec3(r);
		vec3 mx = cut_max[i] + vec3(r);
		if (lp.x > mn.x && lp.y > mn.y && lp.z > mn.z && lp.x < mx.x && lp.y < mx.y && lp.z < mx.z) { discard; }
	}
	vec4 c = texture(albedo_tex, UV) * albedo_col;
	ALBEDO = c.rgb;
	if (has_normal > 0.5) { NORMAL_MAP = texture(normal_tex, UV).rgb; }
	if (has_orm > 0.5) {
		vec3 orm = texture(orm_tex, UV).rgb;
		AO = orm.r;
		ROUGHNESS = orm.g;
		METALLIC = orm.b;
	} else {
		ROUGHNESS = rough;
	}
}
"""

## The black water in the hall: unshaded (no sky in it, it is indoors), the baked candle and moon
## pools mirrored in it, broken by slow ripples and brighter at grazing angles.
const WATER_SHADER := """
shader_type spatial;
render_mode unshaded, blend_mix, cull_back;
varying vec3 wp;
void vertex() { wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz; }
float h2(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453); }
float vn(vec2 p) {
	vec2 i = floor(p); vec2 f = fract(p); f = f * f * (3.0 - 2.0 * f);
	return mix(mix(h2(i), h2(i + vec2(1, 0)), f.x), mix(h2(i + vec2(0, 1)), h2(i + vec2(1, 1)), f.x), f.y);
}
void fragment() {
	float t = TIME * 0.3;
	float n1 = vn(wp.xz * 1.1 + vec2(t, t * 0.6));
	float n2 = vn(wp.xz * 2.6 - vec2(t * 0.8, t * 1.3));
	float fres = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 3.0);
	float streak = 0.3 + 0.9 * smoothstep(0.4, 0.85, n1 * 0.6 + n2 * 0.6);
	ALBEDO = vec3(0.006, 0.007, 0.008) + COLOR.rgb * (0.12 + 0.6 * fres) * streak;
}
"""

## Ground mist over the flooded hall: drifting value noise, faded at the card's edges.
const MIST_SHADER := """
shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, cull_disabled, shadows_disabled;
uniform vec4 tint : source_color = vec4(0.1, 0.115, 0.13, 1.0);
uniform float strength = 0.22;
varying vec3 wp;
void vertex() { wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz; }
float h2(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453); }
float vn(vec2 p) {
	vec2 i = floor(p); vec2 f = fract(p); f = f * f * (3.0 - 2.0 * f);
	return mix(mix(h2(i), h2(i + vec2(1, 0)), f.x), mix(h2(i + vec2(0, 1)), h2(i + vec2(1, 1)), f.x), f.y);
}
void fragment() {
	float t = TIME * 0.06;
	float n = vn(wp.xz * 0.55 + vec2(t, t * 0.7)) * 0.6 + vn(wp.xz * 1.3 - vec2(t * 1.4, t * 0.4)) * 0.4;
	vec2 e = min(UV, 1.0 - UV);
	float edge = smoothstep(0.0, 0.18, min(e.x, e.y));
	ALBEDO = tint.rgb;
	ALPHA = clamp((n - 0.32) * 1.6, 0.0, 1.0) * strength * edge;
}
"""

## A moonlight shaft: additive, brightest at the hole and fading toward the floor, with dust bands.
const SHAFT_SHADER := """
shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled;
uniform vec4 tint : source_color = vec4(0.55, 0.65, 0.95, 1.0);
uniform float strength = 0.16;
varying vec3 lp;
void vertex() { lp = VERTEX; }
float h2(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453); }
float vn(vec2 p) {
	vec2 i = floor(p); vec2 f = fract(p); f = f * f * (3.0 - 2.0 * f);
	return mix(mix(h2(i), h2(i + vec2(1, 0)), f.x), mix(h2(i + vec2(0, 1)), h2(i + vec2(1, 1)), f.x), f.y);
}
void fragment() {
	float v = UV.y; // 0 at the hole, 1 at the floor
	float side = 1.0 - pow(abs(UV.x - 0.5) * 2.0, 2.0);
	float dust = 0.65 + 0.35 * vn(vec2(UV.x * 6.0, v * 3.0 - TIME * 0.08));
	float fres = pow(clamp(abs(dot(NORMAL, VIEW)), 0.0, 1.0), 0.6);
	ALBEDO = tint.rgb;
	ALPHA = strength * side * dust * (1.0 - v * 0.75) * fres;
}
"""

## Dirty glass with the moon behind it (unshaded, so it reads through the dark).
const WINDOW_SHADER := """
shader_type spatial;
render_mode unshaded, cull_back;
uniform sampler2D tex : source_color, filter_linear_mipmap;
uniform float energy = 1.0;
uniform float flash = 0.0;
void fragment() {
	vec3 c = texture(tex, UV).rgb;
	ALBEDO = c * energy + vec3(0.55, 0.62, 0.9) * flash * (0.4 + c.b);
}
"""


# ---------------------------------------------------------------- textures
static var _lib_cache := {}


static func lib(name: String) -> Array:
	if _lib_cache.has(name):
		return _lib_cache[name]
	var out := []
	for k in ["albedo", "normal", "roughness"]:
		var p := "res://assets/textures/library/%s_%s.jpg" % [name, k]
		out.append(load(p) if ResourceLoader.exists(p) else null)
	_lib_cache[name] = out
	return out


static func _h(x: int, y: int, s: int) -> float:
	var n := (x * 374761393 + y * 668265263 + s * 2147483647) & 0x7fffffff
	n = (n ^ (n >> 13)) * 1274126177
	return float((n ^ (n >> 16)) & 0xffff) / 65535.0


static func _vnoise(x: float, y: float, s: int) -> float:
	var ix := int(floorf(x))
	var iy := int(floorf(y))
	var fx := x - ix
	var fy := y - iy
	fx = fx * fx * (3.0 - 2.0 * fx)
	fy = fy * fy * (3.0 - 2.0 * fy)
	var a := lerpf(_h(ix, iy, s), _h(ix + 1, iy, s), fx)
	var b := lerpf(_h(ix, iy + 1, s), _h(ix + 1, iy + 1, s), fx)
	return lerpf(a, b, fy)


## Damask wallpaper with tears: RGB the paper (a repeating flourish over a ground colour, stripes),
## A the paper's coverage (0 where it has peeled off to the plaster underneath).
static func wallpaper(ground: Color, ink: Color, seed: int, torn: float) -> ImageTexture:
	var W := 128
	var img := Image.create(W, W, false, Image.FORMAT_RGBA8)
	for y in W:
		for x in W:
			# the damask: a mirrored flourish in each 64 px tile
			var u := absf(float(x % 64) - 32.0) / 32.0
			var v := float(y % 64) / 64.0
			var stem := absf(u - 0.12 - 0.18 * sin(v * TAU * 1.0)) < 0.07
			var leaf := pow(u - 0.45, 2.0) / 0.06 + pow(v - 0.5, 2.0) / 0.03 < 1.0 and pow(u - 0.45, 2.0) / 0.03 + pow(v - 0.5, 2.0) / 0.015 > 1.0
			var bud := pow(u - 0.0, 2.0) / 0.02 + pow(v - 0.15, 2.0) / 0.01 < 1.0
			var stripe := (x % 32) < 2
			var c := ground
			if stem or leaf or bud:
				c = ink
			elif stripe:
				c = ground.lerp(ink, 0.35)
			# age: blotches, foxing
			var n := _vnoise(x / 9.0, y / 9.0, seed)
			c = c * (0.78 + 0.32 * n)
			c = c.lerp(Color(0.32, 0.27, 0.18), 0.25 * _vnoise(x / 23.0, y / 31.0, seed + 5))
			# tears: big low-frequency holes with a ragged rim, more toward the bottom rows
			var t := _vnoise(x / 26.0, y / 20.0, seed + 11) * 0.75 + _vnoise(x / 6.0, y / 6.0, seed + 3) * 0.25
			var a := 1.0
			if t < torn:
				a = 0.0
			elif t < torn + 0.035:
				c = Color(0.78, 0.72, 0.6) # the paper's torn white edge
			img.set_pixel(x, y, Color(c.r, c.g, c.b, a))
	img.generate_mipmaps()
	return ImageTexture.create_from_image(img)


## Four family portraits in one 256 x 128 atlas (each 64 x 128 inside a gilt frame band): dark
## oil grounds, a pale oval face and shoulders, and on two of them the eyes gouged out.
static func portraits() -> ImageTexture:
	var W := 256
	var H := 128
	var img := Image.create(W, H, false, Image.FORMAT_RGB8)
	var grounds := [Color(0.1, 0.07, 0.05), Color(0.06, 0.08, 0.06), Color(0.09, 0.05, 0.06), Color(0.05, 0.05, 0.08)]
	var dress := [Color(0.08, 0.06, 0.05), Color(0.25, 0.05, 0.06), Color(0.05, 0.08, 0.1), Color(0.18, 0.16, 0.14)]
	for k in 4:
		var x0 := k * 64
		for y in H:
			for x in 64:
				var u := (x - 32.0) / 32.0
				var v := float(y) / H
				var c: Color = grounds[k] * (0.7 + 0.6 * _vnoise(x / 7.0, y / 7.0, k + 40))
				# vignette glow behind the head
				c += Color(0.16, 0.11, 0.06) * maxf(0.0, 1.0 - Vector2(u, (v - 0.32) * 2.0).length())
				# shoulders and dress
				if v > 0.55 and absf(u) < 0.35 + (v - 0.55) * 1.6:
					c = dress[k] * (0.8 + 0.4 * _vnoise(x / 5.0, y / 5.0, k + 9))
				# the face and neck
				var fe := pow(u / 0.26, 2.0) + pow((v - 0.36) / 0.17, 2.0)
				if fe < 1.0 or (absf(u) < 0.09 and v > 0.45 and v < 0.6):
					var shade := 0.75 + 0.25 * (1.0 - fe)
					c = Color(0.62, 0.5, 0.42) * shade
					# eyes, mouth (gouged eyes on 1 and 3)
					for ex in [-0.1, 0.1]:
						if pow((u - ex) / 0.055, 2.0) + pow((v - 0.34) / 0.02, 2.0) < 1.0:
							c = Color(0.02, 0.01, 0.01) if k % 2 == 1 else Color(0.12, 0.08, 0.06)
					if absf(u) < 0.06 and absf(v - 0.44) < 0.008:
						c = Color(0.28, 0.12, 0.1)
				# hair
				if pow(u / 0.3, 2.0) + pow((v - 0.3) / 0.2, 2.0) < 1.0 and v < 0.3 and fe >= 1.0:
					c = Color(0.06, 0.04, 0.03) if k != 3 else Color(0.5, 0.48, 0.44)
				# craquelure and a water stain from the top
				if _vnoise(x / 2.0, y / 2.0, k + 77) > 0.86:
					c *= 0.6
				c = c.lerp(Color(0.2, 0.17, 0.1), 0.5 * maxf(0.0, _vnoise(x / 11.0, y / 4.0, k + 3) - 0.55) * 2.0 * (1.0 - v))
				# gilt frame
				var fr := mini(mini(x, 63 - x), mini(y, H - 1 - y))
				if fr < 6:
					var g := 0.55 + 0.35 * sin(fr * 1.3) + 0.2 * _vnoise(x, y, 5)
					c = Color(0.62, 0.45, 0.16) * g
				img.set_pixel(x0 + x, y, c)
	img.generate_mipmaps()
	return ImageTexture.create_from_image(img)


## Rows of book spines (128 x 64): leather colours, gilt bands, a few gaps.
static func books() -> ImageTexture:
	var W := 128
	var H := 64
	var img := Image.create(W, H, false, Image.FORMAT_RGB8)
	img.fill(Color(0.03, 0.02, 0.02))
	var pal := [Color(0.3, 0.06, 0.05), Color(0.1, 0.16, 0.08), Color(0.25, 0.17, 0.08), Color(0.08, 0.08, 0.14), Color(0.35, 0.28, 0.18)]
	for row in 2:
		var x := 0
		var r := 0
		while x < W:
			var w := 3 + int(_h(x, row, 7) * 6.0)
			r += 1
			if _h(r, row, 9) < 0.08:
				x += w # a gap
				continue
			var top := 4 + int(_h(x, row, 3) * 8.0)
			var c: Color = pal[int(_h(x, row, 1) * pal.size()) % pal.size()]
			for yy in range(row * 32 + top, row * 32 + 31):
				for xx in range(x, mini(x + w - 1, W)):
					var cc := c * (0.75 + 0.35 * _h(xx, yy, 2))
					var band := (yy - row * 32 - top) % 9
					if band == 2 or band == 3:
						cc = Color(0.55, 0.42, 0.18) * 0.8
					img.set_pixel(xx, yy, cc)
			x += w
		img.fill_rect(Rect2i(0, row * 32 + 31, W, 1), Color(0.18, 0.12, 0.08))
	img.generate_mipmaps()
	return ImageTexture.create_from_image(img)


## A window pane at night (32 x 64): moonlit fog behind grimy glass, mullions, cracks.
static func window_glass() -> ImageTexture:
	var W := 32
	var H := 64
	var img := Image.create(W, H, false, Image.FORMAT_RGB8)
	for y in H:
		for x in W:
			var v := float(y) / H
			var c := Color(0.16, 0.2, 0.3).lerp(Color(0.05, 0.07, 0.1), v)
			c *= 0.7 + 0.5 * _vnoise(x / 5.0, y / 5.0, 21)
			# grime from the corners
			var e := minf(minf(x, W - 1 - x), minf(y, H - 1 - y)) / 10.0
			c = c.lerp(Color(0.04, 0.04, 0.03), clampf(1.0 - e, 0.0, 1.0) * 0.6)
			# glazing bars
			if x % 16 == 0 or x % 16 == 15 or y % 21 == 0:
				c = Color(0.02, 0.02, 0.02)
			# a crack
			if absf(x - (8.0 + y * 0.35 + 3.0 * sin(y * 0.4))) < 0.6 and y > 20 and y < 50:
				c = Color(0.4, 0.45, 0.55)
			img.set_pixel(x, y, c)
	img.generate_mipmaps()
	return ImageTexture.create_from_image(img)


# ---------------------------------------------------------------- materials
static var _room_shader: Shader


static func room_mat(tex: String, tile: float, tint: Color, wet := 0.2, albedo_mul := 0.6, damp := 0.0, house_y := 0.0) -> ShaderMaterial:
	if _room_shader == null:
		_room_shader = Shader.new()
		_room_shader.code = ROOM_SHADER
	var m := ShaderMaterial.new()
	m.shader = _room_shader
	var t := lib(tex)
	if t[0] != null:
		m.set_shader_parameter("albedo_tex", t[0])
	if t[1] != null:
		m.set_shader_parameter("normal_tex", t[1])
	if t[2] != null:
		m.set_shader_parameter("rough_tex", t[2])
	m.set_shader_parameter("uv_scale", 1.0 / tile)
	m.set_shader_parameter("tint", tint)
	m.set_shader_parameter("wet", wet)
	m.set_shader_parameter("albedo_mul", albedo_mul)
	m.set_shader_parameter("damp", damp)
	m.set_shader_parameter("house_y", house_y)
	return m


static func shader_mat(code: String) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = Shader.new()
	m.shader.code = code
	return m


static func std(c: Color, rough: float, metal := 0.0, emit := 0.0) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = c
	m.roughness = rough
	m.metallic = metal
	if emit > 0.0:
		m.emission_enabled = true
		m.emission = c
		m.emission_energy_multiplier = emit
	return m


## Every material of the house, keyed by the names the builder uses.
static func make_mats(house_y: float) -> Dictionary:
	var M := {}
	M["floor"] = room_mat("wood_planks", 2.2, Color(0.62, 0.5, 0.4), 0.45, 0.55, 0.0, house_y)
	M["floor_u"] = room_mat("wood_planks", 2.2, Color(0.7, 0.58, 0.46), 0.12, 0.6, 0.0, house_y)
	M["wood"] = room_mat("wood_planks", 1.4, Color(0.55, 0.4, 0.3), 0.15, 0.6, 0.0, house_y)
	M["panel"] = room_mat("wood_planks", 1.0, Color(0.32, 0.22, 0.16), 0.2, 0.6, 0.35, house_y)
	M["plaster"] = room_mat("stucco", 2.5, Color(0.78, 0.74, 0.66), 0.05, 0.55, 0.0, house_y)
	M["stone"] = room_mat("limestone", 1.6, Color(0.8, 0.76, 0.7), 0.1, 0.6, 0.0, house_y)
	M["velvet"] = room_mat("stucco", 0.8, Color(0.42, 0.06, 0.07), 0.0, 0.7, 0.0, house_y)
	M["linen"] = room_mat("stucco", 1.2, Color(0.82, 0.78, 0.68), 0.0, 0.65, 0.0, house_y)
	var pg := room_mat("stucco", 2.5, Color(0.7, 0.66, 0.58), 0.05, 0.55, 1.5, house_y)
	pg.set_shader_parameter("paper_tex", wallpaper(Color(0.3, 0.38, 0.3), Color(0.55, 0.52, 0.34), 3, 0.3))
	pg.set_shader_parameter("paper", 1.0)
	M["paper"] = pg
	var pu := room_mat("stucco", 2.5, Color(0.72, 0.68, 0.6), 0.05, 0.55, 0.45, house_y)
	pu.set_shader_parameter("paper_tex", wallpaper(Color(0.36, 0.1, 0.1), Color(0.6, 0.42, 0.25), 9, 0.24))
	pu.set_shader_parameter("paper", 1.0)
	M["paper_u"] = pu
	var po := room_mat("stucco", 1.0, Color.WHITE, 0.0, 0.85, 0.0, house_y)
	po.set_shader_parameter("albedo_tex", portraits())
	po.set_shader_parameter("explicit_uv", 1.0)
	po.set_shader_parameter("wet", 0.3)
	M["portrait"] = po
	var bk := room_mat("stucco", 1.0, Color.WHITE, 0.0, 0.8, 0.0, house_y)
	bk.set_shader_parameter("albedo_tex", books())
	bk.set_shader_parameter("explicit_uv", 1.0)
	M["books"] = bk
	var water := shader_mat(WATER_SHADER)
	M["water"] = water
	var win := shader_mat(WINDOW_SHADER)
	win.set_shader_parameter("tex", window_glass())
	M["glass"] = win
	M["brass"] = std(Color(0.5, 0.38, 0.16), 0.38, 0.85)
	M["iron"] = std(Color(0.06, 0.055, 0.05), 0.5, 0.6)
	M["mirror"] = std(Color(0.05, 0.06, 0.07), 0.05, 0.9)
	M["crystal"] = std(Color(0.7, 0.72, 0.78), 0.1, 0.2, 0.25)
	M["void"] = std(Color(0, 0, 0), 1.0)
	(M["void"] as StandardMaterial3D).shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	var wax := std(Color(0.85, 0.78, 0.62), 0.6, 0.0, 0.35)
	wax.emission = Color(1.0, 0.62, 0.3)
	M["wax"] = wax
	M["lamp"] = std(Color(1.0, 0.7, 0.36), 0.5, 0.0, 4.5)
	M["ember"] = std(Color(1.0, 0.3, 0.08), 0.8, 0.0, 3.0)
	M["flame"] = shader_mat(UC.FLAME_SHADER)
	M["halo"] = shader_mat(UC.HALO_SHADER)
	M["mist"] = shader_mat(MIST_SHADER)
	M["shaft"] = shader_mat(SHAFT_SHADER)
	return M


# ---------------------------------------------------------------- emitters (onto a Geo)
## An oriented box: xf places its centre and axes, size its full extents. skip: 1 +x, 2 -x,
## 4 +y, 8 -y, 16 +z, 32 -z (in the box's own axes).
static func obox(g, xf: Transform3D, size: Vector3, tint := Color.WHITE, skip := 0, cell := 4.0) -> void:
	var h := size * 0.5
	var b := xf.basis
	var o := xf.origin
	var faces := [
		[Vector3(1, 0, 0), Vector3(0, 0, 1), Vector3(0, 1, 0), 1],
		[Vector3(-1, 0, 0), Vector3(0, 0, -1), Vector3(0, 1, 0), 2],
		[Vector3(0, 1, 0), Vector3(1, 0, 0), Vector3(0, 0, 1), 4],
		[Vector3(0, -1, 0), Vector3(1, 0, 0), Vector3(0, 0, -1), 8],
		[Vector3(0, 0, 1), Vector3(-1, 0, 0), Vector3(0, 1, 0), 16],
		[Vector3(0, 0, -1), Vector3(1, 0, 0), Vector3(0, 1, 0), 32],
	]
	for f in faces:
		if skip & int(f[3]):
			continue
		var n: Vector3 = f[0]
		var u: Vector3 = f[1]
		var v: Vector3 = f[2]
		var c := n * h
		var hu := u * h
		var hv := v * h
		var p0 := o + b * (c - hu - hv)
		var p1 := o + b * (c + hu - hv)
		var p2 := o + b * (c + hu + hv)
		var p3 := o + b * (c - hu + hv)
		g.quad(p0, p1, p2, p3, (b * n).normalized(), tint, cell)


## An axis-aligned box from its min corner to its max corner.
static func abox(g, mn: Vector3, mx: Vector3, tint := Color.WHITE, skip := 0, cell := 4.0) -> void:
	obox(g, Transform3D(Basis(), (mn + mx) * 0.5), (mx - mn).abs(), tint, skip, cell)


## A beam between two points (square w x h section) that also works for steep and vertical runs.
static func beam(g, p0: Vector3, p1: Vector3, w: float, h: float, tint := Color.WHITE) -> void:
	var z := p1 - p0
	var len := z.length()
	if len < 0.001:
		return
	z /= len
	var up := Vector3.UP if absf(z.y) < 0.95 else Vector3.RIGHT
	var x := up.cross(z).normalized()
	var y := z.cross(x).normalized()
	obox(g, Transform3D(Basis(x, y, z), (p0 + p1) * 0.5), Vector3(w, h, len), tint, 0, 8.0)


## A cylinder (or cone) on axis `ax` from `base`, `sides` facets, capped at the top.
static func cyl(g, base: Vector3, r0: float, r1: float, h: float, sides := 8, tint := Color.WHITE, ax := Basis(), cap := true) -> void:
	var top := base + ax * Vector3(0, h, 0)
	for s in sides:
		var a0 := TAU * s / sides
		var a1 := TAU * (s + 1) / sides
		var d0 := ax * Vector3(cos(a0), 0, sin(a0))
		var d1 := ax * Vector3(cos(a1), 0, sin(a1))
		var nm := (d0 + d1).normalized()
		g.quad(base + d0 * r0, base + d1 * r0, top + d1 * r1, top + d0 * r1, nm, tint, 8.0)
	if cap and r1 > 0.001:
		var up := (ax * Vector3.UP).normalized()
		var c: int = g.vert(top, up, tint)
		for s in sides:
			var a0 := TAU * s / sides
			var a1 := TAU * (s + 1) / sides
			var i0: int = g.vert(top + ax * Vector3(cos(a0), 0, sin(a0)) * r1, up, tint)
			var i1: int = g.vert(top + ax * Vector3(cos(a1), 0, sin(a1)) * r1, up, tint)
			g.tri_i(c, i0, i1, up)


## A quad with explicit UVs (portraits, book rows): a b c d around it, uv rect (u0, v0)-(u1, v1)
## mapped a -> (u0, v1), b -> (u1, v1), c -> (u1, v0), d -> (u0, v0).
static func uv_quad(g, a: Vector3, b: Vector3, c: Vector3, d: Vector3, nrm: Vector3, uv: Rect2, tint := Color.WHITE) -> void:
	var i0: int = g.vert(a, nrm, tint, Vector2(uv.position.x, uv.end.y))
	var i1: int = g.vert(b, nrm, tint, Vector2(uv.end.x, uv.end.y))
	var i2: int = g.vert(c, nrm, tint, Vector2(uv.end.x, uv.position.y))
	var i3: int = g.vert(d, nrm, tint, Vector2(uv.position.x, uv.position.y))
	g.tri_i(i0, i1, i2, nrm)
	g.tri_i(i0, i2, i3, nrm)


# ---------------------------------------------------------------- synthesized sounds
## PCM16 mono AudioStreamWAV from float samples (-1..1).
static func wav(samples: PackedFloat32Array, rate: int, loop := false) -> AudioStreamWAV:
	var data := PackedByteArray()
	data.resize(samples.size() * 2)
	for i in samples.size():
		data.encode_s16(i * 2, int(clampf(samples[i], -1.0, 1.0) * 32000.0))
	var s := AudioStreamWAV.new()
	s.format = AudioStreamWAV.FORMAT_16_BITS
	s.mix_rate = rate
	s.stereo = false
	s.data = data
	if loop:
		s.loop_mode = AudioStreamWAV.LOOP_FORWARD
		s.loop_begin = 0
		s.loop_end = samples.size()
	return s


## A floorboard creak: stick-slip pulses with a wandering period, rung through two resonators.
static func creak_sound(seed: int) -> AudioStreamWAV:
	var rate := 22050
	var n := int(rate * (0.45 + 0.25 * _h(seed, 1, 3)))
	var out := PackedFloat32Array()
	out.resize(n)
	var period := 70.0 + 50.0 * _h(seed, 2, 5)
	var nextp := 0.0
	var r1 := [0.0, 0.0]
	var r2 := [0.0, 0.0]
	var f1 := 380.0 + 260.0 * _h(seed, 3, 1)
	var f2 := 1150.0 + 500.0 * _h(seed, 4, 1)
	var w1 := TAU * f1 / rate
	var w2 := TAU * f2 / rate
	var q1 := 0.992
	var q2 := 0.985
	for i in n:
		var t := float(i) / n
		var x := 0.0
		if i >= nextp:
			x = 1.0
			# the period drifts like a board bending under weight
			nextp = i + period * (1.0 + 0.35 * sin(t * 9.0 + seed) + 0.25 * (_h(i, seed, 7) - 0.5))
		var y1: float = x + 2.0 * q1 * cos(w1) * r1[0] - q1 * q1 * r1[1]
		r1[1] = r1[0]
		r1[0] = y1
		var y2: float = x + 2.0 * q2 * cos(w2) * r2[0] - q2 * q2 * r2[1]
		r2[1] = r2[0]
		r2[0] = y2
		var env := sin(PI * pow(t, 0.7)) * (0.7 + 0.3 * sin(t * 31.0))
		out[i] = (y1 * 0.05 + y2 * 0.025) * env
	return wav(out, rate)


## A drip: a rising "plink" and a tiny splash.
static func drip_sound(seed: int) -> AudioStreamWAV:
	var rate := 22050
	var n := int(rate * 0.32)
	var out := PackedFloat32Array()
	out.resize(n)
	var f0 := 700.0 + 500.0 * _h(seed, 9, 2)
	var ph := 0.0
	for i in n:
		var t := float(i) / rate
		var f := f0 * (1.0 + 1.4 * minf(t / 0.05, 1.0))
		ph += TAU * f / rate
		var tone := sin(ph) * exp(-t * 38.0)
		var splash := (_h(i, seed, 4) * 2.0 - 1.0) * exp(-t * 60.0) * 0.25
		out[i] = (tone * 0.5 + splash) * 0.8
	return wav(out, rate)


## The wind outside: a 6 s loop of low-passed noise breathing in gusts, with a thin whistle at
## the broken roof. Ends cross-faded so the loop has no seam.
static func wind_sound() -> AudioStreamWAV:
	var rate := 11025
	var n := rate * 6
	var raw := PackedFloat32Array()
	raw.resize(n)
	var lp := 0.0
	var lp2 := 0.0
	var ph := 0.0
	for i in n:
		var t := float(i) / n
		var gust := 0.55 + 0.45 * sin(t * TAU * 2.0) * sin(t * TAU * 3.0 + 1.0)
		var cut := 0.04 + 0.08 * gust
		var w := _h(i, 17, 3) * 2.0 - 1.0
		lp += (w - lp) * cut
		lp2 += (lp - lp2) * cut
		ph += TAU * (640.0 + 90.0 * sin(t * TAU * 1.0)) / rate
		var whistle := sin(ph) * 0.05 * maxf(0.0, gust - 0.6) * 2.5
		raw[i] = lp2 * 2.2 * gust + whistle
	var fade := rate # 1 s crossfade
	var out := PackedFloat32Array()
	out.resize(n - fade)
	for i in n - fade:
		if i < fade:
			var k := float(i) / fade
			out[i] = raw[i] * k + raw[n - fade + i] * (1.0 - k)
		else:
			out[i] = raw[i]
	return wav(out, rate, true)
