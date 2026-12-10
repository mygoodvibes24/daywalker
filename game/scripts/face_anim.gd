extends Node
## Faces (round 5, Group L; critic R4 C1/C3): blinks, a voice-driven jaw and Sol's neck fix, on rigs
## that have no blendshapes, no jaw bone and no eyelid bones (every character in the game: Sol's
## Tripo bust, Nia's statue mesh and the Meshy civilian / vampire / Marcus bodies; see RIGS).
##
## Everything happens in the face's own material, so nothing is re-exported or re-skinned:
##   * The vertex shader takes each skinned vertex back into the head bone's REST frame
##     (face_to_rest = rest * pose^-1, from the skeleton every frame), where the face is where it
##     was measured. The lower face (below the lip line, in front of the jaw hinge, above the
##     neck) turns about the hinge by `face_jaw` radians, and goes back to the posed frame.
##     The stretched lip line is painted as the mouth's dark inside.
##   * Blinks are painted in the fragment shader: inside an ellipse over each painted eye, skin
##     (the rig's lid colour) comes down from the top to a lash line, and goes back up.
##   * Sol's bust has a ragged, dark lower neck with orange texture-padding lines (the "glowing
##     seam" in every close-up): below the jaw it is repainted as plain neck skin, flat normal.
##
##   FaceAnim.attach(model, "civilian", "watchman")   # rig key (RIGS), dialogue speaker id
##
## The jaw follows the Dialogue autoload (Dialogue.mouth(speaker)): a precomputed envelope of the
## voiced clip (data/voice_env.json, tools/build_voice_env.py), or a syllable rhythm from the text
## for subtitle-only lines. Faces far from the camera or hidden switch the face code off.

## Measured on each rig at rest (tests/_tmp face shots, docs: the L report): skeleton-space metres.
## eyes: painted eye centres (subject right, left); eye: half width / height of the lid ellipse;
## lid: upper-lid skin; mouth: centre of the lip line; mw: half the mouth width; chin: lowest chin y.
const RIGS := {
	"sol": {"mesh": "HeadMesh", "bone": "Head", "eyes": [Vector3(-0.0316, 1.7514, 0.1046), Vector3(0.0372, 1.7514, 0.1057)],
		"eye": Vector2(0.0168, 0.0064), "lid": Color(0.47, 0.32, 0.22, 0.0), "mouth": Vector3(0.0032, 1.6832, 0.1357), "mw": 0.027,
		"chin": 1.629, "neck": Vector2(1.619, 1.604), "neck_col": Color(0.55, 0.37, 0.26)},
	"nia": {"mesh": "Body", "bone": "", "eyes": [Vector3(-0.029, 1.520, 0.092), Vector3(0.0346, 1.522, 0.0916)],
		"eye": Vector2(0.0138, 0.0058), "lid": Color(0.38, 0.27, 0.22, 0.5), "mouth": Vector3(0.0026, 1.458, 0.0852), "mw": 0.023, "chin": 1.433},
	"civilian": {"mesh": "Body", "bone": "Head", "eyes": [Vector3(-0.0346, 1.6528, 0.0935), Vector3(0.0334, 1.6548, 0.0926)],
		"eye": Vector2(0.0138, 0.0064), "lid": Color(0.6, 0.36, 0.27, 0.5), "mouth": Vector3(0.0003, 1.586, 0.1124), "mw": 0.03, "chin": 1.526},
	"vampire": {"mesh": "Body", "bone": "Head", "eyes": [Vector3(-0.027, 1.702, 0.1187), Vector3(0.0295, 1.704, 0.119)],
		"eye": Vector2(0.0152, 0.0064), "lid": Color(0.42, 0.25, 0.22, 0.4), "mouth": Vector3(0.0027, 1.63, 0.1326), "mw": 0.027, "chin": 1.575},
	"marcus": {"mesh": "Body", "bone": "Head", "eyes": [Vector3(-0.0312, 1.7445, 0.1208), Vector3(0.0336, 1.7454, 0.1180)],
		"eye": Vector2(0.0148, 0.0058), "lid": Color(0.38, 0.3, 0.32, 0.4), "mouth": Vector3(0.0032, 1.6817, 0.1283), "mw": 0.024, "chin": 1.644},
}
const JAW_MAX := 0.075 # rad at full voice: the chin drops ~7 mm, the lips part ~6 mm
const HINGE_BACK := 0.085 # the jaw hinge: this far behind the lips ...
const HINGE_UP := 0.03 # ... and this far above them
const BLINK_GAP := Vector2(2.0, 6.0) # seconds between blinks
const DOUBLE_CHANCE := 0.14
const CLOSE_S := 0.075 # a blink: down fast, a short hold, up slower
const HOLD_S := 0.035
const OPEN_S := 0.14
const ACTIVE_RANGE := 14.0 # m from the camera; beyond it the face code is off

