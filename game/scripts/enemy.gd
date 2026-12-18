class_name Enemy
extends CharacterBody3D
## Vampires of the Velvet Court and the Hollow Pack (who change at night).

const NpcLook = preload("res://scripts/world/npc_look.gd")
const U = preload("res://scripts/util.gd")
const Vfx = preload("res://scripts/vfx_kit.gd")
const HFx = preload("res://scripts/hunt/hunt_fx.gd") # glints, blood spray, the soft landing cue
const EnemyPose = preload("res://scripts/enemy_pose.gd") # the relaxed idle arms, breathing, the head look
const Face = preload("res://scripts/face_anim.gd") # the mouth: hisses, pain, the slack jaw of the dead
const Stride = preload("res://scripts/stride.gd") # ENEMY STRIDE: clip paces, the loop-seam fix
const PATH_BUDGET := 2 # FIGHT LAG: path queries a physics frame, all chasers together (see _chase)
const REPATH_MOVE := 0.75 # FIGHT LAG: a goal that moved less than this keeps its path
static var path_queries := 0 # (tests/fight_probe.gd counts them)
static var _pq_frame := -1
static var _pq_used := 0
const PATH_REACH := 24.0 # PERF (lag round): a far chaser paths to a waypoint this far towards Sol (see _chase)
enum { VAMPIRE, WEREWOLF }

## Second attacks, as data (the swipe is the first). Round 3: they telegraph with the BODY, the way
## Elden Ring does, never with floor decals: the clip's own wind-up played on a slow-in curve (a quick
## rise into the cocked pose, a held coil, then the snap: HFx.tell_curve), a glint in the eyes and a
## hiss or growl ~0.3 s before the strike (_tell). Only the leap's landing gets a soft shadow on the
## ground (a big area attack).
##   lunge (vampires): the vampire_anim_lunge clip's crouch, then a straight dash of up to `dist` m at
##     `speed`; the first contact strikes (clip strike 0.77 s). Dodge sideways or Blood Dash through
##     it; a parry still turns it aside.
##   leap (wolves, changed): the pounce clip's crouch (take-off 0.6 s), the code flies the arc onto
##     where Sol stood, landing on the clip's 1.3 s (`radius` m slam).
## min / max: the distance band it is used from. cd: seconds before it can come again. dmg: x damage.
const SPECIALS := {
	"lunge": {"windup": 0.55, "dist": 7.5, "speed": 17.0, "width": 1.4, "dmg": 1.25,
		"min": 2.6, "max": 8.0, "cd": 4.5, "color": Color(1.0, 0.05, 0.15)},
	"leap": {"windup": 0.5, "air": 0.6, "height": 2.4, "radius": 2.4, "dmg": 1.4,
		"min": 3.2, "max": 10.0, "cd": 5.5, "color": Color(1.0, 0.35, 0.05)},
}
## Vampires' close-range second pattern: the first two rakes of vampire_anim_claw_combo (clip strikes
## 0.57 / 1.3 s, played at 1x after the tell), stepping in `advance` m and re-aiming between the rakes
## (a panic dodge after the first one gets caught by the second). Each rake is parryable in its last
## PARRY_LEAD s. Picked over the plain swipe with `chance` when it is off cooldown.
const CLAW := {"windup": 0.5, "hits": [0.57, 1.3], "end": 1.8, "advance": 1.3, "dmg": 0.8,
	"reach": 0.7, "cd": 4.5, "chance": 0.4}
const PARRY_LEAD := 0.3
## Vampires read a charged slash: when Sol holds attack (or swings the charge) close by, one may
## backflip out of it (vampire_anim_backflip from `from`, at `speed`), untouchable between clip
## i-frame times, carried `dist` m back by code. Then the lunge is ready to punish the whiff.
const FLIP := {"from": 0.2, "speed": 1.3, "iframes": [0.55, 1.45], "air": [0.35, 1.5], "dist": 3.0,
	"range": 4.8, "chance": 0.65, "cd": 6.0}
## The tells: the cue (hiss / growl) and the eye glint come this long before the strike.
const CUE_LEAD := 0.3
const HIT_RIM := Color(1.0, 0.32, 0.18) # the hit read: a short hot rim on the body, not a white flash
const RIM_TIME := 0.06 # VFX round: a 60 ms fresnel pulse (the critic's C7), not a flat body
const HITSTOP := 0.06 # the victim's own freeze on a hit (animation and slide hold)
const FX_SHADER := """
shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, cull_back, shadows_disabled, fog_disabled;
uniform vec4 tint : source_color = vec4(0.0);
uniform vec4 rim_color : source_color = vec4(1.0, 0.32, 0.18, 1.0);
uniform float rim = 0.0;
void fragment() {
	float f = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 3.0);
	float r = clamp(f * rim * 1.5, 0.0, 0.6); // a rim band, at most a 0.6 mix: never the whole body
	float a = clamp(tint.a + r, 0.0, 1.0);
	ALBEDO = mix(tint.rgb, rim_color.rgb, r / max(a, 0.001));
	ALPHA = a;
}
"""
static var _fx_shader: Shader
## The ash death's overlay: shaded grey over the body (a shader, so the face's jaw reaches it).
const ASH_SHADER := """
shader_type spatial;
render_mode blend_mix, depth_draw_never, cull_back;
uniform vec4 albedo : source_color = vec4(1.0, 1.0, 1.0, 0.0);
void fragment() {
	ALBEDO = albedo.rgb;
	ALPHA = albedo.a;
}
"""
static var _ash_shader: Shader
## QA2 #7: pressed up against Sol with the special ready, an enemy often hops back out of reach
## (BACKSTEP_CHANCE) and opens with it from there, so a player standing still sees it too.
const BACKSTEP_CHANCE := 0.55
const BACKSTEP_TIME := 0.4
const BACKSTEP_SPEED := 8.0
const STAGGER_FRAC := 0.25 # at or below this share of max hp a hit staggers (the bar turns red)
const BAR_SIZE := Vector2(0.9, 0.09)
const BAR_SHADER := """
shader_type spatial;
render_mode unshaded, cull_disabled, depth_test_disabled, shadows_disabled;
uniform float frac = 1.0;
uniform vec4 fill_col : source_color = vec4(0.86, 0.82, 0.78, 1.0);
void vertex() {
	MODELVIEW_MATRIX = VIEW_MATRIX * mat4(INV_VIEW_MATRIX[0], INV_VIEW_MATRIX[1], INV_VIEW_MATRIX[2], MODEL_MATRIX[3]);
}
void fragment() {
	bool edge = UV.x < 0.015 || UV.x > 0.985 || UV.y < 0.16 || UV.y > 0.84;
	vec3 c = UV.x < frac ? fill_col.rgb : vec3(0.06, 0.05, 0.05);
	ALBEDO = edge ? vec3(0.0) : c;
	ALPHA = 0.92;
}
"""
static var _bar_shader: Shader
static var _bar_mesh: QuadMesh

var main
var kind: int = VAMPIRE
var max_hp := 40.0
var hp := 40.0
var speed := 7.0
var damage := 8.0
var attack_range := 1.5
var attack_cd := 0.0
var windup_t := 0.0
var staggered := false
var stagger_t := 0.0
var transformed := false
var transform_t := 0.0
var dead := false
var knockback := Vector3.ZERO
var flash_t := 0.0
var burning := false
var sheltered := false # VELVET UNDER HOOK: below the street (map/under_kit.gd), out of the sun
var phase := 0.0
var agent: NavigationAgent3D
var repath_t := 0.0
var avoid_frames := 99 # physics frames since the last avoidance callback
var strike_dir := Vector3.FORWARD # locked when the wind-up starts
var orbit_sign := 1.0
var wolf_parts: Array[Node3D] = []
var human_stats := {}

var visual: Node3D
# MOBILE MODE: drawn between physics ticks when they come slower than frames (30 Hz on a phone):
# the model is offset back toward the last tick's spot by the share of the tick still to come.
# ENEMY STRIDE: at 60 Hz too (frames and ticks drift apart on a 60 / 120 Hz screen, and a frame with
# no tick, or two, stepped the body while the clip ran smoothly on: the planted foot skated and snapped)
static var interp_on := true
static var _fixed_fps: bool = "--fixed-fps" in OS.get_cmdline_args()
var _ip_prev := Vector3.ZERO # where the body was when this tick began
var _ip_cur := Vector3.ZERO # where the tick left it
var _ip_tick := -1
var _ip_seen := -1
var _ip_yaw_prev := 0.0 # ENEMY STRIDE: his facing too (a turn in 30 Hz steps swung the planted foot round in jumps)
var _ip_yaw_cur := 0.0
var _ip_t := 0.0 # game time since the tick (its own clock: the engine's fraction reads 0 under --fixed-fps)
var body_mat: StandardMaterial3D
var skin_mat: StandardMaterial3D
var eye_mat: StandardMaterial3D
var body_color: Color
var skin_color: Color
var eye_color: Color
var marker: MeshInstance3D
var face: Node # face_anim.gd on the body (vampires and people), null on a wolf or a primitive body

