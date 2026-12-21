class_name BossBase
extends CharacterBody3D
## Shared body and brain for Hunt bosses (night bosses and field-boss landmarks).
## The bodies are the auto-rigged enemy models (*_anim.scn, tools/build_enemy_anims.gd) driven
## by real mocap clips: the street enemies' set (idle / run / sprint / attack / hit / death /
## jump) plus a boss-only library of the hero's heavier sword moves, retargeted onto the same
## skeletons (<body>_boss_clips.res: heavy, thrust, judgment, quick, stance, combo; built with
## BOSS_CLIPS=1). Each boss is set apart by scale, a fresnel aura, glowing veins (an overlay
## shader) and a silhouette piece of its own (a cape, a mane, spikes, a fused rider).
## Speaks enemy.gd's public API (kind, transformed, staggered, dead, max_hp, hp, take_hit,
## drain), so the player's blade, the Vows and loot treat it like any other enemy.
##
## Round 5 (Group K): a staged entrance on the cutscene helper (boss_entrance.gd) before the fight,
## the aura shell and the coloured light only during that entrance and the enrage beat (critic R4
## C2), veins only once enraged, a delayed swing per boss (a long held wind-up that punishes a panic
## roll; `delay` on a swipe), and a guard stance (`guard`) that blocks the blade and ripostes, broken
## by a kick (the Knight).
##
## Attacks are data: {type, windup, ...}. Every attack telegraphs (a wind-up clip timed so its
## strike frame lands on the hit, and a red ground marker), commits its aim, and can be dashed
## through (perfect dodge) or outrun.
##   swipe  {range, arc, dmg}            slam  {radius, dmg, leap (s), self?}
##   dash   {length, dmg, chain}          bolts {count, spread, dmg, ring?}
##   howl   {summon: [kind...]}           blink {then: attack}
##   any melee swipe may carry delay (s): the wind-up freezes near its peak for that long
##   guard  {dur, riposte: attack}        blocks blade hits, ripostes; a kick breaks it

const U = preload("res://scripts/util.gd")
const Stride = preload("res://scripts/stride.gd") # ENEMY STRIDE: per-rig clip paces, the loop-seam fix
const EnemyPose = preload("res://scripts/enemy_pose.gd") # the head look (pacing round Sol)
const HFx = preload("res://scripts/hunt/hunt_fx.gd")
const Vfx = preload("res://scripts/vfx_kit.gd")
const ANIM_PATHS := {
	"vampire": "res://assets/characters/vampire/vampire_anim.scn",
	"werewolf": "res://assets/characters/werewolf/werewolf_anim.scn",
	"civilian": "res://assets/characters/civilian/civilian_anim.scn",
	# bodies of their own (asset round 3, tools/build_r3_anims.gd)
	"marcus": "res://assets/characters/marcus/marcus_anim.scn",
	"abomination": "res://assets/characters/abomination/abomination_anim.scn",
}
const BOSS_CLIPS := {
	"vampire": "res://assets/characters/vampire/vampire_boss_clips.res",
	"werewolf": "res://assets/characters/werewolf/werewolf_boss_clips.res",
	"marcus": "res://assets/characters/marcus/marcus_boss_clips.res",
	"abomination": "res://assets/characters/abomination/abomination_boss_clips.res",
}
const GRAVITY := 24.0
## Wind-up clip per attack type: [clip, follow-through seconds after the strike].
const WINDUP_CLIP := {
	"swipe": ["attack", 0.45], "slam": ["boss/heavy", 0.6], "dash": ["boss/thrust", 0.5],
	"bolts": ["boss/judgment", 0.55], "howl": ["boss/stance", 0.4],
}

## Overlay on every boss body: the flash / enrage / death tint, plus glowing veins that crawl
## over the skin (unshaded, so they read as light at night), pulsing.
const OVERLAY_SHADER := """
shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, cull_back, shadows_disabled, fog_disabled;
uniform vec4 tint : source_color = vec4(0.0);
uniform vec4 vein_color : source_color = vec4(1.0, 0.1, 0.1, 1.0);
uniform float vein_amount = 0.0;
uniform float vein_scale = 6.0;
uniform float vein_width = 0.05;
uniform float rim = 0.0; // VFX round: the hit read is a fresnel rim pulse, not a white body
uniform vec4 rim_color : source_color = vec4(1.0, 0.45, 0.3, 1.0);
varying vec3 lp;
float h3(vec3 p) { return fract(sin(dot(p, vec3(127.1, 311.7, 74.7))) * 43758.5453); }
float vnoise(vec3 p) {
	vec3 i = floor(p); vec3 f = fract(p); f = f * f * (3.0 - 2.0 * f);
	return mix(mix(mix(h3(i), h3(i + vec3(1,0,0)), f.x), mix(h3(i + vec3(0,1,0)), h3(i + vec3(1,1,0)), f.x), f.y),
		mix(mix(h3(i + vec3(0,0,1)), h3(i + vec3(1,0,1)), f.x), mix(h3(i + vec3(0,1,1)), h3(i + vec3(1,1,1)), f.x), f.y), f.z);
}
void vertex() { lp = VERTEX; }
void fragment() {
	vec3 p = lp * vein_scale;
	float n = (vnoise(p) + 0.5 * vnoise(p * 2.13 + 7.31)) / 1.5;
	float ridge = abs(n - 0.5);
	float v = (1.0 - smoothstep(vein_width * 0.35, vein_width, ridge)) * vein_amount;
	v *= 0.65 + 0.35 * sin(TIME * 3.0 + lp.y * 5.0);
	float rr = clamp(pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 3.0) * rim * 1.5, 0.0, 0.6);
	float a = clamp(tint.a + v + rr, 0.0, 1.0);
	vec3 base = mix(tint.rgb, vein_color.rgb * 1.5, clamp(v / max(tint.a + v, 0.001), 0.0, 1.0));
	ALBEDO = mix(base, rim_color.rgb, clamp(rr / max(a, 0.001), 0.0, 1.0));
	ALPHA = a;
}
"""

signal died(boss)

var voice := "" # the dialogue speaker whose lines move this boss's jaw (face_anim.gd)
var main
var director
# --- enemy.gd-compatible surface
var kind := 1
var transformed := true
var staggered := false
var dead := false
var max_hp := 1000.0
var hp := 1000.0
# --- boss
var boss_name := "BOSS"
var boss_title := ""
var boss_id := ""
var aura_color := Color(1.0, 0.1, 0.1)
var vein_color := Color(1.0, 0.1, 0.1)
var vein_amount := 0.8
var vein_scale := 6.0
var vein_width := 0.05
var body_radius := 0.9
var body_height := 3.0
var speed := 6.0
var keep_dist := 2.6
var windup_mult := 1.0
var dmg_mult := 1.0
var dormant := false
var home := Vector3.ZERO
var arena_center := Vector3.ZERO
var arena_radius := 0.0
var enraged := false
var is_field_boss := false
var intro_t := 0.0
## Owner's music rule: the hip-hop boss theme starts only once the fight is really on (Sol inside
## the arena / close to it after the intro, or a blow lands either way), never on a wake at range.
const FIGHT_RANGE := 10.0
var fighting := false
# --- round 5: the staged entrance and the aura beats
const BossEntrance = preload("res://scripts/hunt/bosses/boss_entrance.gd")
const AURA_ENRAGE_S := 3.0 # the aura flares for this long on the enrage beat, then goes
signal entrance_done # the entrance is over (played, skipped or not staged): Sol answers now (hunt_story)
var in_entrance := false # boss_entrance.gd is staging this boss: no brain, no damage, no music yet
var in_air := false # the entrance holds it in the air (a leap): no gravity
var entrance_line := "" # the voiced line of the entrance (data/dialogue.json)
var aura_t := 0.0 # > 0: the enrage beat's aura
var vein_full := 0.0 # the veins it shows once enraged (none before: critic R4 C2)
var light_rest := 0.35 # the coloured light's energy mid-fight (it washed the arena floor magenta)
# tests
var delayed_swings := 0 # delayed swings started
var guards := 0 # guard stances taken
var ripostes := 0 # ripostes out of the guard
var guard_breaks := 0 # guards broken by a kick