## Tests: every face alive, and the shared shaders.
static var faces: Array = []
## Blink timing has its own generator: a face must never draw from the global RNG, or it shifts
## seeded gameplay (enemy AI, Hunt seeds) whenever a face is on screen.
static var _rng := RandomNumberGenerator.new()
static var _shaders := {}

## Injected into a spatial shader (see skin_shader() and world/npc_look.gd).
const UNIFORMS := """
uniform float face_on = 0.0;
uniform mat4 face_to_rest = mat4(1.0);
uniform mat4 face_from_rest = mat4(1.0);
uniform vec3 face_eye_r = vec3(0.0, -9.0, 0.0);
uniform vec3 face_eye_l = vec3(0.0, -9.0, 0.0);
uniform vec2 face_eye = vec2(0.015, 0.006);
uniform float face_blink = 0.0;
uniform vec4 face_lid : source_color = vec4(0.5, 0.35, 0.26, 1.0);
uniform vec4 face_mouth = vec4(0.0, -9.0, 0.0, 0.025);
uniform vec3 face_pivot = vec3(0.0, -9.0, 0.0);
uniform float face_chin = -9.0;
uniform float face_jaw = 0.0;
uniform vec3 face_neck = vec3(0.0, 0.0, 0.0);
uniform vec4 face_neck_col : source_color = vec4(0.55, 0.37, 0.26, 1.0);
const float HINGE_R = 0.09; // m from the hinge to the lips
varying vec3 face_p;
varying float face_jw;
"""
## Goes at the start of vertex(): VERTEX / NORMAL in, jaw-turned VERTEX / NORMAL out.
const VERTEX := """
	face_p = vec3(0.0, -9.0, 0.0);
	face_jw = 0.0;
	if (face_on > 0.5) {
		vec3 fp = (face_to_rest * vec4(VERTEX, 1.0)).xyz;
		face_p = fp;
		if (face_jaw > 0.0001) {
			float fdx = abs(fp.x - face_mouth.x);
			float fsoft = mix(0.0016, 0.012, smoothstep(face_mouth.w * 0.8, face_mouth.w * 1.7, fdx));
			float fw = 1.0 - smoothstep(face_mouth.y - fsoft, face_mouth.y + fsoft, fp.y);
			fw *= smoothstep(face_pivot.z + 0.012, face_pivot.z + 0.05, fp.z);
			fw *= smoothstep(face_chin - 0.04, face_chin - 0.008, fp.y);
			fw *= 1.0 - smoothstep(0.045, 0.068, fdx);
			if (fw > 0.0) {
				float fa = face_jaw * fw;
				float fc = cos(fa);
				float fs = sin(fa);
				vec3 fq = fp - face_pivot;
				fq = vec3(fq.x, fq.y * fc - fq.z * fs, fq.y * fs + fq.z * fc);
				VERTEX = (face_from_rest * vec4(face_pivot + fq, 1.0)).xyz;
				vec3 fn = mat3(face_to_rest) * NORMAL;
				fn = vec3(fn.x, fn.y * fc - fn.z * fs, fn.y * fs + fn.z * fc);
				NORMAL = normalize(mat3(face_from_rest) * fn);
			}
			face_jw = fw;
		}
	}
"""
## Goes in fragment() (needs `vec3 face_tex(vec2 uv)`, the albedo at uv, defined by the host shader)
## after the albedo is in `col` (vec3) and before ALBEDO = col; sets `face_flat`
## (declare `float face_flat = 0.0;` first): 1 where the normal map should be flat.
const FRAGMENT := """
	if (face_on > 0.5) {
		if (face_blink > 0.002) {
			// texture space per rest-space metre, from screen derivatives: the lid wears the skin from
			// just above the eye, slid down with it (the real upper lid), not a flat colour
			mat2 fA = mat2(dFdx(face_p.xy), dFdy(face_p.xy));
			mat2 fB = mat2(dFdx(UV), dFdy(UV));
			vec2 fup = vec2(0.0);
			if (abs(determinant(fA)) > 1e-14) {
				fup = (fB * inverse(fA)) * vec2(0.0, 1.0);
			}
			for (int fe = 0; fe < 2; fe++) {
				vec3 fc = fe == 0 ? face_eye_r : face_eye_l;
				vec2 fd = (face_p.xy - fc.xy) / face_eye;
				float fr = length(fd);
				if (fr < 1.25 && face_p.z > fc.z - 0.016) {
					float fcl = clamp(fd.x, -1.0, 1.0);
					// the lid's edge: from the ellipse top down past its bottom, curved like a lid
					float fedge = fc.y + face_eye.y * (1.0 - 1.95 * face_blink) - face_eye.y * 0.32 * face_blink * (1.0 - fcl * fcl);
					float flid = smoothstep(fedge - 0.00035, fedge + 0.00035, face_p.y);
					float fin = 1.0 - smoothstep(0.78, 1.0, fr);
					float fshade = 0.74 + 0.2 * clamp((face_p.y - fedge) / (2.0 * face_eye.y), 0.0, 1.0);
					float ftop = fc.y + face_eye.y * 1.08;
					vec2 fuv = UV + fup * (ftop + (face_p.y - fedge) * 0.55 - face_p.y);
					vec3 fskin = face_tex(fuv);
					vec3 flc = mix(face_lid.rgb, fskin, face_lid.a) * fshade;
					col = mix(col, flc, flid * fin);
					// the lid is a smooth dome over the eye, whatever the socket's own normals say
					vec3 fln = normalize(vec3(fd.x * 0.45, (face_p.y - fc.y) / face_eye.y * 0.3 + 0.1, 1.0));
					vec3 fvn = normalize((VIEW_MATRIX * (MODEL_MATRIX * vec4(mat3(face_from_rest) * fln, 0.0))).xyz);
					NORMAL = normalize(mix(NORMAL, fvn, flid * fin * 0.55));
					face_flat = max(face_flat, flid * fin);
					float flash = (1.0 - smoothstep(0.0, 0.00085, abs(face_p.y - fedge - 0.0002))) * smoothstep(0.02, 0.2, face_blink);
					col = mix(col, vec3(0.035, 0.024, 0.02), flash * 0.8 * (1.0 - smoothstep(0.85, 1.15, fr)));
				}
			}
		}
		if (face_jaw > 0.0001 && face_jw > 0.001 && face_jw < 0.999) {
			// the lip line's triangles stretch as the jaw drops: the share of each that is new gap
			// (gap / (its rest height + gap)) is painted as the dark mouth, centred in the stretch
			float fmx = abs(face_p.x - face_mouth.x) / face_mouth.w;
			float fdj = length(vec2(dFdx(face_jw), dFdy(face_jw)));
			float fdy = length(vec2(dFdx(face_p.y), dFdy(face_p.y)));
			float fh = fdy / max(fdj, 1e-5); // rest height over which the weight goes 0 -> 1
			float fgap = face_jaw * HINGE_R;
			float fhalf = 0.5 * fgap / (fh + fgap) * sqrt(max(1.0 - fmx * fmx, 0.0)); // a lens: thin at the corners
			float fd = abs(face_jw - 0.5);
			float fin = 1.0 - smoothstep(fhalf * 0.35, fhalf * 1.1, fd);
			vec3 finside = mix(vec3(0.075, 0.022, 0.022), vec3(0.012, 0.004, 0.004), 1.0 - smoothstep(0.0, fhalf + 0.001, fd));
			col = mix(col, finside, fin * (1.0 - smoothstep(0.7, 1.0, fmx)) * smoothstep(0.003, 0.02, face_jaw));
		}
		if (face_neck.z > 0.5) {
			float fk = 1.0 - smoothstep(face_neck.y, face_neck.x, face_p.y);
			vec3 fnc = face_neck_col.rgb * mix(0.74, 1.0, smoothstep(face_neck.y - 0.05, face_neck.x, face_p.y));
			col = mix(col, fnc, fk);
			face_flat = fk;
		}
	}
"""

