extends Node
## Faces: blinks, a real mouth (jaw, upper lip, teeth, tongue) and Sol's neck fix, on rigs that have
## no blendshapes, no jaw bone and no eyelid bones (every character in the game: Sol's Tripo bust,
## Nia's statue mesh and the Meshy civilian / vampire / Marcus bodies; see RIGS). One script, reused
## on any model: measure the rig at rest (eyes, lip line, mouth width, chin) and add a RIGS entry.
##
## Everything happens in the face's own material plus a small mouth set on the head bone, so nothing
## is re-exported or re-skinned (the skinned meshes stay exactly as imported, never compressed):
##   * The vertex shader takes each skinned vertex back into the head bone's REST frame
##     (face_to_rest = rest * pose^-1, from the skeleton every frame), where the face is where it
##     was measured. The lower face (below the lip line, in front of the jaw hinge, above the
##     neck) turns about the hinge by `face_jaw` radians and glides forward a little, as a real
##     jaw does; the upper lip lifts by `face_lip` metres (a snarl bares the canines most).
##   * The lip line's triangles stretch as the lips part. The new gap's share of each is cut out
##     (discard, close faces only: FACE_HOLE) and the mouth set behind it shows through: a dark wet
##     cavity, gums, upper and lower teeth rows (fangs on vampires, small ones on Sol), a tongue.
##     The lower set rides a Jaw node turned by the same angle about the same hinge. Further out,
##     and in Mobile mode, the gap is painted as the mouth's dark inside instead (no discard).
##   * Overlays on the face mesh (hit rim, burn tint, the ash death, boss veins) get the same jaw
##     (their shader is given the face code), so a hit flash never shows a closed ghost mouth.
##   * Blinks are painted in the fragment shader: inside an ellipse over each painted eye, skin
##     (the rig's lid colour) comes down from the top to a lash line, and goes back up.
##   * Sol's bust has a ragged, dark lower neck with orange texture-padding lines (the "glowing
##     seam" in every close-up): below the jaw it is repainted as plain neck skin, flat normal.
##
##   FaceAnim.attach(model, "civilian", "watchman")   # rig key (RIGS), dialogue speaker id
##   FaceAnim.react(enemy, "pain")                     # an expression: snarl, pain, bite, death
##   FaceAnim.follow(enemy, audio_player, "hiss")      # the jaw rides that sound's loudness
##
## What moves the mouth (the largest wins, through a soft spring, never a snap):
##   * the speaker's voiced lines: Dialogue.mouth(speaker), a precomputed loudness envelope of the
##     clip (data/voice_env.json, tools/build_voice_env.py), or a syllable rhythm from the text;
##   * a sound the character makes (a hiss, a grunt): the same kind of envelope for that SFX clip,
##     timed from when it started (no bus analyser: the web build's sample playback bypasses it);
##   * expressions (EXPR): short keyframed shapes (a snarl, a pain grimace, Sol's bite) and the
##     slack jaw of the dead, which holds.
## Faces far from the camera or hidden switch the face code off.

const MobileMode = preload("res://scripts/mobile_mode.gd")

## Measured on each rig at rest (tests/_tmp face shots, docs: the L report): skeleton-space metres.
## eyes: painted eye centres (subject right, left); eye: half width / height of the lid ellipse;
## lid: upper-lid skin; mouth: centre of the lip line; mw: half the mouth width; chin: lowest chin y;
## teeth: "human", "sol" (small fangs) or "fangs" (a vampire's).
const RIGS := {
	"sol": {"mesh": "HeadMesh", "bone": "Head", "eyes": [Vector3(-0.0316, 1.7514, 0.1046), Vector3(0.0372, 1.7514, 0.1057)],
		"eye": Vector2(0.0168, 0.0064), "lid": Color(0.47, 0.32, 0.22, 0.0), "mouth": Vector3(0.0032, 1.6832, 0.1357), "mw": 0.027,
		"chin": 1.629, "neck": Vector2(1.619, 1.604), "neck_col": Color(0.55, 0.37, 0.26), "teeth": "sol"},
	"nia": {"mesh": "Body", "bone": "", "eyes": [Vector3(-0.029, 1.520, 0.092), Vector3(0.0346, 1.522, 0.0916)],
		"eye": Vector2(0.0138, 0.0058), "lid": Color(0.38, 0.27, 0.22, 0.5), "mouth": Vector3(0.0026, 1.458, 0.0852), "mw": 0.023, "chin": 1.433,
		"teeth": "human"},
	"civilian": {"mesh": "Body", "bone": "Head", "eyes": [Vector3(-0.0346, 1.6528, 0.0935), Vector3(0.0334, 1.6548, 0.0926)],
		"eye": Vector2(0.0138, 0.0064), "lid": Color(0.6, 0.36, 0.27, 0.5), "mouth": Vector3(0.0003, 1.586, 0.1124), "mw": 0.03, "chin": 1.526,
		"teeth": "human"},
	"vampire": {"mesh": "Body", "bone": "Head", "eyes": [Vector3(-0.027, 1.702, 0.1187), Vector3(0.0295, 1.704, 0.119)],
		"eye": Vector2(0.0152, 0.0064), "lid": Color(0.42, 0.25, 0.22, 0.4), "mouth": Vector3(0.0027, 1.63, 0.1326), "mw": 0.027, "chin": 1.575,
		"teeth": "fangs"},
	"marcus": {"mesh": "Body", "bone": "Head", "eyes": [Vector3(-0.0312, 1.7445, 0.1208), Vector3(0.0336, 1.7454, 0.1180)],
		"eye": Vector2(0.0148, 0.0058), "lid": Color(0.38, 0.3, 0.32, 0.4), "mouth": Vector3(0.0032, 1.6817, 0.1283), "mw": 0.024, "chin": 1.644,
		"teeth": "fangs"},
}
const JAW_MAX := 0.085 # rad at full voice: the chin drops ~8 mm, the lips part ~7.5 mm
const HINGE_BACK := 0.085 # the jaw hinge: this far behind the lips ...
const HINGE_UP := 0.03 # ... and this far above them
const GLIDE := 0.014 # m the jaw slides forward per radian (the condyle's glide: the chin doesn't swing into the neck)
const BLINK_GAP := Vector2(2.0, 6.0) # seconds between blinks
const DOUBLE_CHANCE := 0.14
const CLOSE_S := 0.075 # a blink: down fast, a short hold, up slower
const HOLD_S := 0.035
const OPEN_S := 0.14
const ACTIVE_RANGE := 14.0 # m from the camera; beyond it the face code is off
const MOBILE_RANGE := 8.0 # MOBILE MODE: faces switch off sooner on a phone
const HOLE_IN := 8.0 # m: closer than this the lips really part (discard + the mouth set) ...
const HOLE_OUT := 10.0 # ... and further than this they go back to the painted gap (hysteresis)