# Character models. *_anim.scn (tools/build_enemy_anims.gd) carries an auto-rigged skeleton and
# real clips; the primitive bodies are the fallback. (The older *_rig.scn bodies were deleted in round 3.)
const ANIM_PATHS := {
	"vampire": "res://assets/characters/vampire/vampire_anim.scn",
	"werewolf": "res://assets/characters/werewolf/werewolf_anim.scn",
	"civilian": "res://assets/characters/civilian/civilian_anim.scn",
}
static var _scene_cache := {} # shared PackedScenes (their AnimationLibraries are shared too)
static var _eye_meshes := {}
var model: Node3D
var model_name := ""
var skel: Skeleton3D
var body_mesh: MeshInstance3D
var overlay_mat: ShaderMaterial # the ash-death overlay (shaded grey, ASH_SHADER)
var fx_mat: ShaderMaterial # burn / transform tint plus the hit rim (FX_SHADER)
var eye_att: BoneAttachment3D # the head bone the eyes (and the tell glint) ride
var eye_mid := Vector3.ZERO # between the eyes, in eye_att's space
var bone := {}
var run_blend := 0.0
var windup_blend := 0.0
var stagger_blend := 0.0
# skeletal animation (only with an *_anim.scn model)
var anim: AnimationPlayer
var anim_state := "" # idle / run / sprint / attack / hit / stagger / death / transform
var anim_lock_t := 0.0 # one-shot clip time left before locomotion takes over again
var strike_time := 1.0 # clip time of the attack's strike
var anim_accum := 0.0
var anim_slot := 0
# second attack (SPECIALS): "" or "<name>_windup" / "<name>" / "<name>_recover"
var special := ""
var special_t := 0.0
var special_cd := 0.0
var special_from := Vector3.ZERO
var special_to := Vector3.ZERO
var special_hit := false # the lunge connects once
var telegraph: Node3D # only the leap's soft landing shadow now (no decal for common attacks)
# the body tell (_tell): a clip's wind-up driven on HFx.tell_curve so its strike lands on time
var tell_clip := ""
var tell_from := 0.0
var tell_strike := 0.0
var tell_total := 0.0
var tell_t := 0.0
var cue_t := -1.0 # seconds until the pre-strike glint and hiss (-1: none pending)
var glints := 0 # tells that flashed (smoke test)
var claw_cd := 0.0
var claw_hit := 0 # rakes of the claw combo resolved so far
var flip_cd := 0.0
var flips := 0 # backflips taken (smoke test)
var clip_t := 0.0 # clip-time position of a special that runs on its clip (claw, flip)
# hit feedback
var hitstop_t := 0.0
var recoil := Vector2.ZERO # (pitch, roll) kick away from the blade, springing back
var recoil_v := Vector2.ZERO
var _soft_flash := false # settings: reduced flashing (read on each hit)
# health bar over an engaged enemy (red at the stagger threshold)
var hp_bar: MeshInstance3D
var hp_bar_mat: ShaderMaterial
var engaged_t := 0.0
# the execution: seconds the victim's half of Sword Judgment still owns his animation
var exec_t := 0.0
# ROUND 5 (G3) KNOCKDOWN: a hard kick (items/arsenal.gd _kick_impact) knocks him off his feet:
# a stumble back off the boot, the fall (his death clip from where it buckles, the vampire spun round
# by the kick so he goes down away from Sol), a beat on the ground (hits land for DOWN_BONUS x), and
# the get-up (the same stretch of the death clip played backward). A lighter kick is the stumble
# alone. No knockdown clips exist on the enemy rigs; this re-uses the owned ones.
const KNOCK_STUMBLE := 0.26
const KNOCK_LIGHT := 0.42
const KNOCK_DOWN := 1.15
const KNOCK_FALL_SPEED := 1.55
const KNOCK_RISE_SPEED := 1.35
const DOWN_BONUS := 1.6
## Per rig: [death clip time where the legs buckle, where he is flat on the street, spun 180 for the fall]
const KNOCK_CLIP := {"vampire": [1.2, 2.15, true], "werewolf": [0.66, 1.7, false], "civilian": [0.66, 1.7, false]}
var downed := false # off his feet (fall, down, rise)
var down_phase := "" # "" | stumble | fall | down | rise
var down_t := 0.0
var down_dir := Vector3.FORWARD
var knockdowns := 0 # (smoke test)
var _down_yaw := 0.0
var _rest_n := 0 # PERF: physics frames spent resting (idle and parked)
# ---- SMOOTHER GAMEPLAY (the owner: "the characters tend to slide too much")
## Each rig's run / sprint clip pace (stride.gd PACE: its planted foot's speed at 1x). The clip plays
## at the body's speed over this, so the feet keep pace with the street (it was speed / 4.2 and / 8.0
## for every rig: a chasing vampire's sprint ran at half its ground speed, the feet skating).
const ACCEL := 22.0 # m/s2: a chaser winds up to speed over ~0.3 s (it was instant)
const DECEL := 34.0 # m/s2: and pulls up quickly (a swing's wind-up still plants him at once)
const HIT_PUSH := 3.2 # m/s: a blade's shove (was 6 / 3 m/s gliding up to ~0.7 m): ~8 cm, the recoil and the clip sell the rest
const HIT_PUSH_DECEL := 60.0
var pose # enemy_pose.gd
var move_v := Vector3.ZERO # the eased ground velocity (ACCEL / DECEL)
var hit_push := Vector3.ZERO # the blade's shove (its own fast decay; knockback stays the kicks' and bosses')
var circling := false
var _feet: Array[int] = []
var _foot_prev: Array[Vector3] = []
var _foot_floor: Array[float] = []
var _rm_live := false
var _lock_tail := 0.0
var _last_pos := Vector3.ZERO
var _ground_v := 0.0 # m/s actually covered (smoothed)
const LOCK_TAIL := 0.3 # s the foot lock holds after an attack / hit clip hands back to locomotion
# ENEMY STRIDE: the stride lock. While he runs (or eases to a stop) the planted foot is pinned to its
# spot on the street and the body follows it (a little faster or slower than the AI's speed while that
# foot bears weight, never more than STRIDE_FIX off it); the clip's rate carries the rest.
const STANCE_H := 0.07 # m over the learnt floor: a foot this low bears weight...
const STANCE_VY := 0.6 # m/s: ...unless it is coming down or lifting off faster than this
const STRIDE_FIX := 3.5 # m/s: the most the stride lock moves the body off its own speed
const CLIP_FIX := 9.0 # m/s: the swing's lock (its step at a 5x tell, or a sprint planting into the wind-up)
const MIN_GAP := 0.85 # m centre to centre: no lock carries him closer to Sol (the capsules touch at 0.75)
## A rig whose swipe clip steps in (the vampire's swing carries him ~0.95 m, most of it in the
## follow-through): [m further out a closing swipe starts, m of room it wants past MIN_GAP]. Started at arm's
## length the step was stopped short of Sol and the feet skated in place; now he swings from a little
## further out, and a vampire already in Sol's face takes a half step back first (it reads as spacing).
const SWIPE_STEP := {"vampire": [0.5, 0.85]}
const BACK_OFF := 0.6 # share of his speed he backs off at
var backing := false # backing off to swing room (the run clip played backward, facing Sol)
var _pin := Vector3.ZERO # the stride lock's planted foot, where it stands on the street
var _pin_foot := -1
var _lock_moved := Vector3.ZERO # moved by the locks since the last tick (kept out of the ground speed)
var _lock_hit := false # the clip lock's tail comes from a hit (it reels away, never into the blade)
var _stuck_t := 0.0 # s a circling body has been held up (it turns round)
var _flip_t := 0.0 # s since it turned round (held up again this soon: it stands instead)
var _pace_hold_t := 0.0


func _ready() -> void:
	collision_layer = 4
	collision_mask = 1 | 2 | 4
	var col := CollisionShape3D.new()
	var cap := CapsuleShape3D.new()
	cap.radius = 0.4
	cap.height = 1.8
	col.shape = cap
	col.position.y = 0.9
	add_child(col)
	visual = Node3D.new()
	add_child(visual)
	phase = randf() * TAU
	if kind == VAMPIRE:
		_build_vampire()
	else:
		_build_civilian()
	hp = max_hp
	human_stats = {"max_hp": max_hp, "speed": speed, "damage": damage, "range": attack_range, "body": body_color, "skin": skin_color, "eye": eye_color}
	orbit_sign = 1.0 if randf() < 0.5 else -1.0
	special_cd = randf_range(0.6, 1.8) # not the instant they arrive, but early enough to open with
	agent = NavigationAgent3D.new()
	agent.path_desired_distance = 1.0
	agent.target_desired_distance = 1.2
	agent.radius = 0.5
	agent.height = 1.8
	agent.avoidance_enabled = true
	agent.neighbor_distance = 6.0
	agent.max_neighbors = 8
	agent.time_horizon_agents = 0.8
	agent.max_speed = 12.0
	add_child(agent)
	agent.velocity_computed.connect(_on_safe_velocity)
	marker = U.part(self, U.sphere(0.16), U.glow(Color(1, 0.05, 0.05), 5.0), Vector3(0, 2.7, 0))
	marker.visible = false


static func _model_scene(n: String) -> PackedScene:
	if not _scene_cache.has(n):
		var ps: PackedScene = null
		for path in [ANIM_PATHS[n]]:
			if ResourceLoader.exists(path):
				ps = load(path) as PackedScene
				if ps != null:
					break
		_scene_cache[n] = ps
	return _scene_cache[n]


## Swap the visible body for one of the character models. False if it can't be loaded.
func _set_model(n: String) -> bool:
	var ps := _model_scene(n)
	if ps == null:
		return false
	var inst := ps.instantiate() as Node3D
	var sk: Skeleton3D = null
	if inst != null:
		sk = inst.get_node_or_null("Skeleton") as Skeleton3D
	if sk == null or sk.get_node_or_null("Body") == null:
		if inst != null:
			inst.free()
		return false
	if model != null:
		visual.remove_child(model)
		model.queue_free()
	model = inst
	model_name = n
	skel = sk
	body_mesh = sk.get_node("Body")
	visual.add_child(model)
	anim = model.get_node_or_null("AnimationPlayer") as AnimationPlayer
	anim_state = ""
	anim_lock_t = 0.0
	if anim != null:
		# advanced by hand in _process so far-away enemies can update less often
		anim.callback_mode_process = AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_MANUAL
		anim.playback_default_blend_time = 0.15
		Stride.fix_loop_seams(anim) # (once per rig: the clips are shared)
		strike_time = model.get_meta("strike_time", 1.0)
		anim_slot = randi() % 6
		_play("idle", 0.0)
		anim.seek(randf() * anim.current_animation_length, true)
	bone.clear()
	for i in skel.get_bone_count():
		bone[skel.get_bone_name(i)] = i
	pose = null
	_feet.clear()
	_foot_prev.clear()
	_foot_floor.clear()
	if anim != null:
		var ep = EnemyPose.new()
		if ep.setup(skel, n, randi()):
			pose = ep
		for fb in ["LeftFoot", "RightFoot"]:
			if bone.has(fb):
				_feet.append(bone[fb])
				_foot_prev.append(skel.get_bone_global_pose(bone[fb]).origin)
				_foot_floor.append(INF) # learnt from the clips
	if overlay_mat == null:
		overlay_mat = ShaderMaterial.new()
		overlay_mat.shader = ash_shader()
		overlay_mat.set_shader_parameter("albedo", Color(1, 1, 1, 0))
	if fx_mat == null:
		fx_mat = ShaderMaterial.new()
		fx_mat.shader = fx_shader() # the hit rim opens its mouth with the face
		fx_mat.set_shader_parameter("rim_color", HIT_RIM)
	# glowing eyes ride the head bone
	var r: float = model.get_meta("eye_radius", 0.011)
	if not _eye_meshes.has(r):
		_eye_meshes[r] = U.sphere(r)
	var att := BoneAttachment3D.new()
	skel.add_child(att)
	att.bone_name = model.get_meta("head_bone", "head")
	var head_rest: Vector3 = model.get_meta("head_rest", Vector3(0, 1.5, 0))
	att.visible = n != "civilian"
	eye_att = att
	eye_mid = Vector3.ZERO
	for key in ["eye_l", "eye_r"]:
		var off: Vector3 = model.get_meta(key + "_local") if model.has_meta(key + "_local") else model.get_meta(key, head_rest) - head_rest
		var e := U.part(att, _eye_meshes[r], eye_mat, off)
		e.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		eye_mid += off * 0.5
	load("res://scripts/mobile_mode.gd").merge_meshes(att) # MOBILE MODE: both eyes one draw
	# the mouth (face_anim.gd): hisses bare the teeth, blows make him grimace, the dead hang slack-jawed
	face = Face.attach(model, n) if n == "vampire" or n == "civilian" else null
	return true


## The overlays' shaders, with the face code (face_anim.gd overlay_variant: the jaw and the lips'
## opening), shared by every enemy (prewarm.gd compiles them up front).
static func fx_shader() -> Shader:
	if _fx_shader == null:
		var sh := Shader.new()
		sh.code = FX_SHADER
		_fx_shader = Face.overlay_variant(sh)
	return _fx_shader


static func ash_shader() -> Shader:
	if _ash_shader == null:
		var sh := Shader.new()
		sh.code = ASH_SHADER
		_ash_shader = Face.overlay_variant(sh)
	return _ash_shader


## The live overlay: a tint (burning, the change) and the hit rim. No pass at all when both are off.
func _set_overlay(c: Color, rim := 0.0) -> void:
	if body_mesh == null or fx_mat == null:
		return
	if c.a <= 0.01 and rim <= 0.01:
		if body_mesh.material_overlay != null:
			body_mesh.material_overlay = null # no extra pass when there is nothing to show
		return
	fx_mat.set_shader_parameter("tint", c)
	fx_mat.set_shader_parameter("rim", rim)
	if body_mesh.material_overlay != fx_mat:
		body_mesh.material_overlay = fx_mat


