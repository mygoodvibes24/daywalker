extends RefCounted
## Per-NPC looks on the one civilian model (QA4 #8: Amos, Lionel, the captive and the dancers all
## wore the same face, tan jacket and jeans). No new assets and no re-saved meshes (the skinned mesh
## is never touched): a ShaderMaterial override on the body recolours the texture by what it shows
## (the tan jacket, the denim, the skin, the hair), the model's scale varies the build, and small
## procedural accessories (caps, a beanie, glasses, a scarf) ride BoneAttachment3Ds, placed in
## skeleton space at rest the way sol_outfit.gd places Sol's hat and scarf.
##
## look: {jacket: Color, denim: Color, skin: Color (a multiplier, white = as modelled), hair: Color,
##        height: float, build: float (width), hat: "" | "cap" | "flat" | "beanie" | "watch",
##        hat_col: Color, glasses: bool, scarf: Color (alpha 0 = none)}

const U = preload("res://scripts/util.gd")
const Face = preload("res://scripts/face_anim.gd")

## The civilian rig at rest (skeleton space, metres; measured from civilian_anim.scn).
const CROWN_Y := 1.76 # where a hat band sits
const HEAD_C := Vector3(0.0, 1.70, 0.0) # the skull's centre
const EYE := Vector3(0.0, 1.665, 0.098) # between the eyes, at the brow line's depth
const NECK := Vector3(0.0, 1.49, -0.03)

static var _shader: Shader

## Hand-picked looks for the named cast; anyone else draws one from `random_look`.
const CAST := {
	# Lionel, the night watchman: a navy uniform jacket, dark trousers, his peaked cap
	"lionel": {"jacket": Color(0.1, 0.13, 0.24), "denim": Color(0.08, 0.09, 0.13), "skin": Color(0.62, 0.5, 0.44), "hair": Color(0.05, 0.045, 0.04),
		"height": 1.03, "build": 1.07, "hat": "watch", "hat_col": Color(0.1, 0.13, 0.24), "glasses": false, "scarf": Color(0, 0, 0, 0)},
	# Amos, the old groundskeeper: an olive work coat, brown cords, grey hair, a flat cap, reading glasses
	"amos": {"jacket": Color(0.24, 0.26, 0.16), "denim": Color(0.27, 0.19, 0.12), "skin": Color(0.92, 0.82, 0.76), "hair": Color(0.52, 0.5, 0.48),
		"height": 0.95, "build": 1.04, "hat": "flat", "hat_col": Color(0.2, 0.17, 0.13), "glasses": true, "scarf": Color(0.38, 0.12, 0.1, 1)},
	# the captive: a torn grey hoodie-coloured jacket, black jeans, darker skin
	"captive": {"jacket": Color(0.36, 0.36, 0.38), "denim": Color(0.07, 0.07, 0.08), "skin": Color(0.55, 0.42, 0.34), "hair": Color(0.03, 0.025, 0.02),
		"height": 0.98, "build": 0.95, "hat": "", "hat_col": Color(0, 0, 0), "glasses": false, "scarf": Color(0, 0, 0, 0)},
}

const JACKETS := [Color(0.06, 0.06, 0.07), Color(0.42, 0.06, 0.08), Color(0.12, 0.2, 0.32), Color(0.5, 0.48, 0.44), Color(0.22, 0.12, 0.3),
	Color(0.08, 0.22, 0.16), Color(0.55, 0.36, 0.14), Color(0.7, 0.68, 0.62), Color(0.3, 0.06, 0.2), Color(0.16, 0.16, 0.18)]
const DENIMS := [Color(0.13, 0.19, 0.32), Color(0.05, 0.05, 0.06), Color(0.3, 0.28, 0.26), Color(0.18, 0.12, 0.08), Color(0.36, 0.06, 0.08), Color(0.62, 0.6, 0.56)]
const SKINS := [Color(1.0, 1.0, 1.0), Color(0.86, 0.76, 0.68), Color(0.7, 0.56, 0.46), Color(0.55, 0.42, 0.34), Color(0.42, 0.31, 0.25), Color(1.04, 0.98, 0.95)]
const HAIRS := [Color(0.03, 0.025, 0.02), Color(0.16, 0.09, 0.05), Color(0.42, 0.25, 0.1), Color(0.62, 0.5, 0.3), Color(0.5, 0.06, 0.08), Color(0.55, 0.54, 0.52)]
const HATS := ["", "", "", "cap", "beanie", "flat"]