## Expressions: keyframes [t s, jaw rad, upper lip m], eased between (smoothstep). "death" holds its
## last key (the slack jaw of the dead). Sizes: a snarl bares the teeth (the lip lifts 5-6 mm over
## the canines) with the jaw well open; the bite opens wide before it lands, clamps on the throat
## and lets go; pain is a short grimace, teeth showing; death drops the jaw and leaves it slack.
const EXPR := {
	"snarl": [[0.0, 0.0, 0.0], [0.16, 0.27, 0.0058], [0.55, 0.24, 0.0052], [0.95, 0.0, 0.0]],
	"effort": [[0.0, 0.0, 0.0], [0.12, 0.05, 0.0035], [0.45, 0.04, 0.003], [0.75, 0.0, 0.0]],
	"pain": [[0.0, 0.0, 0.0], [0.07, 0.15, 0.0032], [0.24, 0.12, 0.0026], [0.62, 0.0, 0.0]],
	"bite": [[0.0, 0.0, 0.0], [0.17, 0.38, 0.0048], [0.28, 0.13, 0.0022], [0.52, 0.13, 0.002], [0.85, 0.0, 0.0]],
	"death": [[0.0, 0.0, 0.0], [0.12, 0.2, 0.0022], [0.5, 0.21, 0.0008], [1.1, 0.16, 0.0]],
}
## Sounds a face makes (follow): how far the envelope's 1.0 opens the jaw and lifts the lip.
const SOUND := {
	"hiss": {"jaw": 0.2, "lip": 0.0062}, # a vampire's hiss: teeth bared, jaw half open
	"grunt": {"jaw": 0.11, "lip": 0.0022},
	"roar": {"jaw": 0.34, "lip": 0.005},
	"voice": {"jaw": JAW_MAX, "lip": 0.0008},
}
## Enamel shade from the root (in the gum, darker) to the biting edge (a touch greyer, thinner).
const RING_SHADE := [0.62, 0.92, 1.0, 0.97, 0.88]
const JAW_LIMIT := 0.4 # rad: never past this, whatever adds up
const LIP_LIMIT := 0.007

## Tests: every face alive, and the shared shaders.
static var faces: Array = []
## Blink timing has its own generator: a face must never draw from the global RNG, or it shifts
## seeded gameplay (enemy AI, Hunt seeds) whenever a face is on screen.
static var _rng := RandomNumberGenerator.new()
static var _shaders := {}
static var _hole_of := {} # base Shader -> its FACE_HOLE variant
static var _base_of := {} # FACE_HOLE variant -> base Shader
static var _overlay_of := {} # an overlay Shader -> the same with the face code
static var _mouth_meshes := {} # rig -> [upper ArrayMesh, lower ArrayMesh]
static var _mouth_shader: Shader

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
uniform float face_lip = 0.0;
uniform float face_drop = 0.0; // m the lower lip's centre has dropped (from face_jaw, set by the script)
uniform vec3 face_neck = vec3(0.0, 0.0, 0.0);
uniform vec4 face_neck_col : source_color = vec4(0.55, 0.37, 0.26, 1.0);
const float HINGE_R = 0.09; // m from the hinge to the lips
const float FACE_GLIDE = 0.014; // m forward per radian of jaw
varying vec3 face_p;
varying vec3 face_d;
varying float face_jw;
// how much of the upper lip's lift reaches the lip line at `fdx` from the mouth's centre: most over
// the canines, a little less in the middle, none past the corners
float face_lipx(float fdx) {
	return (1.0 - smoothstep(face_mouth.w * 0.7, face_mouth.w * 1.15, fdx)) * (0.7 + 0.3 * smoothstep(0.0, face_mouth.w * 0.55, fdx));
}
// The lips' opening at a point of the lip line's stretch (rest position rp, moved position dp, both
// rest space): > 0 inside it (m to its nearer edge), < 0 outside. It runs from the dropped lower lip
// up to the lifted upper lip, a lens that closes at the corners: a smooth curve whatever the mesh's
// triangles are, so the lips' inner edges never come out ragged.
float face_open(vec3 rp, vec3 dp) {
	float fdx = abs(rp.x - face_mouth.x);
	float fmx = fdx / (face_mouth.w * 0.92);
	float fm2 = fmx * fmx;
	// parted lips (speech) are a flat slit rounding into the corners; a wide-open mouth is an oval.
	// Where the lips turn back into the cheeks (seen in a three-quarter view) it closes: no cut there.
	float fe = sqrt(max(1.0 - fm2 * mix(fm2, 1.0, smoothstep(0.008, 0.03, face_drop)), 0.0));
	fe *= smoothstep(face_mouth.z - 0.026, face_mouth.z - 0.013, rp.z);
	float fz = smoothstep(face_mouth.z - 0.03, face_mouth.z - 0.012, rp.z);
	float ftop = face_mouth.y + face_lip * face_lipx(fdx) * fz * fe;
	float fbot = face_mouth.y - face_drop * fe;
	return min(ftop - dp.y, dp.y - fbot);
}
// in the lip line's stretch, close to the mouth (where the opening can be)
bool face_in_lips(vec3 rp, float jw) {
	return jw > 0.001 && jw < 0.999 && abs(rp.x - face_mouth.x) < face_mouth.w && rp.z > face_mouth.z - 0.03 && abs(rp.y - face_mouth.y) < 0.012 + face_lip;
}
"""
## Goes at the start of vertex(): VERTEX / NORMAL in, jaw-turned VERTEX / NORMAL out.
const VERTEX := """
	face_p = vec3(0.0, -9.0, 0.0);
	face_d = face_p;
	face_jw = 0.0;
	if (face_on > 0.5) {
		vec3 fp = (face_to_rest * vec4(VERTEX, 1.0)).xyz;
		face_p = fp;
		face_d = fp;
		if (face_jaw > 0.0001 || face_lip > 0.00005) {
			float fdx = abs(fp.x - face_mouth.x);
			float fsoft = mix(0.0016, 0.012, smoothstep(face_mouth.w * 0.8, face_mouth.w * 1.7, fdx));
			float fw = 1.0 - smoothstep(face_mouth.y - fsoft, face_mouth.y + fsoft, fp.y);
			fw *= smoothstep(face_pivot.z + 0.012, face_pivot.z + 0.05, fp.z);
			fw *= smoothstep(face_chin - 0.04, face_chin - 0.008, fp.y);
			fw *= 1.0 - smoothstep(0.045, 0.068, fdx);
			vec3 fr = fp;
			vec3 fn = mat3(face_to_rest) * NORMAL;
			float fmove = 0.0;
			if (fw > 0.0 && face_jaw > 0.0001) {
				float fa = face_jaw * fw;
				float fc = cos(fa);
				float fs = sin(fa);
				vec3 fq = fp - face_pivot;
				fq = vec3(fq.x, fq.y * fc - fq.z * fs, fq.y * fs + fq.z * fc);
				fr = face_pivot + fq + vec3(0.0, 0.0, FACE_GLIDE * fa);
				fn = vec3(fn.x, fn.y * fc - fn.z * fs, fn.y * fs + fn.z * fc);
				fmove = 1.0;
			}
			if (face_lip > 0.00005) {
				// the upper lip: from the lip line up to below the nose, the front of the face only
				float fu = (1.0 - fw) * face_lipx(fdx);
				fu *= 1.0 - smoothstep(face_mouth.y + 0.003, face_mouth.y + 0.017, fp.y);
				fu *= smoothstep(face_mouth.y - 0.012, face_mouth.y - 0.004, fp.y);
				fu *= smoothstep(face_mouth.z - 0.03, face_mouth.z - 0.012, fp.z);
				if (fu > 0.0) {
					fr += vec3(0.0, 1.0, 0.3) * (face_lip * fu);
					fmove = 1.0;
				}
			}
			face_d = fr;
			if (fmove > 0.5) {
				VERTEX = (face_from_rest * vec4(fr, 1.0)).xyz;
				NORMAL = normalize(mat3(face_from_rest) * fn);
			}
			face_jw = fw;
		}
	}