var visual: Node3D
var rigs: Array = [] # [{model, skel, bone, wolf, torso, anim, strikes}]
var overlay: ShaderMaterial
var base_overlay := Color(0, 0, 0, 0)
var aura: MeshInstance3D
var light: OmniLight3D
var state := "chase"
var state_t := 0.0
var atk := {}
var act := {}
var cooldown := 1.8
var facing := 0.0
var flash_t := 0.0
var _rim_last := -1.0
var invuln_t := 0.0
var anim_t := 0.0
var run_b := 0.0
var howl_b := 0.0
var crouch_b := 0.0
var anim_lock_t := 0.0 # a one-shot clip is playing; locomotion waits
var loco := "" # the locomotion clip playing
var bolts: Array = []
var hit_done := false
# ---- BOSS STRIDE (the owner hates sliding in fights): the street enemies' helpers (stride.gd), on
# the bosses' run in and their pacing round Sol. Only the drawn model sits between ticks; the body the
# blade, the telegraphs and the strikes measure from is the physics one, as ever. The foot pin holds
# only while he walks (never in a wind-up, a strike, a leap, a dash or the entrance).
const ACCEL := 26.0 # m/s2: he winds up to speed and turns onto a new path (it was instant)...
const DECEL := 40.0 # m/s2: ...and slows into his pacing; an attack still plants him at once
const PACE_SPEED := 0.25 # of his speed, pacing round Sol
const PACE_OUT := 0.8 # m past his ring before he runs in again (he flicked between the two at its edge)
const DRAW_SNAP := 2.0 # m a tick: more is a jump, not drawn through (a dash covers 1.1 m at 30 Hz)
var move_v := Vector3.ZERO # the eased ground velocity while he walks
var pacing := false
var between := Stride.Between.new()
var feet := Stride.Feet.new() # the main body's (the fused rider has none)
var pace := Stride.Pace.new()
var pose # enemy_pose.gd
var silhouette: Array = [] # [{node, kind}] silhouette pieces that sway with the body

static var _scene_cache := {}
static var _lib_cache := {}
static var _overlay_shader: Shader
static var _bolt_mesh: SphereMesh
static var _bolt_mat: StandardMaterial3D


# ---------------------------------------------------------------- subclass hooks
func _build() -> void:
	pass


func _choose_attack(_dist: float) -> Dictionary:
	return {"type": "swipe", "windup": 0.6, "range": 3.0, "dmg": 15.0, "recover": 0.6, "cd": 1.2}


func _on_half() -> void:
	pass


# ---------------------------------------------------------------- setup
## The bosses' shared overlay shader (the hit flash, the aura tint, the veins); prewarm.gd PhoneWarm
## compiles it on a street body (a shader compiles once per skinned / plain variant, whatever mesh).
static func overlay_shader() -> Shader:
	if _overlay_shader == null:
		_overlay_shader = Shader.new()
		_overlay_shader.code = OVERLAY_SHADER
	return _overlay_shader


func _ready() -> void:
	collision_layer = 4
	collision_mask = 1 | 2
	var col := CollisionShape3D.new()
	var cap := CapsuleShape3D.new()
	visual = Node3D.new()
	add_child(visual)
	overlay = ShaderMaterial.new()
	overlay.shader = overlay_shader()
	_build()
	vein_full = vein_amount
	vein_amount = 0.0 # veins only once enraged
	overlay.set_shader_parameter("vein_color", vein_color)
	overlay.set_shader_parameter("vein_amount", vein_amount)
	overlay.set_shader_parameter("vein_scale", vein_scale)
	overlay.set_shader_parameter("vein_width", vein_width)
	_set_tint(base_overlay)
	cap.radius = body_radius
	cap.height = maxf(body_height, body_radius * 2.0 + 0.1)
	col.shape = cap
	col.position.y = cap.height * 0.5
	add_child(col)
	hp = max_hp
	aura = HFx.aura(self, aura_color, body_radius * 3.2, body_height * 1.25, 1.0)
	light = OmniLight3D.new()
	light.light_color = aura_color
	light.light_energy = 1.6
	light.omni_range = 7.0
	light.shadow_enabled = false
	light.position = Vector3(0, body_height * 0.6, 0)
	add_child(light)
	_aura_tick(0.0)
	if main != null and main.player != null:
		var to: Vector3 = main.player.global_position - global_position
		facing = atan2(to.x, to.z)
		visual.rotation.y = facing
	if intro_t > 0.0:
		_arrive_pop()
	else:
		_play_all("idle", 0.0)


## The short arrival without a staged entrance (Options: Boss entrances Off, or already seen).
func _arrive_pop() -> void:
	visual.scale = Vector3.ONE * 0.2
	var tw := create_tween()
	tw.tween_property(visual, "scale", Vector3.ONE, 1.1).set_trans(Tween.TRANS_ELASTIC).set_ease(Tween.EASE_OUT)
	HFx.puff(main, global_position + Vector3(0, 1.2, 0), aura_color, 18, 0.28, 4.0)
	HFx.explosion(main, global_position, 9.0, aura_color, "dust", 1.1) # VFX: it lands
	_play_all("boss/stance", 0.0, 0.7)
	anim_lock_t = intro_t
	_sfx("boss_slam", global_position, -4.0) # AUDIO HOOK: the entrance lands


static func _model_scene(n: String) -> PackedScene:
	if not _scene_cache.has(n):
		var ps: PackedScene = null
		for path in [ANIM_PATHS.get(n, "")]:
			if path != "" and ResourceLoader.exists(path):
				ps = load(path) as PackedScene
				if ps != null:
					break
		_scene_cache[n] = ps
	return _scene_cache[n]


static func _boss_lib(n: String) -> AnimationLibrary:
	if not _lib_cache.has(n):
		var path: String = BOSS_CLIPS.get(n, "")
		_lib_cache[n] = load(path) as AnimationLibrary if path != "" and ResourceLoader.exists(path) else null
	return _lib_cache[n]