func _rot(b: String, q: Quaternion) -> void:
	skel.set_bone_pose_rotation(bone[b], q)


func _play(clip: String, blend := -1.0, spd := 1.0, from := -1.0) -> void:
	anim_state = clip
	anim.play(clip, blend)
	anim.speed_scale = spd
	if from >= 0.0:
		anim.seek(from, true)


## Wind-up started: the attack clip's own wind-up as a body tell, its strike frame on the wind-up's end.
func _anim_attack(windup: float) -> void:
	var lead := minf(strike_time, 0.9) # skip the clip's idle lead-in
	_tell("attack", strike_time - lead, strike_time, windup)
	if anim != null:
		anim_lock_t = windup + 0.6


## The body tell: play `clip` from `from` so that its strike frame `strike` lands `total` s from now,
## along HFx.tell_curve (rise into the cocked pose, hold the coil, snap). The eye glint and the hiss /
## growl come CUE_LEAD s before the strike. No floor decal.
func _tell(clip: String, from: float, strike: float, total: float, cue := true) -> void:
	tell_total = maxf(total, 0.05)
	tell_t = 0.0
	tell_clip = clip
	tell_from = maxf(from, 0.0)
	tell_strike = maxf(strike, tell_from + 0.05)
	cue_t = maxf(tell_total - CUE_LEAD, 0.0) if cue else -1.0
	if anim != null and anim.has_animation(clip):
		_play(clip, 0.08, (tell_strike - tell_from) / tell_total, tell_from)
	else:
		tell_clip = ""


## Per physics frame while a tell runs: steer the clip's rate onto the curve; fire the cue on time.
func _tell_tick(delta: float) -> void:
	if tell_total <= 0.0:
		return
	tell_t += delta
	if cue_t >= 0.0:
		cue_t -= delta
		if cue_t < 0.0:
			_cue()
	if tell_clip != "" and anim != null and anim_state == tell_clip:
		var span := tell_strike - tell_from
		var cock := clampf(1.0 - 0.16 / maxf(span, 0.01), 0.45, 0.85)
		var k_next := (tell_t + delta) / tell_total
		var want := tell_from + span * HFx.tell_curve(k_next, cock)
		anim.speed_scale = clampf((want - anim.current_animation_position) / maxf(delta, 0.001), 0.0, 8.0)
	if tell_t >= tell_total:
		tell_total = 0.0
		if tell_clip != "" and anim != null and anim_state == tell_clip:
			anim.speed_scale = 1.0


## The last beat before a strike: the eyes flare with a glint and the creature hisses or growls.
func _cue() -> void:
	glints += 1
	var wolf := kind == WEREWOLF and transformed
	if eye_att != null and (kind == VAMPIRE or wolf):
		HFx.glint(eye_att, eye_mid + Vector3(0, 0, 0.02), Color(1.0, 0.22, 0.12) if kind == VAMPIRE else Color(1.0, 0.7, 0.2), 0.3 if wolf else 0.24, 0.24)
	var a := get_node_or_null("/root/Audio")
	if a != null:
		var p = a.play_at("wolf_growl" if wolf else ("vamp_hiss" if kind == VAMPIRE else "claw_swipe"), global_position, -5.0 if not wolf else -3.0, 0.12)
		if kind == VAMPIRE and p != null:
			Face.follow(self, p, "hiss") # the jaw rides the hiss
	if kind == VAMPIRE:
		Face.react(self, "snarl")
	elif not wolf:
		Face.react(self, "effort") # a man bares his teeth into the swing


func _anim_strike() -> void:
	if anim != null and anim_state == "attack":
		anim.speed_scale = 1.5 # follow-through, then back to locomotion
		anim_lock_t = 0.45


func _anim_hit() -> void:
	if anim == null or dead:
		return
	if staggered:
		_play("hit", 0.08, 1.2, 0.0)
		anim_state = "stagger"
	else:
		_play("hit", 0.06, 1.6, 0.05)
		anim_lock_t = 0.45


## Skeletal animation: locomotion by speed, one-shots on top (driven from _animate).
func _anim_update(delta: float, spd: float) -> void:
	anim_lock_t = maxf(anim_lock_t - delta, 0.0)
	if dead:
		return
	if down_phase != "":
		return # knock_down drives the clips
	if exec_t > 0.0:
		return # execution_victim() drives the clips until the killing cut
	if special != "":
		return # the second attack plays its own clips (_special_tick)
	if transform_t > 0.0:
		if anim_state != "transform":
			_play("hit", 0.1, 0.7, 0.2) # writhing through the change
			anim_state = "transform"
		return
	if staggered:
		if anim_state != "stagger":
			_play("hit", 0.1, 1.2, 0.0)
			anim_state = "stagger"
		# hold the slump at the bottom of the flinch
		anim.speed_scale = 0.0 if anim.current_animation_position >= 0.5 else 1.2
		return
	if anim_lock_t > 0.0 and anim_state in ["attack", "hit"]:
		return
	var want := "idle"
	if spd > 0.4:
		want = "back" if backing else ("sprint" if spd > (6.0 if anim_state != "sprint" else 5.4) else "run")
	if want in ["run", "sprint"] and anim_state in ["run", "sprint"] and want != anim_state and _pin_foot < 0 \
			and anim.current_animation == anim_state:
		want = anim_state # change gait on a planted foot, not mid-flight (the cross-fade swung the airborne legs)
	if want != anim_state:
		if want in ["run", "sprint"] and anim_state in ["run", "sprint"] and anim.current_animation == anim_state:
			# ENEMY STRIDE: from one gait to the other in step (stride.gd PHASE)
			_play(want, 0.2, 1.0, Stride.in_step(model_name, anim_state, anim.current_animation_position, anim.current_animation_length,
					want, anim.get_animation(want).length))
		elif want == "back":
			anim.play_backwards("run", 0.12)
			anim_state = "back"
		else:
			_play(want, 0.2)
	match want:
		"run", "sprint":
			anim.speed_scale = Stride.rate(model_name, want, spd, visual.scale.z)
		"back":
			anim.speed_scale = Stride.rate(model_name, "run", spd, visual.scale.z)
		_:
			anim.speed_scale = 1.0


func _process(delta: float) -> void:
	if _ip_tick >= 0:
		_interp_visual()
	if anim == null or not is_instance_valid(anim):
		return
	anim_accum += delta
	# full rate up close, every 2nd frame past 25 m, every 3rd past 45 m
	var step := 1
	var cam := get_viewport().get_camera_3d()
	if cam != null:
		var d2 := cam.global_position.distance_squared_to(global_position)
		step = 3 if d2 > 2025.0 else (2 if d2 > 625.0 else 1)
		# PERF: behind the camera and not right next to it: a slow tick
		if d2 > 64.0 and (-cam.global_transform.basis.z).dot(global_position - cam.global_position) < 0.0:
			step = 6
	if step > 1 and (Engine.get_process_frames() + anim_slot) % step != 0:
		return
	if hitstop_t > 0.0:
		anim_accum = 0.0 # the victim's hit-stop: the pose holds
		return
	anim.advance(anim_accum)
	if pose != null:
		var free: bool = not dead and special == "" and down_phase == "" and exec_t <= 0.0 and transform_t <= 0.0
		pose.apply(anim_accum, free and anim_state == "idle", free and not (anim_state in ["attack", "hit", "stagger", "knock"]))
	_foot_lock()
	anim_accum = 0.0


## MOBILE MODE: the model drawn where the body was a share of the way through the last tick (the
## tick's start lerped to its end by the time since the tick). Snaps on a jump > 1 m.
func _interp_visual() -> void:
	if model == null or visual == null:
		return
	if _ip_seen != _ip_tick:
		_ip_seen = _ip_tick
		_ip_cur = global_position
		_ip_yaw_cur = visual.rotation.y
	_ip_t += get_process_delta_time()
	var d := _ip_cur - _ip_prev
	var off := Vector3.ZERO
	if d.length() < 1.0 and not dead:
		# ENEMY STRIDE: the engine's own fraction of a tick (as Sol's, player.gd): the time since the tick
		# was RUN ran the body's drawn speed unevenly through each tick (it is ahead of the frame), which
		# the planted feet read as a shuffle; under --fixed-fps that fraction reads 0, so the clock there
		var f := clampf(_ip_t / maxf(get_physics_process_delta_time(), 0.001), 0.0, 1.0) if _fixed_fps \
				else clampf(Engine.get_physics_interpolation_fraction(), 0.0, 1.0)
		off = -d * (1.0 - f)
		var dy := wrapf(_ip_yaw_cur - _ip_yaw_prev, -PI, PI)
		model.rotation.y = -dy * (1.0 - f) if absf(dy) < 1.0 else 0.0
	else:
		model.rotation.y = 0.0
	model.position = visual.global_basis.inverse() * off


## SMOOTHER GAMEPLAY: the foot lock. The swipe and hit clips step (the vampire's swipe ~1 m forward) but
## their root motion was dropped in the retarget, so the planted foot slid under a body that stood
## still. While one plays, the planted (lower, grounded) foot's travel in skeleton space is collected
## and the body moves by it, so that foot stays on its spot.
## ENEMY STRIDE: and the stride lock while he runs (see STANCE_H): the planted foot is pinned where it
## landed on the street and the body follows it (at most STRIDE_FIX m/s off his own speed).
func _foot_lock() -> void:
	if _feet.size() < 2:
		return
	# held through the cross-fade out of the clip too (LOCK_TAIL): the hit clip carries its stagger in
	# the hips, and blending back to the idle slid both feet home under a body that stood still
	if anim_state in ["attack", "hit", "stagger"]:
		_lock_tail = LOCK_TAIL
		_lock_hit = anim_state != "attack"
	elif move_v.length() > 0.3:
		_lock_tail = 0.0 # off and running: the stride lock takes over
	else:
		_lock_tail = maxf(_lock_tail - anim_accum, 0.0)
	var free: bool = not dead and special == "" and down_phase == "" and exec_t <= 0.0 and transform_t <= 0.0
	var on: bool = free and _lock_tail > 0.0
	var dt := maxf(anim_accum, 0.0001)
	var cur: Array[Vector3] = []
	for i in 2:
		var p := skel.get_bone_global_pose(_feet[i]).origin
		cur.append(p)
		_foot_floor[i] = minf(_foot_floor[i] + 0.03 * anim_accum, p.y) # the grounded ankle height (creeps up to re-learn)
	# the stance foot: the lower one (over its learnt floor), unless it is lifting or coming down
	var best := 0 if cur[0].y - _foot_floor[0] <= cur[1].y - _foot_floor[1] else 1
	var h := cur[best].y - _foot_floor[best]
	var vy := absf(cur[best].y - _foot_prev[best].y) / dt
	# (not while he slides along a wall: the street's own push wins there)
	var stride: bool = (free or (anim_state == "run_back" and not dead)) and not on and anim_state in ["run", "sprint", "back", "run_back", "idle"] and (anim_state != "idle" or move_v.length() > 0.02) \
			and not is_on_wall()
	if on and _lock_hit:
		# a hit: the planted foot's travel in the clip moves the body (the blade's shove slides him too)
		if _rm_live and h <= 0.3 and absf(cur[best].y - _foot_prev[best].y) <= 0.02:
			var d := _foot_prev[best] - cur[best]
			d.y = 0.0
			if d.length() < 0.3:
				# applied now, with the pose (a physics-tick lag would let the foot slip a frame and snap back)
				var w := skel.global_transform.basis * d
				w.y = 0.0
				var sol = main.player if main != null else null
				if sol != null:
					# a hit reaction reels away or aside, never into the blade that struck it
					var ts: Vector3 = sol.global_position - global_position
					ts.y = 0.0
					if ts.length() > 0.01:
						ts = ts.normalized()
						w -= ts * maxf(w.dot(ts), 0.0)
				w = _gap_clamp(w)
				global_position += w
				_lock_moved += w
		_pin_foot = -1
	elif (on and h <= 0.3 and vy <= 3.0) or (stride and h < STANCE_H and vy < STANCE_VY):
		# ENEMY STRIDE: the swing (and its hand-back to locomotion) and the run pin the planted foot to
		# its spot on the street; the body follows it (the clip's step, and his turn onto the strike,
		# pivot on that foot: the turn read as a skid when only the clip's step was followed)
		var w := skel.global_transform * cur[best]
		if best == _pin_foot:
			var c := _pin - w
			c.y = 0.0
			c = _gap_clamp(c.limit_length((CLIP_FIX if on else STRIDE_FIX) * dt))
			global_position += c
			_lock_moved += c
			w += c
		_pin_foot = best
		_pin = w
	else:
		_pin_foot = -1 # in the air between strides, or no lock
	_rm_live = on
	_foot_prev = cur