var rig := ""
var speaker := ""
var data := {}
var mi: MeshInstance3D
var skel: Skeleton3D
var bone := -1
var mat: ShaderMaterial
var blink := 0.0 # 0 open .. 1 shut (tests)
var jaw := 0.0 # rad (tests)
var blinks := 0 # count (tests)
var active := false
var hold_blink := -1.0 # tests / screenshots: >= 0 holds the lids there
var hold_jaw := -1.0 # tests / screenshots: >= 0 holds the jaw there (rad)
var _rest := Transform3D.IDENTITY
var _next := 0.0
var _bt := -1.0 # time into the blink in progress (-1: none)
var _double := false
var _jaw_v := 0.0
var _check := 0.0
var _lid := Color.WHITE


## Give `model` a face. `rig` is a RIGS key; `speaker` the dialogue speaker whose lines move the jaw
## ("" for none). Returns the FaceAnim node (a child of the model), or null if the rig has no face.
static func attach(model: Node, rig_: String, speaker_: String = "") -> Node:
	if model == null or not RIGS.has(rig_):
		return null
	var old := model.get_node_or_null("FaceAnim")
	if old != null:
		old.speaker = speaker_
		return old
	var d: Dictionary = RIGS[rig_]
	var m := model.find_child(String(d.mesh), true, false) as MeshInstance3D
	if m == null or m.mesh == null:
		return null
	var f = load("res://scripts/face_anim.gd").new()
	f.name = "FaceAnim"
	f.rig = rig_
	f.speaker = speaker_
	f.data = d
	f.mi = m
	model.add_child(f)
	return f