## Add one character body to `parent`, scaled, with the boss overlay, glowing eyes and its
## clips. Falls back to a primitive silhouette if the model can't load.
func add_rig(n: String, scale_: float, parent: Node3D = null, eye := Color(1, 0.1, 0.05), torso := false) -> Dictionary:
	if parent == null:
		parent = visual
	var ps := _model_scene(n)
	var inst: Node3D = ps.instantiate() as Node3D if ps != null else null
	var sk: Skeleton3D = inst.get_node_or_null("Skeleton") as Skeleton3D if inst != null else null
	var r := {"model": null, "skel": null, "bone": {}, "wolf": n == "werewolf", "torso": torso, "anim": null, "strikes": {}, "name": n}
	if sk == null:
		if inst != null:
			inst.free()
		var fb := Node3D.new()
		parent.add_child(fb)
		fb.scale = Vector3.ONE * scale_
		U.part(fb, U.capsule(0.35, 1.9), U.mat(Color(0.1, 0.05, 0.05), 0.7), Vector3(0, 0.95, 0))
		U.part(fb, U.sphere(0.22), U.mat(Color(0.2, 0.1, 0.1), 0.7), Vector3(0, 2.05, 0.05))
		r.model = fb
		rigs.append(r)
		return r
	inst.scale = Vector3.ONE * scale_
	parent.add_child(inst)
	r.model = inst
	r.skel = sk
	for i in sk.get_bone_count():
		r.bone[sk.get_bone_name(i)] = i
	for mi in inst.find_children("*", "MeshInstance3D", true, false):
		(mi as MeshInstance3D).material_overlay = overlay
	if n in ["vampire", "marcus", "civilian"] and not torso and parent == visual:
		# human-form bosses blink and move their jaw on their own lines (face_anim.gd); `voice` is the
		# dialogue speaker (velvet_fang.gd, blood_knight.gd)
		load("res://scripts/face_anim.gd").attach(inst, n, String(get("voice")) if get("voice") != null else "")
	var ap := inst.get_node_or_null("AnimationPlayer") as AnimationPlayer
	if ap != null:
		ap.callback_mode_process = AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_MANUAL
		ap.playback_default_blend_time = 0.15
		Stride.fix_loop_seams(ap) # (the street rigs' run / sprint froze a frame at each loop)
		var lib := _boss_lib(n)
		if lib != null and not ap.has_animation_library("boss"):
			ap.add_animation_library("boss", lib)
			var st: Dictionary = lib.get_meta("strike_times", {})
			for k in st:
				r.strikes["boss/" + k] = st[k]
		r.strikes["attack"] = inst.get_meta("strike_time", 0.9)
		r.anim = ap
	var head_bone: String = inst.get_meta("head_bone", "head")
	if r.bone.has(head_bone):
		var att := BoneAttachment3D.new()
		sk.add_child(att)
		att.bone_name = head_bone
		var head_rest: Vector3 = inst.get_meta("head_rest", Vector3(0, 1.5, 0))
		var er: float = inst.get_meta("eye_radius", 0.011) * 1.6
		var em := U.glow(eye, 8.0)
		for key in ["eye_l", "eye_r"]:
			var off: Vector3 = inst.get_meta(key + "_local") if inst.has_meta(key + "_local") else inst.get_meta(key, head_rest) - head_rest
			var e := U.part(att, U.sphere(er), em, off)
			e.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	rigs.append(r)
	if ap != null and rigs.size() == 1:
		feet.setup(sk)
		var ep = EnemyPose.new()
		if ep.setup(sk, n, randi()):
			pose = ep
	return r


## A node riding one of a rig's bones, its axes turned to the MODEL's (x right, y up, z forward),
## so silhouette pieces can be placed in plain model-space metres. Null if the bone is missing.
func bone_mount(r: Dictionary, bone_name: String) -> Node3D:
	if r.skel == null or not r.bone.has(bone_name):
		return null
	var sk: Skeleton3D = r.skel
	var att := BoneAttachment3D.new()
	att.bone_name = bone_name
	sk.add_child(att)
	var holder := Node3D.new()
	att.add_child(holder)
	holder.basis = sk.get_bone_global_rest(r.bone[bone_name]).basis.orthonormalized().inverse()
	return holder


## Glowing horn-like spikes on a bone mount, fanned along `dir` (model space).
func add_spikes(mount: Node3D, count: int, length: float, dir: Vector3, spread: float, mat: Material, radius := 0.05) -> void:
	if mount == null:
		return
	var cone := CylinderMesh.new()
	cone.top_radius = 0.0
	cone.bottom_radius = radius
	cone.height = length
	cone.radial_segments = 6
	cone.rings = 1
	for i in count:
		var k := (float(i) / maxf(count - 1, 1)) - 0.5 if count > 1 else 0.0
		var d := dir.normalized().rotated(Vector3.UP, k * spread).rotated(Vector3.RIGHT, 0.25 * sin(i * 2.3))
		var mi := MeshInstance3D.new()
		mi.mesh = cone
		mi.material_override = mat
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mount.add_child(mi)
		mi.position = Vector3(k * spread * 0.18, 0, 0) + d * length * 0.5
		mi.basis = Basis(Quaternion(Vector3.UP, d))


# ---------------------------------------------------------------- frame
func _physics_process(delta: float) -> void:
	if dead or in_entrance or rigs.is_empty():
		between.off(_body_model()) # (the entrance moves him itself, frame by frame)
	else:
		between.tick(global_position, visual.rotation.y)
	if dead:
		return
	_aura_tick(delta)
	if in_entrance:
		# boss_entrance.gd moves the body and plays its clips; the brain waits
		flash_t = 0.0
		visual.rotation.y = lerp_angle(visual.rotation.y, facing, 10.0 * delta)
		_sway(delta)
		return
	if not is_on_floor():
		velocity.y -= GRAVITY * delta
	else:
		velocity.y = -0.5
	flash_t = maxf(flash_t - delta, 0.0)
	invuln_t = maxf(invuln_t - delta, 0.0)
	_update_bolts(delta)
	var p = main.player
	var hv := Vector3.ZERO
	if not fighting and not dormant and not in_entrance and p != null and not p.dead and _sol_in_fight(p):
		_engage_fight()
	if intro_t > 0.0:
		intro_t -= delta
		howl_b = 1.0
	elif dormant:
		if p != null and not p.dead and (p.global_position.distance_to(global_position) < 15.0 or hp < max_hp):
			wake()
	elif p == null or p.dead:
		state = "chase"
	else:
		hv = _brain(delta, p)
	var walking := state == "chase" and hv != Vector3.ZERO
	if walking:
		move_v = move_v.move_toward(hv, (ACCEL if hv.length() > move_v.length() + 0.01 else DECEL) * delta)
		hv = move_v
	else:
		move_v = Vector3.ZERO # a wind-up plants him at once; a dash is its own speed
		pacing = false
	if state != "act" or not act.get("air", false):
		velocity.x = hv.x
		velocity.z = hv.z
		move_and_slide()
	_clamp_arena()
	pace.tick(global_position, delta)
	# on the move he faces the way he is going (pacing round Sol too: the run clip only runs forward,
	# so he ran sideways across the street); `facing`, what his strikes aim by, stays on Sol
	var on_path := walking and move_v.length() > 0.5
	visual.rotation.y = lerp_angle(visual.rotation.y, atan2(move_v.x, move_v.z) if on_path else facing, minf((16.0 if on_path else 10.0) * delta, 1.0))
	if pose != null:
		pose.want_look = walking
		pose.look_yaw = wrapf(facing - visual.rotation.y, -PI, PI)
	_animate(delta, pace.clip_speed(move_v.length()) if walking else Vector2(hv.x, hv.z).length())