## `w` (a nudge of the body) cut so it carries him no closer to Sol than MIN_GAP.
func _gap_clamp(w: Vector3) -> Vector3:
	var sol = main.player if main != null else null
	if sol == null:
		return w
	var ts: Vector3 = sol.global_position - global_position
	ts.y = 0.0
	var d := ts.length()
	if d < 0.01:
		return w
	ts /= d
	var into := w.dot(ts)
	var room := maxf(d - MIN_GAP, 0.0)
	if into > room:
		w -= ts * (into - room)
	return w


## Procedural pose on the baked skeleton (rest pose is a T-pose, +Z forward).
func _pose(delta: float, spd: float) -> void:
	var wolf := model_name == "werewolf"
	run_blend = lerpf(run_blend, clampf(spd / 4.0, 0.0, 1.0), minf(8.0 * delta, 1.0))
	windup_blend = lerpf(windup_blend, 1.0 if windup_t > 0.0 else 0.0, minf(14.0 * delta, 1.0))
	stagger_blend = lerpf(stagger_blend, 1.0 if staggered else 0.0, minf(8.0 * delta, 1.0))
	var r := run_blend * (1.0 - stagger_blend)
	var up := windup_blend
	var sl := stagger_blend
	var s := sin(phase)
	var c := cos(phase)
	var idle := sin(phase * 0.35) * (1.0 - r)
	var stride := 0.75 if wolf else 0.65
	_rot("thigh_l", Quaternion(Vector3.RIGHT, (-s * stride - 0.12) * r + 0.08 * sl))
	_rot("thigh_r", Quaternion(Vector3.RIGHT, (s * stride - 0.12) * r - 0.1 * sl))
	_rot("shin_l", Quaternion(Vector3.RIGHT, (0.2 + 0.9 * maxf(c, 0.0)) * r + 0.2 * sl))
	_rot("shin_r", Quaternion(Vector3.RIGHT, (0.2 + 0.9 * maxf(-c, 0.0)) * r + 0.15 * sl))
	var down := (1.05 if wolf else 1.25) + 0.15 * sl - 0.45 * up + idle * 0.02
	var swing := s * 0.6 * r
	var raise := -1.35 * up + 0.12 * sl
	_rot("upper_l", Quaternion(Vector3.RIGHT, swing + raise) * Quaternion(Vector3.BACK, -down))
	_rot("upper_r", Quaternion(Vector3.RIGHT, -swing + raise) * Quaternion(Vector3.BACK, down))
	var bend := (0.55 if wolf else 0.2) + 0.9 * r + 0.5 * up
	_rot("fore_l", Quaternion(Vector3.UP, -bend))
	_rot("fore_r", Quaternion(Vector3.UP, bend))
	_rot("spine", Quaternion(Vector3.RIGHT, 0.1 * r + 0.3 * sl - 0.12 * up) * Quaternion(Vector3.BACK, idle * 0.035))
	_rot("chest", Quaternion(Vector3.UP, s * 0.14 * r) * Quaternion(Vector3.RIGHT, 0.15 * sl))
	_rot("head", Quaternion(Vector3.RIGHT, 0.45 * sl - 0.1 * r - (0.2 if wolf else 0.0)) * Quaternion(Vector3.UP, idle * 0.08))


func _limbs(leg_mat: Material, torso_mat: Material, arm_mat: Material) -> void:
	U.part(visual, U.capsule(0.12, 0.9), leg_mat, Vector3(-0.13, 0.45, 0))
	U.part(visual, U.capsule(0.12, 0.9), leg_mat, Vector3(0.13, 0.45, 0))
	U.part(visual, U.capsule(0.26, 0.9), torso_mat, Vector3(0, 1.2, 0))
	U.part(visual, U.capsule(0.08, 0.75), arm_mat, Vector3(-0.34, 1.15, 0), Vector3(0, 0, 0.15))
	U.part(visual, U.capsule(0.08, 0.75), arm_mat, Vector3(0.34, 1.15, 0), Vector3(0, 0, -0.15))
	U.part(visual, U.sphere(0.17), skin_mat, Vector3(0, 1.78, 0))
	U.part(visual, U.sphere(0.03), eye_mat, Vector3(-0.06, 1.8, 0.155))
	U.part(visual, U.sphere(0.03), eye_mat, Vector3(0.06, 1.8, 0.155))


func _build_vampire() -> void:
	body_color = Color(0.08, 0.02, 0.03)
	skin_color = Color(0.86, 0.83, 0.82)
	eye_color = Color(1, 0.05, 0.05)
	body_mat = U.mat(body_color, 0.35, 0.1)
	skin_mat = U.mat(skin_color, 0.5)
	eye_mat = U.glow(eye_color, 5.0)
	if not _set_model("vampire"):
		_limbs(body_mat, body_mat, body_mat)
		U.part(visual, U.sphere(0.175), U.mat(Color(0.02, 0.02, 0.02), 0.15), Vector3(0, 1.83, -0.03), Vector3.ZERO, Vector3(1, 0.75, 1))
		U.part(visual, U.box(Vector3(0.75, 1.35, 0.04)), U.mat(Color(0.45, 0.0, 0.05), 0.5), Vector3(0, 1.0, -0.3), Vector3(0.12, 0, 0))
		U.part(visual, U.box(Vector3(0.6, 0.25, 0.05)), U.mat(Color(0.45, 0.0, 0.05), 0.5), Vector3(0, 1.62, -0.18), Vector3(-0.3, 0, 0))
	max_hp = 40.0
	speed = 7.6
	damage = 8.0


func _build_civilian() -> void:
	var shirts: Array[Color] = [Color(0.25, 0.3, 0.45), Color(0.4, 0.2, 0.15), Color(0.2, 0.35, 0.2), Color(0.5, 0.45, 0.35), Color(0.3, 0.3, 0.3)]
	var skins: Array[Color] = [Color(0.36, 0.23, 0.15), Color(0.55, 0.38, 0.26), Color(0.8, 0.62, 0.5), Color(0.25, 0.16, 0.1)]
	body_color = shirts[randi() % shirts.size()]
	skin_color = skins[randi() % skins.size()]
	eye_color = Color(0.05, 0.05, 0.05)
	body_mat = U.mat(body_color, 0.9)
	skin_mat = U.mat(skin_color, 0.6)
	eye_mat = U.glow(eye_color, 0.0)
	if _set_model("civilian"):
		NpcLook.apply(model, NpcLook.random_look(randi())) # QA4 #8: no two passers-by alike
	else:
		_limbs(U.mat(Color(0.15, 0.18, 0.3), 0.9), body_mat, body_mat)
		U.part(visual, U.sphere(0.175), U.mat(Color(0.08, 0.06, 0.05), 0.9), Vector3(0, 1.84, -0.02), Vector3.ZERO, Vector3(1, 0.7, 1))
	max_hp = 50.0
	speed = 5.4
	damage = 7.0


func _start_transform() -> void:
	transformed = true
	transform_t = 1.4
	_clear_combat_state()
	var full: bool = main.is_full_moon()
	max_hp = 160.0 if full else 110.0
	hp = max_hp
	speed = 9.2 if full else 8.2
	damage = 18.0 if full else 14.0
	attack_range = 1.9
	body_color = Color(0.24, 0.16, 0.1) if randf() < 0.5 else Color(0.32, 0.32, 0.34)
	skin_color = body_color.darkened(0.25)
	eye_color = Color(1.0, 0.75, 0.1)
	eye_mat.albedo_color = eye_color
	eye_mat.emission = eye_color
	eye_mat.emission_energy_multiplier = 5.0
	var tw := create_tween().set_parallel(true)
	tw.tween_property(body_mat, "albedo_color", body_color, 1.0)
	tw.tween_property(skin_mat, "albedo_color", skin_color, 1.0)
	if model != null and _set_model("werewolf"):
		# the wolf model is already 2.4 m: start it man-sized and let it burst up
		visual.scale = Vector3(0.7, 0.72, 0.7)
		tw.tween_property(visual, "scale", Vector3.ONE, 1.2).set_trans(Tween.TRANS_ELASTIC).set_ease(Tween.EASE_OUT)
	else:
		tw.tween_property(visual, "scale", Vector3(1.45, 1.35, 1.45), 1.2).set_trans(Tween.TRANS_ELASTIC).set_ease(Tween.EASE_OUT)
		if model == null:
			wolf_parts = [
				U.part(visual, U.cyl(0.0, 0.06, 0.2), skin_mat, Vector3(-0.1, 1.98, 0), Vector3(0, 0, 0.3)),
				U.part(visual, U.cyl(0.0, 0.06, 0.2), skin_mat, Vector3(0.1, 1.98, 0), Vector3(0, 0, -0.3)),
				U.part(visual, U.box(Vector3(0.14, 0.12, 0.24)), skin_mat, Vector3(0, 1.73, 0.18)),
			]
	main.on_wolf_transform(self)
	Audio.on_wolf_transform(global_position) # AUDIO HOOK


## Sunrise: the wolf shrinks back into a person with civilian stats.
func _revert_transform() -> void:
	transformed = false
	transform_t = 1.0
	_clear_combat_state()
	max_hp = human_stats.max_hp
	hp = max_hp
	speed = human_stats.speed
	damage = human_stats.damage
	attack_range = human_stats.range
	body_color = human_stats.body
	skin_color = human_stats.skin
	eye_color = human_stats.eye
	for part in wolf_parts:
		part.queue_free()
	wolf_parts.clear()
	eye_mat.albedo_color = eye_color
	eye_mat.emission = eye_color
	if model_name == "werewolf" and _set_model("civilian"):
		visual.scale = Vector3(1.3, 1.3, 1.3)
	var tw := create_tween().set_parallel(true)
	tw.tween_property(visual, "scale", Vector3.ONE, 0.9).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tw.tween_property(body_mat, "albedo_color", body_color, 0.9)
	tw.tween_property(skin_mat, "albedo_color", skin_color, 0.9)


func _clear_combat_state() -> void:
	staggered = false
	downed = false
	down_phase = ""
	stagger_t = 0.0
	windup_t = 0.0
	if special != "":
		_cancel_special()
	if marker != null:
		marker.visible = false
	main.release_attack_token(self)