func _ready() -> void:
	faces.append(self)
	_next = _rng.randf_range(0.6, BLINK_GAP.y)
	if String(data.get("bone", "")) != "":
		skel = mi.get_parent() as Skeleton3D
		if skel != null:
			bone = skel.find_bone(String(data.bone))
			if bone >= 0:
				_rest = skel.get_bone_global_rest(bone)
				skel.skeleton_updated.connect(_on_skeleton)
	_bind_material()


func _exit_tree() -> void:
	faces.erase(self)


## Use the mesh's own face-ready ShaderMaterial (npc_look.gd), or turn its StandardMaterial3D
## into the skin shader with the same maps. Re-run when something else swaps the material.
func _bind_material() -> void:
	var cur: Material = mi.material_override if mi.material_override != null else mi.get_active_material(0)
	if cur == mat and mat != null:
		return
	var sm: ShaderMaterial = null
	if cur is ShaderMaterial and (cur as ShaderMaterial).shader != null and (cur as ShaderMaterial).shader.code.contains("face_on"):
		sm = cur
	elif cur is StandardMaterial3D:
		sm = from_standard(cur as StandardMaterial3D)
		if mi.material_override != null:
			mi.material_override = sm
		else:
			mi.set_surface_override_material(0, sm)
	if sm == null:
		mat = null
		return
	mat = sm
	var eyes: Array = data.eyes
	mat.set_shader_parameter("face_eye_r", eyes[0])
	mat.set_shader_parameter("face_eye_l", eyes[1])
	mat.set_shader_parameter("face_eye", data.eye)
	_lid = data.lid
	var sk = mat.get_shader_parameter("skin_mul") # npc_look.gd recolours the skin: the lids follow
	if sk is Color:
		_lid = Color(_lid.r * sk.r, _lid.g * sk.g, _lid.b * sk.b, _lid.a)
	mat.set_shader_parameter("face_lid", _lid)
	var mo: Vector3 = data.mouth
	mat.set_shader_parameter("face_mouth", Vector4(mo.x, mo.y, mo.z, float(data.mw)))
	mat.set_shader_parameter("face_pivot", Vector3(mo.x, mo.y + HINGE_UP, mo.z - HINGE_BACK))
	mat.set_shader_parameter("face_chin", float(data.chin))
	if data.has("neck"):
		var nk: Vector2 = data.neck
		mat.set_shader_parameter("face_neck", Vector3(nk.x, nk.y, 1.0))
		mat.set_shader_parameter("face_neck_col", data.neck_col)
	_push_pose()
	_push_state()