## The main body's model (what is drawn between ticks).
func _body_model() -> Node3D:
	return rigs[0].model if not rigs.is_empty() and is_instance_valid(rigs[0].model) else null


func _process(delta: float) -> void:
	if between.on:
		between.draw(self, visual, _body_model(), DRAW_SNAP, not dead)
	for r in rigs:
		var ap: AnimationPlayer = r.anim
		if ap != null and is_instance_valid(ap):
			ap.advance(delta)
			if r.torso: # a fused rider: no legs below the wolf's back
				for b in ["LeftUpLeg", "RightUpLeg"]:
					if r.bone.has(b):
						r.skel.set_bone_pose_scale(r.bone[b], Vector3.ONE * 0.01)
	if dead or rigs.is_empty():
		return
	if pose != null and (pose.want_look or pose.look_w > 0.0):
		pose.apply(delta, false, not in_entrance)
	_stride_lock(delta)


## The stride lock (enemy.gd _foot_lock's running half): the planted foot is pinned where it landed and
## the body follows it, at most STRIDE_FIX m/s off its own speed.
func _stride_lock(delta: float) -> void:
	if not feet.read(delta):
		return
	if state == "chase" and not in_entrance and intro_t <= 0.0 and loco in ["run", "sprint"] and move_v.length() > 0.02 \
			and feet.planted() and not is_on_wall():
		var c := feet.hold(Stride.STRIDE_FIX * delta, _gap_clamp)
		global_position += c
		pace.nudged += c
	else:
		feet.release()
	feet.done()


## `w` (a nudge of the body) cut so it carries him no closer to Sol than their bodies' reach.
func _gap_clamp(w: Vector3) -> Vector3:
	var sol = main.player if main != null else null
	return w if sol == null else Stride.gap_clamp(w, global_position, sol.global_position, body_radius + 0.45)


func wake() -> void:
	if not dormant:
		return
	dormant = false
	cooldown = 1.0
	howl_b = 1.0
	_play_all("boss/stance", 0.1, 1.0)
	anim_lock_t = 0.8
	if director != null:
		director.on_boss_woke(self)
	# no music change on the wake itself: a guardian stirring at 15 m keeps the street music
	if is_field_boss:
		begin_entrance("field")


# ---------------------------------------------------------------- the staged entrance
## Which entrance this boss stages (boss_entrance.gd): stair, leap, draw, burst, field.
func entrance_style() -> String:
	return "field"


## The boss's height for framing its shots (heads stay in frame).
func entrance_height() -> float:
	return body_height


## The entrance's id for "first time only" (one per boss; field bosses by name).
func entrance_id() -> String:
	return boss_id if boss_id != "" else boss_name.to_lower().replace(" ", "_").replace(",", "")


## Stage the entrance (or, with entrances off / already seen, just the card and the line). The
## fight (and its music) starts in end_entrance().
func begin_entrance(style := "") -> void:
	if dead:
		return
	if style == "":
		style = entrance_style()
	in_entrance = true
	velocity = Vector3.ZERO
	var title := boss_title.get_slice("  ·  ", 1) if boss_title.contains("  ·  ") else boss_title
	var e = BossEntrance.run(self, main, style, entrance_id(), entrance_line, boss_name, title)
	if e == null:
		in_entrance = false
		entrance_done.emit.call_deferred()
		if intro_t <= 0.0 and not is_field_boss:
			intro_t = 1.2 # no cutscene: the short arrival (the aura flares while it lasts)
			_arrive_pop()


## The entrance is over (played out or skipped): the fight is on, and its music starts now.
func end_entrance() -> void:
	in_entrance = false
	entrance_done.emit()
	in_air = false
	anim_lock_t = 0.0
	loco = ""
	cooldown = maxf(cooldown, 1.2) # a beat before the first swing
	_engage_fight()


## Aura and coloured light: only while it arrives (the entrance, the short intro) and on the
## enrage beat. The rest of the fight it is a body in the street, not a pickup (critic R4 C2, V3).
func _aura_tick(delta: float) -> void:
	aura_t = maxf(aura_t - delta, 0.0)
	var on := intro_t > 0.0 or aura_t > 0.0 # the entrance flares it on its arrival beat (boss_entrance._flare)
	if aura != null:
		aura.visible = on and not _aura_suppressed()
	if light != null and not dead:
		light.light_energy = 1.6 if on else light_rest


## A subclass that never shows its shell (Marcus on his own model).
func _aura_suppressed() -> bool:
	return false


func aura_on() -> bool:
	return aura != null and aura.visible


## Is Sol in the fight? Inside the arena (night bosses), or within FIGHT_RANGE of a field boss
## once it is awake (and past the night boss's intro, if he is outside the arena).
func _sol_in_fight(p) -> bool:
	var d: float = p.global_position.distance_to(global_position)
	if arena_radius > 0.0 and not is_field_boss:
		var off: Vector3 = p.global_position - arena_center
		off.y = 0.0
		return off.length() <= arena_radius + 2.0 or (intro_t <= 0.0 and d < FIGHT_RANGE)
	return d < FIGHT_RANGE


## The fight is on: the boss music starts (Audio.set_boss / engage watch `fighting`).
func _engage_fight() -> void:
	if fighting or dead or in_entrance:
		return
	fighting = true
	var a := get_node_or_null("/root/Audio")
	if a == null:
		return
	if is_field_boss:
		a.engage(self, "boss") # AUDIO HOOK: the shared boss track while the guardian fights
	else:
		a._update_context() # a night boss: Audio.set_boss(true, id, self) was waiting on this


func _clamp_arena() -> void:
	if arena_radius <= 0.0:
		return
	var off := global_position - arena_center
	off.y = 0.0
	var lim := arena_radius - body_radius - 0.5
	if off.length() > lim:
		var p := arena_center + off.normalized() * lim
		global_position = Vector3(p.x, global_position.y, p.z)


func _to_player(p) -> Vector3:
	var to: Vector3 = p.global_position - global_position
	to.y = 0.0
	return to