"""
## Overlays (hit rim, ash, veins): the lips' gap cut out, at the start of fragment(). The face
## shader has the same cut inside FRAGMENT (FACE_HOLE only).
const HOLE := """
	if (face_on > 0.5 && (face_jaw > 0.0001 || face_lip > 0.00005) && face_in_lips(face_p, face_jw) && face_open(face_p, face_d) > 0.0002) {
		discard;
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
		if ((face_jaw > 0.0001 || face_lip > 0.00005) && face_in_lips(face_p, face_jw)) {
			// the lip line's triangles stretch as the lips part: the opening (face_open) is cut out close
			// up (the mouth set shows through), its rim painted as the wet inside of the lips; further
			// out, and in Mobile mode, the opening itself is painted as the mouth's dark inside
			float fo = face_open(face_p, face_d);
#ifdef FACE_HOLE
			if (fo > 0.0002) {
				discard;
			}
#endif
			float frim = smoothstep(-0.0014, 0.0, fo);
			vec3 finside = mix(vec3(0.2, 0.06, 0.06), vec3(0.025, 0.008, 0.008), smoothstep(0.0, 0.0025, fo));
			col = mix(col, finside * mix(0.85, 1.0, frim), frim * 0.92);
		}
		if (face_neck.z > 0.5) {
			float fk = 1.0 - smoothstep(face_neck.y, face_neck.x, face_p.y);
			vec3 fnc = face_neck_col.rgb * mix(0.74, 1.0, smoothstep(face_neck.y - 0.05, face_neck.x, face_p.y));
			col = mix(col, fnc, fk);
			face_flat = fk;
		}
	}