## A ShaderMaterial (skin_shader) carrying `src`'s maps and values.
static func from_standard(src: StandardMaterial3D) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = skin_shader(src.cull_mode == BaseMaterial3D.CULL_DISABLED)
	m.set_shader_parameter("albedo_tex", src.albedo_texture)
	m.set_shader_parameter("albedo_col", src.albedo_color)
	var orm: Texture2D = src.roughness_texture if src.roughness_texture != null else src.metallic_texture
	m.set_shader_parameter("orm_tex", orm)
	m.set_shader_parameter("rough_ch", _channel(src.roughness_texture_channel) if src.roughness_texture != null else Vector4.ZERO)
	m.set_shader_parameter("metal_ch", _channel(src.metallic_texture_channel) if src.metallic_texture != null else Vector4.ZERO)
	m.set_shader_parameter("rough_tex_on", 1.0 if src.roughness_texture != null else 0.0)
	m.set_shader_parameter("metal_tex_on", 1.0 if src.metallic_texture != null else 0.0)
	m.set_shader_parameter("roughness", src.roughness)
	m.set_shader_parameter("metallic", src.metallic)
	m.set_shader_parameter("specular", src.metallic_specular)
	m.set_shader_parameter("normal_tex", src.normal_texture)
	m.set_shader_parameter("normal_depth", src.normal_scale if src.normal_enabled and src.normal_texture != null else 0.0)
	var em := Color(0, 0, 0)
	if src.emission_enabled:
		em = src.emission * src.emission_energy_multiplier
	m.set_shader_parameter("emission", em)
	return m


static func _channel(c: int) -> Vector4:
	var v := Vector4.ZERO
	v[clampi(c, 0, 3)] = 1.0
	return v


static func skin_shader(two_sided := false) -> Shader:
	var key := "two" if two_sided else "one"
	if _shaders.has(key):
		return _shaders[key]
	var sh := Shader.new()
	sh.code = """
shader_type spatial;
render_mode %s;
uniform sampler2D albedo_tex : source_color, filter_linear_mipmap, repeat_enable;
uniform vec4 albedo_col : source_color = vec4(1.0);
uniform sampler2D orm_tex : hint_default_white, filter_linear_mipmap, repeat_enable;
uniform vec4 rough_ch = vec4(0.0, 1.0, 0.0, 0.0);
uniform vec4 metal_ch = vec4(0.0, 0.0, 1.0, 0.0);
uniform float rough_tex_on = 1.0;
uniform float metal_tex_on = 1.0;
uniform float roughness = 1.0;
uniform float metallic = 0.0;
uniform float specular = 0.5;
uniform sampler2D normal_tex : hint_normal, filter_linear_mipmap, repeat_enable;
uniform float normal_depth = 1.0;
uniform vec3 emission : source_color = vec3(0.0);
%s
vec3 face_tex(vec2 uv) {
	return texture(albedo_tex, uv).rgb * albedo_col.rgb;
}
void vertex() {
%s
}
void fragment() {
	vec3 col = texture(albedo_tex, UV).rgb * albedo_col.rgb;
	vec4 o = texture(orm_tex, UV);
	float face_flat = 0.0;
%s
	ALBEDO = col;
	ROUGHNESS = mix(mix(roughness, roughness * dot(o, rough_ch), rough_tex_on), 0.7, face_flat);
	METALLIC = mix(metallic, metallic * dot(o, metal_ch), metal_tex_on) * (1.0 - face_flat);
	SPECULAR = specular;
	NORMAL_MAP = mix(texture(normal_tex, UV).rgb, vec3(0.5, 0.5, 1.0), face_flat);
	NORMAL_MAP_DEPTH = normal_depth;
	EMISSION = emission;
}
""" % ["cull_disabled" if two_sided else "cull_back", UNIFORMS, VERTEX, FRAGMENT]
	_shaders[key] = sh
	return sh