func _brain(delta: float, p) -> Vector3:
	var to := _to_player(p)
	var dist := to.length()
	match state:
		"chase":
			if dist > 0.01:
				facing = atan2(to.x, to.z)
			cooldown -= delta
			if cooldown <= 0.0:
				_start_attack(_choose_attack(dist), p)
				return Vector3.ZERO
			var ring := keep_dist + body_radius
			pacing = dist <= ring + (PACE_OUT if pacing else 0.0)
			if not pacing:
				return to / dist * speed
			var radial := to / maxf(dist, 0.01)
			var tangent := Vector3(-radial.z, 0.0, radial.x)
			return (tangent + radial * clampf(dist - ring, 0.0, 1.0) * 1.5).normalized() * speed * PACE_SPEED
		"windup":
			if not atk.get("lock", false) and dist > 0.01 and state_t > 0.18 and not _holding():
				facing = atan2(to.x, to.z)
			state_t -= delta
			_hold_tick()
			if state_t <= 0.0:
				_execute(p)
		"guard":
			if dist > 0.01:
				facing = atan2(to.x, to.z)
			state_t -= delta
			if state_t <= 0.0:
				_end_guard()
				state = "recover"
				state_t = 0.35
		"act":
			return _act(delta, p)
		"recover":
			state_t -= delta
			if state_t <= 0.0:
				state = "chase"
				cooldown = atk.get("cd", 1.0) * (0.65 if enraged else 1.0)
		"vanish":
			state_t -= delta
			if state_t <= 0.0:
				_reappear(p)
	return Vector3.ZERO


# ---------------------------------------------------------------- attacks
func _start_attack(a: Dictionary, p) -> void:
	atk = a.duplicate(true)
	var to := _to_player(p)
	var dir := to.normalized() if to.length() > 0.01 else Vector3(sin(facing), 0, cos(facing))
	state = "windup"
	state_t = float(a.get("windup", 0.6)) * windup_mult
	var hold := float(a.get("delay", 0.0))
	if a.type == "guard":
		_start_guard(a)
		return
	if hold > 0.0:
		# DELAYED SWING: the clip rises to its peak over 70% of the wind-up, freezes there for
		# `delay` s (a trembling hold, the marker still on the ground), then comes down in the rest.
		# A roll on the rise is wasted; the parry window is the last PARRY_OPEN s, after the hold.
		var w := state_t
		state_t = w + hold
		atk["_hold_from"] = w * 0.7
		atk["_hold_to"] = w * 0.7 + hold
		atk["_total"] = state_t
		atk["_held"] = false
		delayed_swings += 1
	match a.type:
		"swipe":
			HFx.circle_telegraph(main, global_position + dir * a.range * 0.45, a.range * 0.75, state_t, Color(1.0, 0.2, 0.05))
		"slam":
			var tgt: Vector3 = global_position if a.get("self", false) else p.global_position
			atk["target"] = tgt
			atk["lock"] = true
			facing = atan2(dir.x, dir.z)
			HFx.circle_telegraph(main, tgt, a.radius, state_t + a.get("leap", 0.0), Color(1.0, 0.1, 0.05))
		"dash":
			atk["dir"] = dir
			atk["lock"] = true
			facing = atan2(dir.x, dir.z)
			HFx.line_telegraph(main, global_position, dir, a.length, 2.6, state_t, Color(1.0, 0.05, 0.15))
		"bolts":
			HFx.puff(main, global_position + Vector3(0, body_height * 0.7, 0), aura_color, 6, 0.12, 1.2)
		"howl":
			HFx.circle_telegraph(main, global_position, 6.0, state_t, Color(1.0, 0.6, 0.1))
		"blink":
			HFx.puff(main, global_position + Vector3(0, 1.2, 0), aura_color, 14, 0.22, 2.5)
			_sfx("boss_blink", global_position) # AUDIO HOOK
			visual.visible = false
			collision_layer = 0
			invuln_t = 1.0
			state = "vanish"
			state_t = 0.45
			return
	_anim_windup(a.type, (state_t - hold) + (float(a.get("leap", 0.0)) if a.type == "slam" else 0.0))
	if hold > 0.0:
		anim_lock_t += hold
		var spd: Array = []
		for r in rigs:
			spd.append(r.anim.speed_scale if r.anim != null else 1.0)
		atk["_spd"] = spd


## In the held part of a delayed swing.
func _holding() -> bool:
	if not atk.has("_hold_from") or state != "windup":
		return false
	var el: float = float(atk._total) - state_t
	return el >= float(atk._hold_from) and el < float(atk._hold_to)


func _hold_tick() -> void:
	if not atk.has("_hold_from"):
		return
	var h := _holding()
	var spd: Array = atk.get("_spd", [])
	for i in rigs.size():
		var ap: AnimationPlayer = rigs[i].anim
		if ap == null:
			continue
		ap.speed_scale = 0.03 if h else (float(spd[i]) if i < spd.size() else 1.0)
	if h and not atk._held:
		atk._held = true # the tell: a glint at the raised hand, a low growl, the body tensing
		HFx.glint(visual, Vector3(0.35, body_height * 0.85, 0.3), Color(1.0, 0.85, 0.6), 0.32, 0.3)
		_sfx("wolf_growl" if kind == 1 else "vamp_hiss", global_position, -2.0)
	visual.position.x = 0.012 * sin(anim_t * 47.0) if h else 0.0 # cocked, trembling


## GUARD STANCE (the Knight): he plants and raises the blade. A blade striking the guard is turned
## (no damage) and answered at once with a fast riposte; a kick breaks the guard and leaves him open.
## The tell: the stance clip held, a cold steel rim on his body, no ground marker (nothing to dodge yet).
const GUARD_RIM := Color(0.7, 0.8, 1.0)


func _start_guard(a: Dictionary) -> void:
	state = "guard"
	state_t = float(a.get("dur", 1.8))
	guards += 1
	for r in rigs:
		var ap: AnimationPlayer = r.anim
		if ap == null:
			continue
		var c := "boss/stance" if ap.has_animation("boss/stance") else "idle"
		ap.play(c, 0.12)
		ap.seek(minf(float(r.strikes.get(c, 0.6)) * 0.9, 0.6), true)
		ap.speed_scale = 0.02
	loco = ""
	anim_lock_t = state_t + 0.2
	overlay.set_shader_parameter("rim_color", GUARD_RIM)
	_sfx("metal_ring", global_position + Vector3(0, body_height * 0.6, 0), -6.0)


func guarding() -> bool:
	return state == "guard" and not dead


func _end_guard() -> void:
	overlay.set_shader_parameter("rim_color", Color(1.0, 0.45, 0.3))
	overlay.set_shader_parameter("rim", 0.0)
	_rim_last = -1.0
	anim_lock_t = 0.0


## A hit landed on the guard. True if the guard took it (the caller deals no damage).
func _guard_hit(_amount: float, _dir: Vector3) -> bool:
	if Vfx.blunt: # a boot: the guard breaks, he reels open
		guard_breaks += 1
		_end_guard()
		atk = {"type": "guard_broken", "recover": 1.6, "cd": 1.0}
		state = "recover"
		state_t = 1.6 * (0.75 if enraged else 1.0)
		if not _play_all("hit", 0.06, 0.8, 0.0):
			_play_all("boss/stance", 0.1, 1.2)
		anim_lock_t = state_t
		_sfx("parry_clang", global_position + Vector3(0, body_height * 0.6, 0), 2.0)
		return false
	# a blade: turned aside, and the riposte comes
	ripostes += 1
	_end_guard()
	HFx.glint(visual, Vector3(0.3, body_height * 0.7, 0.45), Color(0.85, 0.9, 1.0), 0.4, 0.22)
	_sfx("parry_clang", global_position + Vector3(0, body_height * 0.6, 0), 0.0)
	var p = main.player if main != null else null
	if p != null:
		p.shake = maxf(p.shake, 0.25)
		var to := _to_player(p)
		if to.length() > 0.01:
			facing = atan2(to.x, to.z)
		var rip: Dictionary = atk.get("riposte", {"type": "swipe", "windup": 0.32, "range": 3.8, "arc": 0.0, "dmg": 24.0, "recover": 0.8, "cd": 1.0})
		_start_attack(rip, p)
	return true