static func look_for(id: String) -> Dictionary:
	return CAST.get(id, {})


## A varied passer-by / dancer, the same for the same seed.
static func random_look(seed_: int) -> Dictionary:
	var r := RandomNumberGenerator.new()
	r.seed = seed_ * 7349 + 11
	var hat: String = HATS[r.randi() % HATS.size()]
	return {"jacket": JACKETS[r.randi() % JACKETS.size()], "denim": DENIMS[r.randi() % DENIMS.size()],
		"skin": SKINS[r.randi() % SKINS.size()], "hair": HAIRS[r.randi() % HAIRS.size()],
		"height": r.randf_range(0.94, 1.05), "build": r.randf_range(0.93, 1.08),
		"hat": hat, "hat_col": JACKETS[r.randi() % JACKETS.size()].darkened(0.2),
		"glasses": r.randf() < 0.25, "scarf": DENIMS[r.randi() % DENIMS.size()] if r.randf() < 0.2 else Color(0, 0, 0, 0)}


## Dress `model` (an instanced civilian_anim.scn, already scaled to its height) in `look`.
static func apply(model: Node3D, look: Dictionary) -> void:
	if model == null or look.is_empty():
		return
	var sk := model.get_node_or_null("Skeleton") as Skeleton3D
	var body := sk.get_node_or_null("Body") as MeshInstance3D if sk != null else null
	if body == null or body.mesh == null:
		return
	var src := body.mesh.surface_get_material(0) as StandardMaterial3D
	if src != null:
		var m := ShaderMaterial.new()
		m.shader = shader()
		m.set_shader_parameter("albedo_tex", src.albedo_texture)
		m.set_shader_parameter("normal_tex", src.normal_texture)
		m.set_shader_parameter("orm_tex", src.roughness_texture)
		m.set_shader_parameter("normal_depth", src.normal_scale if src.normal_enabled else 0.0)
		m.set_shader_parameter("jacket", look.get("jacket", Color(0.5, 0.4, 0.25)))
		m.set_shader_parameter("denim", look.get("denim", Color(0.13, 0.19, 0.32)))
		m.set_shader_parameter("skin_mul", look.get("skin", Color.WHITE))
		m.set_shader_parameter("hair", look.get("hair", Color(0.1, 0.06, 0.04)))
		body.set_surface_override_material(0, m)
		body.material_overlay = null
	var hgt := float(look.get("height", 1.0))
	var bld := float(look.get("build", 1.0))
	model.scale = Vector3(model.scale.x * bld, model.scale.y * hgt, model.scale.z * bld)
	_accessories(sk, look)