"""
## The mouth set's material: vertex colours (alpha: enamel), darkened with depth behind the lips and
## towards the corners (no light gets in there), and by how far the lips are apart (`open_k`).
## The mouth set's material. Vertex colours carry what each part is (g, b: 0/1 flags, which survive
## any colour-space handling: cavity, gum, tongue, enamel) and a shade (r: the tooth's root to edge);
## the colours themselves are uniforms (source_color, the same in Forward+ and Compatibility).
## Darkened with depth behind the lips and towards the corners (no light gets in there), and by how
## far the lips are apart (`open_k`).
const MOUTH_SHADER := """
shader_type spatial;
render_mode cull_back;
uniform vec4 mouth = vec4(0.0, 0.0, 0.0, 0.027);
uniform float open_k = 1.0;
uniform vec4 enamel : source_color = vec4(0.66, 0.62, 0.52, 1.0);
uniform vec4 gum : source_color = vec4(0.56, 0.2, 0.21, 1.0);
uniform vec4 cavity : source_color = vec4(0.34, 0.08, 0.08, 1.0);
uniform vec4 tongue : source_color = vec4(0.52, 0.2, 0.21, 1.0);
varying vec3 lp;
void vertex() {
	lp = VERTEX;
}
void fragment() {
	float tooth = step(0.5, COLOR.g) * step(0.5, COLOR.b);
	vec3 soft = mix(mix(cavity.rgb, gum.rgb, step(0.5, COLOR.g)), tongue.rgb, step(0.5, COLOR.b));
	vec3 base = mix(soft, enamel.rgb, tooth) * clamp(COLOR.r, 0.0, 1.0);
	float depth = clamp((mouth.z - lp.z) / 0.045, 0.0, 1.0);
	float side = clamp(abs(lp.x - mouth.x) / mouth.w, 0.0, 1.0);
	float ao = (1.0 - 0.8 * smoothstep(0.12, 0.9, depth)) * (1.0 - 0.72 * smoothstep(0.3, 0.85, side));
	ao *= open_k;
	ALBEDO = base * ao;
	AO = ao; // and the ambient light's reflection: no grey sheen off a dark mouth's walls (Forward+)
	AO_LIGHT_AFFECT = 0.8;
	ROUGHNESS = mix(0.5, 0.26, tooth);
	SPECULAR = mix(0.06, 0.45, tooth) * ao;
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
var lip := 0.0 # m, the upper lip's lift (tests)
var blinks := 0 # count (tests)
var active := false
var hole := false # the lips really part (close up, not Mobile mode): discard + the mouth set
var hold_blink := -1.0 # tests / screenshots: >= 0 holds the lids there
var hold_jaw := -1.0 # tests / screenshots: >= 0 holds the jaw there (rad)
var hold_lip := -1.0 # tests / screenshots: >= 0 holds the upper lip there (m)
var force_hole := false # prewarm / screenshots: the close-up mouth whatever the distance
var mouth_node: Node3D # the mouth set (on the head bone), shown while the lips are apart
var jaw_node: Node3D # its lower half, turned with the jaw
var mouth_mat: ShaderMaterial
var mirrors: Array = [] # overlay materials that carry the face code too (they get the same values)
var _ov: Material
var _pushed := Vector4(-1, -1, -1, -1) # the state last sent to the materials
var _rest := Transform3D.IDENTITY
var _next := 0.0
var _bt := -1.0 # time into the blink in progress (-1: none)
var _double := false
var _jaw_v := 0.0
var _lip_v := 0.0
var _check := 0.0
var _lid := Color.WHITE
var _exprs: Array = [] # [{k: keys, t: s}]
var _sounds: Array = [] # [{p: WeakRef, env: PackedByteArray, rate, start: msec, pitch, jaw, lip, len}]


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


## The face on `n`: a model with a FaceAnim, or a character holding one in `model` / `model_root`.
static func of(n: Node) -> Node:
	if n == null or not is_instance_valid(n):
		return null
	var f := n.get_node_or_null("FaceAnim")
	if f != null:
		return f
	for prop in ["model", "model_root"]:
		var m = n.get(prop)
		if m is Node and is_instance_valid(m):
			f = (m as Node).get_node_or_null("FaceAnim")
			if f != null:
				return f
	return null


## Play an expression (EXPR key) on `n`'s face, if it has one.
static func react(n: Node, what: String) -> void:
	var f := of(n)
	if f != null:
		f.express(what)


## Move `n`'s mouth with the sound `p` (an AudioStreamPlayer / 3D just started) makes, as `style` (SOUND).
static func follow(n: Node, p: Node, style: String) -> void:
	var f := of(n)
	if f != null and p != null:
		f.follow_sound(p, style)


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
	_set_mouth_params(mat)
	if data.has("neck"):
		var nk: Vector2 = data.neck
		mat.set_shader_parameter("face_neck", Vector3(nk.x, nk.y, 1.0))
		mat.set_shader_parameter("face_neck_col", data.neck_col)
	_apply_hole()
	_push_pose()
	_pushed = Vector4(-1, -1, -1, -1)
	_push_state()


func _set_mouth_params(m: ShaderMaterial) -> void:
	var mo: Vector3 = data.mouth
	m.set_shader_parameter("face_mouth", Vector4(mo.x, mo.y, mo.z, float(data.mw)))
	m.set_shader_parameter("face_pivot", pivot())
	m.set_shader_parameter("face_chin", float(data.chin))


## How far (m) the lower lip's centre drops at a jaw angle: the lip line turned about the hinge.
static func drop_of(a: float) -> float:
	var q := Vector2(-HINGE_UP, HINGE_BACK) # the lips from the hinge (y, z)
	return -(q.x * cos(a) - q.y * sin(a) - q.x)


## The jaw hinge, rest space.
func pivot() -> Vector3:
	var mo: Vector3 = data.mouth
	return Vector3(mo.x, mo.y + HINGE_UP, mo.z - HINGE_BACK)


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


## The FACE_HOLE variant of a face shader (the lips' gap cut out): the same code with one define.
static func hole_variant(base: Shader) -> Shader:
	if base == null:
		return null
	if _base_of.has(base):
		return base
	if not _hole_of.has(base):
		var sh := Shader.new()
		sh.code = base.code.replace("shader_type spatial;", "shader_type spatial;\n#define FACE_HOLE")
		_hole_of[base] = sh
		_base_of[sh] = base
	return _hole_of[base]


static func base_variant(sh: Shader) -> Shader:
	return _base_of.get(sh, sh)


## `src` (an overlay's shader: hit rim, tint, veins) with the face's jaw and the lips' gap.
static func overlay_variant(src: Shader) -> Shader:
	if src == null or src.code.contains("face_on"):
		return src
	if _overlay_of.has(src):
		return _overlay_of[src]
	var code := src.code
	var lines := code.split("\n")
	# the uniforms after the shader_type / render_mode lines
	var at := 0
	for i in lines.size():
		var l := lines[i].strip_edges()
		if l.begins_with("shader_type") or l.begins_with("render_mode"):
			at = i + 1
	lines.insert(at, UNIFORMS)
	code = "\n".join(lines)
	var vi := code.find("void vertex() {")
	if vi >= 0:
		vi += "void vertex() {".length()
		code = code.substr(0, vi) + "\n" + VERTEX + code.substr(vi)
	else:
		var fi := code.find("void fragment() {")
		code = code.substr(0, fi) + "void vertex() {\n" + VERTEX + "\n}\n" + code.substr(fi)
	var fi2 := code.find("void fragment() {")
	if fi2 >= 0:
		fi2 += "void fragment() {".length()
		code = code.substr(0, fi2) + "\n" + HOLE + code.substr(fi2)
	var sh := Shader.new()
	sh.code = code
	_overlay_of[src] = sh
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


# ---------------------------------------------------------------- what moves the mouth
## Play an expression (EXPR key). The same one again restarts it.
func express(what: String) -> void:
	if not EXPR.has(what):
		return
	for e in _exprs:
		if e.k == EXPR[what]:
			e.t = 0.0
			return
	var e := {"k": EXPR[what], "t": 0.0, "hold": what == "death"}
	if e.hold:
		# the dead stay slack-jawed until whoever died is up again (a revive, a new run)
		var n := get_parent()
		for i in 5:
			if n == null:
				break
			if n.get("dead") != null:
				e["who"] = weakref(n)
				break
			n = n.get_parent()
	_exprs.append(e)


## Back to rest: drop every expression and sound (a body revived, a cutscene reset).
func calm() -> void:
	_exprs.clear()
	_sounds.clear()


## The jaw follows the loudness of what `p` plays from now on (precomputed envelope of its stream);
## a stream without one gets the matching expression over the stream's length instead.
func follow_sound(p: Node, style: String) -> void:
	var st: Dictionary = SOUND.get(style, SOUND.grunt)
	var stream: AudioStream = p.get("stream")
	if stream == null:
		return
	var env := envelope_of(stream.resource_path)
	var pitch := float(p.get("pitch_scale")) if p.get("pitch_scale") != null else 1.0
	var length := stream.get_length() / maxf(pitch, 0.05)
	if env.is_empty():
		var k := [[0.0, 0.0, 0.0], [minf(0.12, length * 0.3), st.jaw, st.lip], [maxf(length - 0.15, 0.15), st.jaw * 0.8, st.lip * 0.8], [length, 0.0, 0.0]]
		_exprs.append({"k": k, "t": 0.0, "hold": false})
		return
	_sounds.append({"p": weakref(p), "stream": stream, "env": env, "start": Time.get_ticks_msec(), "pitch": pitch, "jaw": float(st.jaw), "lip": float(st.lip), "len": length})


## The loudness envelope (bytes 0..15 at Dialogue's rate) of a clip, empty if none was built.
static func envelope_of(path: String) -> PackedByteArray:
	var ml := Engine.get_main_loop() as SceneTree
	var d = ml.root.get_node_or_null("Dialogue") if ml != null else null
	if d == null or not d.has_method("envelope"):
		return PackedByteArray()
	return d.envelope(path)


static func _env_at(env: PackedByteArray, rate: float, t: float) -> float:
	var x := t * rate
	var i := int(x)
	if x < 0.0 or i >= env.size():
		return 0.0
	if i >= env.size() - 1:
		return env[i] / 15.0
	return lerpf(env[i], env[i + 1], x - i) / 15.0


## An expression's shape at `t`: eased between its keys. Returns Vector2(jaw, lip).
static func shape_at(keys: Array, t: float) -> Vector2:
	if keys.is_empty():
		return Vector2.ZERO
	if t <= keys[0][0]:
		return Vector2(keys[0][1], keys[0][2])
	for i in range(1, keys.size()):
		var b: Array = keys[i]
		if t <= b[0]:
			var a: Array = keys[i - 1]
			var u := clampf((t - a[0]) / maxf(b[0] - a[0], 0.001), 0.0, 1.0)
			u = u * u * (3.0 - 2.0 * u)
			return Vector2(lerpf(a[1], b[1], u), lerpf(a[2], b[2], u))
	var l: Array = keys[keys.size() - 1]
	return Vector2(l[1], l[2])


## What the mouth wants right now: Vector2(jaw rad, lip m), before the spring.
func _target(delta: float) -> Vector2:
	var want := Vector2.ZERO
	if speaker != "":
		var d = get_node_or_null("/root/Dialogue")
		if d != null and d.has_method("mouth"):
			var v := float(d.mouth(speaker))
			want = Vector2(v * SOUND.voice.jaw, v * SOUND.voice.lip)
	var rate := 30.0
	var d2 = get_node_or_null("/root/Dialogue")
	if d2 != null and d2.get("_env_rate") != null:
		rate = float(d2._env_rate)
	var now := Time.get_ticks_msec()
	for i in range(_sounds.size() - 1, -1, -1):
		var s: Dictionary = _sounds[i]
		var p = s.p.get_ref()
		var t := (now - int(s.start)) / 1000.0 * float(s.pitch)
		# done, or its pool slot was taken by another sound (not `playing`: a busy or headless audio
		# server can report a sound that is still going as stopped for a moment)
		if p == null or not p.is_inside_tree() or p.get("stream") != s.stream or t > float(s.len) * float(s.pitch) + 0.1:
			_sounds.remove_at(i)
			continue
		var v := _env_at(s.env, rate, t)
		want.x = maxf(want.x, v * float(s.jaw))
		want.y = maxf(want.y, v * float(s.lip))
	for i in range(_exprs.size() - 1, -1, -1):
		var e: Dictionary = _exprs[i]
		e.t = float(e.t) + delta
		var keys: Array = e.k
		if float(e.t) > float(keys[keys.size() - 1][0]) and not bool(e.hold):
			_exprs.remove_at(i)
			continue
		if e.has("who"):
			var who = e.who.get_ref()
			if who == null or who.get("dead") == false:
				_exprs.remove_at(i)
				continue
		var v := shape_at(keys, float(e.t))
		want.x = maxf(want.x, v.x)
		want.y = maxf(want.y, v.y)
	return Vector2(minf(want.x, JAW_LIMIT), minf(want.y, LIP_LIMIT))


# ---------------------------------------------------------------- per frame
func _on_skeleton() -> void:
	if active:
		_push_pose()


func _push_pose() -> void:
	if mat == null:
		return
	var to := Transform3D.IDENTITY
	if skel != null and bone >= 0:
		to = _rest * skel.get_bone_global_pose(bone).affine_inverse()
	var a := Projection(to)
	var b := Projection(to.affine_inverse())
	mat.set_shader_parameter("face_to_rest", a)
	mat.set_shader_parameter("face_from_rest", b)
	for m in mirrors:
		m.set_shader_parameter("face_to_rest", a)
		m.set_shader_parameter("face_from_rest", b)


func _push_state() -> void:
	if mat == null:
		return
	var on := 1.0 if active else 0.0
	var st := Vector4(on, blink, jaw, lip)
	if st == _pushed:
		return # nothing moved (most frames of a face at rest): no parameter traffic
	_pushed = st
	var drop := drop_of(jaw)
	mat.set_shader_parameter("face_on", on)
	mat.set_shader_parameter("face_blink", blink)
	mat.set_shader_parameter("face_jaw", jaw)
	mat.set_shader_parameter("face_lip", lip)
	mat.set_shader_parameter("face_drop", drop)
	for m in mirrors:
		m.set_shader_parameter("face_on", on)
		m.set_shader_parameter("face_jaw", jaw)
		m.set_shader_parameter("face_lip", lip)
		m.set_shader_parameter("face_drop", drop)
	_update_mouth()


func _process(delta: float) -> void:
	if mi == null or not is_instance_valid(mi):
		return
	_check -= delta
	if _check <= 0.0:
		_check = 0.3
		_bind_material()
		var was := active
		var dist := _distance()
		active = mat != null and mi.is_visible_in_tree() and dist < (MOBILE_RANGE if MobileMode.on() else ACTIVE_RANGE + 2.0)
		var want_hole := active and not MobileMode.on() and (force_hole or dist < (HOLE_OUT if hole else HOLE_IN))
		if want_hole != hole:
			hole = want_hole
			_apply_hole()
		if active != was:
			if active:
				_push_pose()
			_push_state()
	if not active:
		blink = 0.0
		jaw = 0.0
		lip = 0.0
		_jaw_v = 0.0
		_lip_v = 0.0
		# expressions still run out (a death's slack jaw holds), so a face coming into view is in step
		_target(delta)
		return
	_bind_overlay()
	_tick_blink(delta)
	_tick_mouth(delta)
	if hold_blink >= 0.0:
		blink = hold_blink
	if hold_jaw >= 0.0:
		jaw = hold_jaw
	if hold_lip >= 0.0:
		lip = hold_lip
	_push_state()


func _distance() -> float:
	var vp := mi.get_viewport()
	var cam := vp.get_camera_3d() if vp != null else null
	if cam == null:
		return 0.0 # headless tests: no camera, keep the face running
	return cam.global_position.distance_to(mi.global_position)


## An overlay put on the face mesh (hit rim, tint, ash, a boss's veins) gets the face code, so it
## opens its mouth with the face instead of drawing the closed one over it.
func _bind_overlay() -> void:
	var ov := mi.material_overlay
	if ov == _ov:
		return
	_ov = ov
	mirrors.clear()
	if ov is ShaderMaterial and (ov as ShaderMaterial).shader != null:
		var sm := ov as ShaderMaterial
		if not sm.shader.code.contains("face_on"):
			sm.shader = overlay_variant(sm.shader)
		_set_mouth_params(sm)
		mirrors.append(sm)
		_push_pose()
		_pushed = Vector4(-1, -1, -1, -1)


func _apply_hole() -> void:
	if mat == null or mat.shader == null:
		return
	var want := hole_variant(mat.shader) if hole else base_variant(mat.shader)
	if mat.shader != want:
		mat.shader = want
	if hole and mouth_node == null:
		_build_mouth()
	if mouth_node != null and not hole:
		mouth_node.visible = false
	_pushed = Vector4(-1, -1, -1, -1)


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


## A soft spring per channel: quick to open, a touch slower to close, never a snap.
func _tick_mouth(delta: float) -> void:
	var want := _target(delta)
	delta = minf(delta, 0.05) # a long frame must not overshoot the spring
	var k := 340.0 if want.x > jaw else 220.0
	var c := 2.0 * sqrt(k) * 0.95
	_jaw_v += (k * (want.x - jaw) - c * _jaw_v) * delta
	jaw = clampf(jaw + _jaw_v * delta, 0.0, JAW_LIMIT * 1.05)
	if want.x <= 0.0 and jaw < 0.0008 and absf(_jaw_v) < 0.01:
		jaw = 0.0
		_jaw_v = 0.0
	var kl := 300.0 if want.y > lip else 160.0
	var cl := 2.0 * sqrt(kl) * 0.95
	_lip_v += (kl * (want.y - lip) - cl * _lip_v) * delta
	lip = clampf(lip + _lip_v * delta, 0.0, LIP_LIMIT * 1.05)
	if want.y <= 0.0 and lip < 0.00004 and absf(_lip_v) < 0.001:
		lip = 0.0
		_lip_v = 0.0
	if is_nan(jaw) or is_nan(lip):
		jaw = 0.0
		lip = 0.0
		_jaw_v = 0.0
		_lip_v = 0.0


# ---------------------------------------------------------------- the mouth set
## Teeth, gums, tongue and the dark cavity behind the lips, on the head bone (rest space under it,
## like a hat), the lower half on a Jaw node that turns about the same hinge as the shader's jaw.
func _build_mouth() -> void:
	var parent: Node3D = null
	var rest_xf := Transform3D.IDENTITY
	if skel != null and bone >= 0:
		var att := BoneAttachment3D.new()
		att.name = "FaceMouth"
		skel.add_child(att)
		att.bone_idx = bone
		att.on_skeleton_update() # a still skeleton (a posed NPC) may not update again for a while
		parent = att
		rest_xf = _rest.affine_inverse()
	else:
		parent = Node3D.new() # no head bone (Nia's statue): mesh space is rest space
		parent.name = "FaceMouth"
		mi.add_child(parent)
	mouth_node = Node3D.new()
	mouth_node.name = "Rest"
	mouth_node.transform = rest_xf
	parent.add_child(mouth_node)
	var ms := mouth_set(rig)
	if _mouth_shader == null:
		_mouth_shader = Shader.new()
		_mouth_shader.code = MOUTH_SHADER
	mouth_mat = ShaderMaterial.new()
	mouth_mat.shader = _mouth_shader
	var mo: Vector3 = data.mouth
	mouth_mat.set_shader_parameter("mouth", Vector4(mo.x, mo.y, mo.z, float(data.mw)))
	if String(data.get("teeth", "")) == "fangs": # the dead's mouth: yellower teeth, dark gums, a bloodless tongue
		mouth_mat.set_shader_parameter("enamel", Color(0.66, 0.62, 0.5))
		mouth_mat.set_shader_parameter("gum", Color(0.4, 0.1, 0.13))
		mouth_mat.set_shader_parameter("cavity", Color(0.24, 0.04, 0.05))
		mouth_mat.set_shader_parameter("tongue", Color(0.38, 0.12, 0.15))
	var up := MeshInstance3D.new()
	up.name = "Upper"
	up.mesh = ms[0]
	mouth_node.add_child(up)
	jaw_node = Node3D.new()
	jaw_node.name = "Jaw"
	mouth_node.add_child(jaw_node)
	var lo := MeshInstance3D.new()
	lo.name = "Lower"
	lo.mesh = ms[1]
	jaw_node.add_child(lo)
	for m in [up, lo]:
		m.material_override = mouth_mat
		m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mouth_node.visible = false


func _update_mouth() -> void:
	if mouth_node == null:
		return
	var gap := jaw * 0.09 + lip * 0.8
	var show := hole and active and gap > 0.0006
	mouth_node.visible = show
	if not show:
		return
	var pv := pivot()
	jaw_node.transform = Transform3D(Basis(), Vector3(0, 0, GLIDE * jaw)) * Transform3D(Basis(), pv) * Transform3D(Basis(Vector3.RIGHT, jaw), Vector3.ZERO) * Transform3D(Basis(), -pv)
	mouth_mat.set_shader_parameter("open_k", clampf(gap / 0.016, 0.3, 1.0))


## The mouth set's two meshes for a rig, built once: [upper (cavity, gums, upper teeth), lower (gums,
## teeth, tongue)], rest-space vertices, vertex colours. Teeth widths are an adult's, scaled to the
## mouth; the rows follow a dental arch that turns back behind the mouth's corners.
static func mouth_set(rig_: String) -> Array:
	if _mouth_meshes.has(rig_):
		return _mouth_meshes[rig_]
	var d: Dictionary = RIGS[rig_]
	var mo: Vector3 = d.mouth
	var w := float(d.mw)
	var s := w / 0.027
	var kind := String(d.get("teeth", "human"))
	var up := SurfaceTool.new()
	up.begin(Mesh.PRIMITIVE_TRIANGLES)
	var lo := SurfaceTool.new()
	lo.begin(Mesh.PRIMITIVE_TRIANGLES)
	# part flags (MOUTH_SHADER): r shade, g / b what it is
	var enamel := Color(1.0, 1.0, 1.0, 1.0)
	var gum := Color(1.0, 1.0, 0.0, 0.0)
	var cavity := Color(1.0, 0.0, 0.0, 0.0)
	var tongue := Color(1.0, 0.0, 1.0, 0.0)
	var z0 := mo.z - 0.0095 * s # the upper incisors' front, behind the lips
	# the cavity: the back half of an ellipsoid's inside, behind the lips (seen through the gap only)
	_ellipsoid(up, Vector3(mo.x, mo.y - 0.008, mo.z - 0.034 * s), Vector3(w * 1.2, 0.03, 0.036 * s), cavity, true)
	_ellipsoid(lo, Vector3(mo.x, mo.y - 0.0095, z0 - 0.021 * s), Vector3(w * 0.58, 0.0062, 0.02 * s), tongue, false)
	# [width m, crown thickness m, edge y below the lip line (upper) / above (lower), shape]
	# (the upper edge sits ~2.5 mm under the lip line, so parted lips show a little of it; the lower
	# row stands 2 mm up behind it, the overbite, and the lower lip mostly covers it in speech)
	var upper_teeth := [[0.0085, 0.0028, 0.0027, "incisor"], [0.0066, 0.0026, 0.0021, "incisor"], [0.0076, 0.0034, 0.0024, "canine"],
		[0.007, 0.0042, 0.0011, "premolar"], [0.0068, 0.0044, 0.0005, "premolar"]]
	var lower_teeth := [[0.0054, 0.0026, -0.0008, "incisor"], [0.0059, 0.0027, -0.0008, "incisor"], [0.0068, 0.0032, -0.0009, "canine"],
		[0.007, 0.004, -0.0017, "premolar"], [0.0071, 0.0042, -0.0022, "premolar"]]
	if kind == "fangs":
		upper_teeth[2] = [0.0074, 0.0036, 0.0115, "fang"]
		lower_teeth[2] = [0.0064, 0.003, 0.0022, "fang"]
	elif kind == "sol":
		upper_teeth[2] = [0.0074, 0.0035, 0.0044, "fang"]
	for side in [-1.0, 1.0]:
		_teeth_row(up, mo, z0, s, side, upper_teeth, true, enamel)
		_teeth_row(lo, mo, z0 - 0.0021 * s, s, side, lower_teeth, false, enamel)
		_gum_band(up, mo, z0 + 0.0006 * s, s, side, true, gum)
		_gum_band(lo, mo, z0 - 0.0015 * s, s, side, false, gum)
	var r := [up.commit(), lo.commit()]
	_mouth_meshes[rig_] = r
	return r


## The dental arch: x across, z back from the incisors (z0), at arc length `a` from the centre.
static func _arch(a: float, s: float) -> Vector2:
	var k := 42.0 / s # z = -k x^2 (back from the front teeth)
	# the parabola's arc length from the centre, inverted by Newton's method (a few steps)
	var x := a
	for i in 6:
		var u := 2.0 * k * x
		var r := sqrt(1.0 + u * u)
		var length := (u * r + log(u + r)) / (4.0 * k)
		x = maxf(x - (length - a) / r, 0.0)
	return Vector2(x, -k * x * x)


static func _arch_frame(a: float, s: float, side: float, mo: Vector3, z0: float) -> Array:
	var p := _arch(a, s)
	var q := _arch(a + 0.001 * s, s)
	var pos := Vector3(mo.x + side * p.x, 0.0, z0 + p.y)
	var tan := Vector3(side * (q.x - p.x), 0.0, q.y - p.y).normalized()
	var out := Vector3(-tan.z, 0.0, tan.x) * side # outward, away from the tongue
	return [pos, tan, out]


static func _teeth_row(st: SurfaceTool, mo: Vector3, z0: float, s: float, side: float, teeth: Array, upper: bool, col: Color) -> void:
	var a := 0.0
	for t in teeth:
		var tw := float(t[0]) * s
		var mid := a + tw * 0.5
		var fr := _arch_frame(mid, s, side, mo, z0)
		var th := float(t[1]) * s
		var c: Vector3 = fr[0] - fr[2] * th * 0.5
		var edge := mo.y - float(t[2]) * s if upper else mo.y + float(t[2]) * s
		var root := mo.y + 0.011 * s if upper else mo.y - 0.011 * s
		# no two teeth quite alike: a touch of size, tilt and shade (fixed per tooth, not random per run)
		var h := fposmod(sin(a * 1931.7 + side * 3.1 + (11.0 if upper else 0.0)) * 437.58, 1.0)
		var tc := Color(col.r * (1.0 - 0.08 * h), col.g, col.b, col.a)
		_tooth(st, c, fr[1], fr[2], tw * (0.44 + 0.03 * h), th * 0.5, root, edge + (h - 0.5) * 0.0005 * s, String(t[3]), tc)
		a += tw


## One tooth: elliptical rings from the root (inside the gum) to the edge, the edge capped. Shapes:
## incisors thin to a chisel edge, canines to a blunt point, premolars stay round, fangs to a tip.
static func _tooth(st: SurfaceTool, c: Vector3, tan: Vector3, out: Vector3, hw: float, ht: float, root: float, edge: float, shape: String, col: Color) -> void:
	var seg := 8
	var vs := [0.0, 0.45, 0.75, 0.92, 1.0]
	var wk := {"incisor": [0.8, 1.0, 1.0, 0.96, 0.82], "canine": [0.85, 1.0, 0.86, 0.55, 0.2], "premolar": [0.85, 1.0, 1.0, 0.9, 0.6],
		"fang": [0.85, 0.95, 0.62, 0.3, 0.04]}
	var tk := {"incisor": [1.0, 1.0, 0.75, 0.45, 0.25], "canine": [1.0, 1.0, 0.85, 0.6, 0.25], "premolar": [1.0, 1.0, 1.0, 0.9, 0.6],
		"fang": [1.0, 0.95, 0.65, 0.35, 0.05]}
	var ws: Array = wk.get(shape, wk.premolar)
	var ts: Array = tk.get(shape, tk.premolar)
	var down := Vector3(0, -1, 0) if edge < root else Vector3(0, 1, 0)
	var rings: Array = []
	for r in vs.size():
		var y := lerpf(root, edge, vs[r])
		var ring: Array = []
		for i in seg:
			var ang := TAU * i / seg
			var ca := cos(ang)
			var sa := sin(ang)
			var p := c + tan * (ca * hw * float(ws[r])) + out * (sa * ht * float(ts[r]))
			p.y = y
			var n := (tan * (ca / maxf(hw, 1e-4)) + out * (sa / maxf(ht, 1e-4))).normalized()
			n = (n + down * (0.6 if r >= 3 else 0.0)).normalized()
			var rc := Color(col.r * RING_SHADE[r], col.g, col.b, col.a)
			ring.append([p, n, rc])
		rings.append(ring)
	for r in vs.size() - 1:
		for i in seg:
			var j := (i + 1) % seg
			var a0: Array = rings[r][i]
			var a1: Array = rings[r][j]
			var b0: Array = rings[r + 1][i]
			var b1: Array = rings[r + 1][j]
			_quad(st, a0, a1, b1, b0, col)
	var tip := c
	tip.y = edge + down.y * 0.0004
	var tn := [tip, down]
	var last: Array = rings[vs.size() - 1]
	tn.append(last[0][2])
	for i in seg:
		_tri(st, last[i], last[(i + 1) % seg], tn, col)


## The gum along a row: a band from just over the teeth's necks into the lip, curving in at the top.
static func _gum_band(st: SurfaceTool, mo: Vector3, z0: float, s: float, side: float, upper: bool, col: Color) -> void:
	var n := 9
	var length := 0.034 * s
	var dir := 1.0 if upper else -1.0
	var y0 := mo.y + dir * 0.0058 * s
	var y1 := mo.y + dir * 0.016 * s
	var prev: Array = []
	for i in n + 1:
		var fr := _arch_frame(length * i / n, s, side, mo, z0)
		var p0: Vector3 = fr[0] + fr[2] * 0.0012 * s
		p0.y = y0
		var p1: Vector3 = fr[0] - fr[2] * 0.003 * s
		p1.y = y1
		var nn: Vector3 = (fr[2] as Vector3 + Vector3(0, dir * 0.35, 0)).normalized()
		var cur := [[p0, nn], [p1, nn]]
		if not prev.is_empty():
			_quad(st, prev[0], cur[0], cur[1], prev[1], col)
		prev = cur


static func _ellipsoid(st: SurfaceTool, c: Vector3, r: Vector3, col: Color, inward: bool) -> void:
	var rings := 8
	var seg := 16
	var pts: Array = []
	for i in rings + 1:
		var th := PI * i / rings
		var row: Array = []
		for j in seg:
			var ph := TAU * j / seg
			var u := Vector3(sin(th) * cos(ph), cos(th), sin(th) * sin(ph))
			var p := c + u * r
			var n := Vector3(u.x / r.x, u.y / r.y, u.z / r.z).normalized()
			if inward:
				n = -n
			row.append([p, n])
		pts.append(row)
	for i in rings:
		for j in seg:
			var k := (j + 1) % seg
			if inward and pts[i][j][0].z > c.z + 0.0001 and pts[i][k][0].z > c.z + 0.0001 and pts[i + 1][k][0].z > c.z + 0.0001 and pts[i + 1][j][0].z > c.z + 0.0001:
				continue # the cavity is only its back half: the front would poke out of a cheek seen from the side
			_quad(st, pts[i][j], pts[i][k], pts[i + 1][k], pts[i + 1][j], col)


## A quad as two triangles, each wound so its front faces along its vertices' normals.
static func _quad(st: SurfaceTool, a: Array, b: Array, c: Array, d: Array, col: Color) -> void:
	_tri(st, a, b, c, col)
	_tri(st, a, c, d, col)


static func _tri(st: SurfaceTool, a: Array, b: Array, c: Array, col: Color) -> void:
	var pa: Vector3 = a[0]
	var pb: Vector3 = b[0]
	var pc: Vector3 = c[0]
	var n: Vector3 = a[1] + b[1] + c[1]
	var face := (pb - pa).cross(pc - pa)
	if face.length_squared() < 1e-16:
		return
	if face.dot(n) > 0.0: # Godot draws clockwise faces as the front
		var t := b
		b = c
		c = t
	for v in [a, b, c]:
		st.set_color(v[2] if v.size() > 2 else col)
		st.set_normal(v[1])
		st.add_vertex(v[0])