func _execute(p) -> void:
	visual.position.x = 0.0
	var to := _to_player(p)
	var dist := to.length()
	match atk.type:
		"swipe":
			var fwd := Vector3(sin(facing), 0, cos(facing))
			var reach: float = atk.range + body_radius * 0.5
			_sfx("boss_swipe", global_position + fwd * 1.5, 0.0) # AUDIO HOOK
			if dist < reach and (dist < 1.0 or fwd.dot(to / dist) > atk.get("arc", 0.2)):
				_hurt(p, atk.dmg)
				if atk.get("type", "") == "parried":
					return # turned aside: on_parried() set the reel, no chain follows
			else:
				_maybe_perfect(p, dist, reach + 3.0)
			p.shake = maxf(p.shake, 0.12)
			_recover()
		"slam":
			if atk.get("leap", 0.0) > 0.0:
				state = "act"
				act = {"kind": "leap", "from": global_position, "to": atk.target, "t": 0.0, "dur": atk.leap, "air": true}
			else:
				_impact(p)
				_recover()
		"dash":
			state = "act"
			act = {"kind": "dash", "left": atk.length, "dir": atk.dir, "speed": atk.get("speed", 30.0)}
			hit_done = false
			_sfx("boss_swipe", global_position, 2.0) # AUDIO HOOK
		"bolts":
			_fire_bolts(p)
			_sfx("blood_bolt", global_position + Vector3(0, body_height * 0.6, 0), 1.0) # AUDIO HOOK
			_recover()
		"howl":
			HFx.shockwave(main, global_position, 10.0, aura_color, 0.6)
			_sfx("wolf_howl" if kind == 1 else "vamp_hiss", global_position, 3.0) # AUDIO HOOK
			p.shake = maxf(p.shake, 0.4)
			main.rumble(0.3, 0.5, 0.4)
			if director != null:
				for k in atk.get("summon", []):
					director.summon(k, global_position)
			_recover()
		_:
			_recover()


func _recover() -> void:
	var chain: Array = atk.get("chain", [])
	if not chain.is_empty() and not dead and main.player != null and not main.player.dead:
		var nxt: Dictionary = chain[0].duplicate(true)
		nxt["chain"] = chain.slice(1)
		nxt["cd"] = atk.get("cd", 1.0)
		_start_attack(nxt, main.player)
		return
	state = "recover"
	state_t = float(atk.get("recover", 0.6)) * (0.7 if enraged else 1.0)


func _act(delta: float, p) -> Vector3:
	match act.kind:
		"leap":
			act.t += delta
			var k := clampf(act.t / act.dur, 0.0, 1.0)
			var pos: Vector3 = act.from.lerp(act.to, k)
			pos.y = act.from.y + sin(k * PI) * 5.0
			global_position = pos
			crouch_b = 0.0
			if k >= 1.0:
				global_position.y = act.to.y + 0.05
				_impact(p)
				_recover()
			return Vector3.ZERO
		"dash":
			var step: float = act.speed * delta
			act.left -= step
			if not hit_done and p.global_position.distance_to(global_position) < 1.6 + body_radius * 0.5:
				hit_done = true
				_hurt(p, atk.dmg)
				if state != "act":
					return Vector3.ZERO # parried: on_parried() already broke the dash
			if act.left <= 0.0:
				if not hit_done:
					_maybe_perfect(p, _to_player(p).length(), 4.0)
				_recover()
				return Vector3.ZERO
			return act.dir * act.speed
	return Vector3.ZERO


func _impact(p) -> void:
	var c: Vector3 = global_position
	HFx.explosion(main, c, atk.radius * 1.15, aura_color, "fire", 1.0) # VFX: flash, fireball, smoke, embers, grit, scorch
	_sfx("boss_slam", c, 2.0) # AUDIO HOOK
	var d := Vector2(p.global_position.x - c.x, p.global_position.z - c.z).length()
	if d < atk.radius and p.global_position.y < c.y + 2.0:
		_hurt(p, atk.dmg)
	else:
		_maybe_perfect(p, d, atk.radius + 3.0)
	p.shake = maxf(p.shake, 0.45 if d < 14.0 else 0.15)
	main.rumble(0.4, 0.7, 0.3)


func _hurt(p, dmg: float) -> void:
	_engage_fight()
	p.take_damage(dmg * dmg_mult, self) # a dash in progress turns this into a perfect dodge


func _maybe_perfect(p, dist: float, window: float) -> void:
	if dist < window and p.dashed_recently():
		main.perfect_dodge()


# ---------------------------------------------------------------- parry (player.gd asks these)
## Bosses never stagger, but a melee strike can be turned aside: the last PARRY_OPEN seconds of a
## swipe or dash wind-up, and the dash itself. Slams, bolts and howls can't be parried (dodge them).
const PARRY_OPEN := 0.4
const PARRY_PUNISH := 1.3 # seconds the boss reels after a parry (shorter when enraged)


func parry_open() -> bool:
	if dead or dormant or visual == null or not visual.visible:
		return false
	var t: String = atk.get("type", "")
	if state == "windup":
		return (t == "swipe" or t == "dash") and state_t <= PARRY_OPEN
	return state == "act" and act.get("kind", "") == "dash"


## Flat distance from the player at which a parry catches this boss's open attack.
func parry_reach() -> float:
	if state == "act":
		return 2.4 + body_radius
	return float(atk.get("range", 3.0)) + body_radius * 0.5 + 1.4


## RE-style stagger-then-finish (player.gd _finisher_target): a boss in his big reel (parried, or
## kicked reeling) is open to one finisher per reel, which carves a heavy chunk out of him.
var finish_used := false


func finish_open() -> bool:
	return not dead and not finish_used and state == "recover" and String(atk.get("type", "")) in ["parried", "kick_reel", "guard_broken"] # a kicked-open guard (the Knight) too


## The finisher is on its way: he stays in the reel until it lands.
func hold_reel(t: float) -> void:
	if state == "recover":
		state_t = maxf(state_t, t)
		anim_lock_t = maxf(anim_lock_t, t)


## The parry landed: the attack is broken (no chain follows) and the boss reels, open to punishment.
func on_parried(_t: float = 0.0) -> void:
	if dead:
		return
	finish_used = false
	atk = {"type": "parried", "recover": PARRY_PUNISH * (0.7 if enraged else 1.0), "cd": 0.9}
	act = {}
	hit_done = true
	state = "recover"
	state_t = float(atk.recover)
	velocity = Vector3.ZERO
	flash_t = 0.12
	if not _play_all("hit", 0.08, 0.9, 0.0):
		_play_all("boss/stance", 0.1, 1.2)
	anim_lock_t = state_t
	main.release_attack_token(self)