static func _accessories(sk: Skeleton3D, look: Dictionary) -> void:
	var old := sk.get_node_or_null("NpcLookHead")
	if old != null:
		old.free()
	old = sk.get_node_or_null("NpcLookNeck")
	if old != null:
		old.free()
	var hb := sk.find_bone("Head")
	var nb := sk.find_bone("neck")
	if hb >= 0:
		var att := BoneAttachment3D.new()
		att.name = "NpcLookHead"
		att.bone_idx = hb
		sk.add_child(att)
		var inv := sk.get_bone_global_rest(hb).affine_inverse()
		var hc: Color = look.get("hat_col", Color(0.1, 0.1, 0.1))
		var felt := U.mat(hc, 0.85)
		match String(look.get("hat", "")):
			"cap": # a ball cap: dome and a long bill
				var dome := SphereMesh.new()
				dome.radius = 0.112
				dome.height = 0.112
				dome.is_hemisphere = true
				dome.radial_segments = 14
				dome.rings = 5
				_part(att, dome, felt, inv * Transform3D(Basis().scaled(Vector3(1.0, 0.95, 1.1)).rotated(Vector3.RIGHT, -0.12), Vector3(0, CROWN_Y - 0.02, -0.01)))
				_part(att, U.box(Vector3(0.17, 0.012, 0.1)), felt, inv * Transform3D(Basis(Vector3.RIGHT, 0.12), Vector3(0, CROWN_Y - 0.015, 0.135)))
			"flat": # a flat cap, seated over the hair (Group L: the old disc rode 3 cm above it and read as
				# a floating plate): a low dome down to the band, the top pulled forward, a short peak
				var dome := SphereMesh.new()
				dome.radius = 0.118
				dome.height = 0.118
				dome.is_hemisphere = true
				dome.radial_segments = 16
				dome.rings = 5
				_part(att, dome, felt, inv * Transform3D(Basis().scaled(Vector3(1.1, 0.96, 1.18)).rotated(Vector3.RIGHT, -0.08), Vector3(0, CROWN_Y - 0.046, -0.01)))
				_part(att, U.box(Vector3(0.16, 0.01, 0.06)), felt, inv * Transform3D(Basis(Vector3.RIGHT, 0.26), Vector3(0, CROWN_Y - 0.04, 0.122)))
			"beanie": # a knit beanie, rolled cuff
				var dome := SphereMesh.new()
				dome.radius = 0.118
				dome.height = 0.15
				dome.is_hemisphere = true
				dome.radial_segments = 14
				dome.rings = 6
				_part(att, dome, felt, inv * Transform3D(Basis().scaled(Vector3(1.0, 1.0, 1.08)).rotated(Vector3.RIGHT, -0.15), Vector3(0, CROWN_Y - 0.035, -0.012)))
				_part(att, U.cyl(0.121, 0.121, 0.04), felt, inv * Transform3D(Basis().scaled(Vector3(1, 1, 1.08)).rotated(Vector3.RIGHT, -0.15), Vector3(0, CROWN_Y - 0.03, -0.01)))
			"watch": # the night watch's peaked cap: navy crown, black peak, a brass badge
				_part(att, U.cyl(0.125, 0.112, 0.075), felt, inv * Transform3D(Basis().scaled(Vector3(1, 1, 1.1)).rotated(Vector3.RIGHT, -0.08), Vector3(0, CROWN_Y + 0.01, -0.005)))
				_part(att, U.box(Vector3(0.18, 0.012, 0.08)), U.mat(Color(0.03, 0.03, 0.035), 0.4, 0.3), inv * Transform3D(Basis(Vector3.RIGHT, 0.22), Vector3(0, CROWN_Y - 0.025, 0.125)))
				_part(att, U.box(Vector3(0.035, 0.03, 0.008)), U.mat(Color(0.85, 0.66, 0.25), 0.35, 0.8), inv * Transform3D(Basis(Vector3.RIGHT, -0.08), Vector3(0, CROWN_Y + 0.015, 0.128)))
		if look.get("glasses", false):
			var frame := U.mat(Color(0.05, 0.04, 0.035), 0.4, 0.5)
			for sx in [-1.0, 1.0]:
				var ring := TorusMesh.new()
				ring.inner_radius = 0.019
				ring.outer_radius = 0.024
				ring.rings = 12
				ring.ring_segments = 4
				_part(att, ring, frame, inv * Transform3D(Basis(Vector3.RIGHT, PI * 0.5), EYE + Vector3(sx * 0.033, 0, 0.012)))
				_part(att, U.box(Vector3(0.004, 0.004, 0.1)), frame, inv * Transform3D(Basis(), EYE + Vector3(sx * 0.06, 0.004, -0.04)))
			_part(att, U.box(Vector3(0.02, 0.004, 0.004)), frame, inv * Transform3D(Basis(), EYE + Vector3(0, 0.004, 0.012)))
	var sc: Color = look.get("scarf", Color(0, 0, 0, 0))
	if nb >= 0 and sc.a > 0.5:
		var att2 := BoneAttachment3D.new()
		att2.name = "NpcLookNeck"
		att2.bone_idx = nb
		sk.add_child(att2)
		var inv2 := sk.get_bone_global_rest(nb).affine_inverse()
		var t := TorusMesh.new()
		t.inner_radius = 0.05
		t.outer_radius = 0.095
		t.rings = 14
		t.ring_segments = 8
		var wool := U.mat(sc, 0.95)
		_part(att2, t, wool, inv2 * Transform3D(Basis().scaled(Vector3(1.05, 0.6, 1.1)).rotated(Vector3.RIGHT, 0.15), NECK + Vector3(0, -0.01, 0.02)))
		_part(att2, U.box(Vector3(0.065, 0.22, 0.016)), wool, inv2 * Transform3D(Basis(Vector3.FORWARD, 0.08), NECK + Vector3(-0.04, -0.12, 0.11)))