## World-space landmarks of a face (cutscene framing, tests): the eye line's centre, the top of
## the forehead, the chin, the mouth, and the face's forward. Works with or without a FaceAnim.
static func points_of(model: Node, rig_: String) -> Dictionary:
	if model == null or not RIGS.has(rig_):
		return {}
	var d: Dictionary = RIGS[rig_]
	var m := model.find_child(String(d.mesh), true, false) as MeshInstance3D
	if m == null or not m.is_inside_tree():
		return {}
	var xf := m.global_transform # mesh space = skeleton space at rest
	var sk := m.get_parent() as Skeleton3D
	if sk != null and String(d.bone) != "":
		var b := sk.find_bone(String(d.bone))
		if b >= 0:
			xf = sk.global_transform * sk.get_bone_global_pose(b) * sk.get_bone_global_rest(b).affine_inverse()
	var e: Vector3 = (d.eyes[0] + d.eyes[1]) * 0.5
	var mo: Vector3 = d.mouth
	return {"eye": xf * e, "top": xf * (e + Vector3(0, 0.075, -0.012)), "chin": xf * Vector3(mo.x, float(d.chin), mo.z - 0.012),
		"mouth": xf * mo, "fwd": (xf.basis * Vector3(0, 0, 1)).normalized()}


func points() -> Dictionary:
	return points_of(get_parent(), rig)


# ---------------------------------------------------------------- per frame
func _on_skeleton() -> void:
	if active:
		_push_pose()


func _push_pose() -> void:
	if mat == null:
		return
	if skel == null or bone < 0:
		mat.set_shader_parameter("face_to_rest", Projection(Transform3D.IDENTITY))
		mat.set_shader_parameter("face_from_rest", Projection(Transform3D.IDENTITY))
		return
	var g := skel.get_bone_global_pose(bone)
	var to := _rest * g.affine_inverse()
	mat.set_shader_parameter("face_to_rest", Projection(to))
	mat.set_shader_parameter("face_from_rest", Projection(to.affine_inverse()))


func _push_state() -> void:
	if mat == null:
		return
	mat.set_shader_parameter("face_on", 1.0 if active else 0.0)
	mat.set_shader_parameter("face_blink", blink)
	mat.set_shader_parameter("face_jaw", jaw)


func _process(delta: float) -> void:
	if mi == null or not is_instance_valid(mi):
		return
	_check -= delta
	if _check <= 0.0:
		_check = 0.3
		_bind_material()
		var was := active
		active = mat != null and mi.is_visible_in_tree() and _near()
		if active != was:
			if active:
				_push_pose()
			_push_state()
	if not active:
		blink = 0.0
		jaw = 0.0
		return
	_tick_blink(delta)
	_tick_jaw(delta)
	if hold_blink >= 0.0:
		blink = hold_blink
	if hold_jaw >= 0.0:
		jaw = hold_jaw
	_push_state()


func _near() -> bool:
	var vp := mi.get_viewport()
	var cam := vp.get_camera_3d() if vp != null else null
	if cam == null:
		return true # headless tests: no camera, keep the face running
	return cam.global_position.distance_to(mi.global_position) < ACTIVE_RANGE + 2.0


func _tick_blink(delta: float) -> void:
	if _bt < 0.0:
		_next -= delta
		blink = 0.0
		if _next <= 0.0:
			_bt = 0.0
			blinks += 1
		return
	_bt += delta
	if _bt < CLOSE_S:
		var k := _bt / CLOSE_S
		blink = k * k * (3.0 - 2.0 * k)
	elif _bt < CLOSE_S + HOLD_S:
		blink = 1.0
	elif _bt < CLOSE_S + HOLD_S + OPEN_S:
		var k := 1.0 - (_bt - CLOSE_S - HOLD_S) / OPEN_S
		blink = k * k * (3.0 - 2.0 * k)
	else:
		blink = 0.0
		_bt = -1.0
		if not _double and _rng.randf() < DOUBLE_CHANCE:
			_double = true
			_next = _rng.randf_range(0.12, 0.22) # a quick second blink
		else:
			_double = false
			_next = _rng.randf_range(BLINK_GAP.x, BLINK_GAP.y)


func _tick_jaw(delta: float) -> void:
	var target := 0.0
	if speaker != "":
		var d = get_node_or_null("/root/Dialogue")
		if d != null and d.has_method("mouth"):
			target = float(d.mouth(speaker)) * JAW_MAX
	# a soft spring: quick to open, a touch slower to close, never a snap
	var k := 340.0 if target > jaw else 220.0
	var c := 2.0 * sqrt(k) * 0.95
	_jaw_v += (k * (target - jaw) - c * _jaw_v) * delta
	jaw = clampf(jaw + _jaw_v * delta, 0.0, JAW_MAX * 1.1)
	if target <= 0.0 and jaw < 0.0008 and absf(_jaw_v) < 0.01:
		jaw = 0.0
		_jaw_v = 0.0