## ROUND 5 (G3, Group N): a hard kick sends a boss reeling, never off his feet: the attack breaks, he
## skids back a step on his hit clip with a heavy lean back, open for HEAVY_REEL s. Once per
## HEAVY_REEL_CD s, so the kick is a punish, not a lock (items/arsenal.gd _kick_impact).
const HEAVY_REEL := 0.95
const HEAVY_REEL_CD := 5.0
var reel_k := 0.0 # the lean back of the reel (read by _animate)
var _heavy_cd_until := 0


func heavy_stagger(dir: Vector3) -> void:
	if dead or dormant or intro_t > 0.0 or state == "vanish":
		return
	var now := Time.get_ticks_msec()
	if now < _heavy_cd_until:
		return
	_heavy_cd_until = now + int(HEAVY_REEL_CD * 1000.0)
	finish_used = false
	atk = {"type": "kick_reel", "recover": HEAVY_REEL * (0.7 if enraged else 1.0), "cd": 0.8}
	act = {}
	hit_done = true
	state = "recover"
	state_t = float(atk.recover)
	velocity = Vector3.ZERO
	flash_t = 0.12
	if not _play_all("hit", 0.06, 0.75, 0.0):
		_play_all("boss/stance", 0.1, 1.2)
	anim_lock_t = state_t
	reel_k = 1.0
	var d := Vector3(dir.x, 0.0, dir.z)
	if d.length() > 0.01:
		var tw := create_tween()
		tw.set_process_mode(Tween.TWEEN_PROCESS_PHYSICS) # (drawn between ticks with the rest of his movement)
		tw.tween_property(self, "global_position", global_position + d.normalized() * 0.9, 0.3).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_QUAD)
	main.release_attack_token(self)


func _reappear(p) -> void:
	var behind: Vector3 = p.global_position - p._forward() * 3.2
	behind.y = global_position.y
	global_position = behind
	_clamp_arena()
	visual.visible = true
	collision_layer = 4
	var to := _to_player(p)
	facing = atan2(to.x, to.z)
	visual.rotation.y = facing
	between.cut(global_position, facing) # there at once, not drawn on his way there
	HFx.puff(main, global_position + Vector3(0, 1.2, 0), aura_color, 14, 0.22, 2.5)
	_sfx("boss_blink", global_position, 2.0) # AUDIO HOOK
	var then: Dictionary = atk.get("then", {"type": "swipe", "windup": 0.45, "range": 3.0, "dmg": 16.0, "recover": 0.5, "cd": 0.8})
	_start_attack(then, p)


func _sfx(name: String, pos: Vector3, db := 0.0) -> void:
	var a := get_node_or_null("/root/Audio")
	if a != null:
		a.play_at(name, pos, db)


# ---------------------------------------------------------------- blood projectiles
func _fire_bolts(p) -> void:
	if _bolt_mesh == null:
		_bolt_mesh = SphereMesh.new()
		_bolt_mesh.radius = 0.22
		_bolt_mesh.height = 0.44
		_bolt_mesh.radial_segments = 8
		_bolt_mesh.rings = 4
		_bolt_mat = HFx.flat(Color(1.0, 0.08, 0.1, 1.0))
	var n: int = atk.get("count", 5)
	var origin := global_position + Vector3(0, body_height * 0.6, 0)
	var to := _to_player(p)
	var base := atan2(to.x, to.z)
	for i in n:
		var a: float
		if atk.get("ring", false):
			a = base + TAU * i / float(n)
		else:
			var spread: float = atk.get("spread", 0.8)
			a = base + (spread * (float(i) / maxf(n - 1, 1) - 0.5) if n > 1 else 0.0)
		var dir := Vector3(sin(a), 0, cos(a))
		var mi := MeshInstance3D.new()
		mi.mesh = _bolt_mesh
		mi.material_override = _bolt_mat
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		main.add_child(mi)
		mi.global_position = origin
		bolts.append({"node": mi, "vel": dir * atk.get("bolt_speed", 15.0), "t": 0.0, "dmg": atk.dmg})


func _update_bolts(delta: float) -> void:
	if bolts.is_empty():
		return
	var p = main.player
	for i in range(bolts.size() - 1, -1, -1):
		var b: Dictionary = bolts[i]
		b.t += delta
		var node: MeshInstance3D = b.node
		node.global_position += b.vel * delta
		node.global_position.y = lerpf(node.global_position.y, 1.1, 3.0 * delta)
		var hit := false
		if p != null and not p.dead and node.global_position.distance_to(p.global_position + Vector3(0, 1.0, 0)) < 0.85:
			_hurt(p, b.dmg)
			hit = true
		if hit or b.t > 3.0:
			node.queue_free()
			bolts.remove_at(i)


func _clear_bolts() -> void:
	for b in bolts:
		if is_instance_valid(b.node):
			b.node.queue_free()
	bolts.clear()


# ---------------------------------------------------------------- damage
func take_hit(amount: float, _dir: Vector3) -> void:
	if dead or invuln_t > 0.0 or not visual.visible or in_entrance:
		return
	if state == "guard" and _guard_hit(amount, _dir):
		flash_t = 0.06
		return
	if dormant:
		wake()
	_engage_fight()
	hp -= amount
	flash_t = 0.12
	if hp > 0.0:
		_faces("pain")
	var hd := Vector3(_dir.x, 0.0, _dir.z)
	if hd.length() < 0.01 and main != null and main.player != null:
		hd = global_position - main.player.global_position
	Vfx.enemy_hit(main, global_position + Vector3(0, 1.6 * visual.scale.y, 0), hd, amount) # VFX: a localised impact
	if not enraged and hp <= max_hp * 0.5 and hp > 0.0:
		enraged = true
		_on_half()
		aura_t = AURA_ENRAGE_S # the aura flares for the enrage beat only
		vein_amount = minf(vein_full * 1.6 + 0.3, 2.0) if vein_full > 0.0 else 0.0
		overlay.set_shader_parameter("vein_amount", vein_amount)
		_play_all("boss/stance", 0.1, 1.2)
		anim_lock_t = maxf(anim_lock_t, 0.9)
	if hp <= 0.0:
		hp = 0.0
		_die(false)


## An expression (face_anim.gd EXPR) on every human-form body's face.
func _faces(what: String) -> void:
	for r in rigs:
		if r.model != null and is_instance_valid(r.model):
			load("res://scripts/face_anim.gd").react(r.model, what)


## Bosses can't be bitten (they never stagger); here for API parity.
func drain() -> int:
	_die(true)
	return 1 if kind == 0 else 2