static func _part(parent: Node3D, mesh: Mesh, mat: Material, xf: Transform3D) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = mat
	mi.transform = xf
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(mi)
	return mi


static func shader() -> Shader:
	if _shader == null:
		_shader = Shader.new()
		_shader.code = ("""
shader_type spatial;
uniform sampler2D albedo_tex : source_color, filter_linear_mipmap;
uniform sampler2D normal_tex : hint_normal, filter_linear_mipmap;
uniform sampler2D orm_tex : hint_default_white, filter_linear_mipmap;
uniform float normal_depth = 1.0;
uniform vec4 jacket : source_color = vec4(0.5, 0.4, 0.25, 1.0);
uniform vec4 denim : source_color = vec4(0.13, 0.19, 0.32, 1.0);
uniform vec4 skin_mul : source_color = vec4(1.0);
uniform vec4 hair : source_color = vec4(0.1, 0.06, 0.04, 1.0);
varying float ly;
%s
void vertex() {
	ly = VERTEX.y;
%s
}
vec3 hsv(vec3 c) {
	vec4 K = vec4(0.0, -1.0 / 3.0, 2.0 / 3.0, -1.0);
	vec4 p = mix(vec4(c.bg, K.wz), vec4(c.gb, K.xy), step(c.b, c.g));
	vec4 q = mix(vec4(p.xyw, c.r), vec4(c.r, p.yzx), step(p.x, c.r));
	float d = q.x - min(q.w, q.y);
	return vec3(abs(q.z + (q.w - q.y) / (6.0 * d + 1e-10)), d / (q.x + 1e-10), q.x);
}
vec3 face_tex(vec2 uv) {
	return texture(albedo_tex, uv).rgb * skin_mul.rgb;
}
float band(float x, float a, float b, float soft) {
	return smoothstep(a - soft, a + soft, x) * (1.0 - smoothstep(b - soft, b + soft, x));
}
void fragment() {
	vec3 a = texture(albedo_tex, UV).rgb;
	vec3 o = texture(orm_tex, UV).rgb;
	vec3 h = hsv(a);
	float lum = dot(a, vec3(0.299, 0.587, 0.114));
	// the texture's parts by colour: denim (blue), skin (pink-orange, light), the tan jacket
	// (yellow-orange, lighter than the boots), hair and beard (dark, warm)
	float blue = band(h.x, 0.5, 0.75, 0.03) * smoothstep(0.08, 0.16, h.y);
	float warm = 1.0 - band(h.x, 0.18, 0.95, 0.02);
	float skin = warm * (band(h.x, -0.1, 0.072, 0.012) + band(h.x, 0.94, 1.1, 0.01)) * smoothstep(0.42, 0.52, h.z) * (1.0 - smoothstep(0.62, 0.72, h.y));
	float torso = smoothstep(0.7, 0.8, ly) * (1.0 - smoothstep(1.42, 1.5, ly)); // the jacket's darker leather patches, not the boots
	float jack = band(h.x, 0.05, 0.17, 0.012) * mix(smoothstep(0.34, 0.44, h.z), smoothstep(0.14, 0.22, h.z), torso) * (1.0 - skin);
	float dark = warm * (1.0 - smoothstep(0.2, 0.3, h.z)) * (1.0 - blue) * smoothstep(1.15, 1.3, ly); // the head only: the boots keep their brown
	vec3 col = a;
	col = mix(col, denim.rgb * clamp(lum / 0.3, 0.3, 2.0), blue);
	col = mix(col, jacket.rgb * clamp(lum / 0.5, 0.35, 1.7), jack);
	col = mix(col, a * skin_mul.rgb, skin);
	col = mix(col, hair.rgb * clamp(lum / 0.12, 0.4, 2.2), dark * 0.85);
	float face_flat = 0.0;
%s
	ALBEDO = col;
	ROUGHNESS = mix(o.g, 0.7, face_flat);
	METALLIC = o.b * (1.0 - face_flat);
	AO = o.r;
	NORMAL_MAP = mix(texture(normal_tex, UV).rgb, vec3(0.5, 0.5, 1.0), face_flat);
	NORMAL_MAP_DEPTH = normal_depth;
}
""") % [Face.UNIFORMS, Face.VERTEX, Face.FRAGMENT]
	return _shader