func _physics_process(delta: float) -> void:
	if interp_on: # the model drawn between ticks (MOBILE MODE's 30 Hz, and 60 Hz off a screen's beat)
		_ip_prev = global_position
		_ip_yaw_prev = visual.rotation.y
		_ip_tick = Engine.get_physics_frames()
		_ip_t = 0.0
	elif _ip_tick >= 0:
		_ip_tick = -1
		if model != null:
			model.position = Vector3.ZERO
			model.rotation.y = 0.0
	if dead:
		return
	var player = main.player
	attack_cd = maxf(attack_cd - delta, 0.0)
	special_cd = maxf(special_cd - delta, 0.0)
	exec_t = maxf(exec_t - delta, 0.0)
	engaged_t = maxf(engaged_t - delta, 0.0)
	flash_t = maxf(flash_t - delta, 0.0)
	claw_cd = maxf(claw_cd - delta, 0.0)
	flip_cd = maxf(flip_cd - delta, 0.0)
	_recoil_tick(delta)
	_drip_tick(delta)
	if hitstop_t > 0.0:
		hitstop_t -= delta # the victim's freeze: hold the pose and the slide for a beat
		_animate(0.0, 0.0)
		_update_bar(player)
		return
	_tell_tick(delta)
	if not is_on_floor():
		velocity.y -= 24.0 * delta
	else:
		velocity.y = -0.5
	var day: bool = main.is_day()
	if kind == WEREWOLF and not transformed and not day:
		_start_transform()
	elif kind == WEREWOLF and transformed and day and transform_t <= 0.0:
		_revert_transform()
	burning = kind == VAMPIRE and not sheltered and main.daylight() > 0.15
	if burning:
		hp -= 20.0 * delta
		if hp <= 0.0:
			_die(false)
			return

	if down_phase != "":
		_down_tick(delta)
		_move(Vector3.ZERO, delta) # the boot's knockback still slides him
		_animate(delta, 0.0)
		_update_bar(player)
		return
	var hvel := Vector3.ZERO
	if special != "" and (transform_t > 0.0 or staggered or player == null or player.dead):
		_cancel_special()
	if transform_t > 0.0:
		transform_t -= delta
	elif special != "":
		_special_tick(player, delta) # moves the body itself (no avoidance steering mid-leap)
		visual.rotation.y = lerp_angle(visual.rotation.y, atan2(strike_dir.x, strike_dir.z), 14.0 * delta)
		engaged_t = 4.0
		_animate(delta, 0.0)
		_update_bar(player)
		return
	elif staggered:
		stagger_t -= delta
		if stagger_t <= 0.0:
			staggered = false
			marker.visible = false
			hp = max_hp * 0.45
			flash_t = RIM_TIME # "recovered" flash: the bite window is gone
	elif player != null and not player.dead:
		var to: Vector3 = player.global_position - global_position
		to.y = 0.0
		var dist := to.length()
		if absf(player.global_position.y - global_position.y) > 2.4:
			dist = maxf(dist, attack_range + 4.6) # MANOR HOOK: Sol on another storey: path up (or down) to him, never swing through the floor
		var look := to
		var pacing := false
		backing = false
		if windup_t > 0.0:
			look = strike_dir # committed: the strike goes where he was
			windup_t -= delta
			if windup_t <= 0.0:
				_resolve_strike(player)
		else:
			var sp := _special_name()
			if _wants_flip(player, dist):
				_start_flip(to, dist)
				_move(Vector3.ZERO, delta)
				_animate(delta, 0.0)
				_update_bar(player)
				return
			var band: float = attack_range + 4.0
			if sp != "":
				band = maxf(band, float(SPECIALS[sp].max))
			var token: bool = dist < band and main.request_attack_token(self)
			if not token and dist >= band:
				main.release_attack_token(self)
			if token and sp != "" and special_cd <= 0.0 and attack_cd <= 0.0 and speed > 0.0 \
					and dist >= float(SPECIALS[sp].min) and dist <= float(SPECIALS[sp].max):
				_start_special(sp, player, to, dist)
				look = strike_dir
			elif token and sp != "" and special_cd <= 0.0 and attack_cd <= 0.0 and speed > 0.0 \
					and dist < float(SPECIALS[sp].min):
				if randf() < BACKSTEP_CHANCE:
					_start_backstep(sp, to, dist)
					look = strike_dir
				else:
					special_cd = randf_range(1.0, 2.0) # swipe for now, think about it again soon
			# (a chaser closing in judges the range half a tick ahead: at Mobile mode's 30 Hz a 7.6 m/s
			# vampire covers 25 cm a tick, and ran on past it into a swing with no room for its step)
			elif token and dist - 0.5 * move_v.length() * delta <= attack_range + (float(SWIPE_STEP.get(model_name, [0.0, 0.0])[0]) if move_v.length() > 1.0 else 0.0):
				var room: bool = not SWIPE_STEP.has(model_name) or dist >= MIN_GAP + float(SWIPE_STEP[model_name][1])
				if attack_cd <= 0.0 and kind == VAMPIRE and claw_cd <= 0.0 and speed > 0.0 and randf() < float(CLAW.chance) \
						and anim != null and anim.has_animation("claw_combo"):
					_start_claw(to, dist)
					look = strike_dir
				elif not room and speed > 0.0:
					hvel = -to / maxf(dist, 0.01) * speed * BACK_OFF
					backing = true
				elif attack_cd <= 0.0:
					strike_dir = to / dist if dist > 0.01 else Vector3(sin(visual.rotation.y), 0, cos(visual.rotation.y))
					windup_t = 0.46 if kind == VAMPIRE else 0.6
					attack_cd = 1.1 if kind == VAMPIRE else 1.3
					_anim_attack(windup_t)
					Audio.enemy_bark(self) # AUDIO HOOK
			elif not token and dist < 5.5:
				_pace_hold_t = maxf(_pace_hold_t - delta, 0.0)
				if _pace_hold_t <= 0.0:
					hvel = _circle(to, dist) # wait for a turn: ring the player
				pacing = true
			else:
				hvel = _chase(player.global_position, to, dist, delta)
		if anim != null and anim_state == "attack" and anim_lock_t > 0.0:
			hvel = Vector3.ZERO # ENEMY STRIDE: the swing's follow-through plays out where he stands (moving under it, the feet skated)
		circling = pacing and hvel != Vector3.ZERO
		var running := windup_t <= 0.0 and hvel != Vector3.ZERO and not backing
		if running:
			# ENEMY STRIDE: on the move the body faces the way it is actually going (its eased velocity),
			# pacing round him too: the run clip only runs forward, so a body facing off its path ran its
			# stride sideways across the street. The head holds on Sol (enemy_pose.gd look).
			look = move_v if move_v.length() > 0.5 else hvel
		if pose != null:
			pose.want_look = dist < 14.0
			pose.look_yaw = wrapf(atan2(to.x, to.z) - visual.rotation.y, -PI, PI)
		if look.length() > 0.01:
			_face(atan2(look.x, look.z), delta, hvel == Vector3.ZERO and windup_t <= 0.0, 16.0 if running else 10.0)
	else:
		main.release_attack_token(self)
		if pose != null:
			pose.want_look = false
	# SMOOTHER GAMEPLAY: speed eases up and pulls up (anim rate follows it); a swing's wind-up plants at once
	if windup_t > 0.0 or special != "":
		move_v = Vector3.ZERO
	else:
		move_v = move_v.move_toward(hvel, (ACCEL if hvel.length() > move_v.length() + 0.01 else DECEL) * delta)
	hvel = move_v

	# PERF: an idle, parked enemy (a camp member or straggler waiting for Sol, speed parked at 0)
	# rests: no avoidance agent, and its body moves only every 6th physics frame
	if hvel == Vector3.ZERO and knockback == Vector3.ZERO and hit_push == Vector3.ZERO and windup_t <= 0.0 and speed <= 0.0 and is_on_floor() and not staggered:
		if agent != null and agent.avoidance_enabled:
			agent.avoidance_enabled = false
		_rest_n += 1
		if _rest_n % 6 != 0:
			_animate(delta, 0.0)
			_update_bar(player)
			return
	else:
		_rest_n = 0
		if agent != null and not agent.avoidance_enabled:
			agent.avoidance_enabled = true
	_move(hvel, delta)
	# the clips follow the ground actually covered: a chaser pressed against a kerb, a car or another
	# body no longer sprints on the spot (the commanded speed is the upper bound)
	# (measured from the position itself: get_real_velocity reads full speed while pinned on a kerb)
	# (the locks' own nudges are not his pace: counted in, a stride lock slowing him would slow the clip,
	# which slowed him more)
	var moved := Vector2(global_position.x - _last_pos.x - _lock_moved.x, global_position.z - _last_pos.z - _lock_moved.z).length() / maxf(delta, 0.001)
	_last_pos = global_position
	_lock_moved = Vector3.ZERO
	_ground_v = lerpf(_ground_v, moved, 0.5)
	# pacing round him into a bench or a lamp post: turn and pace the other way (it ground against it,
	# running on the spot)
	# (boxed in both ways, he stands his ground facing Sol for a beat instead of turning on the spot)
	_flip_t = maxf(_flip_t - delta, 0.0)
	if circling and moved < 0.35 * hvel.length():
		_stuck_t += delta
		if _stuck_t > 0.3:
			_stuck_t = 0.0
			if _flip_t > 0.0:
				_pace_hold_t = 1.2
			else:
				orbit_sign = -orbit_sign
				_flip_t = 1.5
	else:
		_stuck_t = maxf(_stuck_t - delta, 0.0)
	# (its lag behind a chaser winding up to speed is a tick's worth: let the clip lead it by as much)
	_animate(delta, minf(hvel.length(), maxf(_ground_v * 1.35, _ground_v + 0.3)) if hvel != Vector3.ZERO else 0.0)
	_update_bar(player)


# ---------------------------------------------------------------- second attacks (SPECIALS)
## This enemy's second attack: vampires lunge, changed wolves leap. "" for the rest (people by day).
func _special_name() -> String:
	if kind == VAMPIRE:
		return "lunge"
	if kind == WEREWOLF and transformed:
		return "leap"
	return ""


func _start_special(sp: String, player, to: Vector3, dist: float) -> void:
	var d: Dictionary = SPECIALS[sp]
	special = sp + "_windup"
	special_t = float(d.windup)
	special_cd = float(d.cd) * randf_range(0.85, 1.25)
	attack_cd = maxf(attack_cd, 0.8)
	special_hit = false
	strike_dir = to / maxf(dist, 0.01)
	special_from = global_position
	if telegraph != null and is_instance_valid(telegraph):
		telegraph.queue_free()
	telegraph = null
	if sp == "lunge":
		var reach := minf(dist + 1.5, float(d.dist))
		special_to = global_position + strike_dir * reach
		# the lunge clip's crouch on the tell curve; the dash itself plays the rest up to the 0.77 s strike
		if anim != null and anim.has_animation("lunge"):
			var travel := reach / float(d.speed)
			var strike := LUNGE_STRIKE - travel * LUNGE_DASH_RATE
			_tell("lunge", maxf(strike - special_t * 1.1, 0.0), strike, special_t)
		else:
			_tell("attack", maxf(strike_time - 0.9, 0.0), strike_time, special_t + 0.2)
	else:
		# onto where Sol is (a touch ahead of his run), never past the band
		var tgt: Vector3 = player.global_position + Vector3(player.velocity.x, 0, player.velocity.z) * 0.25
		var off := tgt - global_position
		off.y = 0.0
		if off.length() > float(d.max):
			off = off.normalized() * float(d.max)
		special_to = global_position + off
		# the crouch before the spring: the pounce clip up to its take-off, on the tell curve
		_tell("jump", 0.0, POUNCE_TAKEOFF, special_t)
	Audio.enemy_bark(self) # AUDIO HOOK
	knockback = Vector3.ZERO