func _die(drained: bool) -> void:
	if dead:
		return
	dead = true
	collision_layer = 0
	collision_mask = 1
	_clear_bolts()
	main.release_attack_token(self)
	main.on_enemy_killed(self, drained)
	died.emit(self)
	_faces("death")
	HFx.puff(main, global_position + Vector3(0, 1.5, 0), aura_color, 22, 0.3, 4.5)
	HFx.explosion(main, global_position, 10.0, aura_color, "blood", 1.4) # VFX: it bursts
	_sfx("boss_slam", global_position, 0.0) # AUDIO HOOK
	_sfx("vamp_burn" if kind == 0 else "wolf_howl", global_position, 2.0)
	var clipped := _play_all("death", 0.1, 0.9)
	var tw := create_tween()
	tw.tween_method(_set_tint, base_overlay, Color(0.05, 0.0, 0.0, 0.9), 1.2)
	if clipped:
		tw.parallel().tween_property(aura, "scale", aura.scale * 2.0, 0.9)
		tw.tween_interval(0.6)
	else:
		tw.parallel().tween_property(visual, "rotation:x", -1.3 if kind == 1 else 0.0, 0.9).set_ease(Tween.EASE_IN)
		tw.parallel().tween_property(aura, "scale", aura.scale * 2.0, 0.9)
	tw.tween_property(visual, "scale", Vector3(1.2, 0.02, 1.2), 1.0).set_ease(Tween.EASE_IN)
	tw.parallel().tween_property(light, "light_energy", 0.0, 1.0)
	tw.parallel().tween_property(aura, "scale", Vector3.ZERO, 1.0)
	tw.tween_callback(queue_free)


# ---------------------------------------------------------------- look and clips
func _set_tint(c: Color) -> void:
	overlay.set_shader_parameter("tint", c)


## Play a clip on every body (a fused rider mirrors the wolf). False if none has clips.
func _play_all(clip: String, blend := -1.0, spd := 1.0, from := -1.0) -> bool:
	var any := false
	for r in rigs:
		var ap: AnimationPlayer = r.anim
		if ap == null or not ap.has_animation(clip):
			continue
		ap.play(clip, blend)
		ap.speed_scale = spd
		if from >= 0.0:
			ap.seek(from, true)
		any = true
	if any:
		loco = ""
	return any


## Start an attack's wind-up clip so its strike frame lands as the attack resolves.
func _anim_windup(type: String, total: float) -> void:
	var w: Array = WINDUP_CLIP.get(type, [])
	if w.is_empty():
		return
	var clip: String = w[0]
	if type == "swipe" and enraged:
		clip = "boss/quick"
	var wolf_howl: bool = type == "howl" and kind == 1
	if wolf_howl:
		clip = "boss/roar" # the round-3 roar mocap; bodies without one throw their head back (hit)
	for r in rigs:
		var ap: AnimationPlayer = r.anim
		if ap == null:
			continue
		var c := clip if ap.has_animation(clip) else ("hit" if wolf_howl else "attack")
		if not ap.has_animation(c):
			continue
		var strike: float = r.strikes.get(c, 0.6) if c != "hit" else 0.5
		var lead := minf(strike, 1.1) # skip a long idle lead-in
		ap.play(c, 0.08)
		ap.speed_scale = clampf(lead / maxf(total, 0.05), 0.25, 3.0)
		ap.seek(maxf(strike - lead, 0.0), true)
	loco = ""
	anim_lock_t = total + float(w[1])


## Per frame: one-shots run out, then locomotion by speed; procedural lean and tint on top.
func _animate(delta: float, spd: float) -> void:
	anim_t += delta * (3.0 + spd * 0.9)
	run_b = lerpf(run_b, clampf(spd / 5.0, 0.0, 1.0), minf(8.0 * delta, 1.0))
	var winding := state == "windup"
	var t: String = atk.get("type", "")
	crouch_b = lerpf(crouch_b, 1.0 if winding and t == "slam" else 0.0, minf(10.0 * delta, 1.0))
	howl_b = lerpf(howl_b, 1.0 if (winding and t == "howl") or intro_t > 0.0 else 0.0, minf(6.0 * delta, 1.0))
	var c := base_overlay
	if enraged:
		c = c.lerp(Color(0.9, 0.0, 0.05, 0.35), 0.5 + 0.2 * sin(anim_t * 2.0))
	_set_tint(c)
	var rk := flash_t / 0.12 * (0.45 if bool(HFx.opt("reduce_flashing", false)) else 1.0) if flash_t > 0.0 else 0.0
	if state == "guard":
		rk = 0.55 + 0.1 * sin(anim_t * 4.0) # the guard's steady steel rim
	if rk != _rim_last:
		_rim_last = rk
		overlay.set_shader_parameter("rim", rk)
	reel_k = move_toward(reel_k, 0.0, delta * 1.1)
	var lean := 0.12 * crouch_b - 0.22 * howl_b - 0.3 * reel_k # (reel_k: heavy_stagger's lean back)
	visual.rotation.x = lerpf(visual.rotation.x, lean, 8.0 * delta)
	anim_lock_t = maxf(anim_lock_t - delta, 0.0)
	var in_air: bool = state == "act" and act.get("kind", "") == "leap"
	var dashing: bool = state == "act" and act.get("kind", "") == "dash"
	if in_air and loco != "jump" and anim_lock_t <= 0.0:
		_play_all("jump", 0.1, 1.4, 0.2)
		loco = "jump"
	elif dashing and loco != "sprint" and anim_lock_t <= 0.0:
		_play_all("sprint", 0.05, 1.6)
		loco = "sprint"
	elif anim_lock_t <= 0.0 and not in_air and not dashing and state != "windup":
		var want := "idle"
		if spd > 0.6:
			want = "sprint" if spd > (7.5 if loco != "sprint" else 6.9) else "run"
		if want in ["run", "sprint"] and loco in ["run", "sprint"] and want != loco and feet.pin_foot < 0 \
				and not feet.bones.is_empty() and rigs[0].anim.current_animation == loco:
			want = loco # he changes gait on a planted foot, not mid-flight
		if want != loco:
			if want in ["run", "sprint"] and loco in ["run", "sprint"]:
				# ENEMY STRIDE: from one gait to the other in step (stride.gd PHASE)
				for r in rigs:
					var ap: AnimationPlayer = r.anim
					if ap != null and ap.has_animation(want) and ap.current_animation == loco:
						var at := Stride.in_step(r.name, loco, ap.current_animation_position, ap.current_animation_length, want, ap.get_animation(want).length)
						ap.play(want, 0.2)
						ap.seek(at, true)
					elif ap != null and ap.has_animation(want):
						ap.play(want, 0.2)
			else:
				_play_all(want, 0.2)
			loco = want
		# ENEMY STRIDE: each body's clip at its own pace for the ground it covers (stride.gd PACE; it was
		# speed / 4.2 and / 8.0 clamped to 0.6-1.6x for every body: a big boss's feet skated)
		for r in rigs:
			if r.anim != null and r.anim.current_animation == want:
				r.anim.speed_scale = Stride.rate(r.name, want, spd, visual.scale.x * (r.model.scale.x if r.model != null else 1.0)) \
						if want != "idle" else 1.0
	_sway(delta)


## Capes and manes lag behind the body: they flare back with speed and lift on a leap.
func _sway(delta: float) -> void:
	for s in silhouette:
		var n: Node3D = s.node
		if not is_instance_valid(n):
			continue
		var target := 0.12 + 0.75 * run_b + 0.25 * sin(anim_t * 1.7) * 0.2
		if state == "act":
			target = 1.1
		if s.get("kind", "") == "cape":
			n.rotation.x = lerpf(n.rotation.x, target, minf(5.0 * delta, 1.0))
			n.rotation.z = 0.05 * sin(anim_t * 0.9)