## Too close for the special: hop back (facing Sol) to open it from range (_special_tick).
func _start_backstep(sp: String, to: Vector3, dist: float) -> void:
	special = sp + "_back"
	special_t = BACKSTEP_TIME
	strike_dir = to / maxf(dist, 0.01) if dist > 0.01 else Vector3(sin(visual.rotation.y), 0, cos(visual.rotation.y))
	attack_cd = maxf(attack_cd, 0.4)
	if anim != null and anim.has_animation("run"):
		anim.play_backwards("run", 0.1)
		anim.speed_scale = Stride.rate(model_name, "run", BACKSTEP_SPEED, visual.scale.z) # (was 1.3: the feet ran slower than the hop back)
		anim_state = "run_back"


## The pounce clip (werewolf "jump", tools/build_r3_anims.gd): take-off and landing, clip seconds.
const POUNCE_TAKEOFF := 0.6
const POUNCE_LAND := 1.3
## The lunge clip: its strike, and the rate the dash plays it at.
const LUNGE_STRIKE := 0.77
const LUNGE_DASH_RATE := 1.0


## Vampires up close: the two-rake claw string (CLAW) instead of the single swipe.
func _start_claw(to: Vector3, dist: float) -> void:
	special = "claw"
	special_t = CLAW.windup
	clip_t = 0.0
	claw_hit = 0
	claw_cd = float(CLAW.cd) * randf_range(0.85, 1.3)
	attack_cd = maxf(attack_cd, 1.4)
	strike_dir = to / dist if dist > 0.01 else Vector3(sin(visual.rotation.y), 0, cos(visual.rotation.y))
	special_from = global_position
	var hit0: float = CLAW.hits[0]
	_tell("claw_combo" if anim != null and anim.has_animation("claw_combo") else "attack", 0.0, hit0, special_t)
	windup_t = 0.0
	Audio.enemy_bark(self) # AUDIO HOOK
	knockback = Vector3.ZERO


## Sol is charging a heavy cut close by: a vampire may backflip out of it (FLIP).
func _start_flip(to: Vector3, dist: float) -> void:
	special = "flip"
	clip_t = float(FLIP.from)
	special_t = (2.1 - clip_t) / float(FLIP.speed)
	flip_cd = float(FLIP.cd)
	flips += 1
	windup_t = 0.0
	tell_total = 0.0
	cue_t = -1.0
	main.release_attack_token(self)
	strike_dir = to / dist if dist > 0.01 else Vector3(sin(visual.rotation.y), 0, cos(visual.rotation.y))
	special_from = global_position
	if anim != null and anim.has_animation("backflip"):
		_play("backflip", 0.06, float(FLIP.speed), clip_t)
	var a := get_node_or_null("/root/Audio")
	if a != null:
		Face.follow(self, a.play_at("vamp_hiss", global_position, -2.0, 0.1), "hiss")
	knockback = Vector3.ZERO


## True while a backflip's i-frames run: the blade passes through.
func evading() -> bool:
	return special == "flip" and clip_t >= float(FLIP.iframes[0]) and clip_t <= float(FLIP.iframes[1])


## Should this vampire backflip away from Sol right now? (He is winding or swinging a charged slash.)
func _wants_flip(player, dist: float) -> bool:
	if kind != VAMPIRE or flip_cd > 0.0 or special != "" or staggered or speed <= 0.0 or dist > float(FLIP.range):
		return false
	if anim == null or not anim.has_animation("backflip"):
		return false
	var charging: bool = float(player.get("hold_t")) > 0.16 or (player.get("move_name") == "charged" and float(player.get("swing_t")) > 0.25)
	if not charging:
		return false
	if randf() > float(FLIP.chance):
		flip_cd = 1.5 # read it, chose to stand: think again on the next charge
		return false
	return true


func _cancel_special() -> void:
	special = ""
	special_t = 0.0
	tell_total = 0.0
	cue_t = -1.0
	if telegraph != null and is_instance_valid(telegraph):
		telegraph.queue_free()
	telegraph = null
	anim_state = "" # locomotion picks up again


func _special_tick(player, delta: float) -> void:
	special_t -= delta
	var sp := special.get_slice("_", 0)
	var to: Vector3 = player.global_position - global_position
	to.y = 0.0
	if sp == "claw":
		if special == "claw":
			_claw_tick(player, to, delta)
		else:
			_apply_velocity(Vector3.ZERO, delta)
			if special_t <= 0.0:
				_cancel_special()
		return
	if sp == "flip":
		_flip_tick(delta)
		return
	var d: Dictionary = SPECIALS[sp]
	match special:
		"lunge_windup", "leap_windup":
			_apply_velocity(Vector3.ZERO, delta)
			if special_t <= 0.0:
				special = sp
				special_t = (special_from.distance_to(special_to) / float(d.speed)) if sp == "lunge" else float(d.air)
				special_from = global_position
				tell_total = 0.0
				if anim != null:
					if sp == "lunge":
						if anim.has_animation("lunge"):
							# the rest of the lunge clip, its strike on contact
							var rate := 1.0
							if anim_state == "lunge":
								rate = maxf(LUNGE_STRIKE - anim.current_animation_position, 0.05) / maxf(special_t, 0.05)
							_play("lunge", 0.04, rate)
						else:
							_play("sprint", 0.05, 1.7)
					else:
						# the pounce from take-off to the landing frame, timed to the flight
						var from := anim.current_animation_position if anim_state == "jump" else POUNCE_TAKEOFF
						_play("jump", 0.04, maxf(POUNCE_LAND - from, 0.1) / float(d.air), from)
				if sp == "leap":
					telegraph = HFx.soft_ground_cue(main, special_to, float(d.radius) * 0.85, float(d.air))
		"lunge":
			_apply_velocity(strike_dir * float(d.speed), delta)
			# the first contact strikes: Sol close and in front of the dash
			if not special_hit and to.length() < 1.3 and (to.length() < 0.5 or strike_dir.dot(to.normalized()) > 0.2):
				special_hit = true
				player.take_damage(damage * float(d.dmg), self) # a dash through it is a perfect dodge
				special_t = 0.0
			if special_t <= 0.0:
				if not special_hit and to.length() < 4.0 and player.dashed_recently(0.4):
					main.perfect_dodge() # he dashed out of the lunge's line
				_recover(0.45)
		"leap":
			var k := clampf(1.0 - special_t / float(d.air), 0.0, 1.0)
			var want := special_from.lerp(special_to, k) + Vector3.UP * 4.0 * float(d.height) * k * (1.0 - k)
			velocity = (want - global_position) / maxf(delta, 0.001)
			move_and_slide()
			if special_t <= 0.0:
				_slam(player, d)
				_recover(0.55)
		"lunge_back", "leap_back":
			_apply_velocity(-strike_dir * BACKSTEP_SPEED, delta)
			if special_t <= 0.0:
				special = ""
				var dist := to.length()
				_start_special(sp, player, to if dist > 0.01 else strike_dir, maxf(dist, 0.01))
		_: # recover: the follow-through, then back to the fight
			_apply_velocity(Vector3.ZERO, delta)
			if special_t <= 0.0:
				_cancel_special()


## The claw string: tell into rake 1, rake 2 at 1x, re-aiming a little between them, a step in.
func _claw_tick(player, to: Vector3, delta: float) -> void:
	var hits: Array = CLAW.hits
	if special_t > 0.0:
		# the tell into the first rake (the clip runs on the curve); parryable in its last beat
		windup_t = special_t if special_t <= PARRY_LEAD else 0.0
		_apply_velocity(Vector3.ZERO, delta)
		return
	if clip_t < float(hits[0]):
		clip_t = float(hits[0]) # the tell just ended on the first rake's strike frame
		tell_total = 0.0
	else:
		clip_t += delta
	if anim != null and anim_state == "claw_combo":
		anim.speed_scale = 1.0
	var nxt := claw_hit
	if nxt < hits.size():
		var until: float = float(hits[nxt]) - clip_t
		windup_t = until if until > 0.0 and until <= PARRY_LEAD else 0.0
		if nxt > 0 and until > PARRY_LEAD and to.length() > 0.1:
			strike_dir = strike_dir.slerp(to.normalized(), minf(4.0 * delta, 1.0)) # tracks between rakes
		if until <= 0.0:
			claw_hit += 1
			windup_t = 0.0
			_claw_rake(player, to)
			if nxt + 1 < hits.size():
				_later_hiss(maxf(float(hits[nxt + 1]) - clip_t - CUE_LEAD, 0.0))
	var step: float = float(CLAW.advance) / float(CLAW.end)
	_apply_velocity(strike_dir * step if clip_t < float(hits[-1]) and to.length() > 1.1 else Vector3.ZERO, delta)
	if clip_t >= float(CLAW.end):
		windup_t = 0.0
		special = "claw_recover"
		special_t = 0.2
		anim_state = ""


## The second rake is called by a short hiss, not a glint.
func _later_hiss(delay: float) -> void:
	get_tree().create_timer(delay, false).timeout.connect(func():
		if not dead and special == "claw":
			var a := get_node_or_null("/root/Audio")
			if a != null:
				Face.follow(self, a.play_at("vamp_hiss", global_position, -6.0, 0.15), "hiss"))


func _claw_rake(player, to: Vector3) -> void:
	var dist := to.length()
	var reach: float = attack_range + float(CLAW.reach)
	var a := get_node_or_null("/root/Audio")
	if a != null:
		a.play_at("claw_swipe", global_position + strike_dir, -3.0)
	if dist < reach and (dist < 0.6 or strike_dir.dot(to / dist) > 0.4):
		player.take_damage(damage * float(CLAW.dmg), self) # a parry inside the window turns it aside
	elif dist < reach + 3.0 and player.dashed_recently():
		main.perfect_dodge()


## The backflip: carried back along the clip's airborne stretch, untouchable in its i-frames; the
## lunge comes ready for the landing.
func _flip_tick(delta: float) -> void:
	clip_t += delta * float(FLIP.speed)
	var air: Array = FLIP.air
	var v := Vector3.ZERO
	if clip_t >= float(air[0]) and clip_t <= float(air[1]):
		var span: float = (float(air[1]) - float(air[0])) / float(FLIP.speed)
		v = -strike_dir * float(FLIP.dist) / span
	_apply_velocity(v, delta)
	if special_t <= 0.0:
		_cancel_special()
		special_cd = minf(special_cd, 0.25) # the lunge punishes the whiffed charge
		attack_cd = minf(attack_cd, 0.2)


func _recover(t: float) -> void:
	var sp := special.get_slice("_", 0)
	special = sp + "_recover"
	special_t = t
	tell_total = 0.0
	if telegraph != null and is_instance_valid(telegraph):
		telegraph.queue_free()
	telegraph = null
	if anim == null:
		return
	if sp == "lunge" and anim.has_animation("lunge"):
		_play("lunge", 0.05, 1.4, LUNGE_STRIKE) # the lunge's own follow-through
	elif sp == "leap" and anim_state == "jump":
		_play("jump", 0.04, 1.5, POUNCE_LAND) # the pounce's landing
	else:
		_play("attack", 0.06, 1.5, maxf(strike_time - 0.12, 0.0)) # the swipe's follow-through


## The leap lands: a ring on the ground, damage inside it, a shake for Sol nearby.
func _slam(player, d: Dictionary) -> void:
	HFx.shockwave(main, global_position, float(d.radius), d.color, 0.4)
	var to: Vector3 = player.global_position - global_position
	var flat := Vector2(to.x, to.z).length()
	if flat < float(d.radius) and to.y < 1.4:
		player.take_damage(damage * float(d.dmg), self)
	elif flat < float(d.radius) + 2.5 and player.dashed_recently(0.4):
		main.perfect_dodge()
	if flat < 9.0:
		player.shake = maxf(player.shake, 0.22)
		main.rumble(0.3, 0.5, 0.15)
	Audio.play_at("wolf_growl", global_position, 2.0) # AUDIO HOOK


# ---------------------------------------------------------------- health bar
## A thin bar over an engaged enemy: pale while he fights, red at or below STAGGER_FRAC (the next
## heavy hit staggers him: bite or execute), pulsing while staggered.
func _update_bar(player) -> void:
	if dead:
		if hp_bar != null:
			hp_bar.visible = false
		return
	if player != null and not player.dead and speed > 0.0:
		if windup_t > 0.0 or main.attack_tokens.has(self) or global_position.distance_squared_to(player.global_position) < 64.0:
			engaged_t = maxf(engaged_t, 2.5)
	var show := engaged_t > 0.0 or staggered
	var cam := get_viewport().get_camera_3d()
	if cam != null and cam.global_position.distance_squared_to(global_position) < 2.25: # (1.5 m: the over-the-shoulder lens sits closer)
		show = false # right at the lens it would cover the screen (the bar draws over everything)
	if not show:
		if hp_bar != null:
			hp_bar.visible = false
		return
	if hp_bar == null:
		_build_bar()
	hp_bar.visible = true
	var frac := clampf(hp / maxf(max_hp, 1.0), 0.0, 1.0)
	var low := frac <= STAGGER_FRAC + 0.001 or staggered
	var col := Color(0.86, 0.82, 0.78)
	if low:
		col = Color(0.95, 0.06, 0.05)
		if staggered:
			col = col.lerp(Color(1.0, 0.55, 0.45), 0.5 + 0.5 * sin(phase * 2.0))
	hp_bar_mat.set_shader_parameter("frac", frac)
	hp_bar_mat.set_shader_parameter("fill_col", col)
	var h := 2.95 if model_name == "werewolf" else 2.2
	var s := visual.scale.y
	if model != null:
		s *= model.scale.y
	hp_bar.position.y = h * s + 0.12


func _build_bar() -> void:
	if _bar_shader == null:
		_bar_shader = Shader.new()
		_bar_shader.code = BAR_SHADER
		_bar_mesh = QuadMesh.new()
		_bar_mesh.size = BAR_SIZE
	hp_bar_mat = ShaderMaterial.new()
	hp_bar_mat.shader = _bar_shader
	hp_bar_mat.render_priority = 2
	hp_bar = MeshInstance3D.new()
	hp_bar.name = "HealthBar"
	hp_bar.mesh = _bar_mesh
	hp_bar.material_override = hp_bar_mat
	hp_bar.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	hp_bar.extra_cull_margin = 1.0
	add_child(hp_bar)


# ---------------------------------------------------------------- the execution (player.gd _finisher)
## Sol starts Sword Judgment on this (staggered) enemy: face him, reel slowly on the wind-up, flinch
## again halfway in, then execution_death() on the strike frame.
func execution_victim(by: Node3D, strike_delay: float) -> void:
	if dead:
		return
	_cancel_special()
	exec_t = strike_delay + 0.6
	knockback = Vector3.ZERO
	var to := by.global_position - global_position
	if Vector2(to.x, to.z).length() > 0.01:
		visual.rotation.y = atan2(to.x, to.z)
	if anim != null:
		_play("hit", 0.06, 0.5, 0.0)
		anim_state = "executed"
	var tw := create_tween()
	tw.tween_interval(strike_delay * 0.5)
	tw.tween_callback(func():
		if dead or anim == null:
			return
		_play("hit", 0.05, 0.9, 0.12)
		anim_state = "executed"
		flash_t = RIM_TIME)


## The killing cut: thrown back along Sol's swing with a blood burst (the death clip is already playing).
func execution_death(fwd: Vector3) -> void:
	exec_t = 0.0
	var dir := Vector3(fwd.x, 0, fwd.z).normalized()
	var tw := create_tween()
	tw.tween_property(self, "global_position", global_position + dir * 1.3, 0.35).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	HFx.puff(main, global_position + Vector3(0, 1.2, 0) + dir * 0.2, Color(0.55, 0.0, 0.03), 18, 0.2, 3.5)


## Path along the navmesh; straight in when close.
## Turn the body to `yaw`. (Tried in the smoother-gameplay round: capping a standing turn and pivoting it on
## the planted foot; measured, it slipped more than the plain quick turn, so the turn stays as it was.)
func _face(yaw: float, delta: float, _planted: bool, rate := 10.0) -> void:
	visual.rotation.y = lerp_angle(visual.rotation.y, yaw, minf(rate * delta, 1.0))


## FIGHT LAG: the shared per-physics-frame path query budget (see _chase).
static func _path_budget_ok() -> bool:
	var f := Engine.get_physics_frames()
	if f != _pq_frame:
		_pq_frame = f
		_pq_used = 0
	if _pq_used >= PATH_BUDGET:
		return false
	_pq_used += 1
	return true


func _chase(goal: Vector3, to: Vector3, dist: float, delta: float) -> Vector3:
	if dist < 3.0 or agent == null:
		return to / dist * speed
	# PERF (lag round): Godot 4.3's navmesh A* is quadratic in the polygons it opens, and the city's
	# navmesh has ~15k. A path to a goal it can't reach (Sol down in Sanguine, its den or the crypt,
	# which the street's mesh doesn't join) opens all of them: 110-160 ms per query natively, several
	# hundred ms on the web, every repath, for every chaser left on the street. That was the club's
	# lag. A chaser on the other side of the street level waits up top (or walks straight at him when
	# he's just down the stair), and a far chaser paths to a waypoint at most PATH_REACH metres
	# towards him, so the search stays local (a long city path cost 160 ms too).
	var sol_down := goal.y < -1.0
	if sol_down != (global_position.y < -1.0):
		return to / dist * speed if dist < 6.0 else Vector3.ZERO
	repath_t -= delta
	if repath_t <= 0.0:
		# PERF: path queries staggered (random phase) and rarer for a far chaser
		repath_t = (0.25 if dist < 20.0 else 0.6) + randf() * 0.08
		var step: Vector3 = goal - global_position
		var tgt: Vector3 = global_position + step.limit_length(PATH_REACH) if step.length() > PATH_REACH else goal
		# FIGHT LAG: every path query costs ~0.6 ms natively however short (Godot 4.3 finds the start
		# and end polygons by scanning all ~15k of the city's), several ms on a phone, and a pack
		# closing in repathed 4x a second each, several landing on one frame. Now a goal that has
		# barely moved keeps the path it has, and the street's chasers share a budget of
		# PATH_BUDGET queries a physics frame (the rest try again on the next one).
		var moved := tgt.distance_to(agent.target_position)
		if moved < REPATH_MOVE and not agent.is_navigation_finished():
			pass
		elif _path_budget_ok():
			agent.target_position = tgt
			path_queries += 1
		else:
			repath_t = 0.0
	var nxt := agent.get_next_path_position() - global_position
	nxt.y = 0.0
	if nxt.length() < 0.05:
		return to / dist * speed if agent.is_navigation_finished() else Vector3.ZERO
	return nxt.normalized() * speed


func _circle(to: Vector3, dist: float) -> Vector3:
	var radial := to / maxf(dist, 0.01)
	var tangent := Vector3(-radial.z, 0.0, radial.x) * orbit_sign
	var err := clampf(dist - 3.8, -1.0, 1.0)
	return (tangent + radial * err * 1.5).normalized() * speed * 0.45


func _resolve_strike(player) -> void:
	main.release_attack_token(self)
	_anim_strike()
	var to: Vector3 = player.global_position - global_position
	to.y = 0.0
	var dist := to.length()
	var in_arc := dist < attack_range + 0.7 and (dist < 0.6 or strike_dir.dot(to / dist) > 0.5)
	if in_arc:
		player.take_damage(damage, self) # a dash in progress counts as a perfect dodge there
	elif dist < attack_range + 4.0 and player.dashed_recently():
		main.perfect_dodge() # he dashed out of a strike that was coming


func _move(hvel: Vector3, delta: float) -> void:
	var desired := hvel
	avoid_frames += 1
	if agent != null and avoid_frames <= 2:
		agent.velocity = desired # steering comes back through _on_safe_velocity
		return
	if agent != null:
		agent.velocity = desired # (re)start the avoidance callbacks
	_apply_velocity(desired, delta)


func _on_safe_velocity(safe: Vector3) -> void:
	avoid_frames = 0
	if dead:
		return
	_apply_velocity(safe, get_physics_process_delta_time())


func _apply_velocity(hvel: Vector3, delta: float) -> void:
	# PHONE FPS 4b: the shoves move him by their mean speed over the tick (not the tick's start speed),
	# so a hit carries him the same ~8 cm at Mobile mode's 30 Hz as at 60 (it was ~15 cm at 30 Hz, ~11 at 60)
	var kb0 := knockback
	var hp0 := hit_push
	knockback = knockback.move_toward(Vector3.ZERO, 25.0 * delta)
	hit_push = hit_push.move_toward(Vector3.ZERO, HIT_PUSH_DECEL * delta)
	hvel += _mean_v(kb0, knockback, 25.0, delta) + _mean_v(hp0, hit_push, HIT_PUSH_DECEL, delta)
	velocity.x = hvel.x
	velocity.z = hvel.z
	move_and_slide()


## The mean velocity over a tick of a shove decaying from `v0` to `v1` at `decel` m/s^2 (it may stop
## part-way through the tick).
static func _mean_v(v0: Vector3, v1: Vector3, decel: float, delta: float) -> Vector3:
	if v0 == Vector3.ZERO:
		return v0
	if v1 != Vector3.ZERO or delta <= 0.0:
		return (v0 + v1) * 0.5
	return v0 * (v0.length() / (2.0 * decel * delta)) # stopped in the tick: v0^2 / 2a of travel


func _animate(delta: float, spd: float) -> void:
	phase += delta * (4.0 + spd * 1.2)
	var lean := 0.0
	if anim != null: # the clips carry the bob and most of the body language
		visual.position.y = 0.0
		if down_phase == "stumble":
			lean = -0.32 # rocked back off the boot
		elif staggered:
			lean = 0.2
		elif windup_t > 0.0:
			lean = -0.1
		elif transformed:
			lean = 0.12
		# burning: a shiver on top of whatever clip is playing
		visual.rotation.z = (sin(phase * 9.0) * 0.035) if burning else 0.0
	else:
		visual.position.y = absf(sin(phase)) * 0.06 * clampf(spd / 5.0, 0.0, 1.0)
		if down_phase == "stumble":
			lean = -0.32
		elif down_phase in ["fall", "down"]:
			lean = -1.45 # the primitive body: a tweened fall flat on its back
		elif staggered:
			lean = 0.55
		elif windup_t > 0.0:
			lean = -0.25 # rear back before the strike
		elif transformed:
			lean = 0.3
	visual.rotation.x = lerpf(visual.rotation.x, lean, 10.0 * delta) + recoil.x * minf(60.0 * delta, 1.0)
	if not burning:
		visual.rotation.z = recoil.y
	var rim := clampf(flash_t / RIM_TIME, 0.0, 1.0)
	if flash_t > 0.0 and Engine.physics_ticks_per_second < 60:
		# MOBILE MODE (30 Hz): read at the middle of the tick it is drawn for, so the 60 ms pulse
		# opens bright (~0.7, as at 60 Hz) instead of at the tick's end (0.45, its first frame lost)
		rim = clampf((flash_t + 0.5 * get_physics_process_delta_time()) / RIM_TIME, 0.0, 1.0) # (not delta: 0 in the hit-stop)
	if rim > 0.0 and _soft_flash:
		rim *= 0.45 # settings: reduced flashing
	if transform_t <= 0.0:
		var c := body_color
		if burning:
			c = c.lerp(Color(1.0, 0.35, 0.05), 0.5 + 0.5 * sin(phase * 3.0))
		if rim > 0.0:
			c = c.lerp(HIT_RIM, rim * 0.12) # primitive bodies only: a faint warm push (the rim is the read)
		body_mat.albedo_color = c
	if model != null:
		var o := Color(1, 1, 1, 0)
		if transform_t > 0.0: # the change: dark fur colour washing off
			o = Color(body_color.r, body_color.g, body_color.b, clampf(transform_t, 0.0, 1.0) * 0.7)
		if burning:
			o = Color(1.0, 0.35, 0.05, 0.4 + 0.3 * sin(phase * 3.0))
		_set_overlay(o, rim)
		if anim != null:
			_anim_update(delta, spd)
		else:
			_pose(delta, spd)
	eye_mat.emission_energy_multiplier = (9.0 if (windup_t > 0.0 or special.ends_with("_windup")) else 5.0) if (kind == VAMPIRE or transformed) else 0.0
	if staggered:
		marker.position.y = 2.7 + sin(phase * 0.6) * 0.12


## The directional stagger: a kick of the whole body away from the blade that springs back (~0.25 s).
func _recoil_tick(delta: float) -> void:
	if recoil == Vector2.ZERO and recoil_v == Vector2.ZERO:
		return
	recoil_v += (-recoil * 260.0 - recoil_v * 22.0) * delta
	recoil += recoil_v * delta
	if recoil.length() < 0.002 and recoil_v.length() < 0.02:
		recoil = Vector2.ZERO
		recoil_v = Vector2.ZERO


func _hit_feedback(amount: float, dir: Vector3) -> void:
	flash_t = RIM_TIME
	_soft_flash = bool(HFx.opt("reduce_flashing", false))
	hitstop_t = HITSTOP
	var d := Vector3(dir.x, 0, dir.z)
	if d.length() < 0.01:
		d = -Vector3(sin(visual.rotation.y), 0, cos(visual.rotation.y))
	d = d.normalized()
	var local := visual.global_transform.basis.inverse() * d
	var k := clampf(amount / 20.0, 0.5, 1.4)
	recoil_v += Vector2(local.z, -local.x) * 5.5 * k
	var h := 2.0 if model_name == "werewolf" else 1.25
	HFx.blood_spray(main, global_position + Vector3(0, h, 0) - d * 0.15, d, 12 if amount < 25.0 else 18, k)
	Vfx.enemy_hit(main, global_position + Vector3(0, h, 0), d, amount) # VFX: slash arc on the hit side, mist, splat


func take_hit(amount: float, dir: Vector3) -> void:
	if dead or evading():
		return
	if downed:
		# on the ground: the blow lands for DOWN_BONUS x, and he stays down a touch longer
		hp -= amount * DOWN_BONUS
		_hit_feedback(amount * DOWN_BONUS, dir)
		engaged_t = 5.0
		if hp <= 0.0:
			_die(false)
			return
		if down_phase == "down":
			down_t = minf(down_t + 0.15, KNOCK_DOWN)
		return
	if staggered:
		_die(false)
		return
	hp -= amount
	_hit_feedback(amount, dir)
	Face.react(self, "pain") # the blow lands on his face too
	Audio.on_enemy_hurt(self) # AUDIO HOOK: a grunt or a snarl under the blow
	windup_t = 0.0
	engaged_t = 5.0
	if special != "":
		_cancel_special() # a hit breaks the lunge / leap
	main.release_attack_token(self)
	hit_push = Vector3(dir.x, 0.0, dir.z).normalized() * (HIT_PUSH if kind == VAMPIRE and not transformed else HIT_PUSH * 0.7)
	if hp <= max_hp * STAGGER_FRAC:
		staggered = true
		stagger_t = 3.0
		marker.visible = true
		hp = maxf(hp, 1.0)
	_anim_hit()


## Knocked back by a kick (`dir`: away from Sol). hard: off his feet (fall, down, get up); else a
## stumble that keeps him standing. A staggered enemy (the bite window) only reels as before.
func knock_down(dir: Vector3, hard := true) -> void:
	if dead or staggered or exec_t > 0.0 or transform_t > 0.0 or downed:
		return
	if special != "":
		_cancel_special()
	windup_t = 0.0
	tell_t = 0.0
	cue_t = -1.0
	main.release_attack_token(self)
	var d := Vector3(dir.x, 0.0, dir.z)
	down_dir = d.normalized() if d.length() > 0.01 else -Vector3(sin(visual.rotation.y), 0, cos(visual.rotation.y))
	downed = hard
	down_phase = "stumble"
	down_t = KNOCK_STUMBLE if hard else KNOCK_LIGHT
	if hard:
		knockdowns += 1
	if anim != null:
		_play("hit", 0.05, 1.5 if hard else 1.3, 0.0)
		anim_state = "knock"
	attack_cd = maxf(attack_cd, 0.6)


func _knock_clip() -> Array:
	return KNOCK_CLIP.get(model_name, KNOCK_CLIP.civilian)


func _down_tick(delta: float) -> void:
	down_t -= delta
	var kc := _knock_clip()
	var has_death: bool = anim != null and anim.has_animation("death")
	match down_phase:
		"stumble":
			if down_t <= 0.0:
				if not downed:
					down_phase = ""
					anim_state = "" # locomotion picks up again
					return
				down_phase = "fall"
				down_t = (float(kc[1]) - float(kc[0])) / KNOCK_FALL_SPEED
				if has_death:
					_play("death", 0.12, KNOCK_FALL_SPEED, float(kc[0]))
					anim_state = "knock"
				if kc[2]: # this rig's death fall goes forward: the kick spins him round to go down away from Sol
					_down_yaw = atan2(down_dir.x, down_dir.z)
				else:
					_down_yaw = atan2(-down_dir.x, -down_dir.z)
		"fall":
			visual.rotation.y = lerp_angle(visual.rotation.y, _down_yaw, minf(14.0 * delta, 1.0))
			if down_t <= 0.0:
				down_phase = "down"
				down_t = KNOCK_DOWN
				if has_death:
					anim.speed_scale = 0.0 # flat on the street
				HFx.puff(main, global_position + Vector3(0, 0.15, 0) + down_dir * 0.5, Color(0.32, 0.29, 0.26), 10, 0.22, 1.6) # dust off the street
				Audio.play_at("kick_impact", global_position, -8.0, 0.15) # AUDIO HOOK: the body hits the ground
		"down":
			if down_t <= 0.0:
				down_phase = "rise"
				down_t = (float(kc[1]) - float(kc[0])) / KNOCK_RISE_SPEED
				if has_death:
					anim.speed_scale = -KNOCK_RISE_SPEED # the fall, backward: he pushes himself up
		"rise":
			if down_t <= 0.0:
				downed = false
				down_phase = ""
				anim_state = ""
				anim_lock_t = 0.0
				attack_cd = maxf(attack_cd, 0.5)
				if hp <= max_hp * STAGGER_FRAC: # up, but reeling: the bite window
					staggered = true
					stagger_t = 3.0
					marker.visible = true


## VFX: a wounded enemy (under half health, or reeling in the bite window) leaves a trail of drops:
## one every ~0.45 m walked, or now and then standing.
var _drip_t := 0.0
var _drip_at := Vector3.INF
func _drip_tick(delta: float) -> void:
	if hp > max_hp * 0.5 and stagger_t <= 0.0:
		return
	_drip_t -= delta
	var moved := global_position.distance_to(_drip_at) if _drip_at != Vector3.INF else 1.0
	if moved > 0.45 or _drip_t <= 0.0:
		_drip_t = randf_range(0.9, 1.6)
		_drip_at = global_position
		Vfx.blood_drip(main, global_position)


## Called when the Daywalker bites. Returns blood type: 0 human, 1 vampire, 2 wolf.
func drain() -> int:
	var blood := 1 if kind == VAMPIRE else (2 if transformed else 0)
	var from_sol: Vector3 = global_position - main.player.global_position if main != null and main.player != null else Vector3.FORWARD
	Vfx.bite_blood(main, global_position + Vector3(0, 1.5, 0), global_position, from_sol) # VFX: blood off the throat, spatter, drops
	_die(true)
	return blood


func _die(_drained: bool) -> void:
	if dead:
		return
	dead = true
	var was_down := downed
	downed = false
	down_phase = ""
	marker.visible = false
	if hp_bar != null:
		hp_bar.visible = false
	if special != "":
		_cancel_special()
	main.release_attack_token(self)
	if agent != null:
		agent.avoidance_enabled = false
	collision_layer = 0
	collision_mask = 0
	main.on_enemy_killed(self, _drained)
	Face.react(self, "death") # the jaw goes slack and stays
	# VFX: a pool spreads out from under the body (a vampire's ash death bleeds less)
	Vfx.blood_pool(main, global_position, 1.1 if kind == VAMPIRE else 1.7)
	Audio.on_enemy_died(self) # AUDIO HOOK
	var tw := create_tween()
	if anim != null:
		visual.rotation.z = 0.0
		_play("death", 0.1, 2.0 if kind == VAMPIRE else 1.25, float(_knock_clip()[1]) if was_down else 0.0) # killed on the ground: he stays down
	if body_mesh != null:
		body_mesh.material_overlay = null
	if kind == VAMPIRE:
		if anim != null: # crumple into the fall while greying, then collapse to ash
			_ash_overlay()
			tw.tween_property(overlay_mat, "shader_parameter/albedo", Color(0.3, 0.3, 0.3, 0.92), 0.7)
		elif model != null: # turn to ash: grey, shaded overlay
			_ash_overlay()
			tw.tween_property(overlay_mat, "shader_parameter/albedo", Color(0.3, 0.3, 0.3, 0.92), 0.25)
			tw.parallel()
		tw.tween_property(body_mat, "albedo_color", Color(0.25, 0.25, 0.25), 0.25)
		tw.parallel().tween_property(skin_mat, "albedo_color", Color(0.3, 0.3, 0.3), 0.25)
		tw.tween_property(visual, "scale", Vector3(1.4, 0.02, 1.4), 0.45)
	else:
		_set_overlay(Color(1, 1, 1, 0))
		if anim != null: # the clip does the fall; lie there, then sink away
			tw.tween_interval(3.0)
		else:
			tw.tween_property(visual, "rotation:x", -1.5, 0.45).set_ease(Tween.EASE_IN)
			tw.tween_interval(1.2)
		tw.tween_property(visual, "scale", Vector3.ZERO, 0.4)
	tw.tween_callback(queue_free)



## The vampire's ash death: a shaded grey overlay faded in by _die's tween.
func _ash_overlay() -> void:
	if body_mesh == null:
		return
	overlay_mat.set_shader_parameter("albedo", Color(0.3, 0.3, 0.3, 0.05))
	body_mesh.material_overlay = overlay_mat
