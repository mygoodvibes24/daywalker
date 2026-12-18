class_name Player
extends CharacterBody3D
## Elijah "Sol" Marrow — the Daywalker. Fast movement, blade combos, the bite.

const U = preload("res://scripts/util.gd")
const SOL_MODULAR := "res://assets/characters/sol/sol_modular.scn"
const SolModularAnim = preload("res://scripts/sol_modular_anim.gd")
const SolMoves = preload("res://scripts/sol_moves.gd") # the sword moves as data (clips, timing, damage)
const WeaponVisual = preload("res://scripts/items/weapon_visual.gd")
const ItemDBR = preload("res://scripts/items/item_db.gd") # RE-style: the borrowed weapon's look
const HFx = preload("res://scripts/hunt/hunt_fx.gd") # settings hooks (shake, sprint toggle)
const Vfx = preload("res://scripts/vfx_kit.gd") # the VFX kit: clash, hurt, punch
const SolSheath = preload("res://scripts/sol_sheath.gd") # the sword on his back: draw / sheathe
const Face = preload("res://scripts/face_anim.gd") # his mouth: the voiced jaw, the bite, pain, death
const SolLoco = preload("res://scripts/sol_locomotion.gd") # walk / crouch speeds, the stick's walk band
const SolOutfit = preload("res://scripts/sol_outfit.gd") # WARDROBE: clothes on the modular body
const HandGrip = preload("res://scripts/sol_hand_grip.gd") # the fists closed round the weapon's grip
const SHEATHE_AFTER := 7.0 # seconds of calm (no enemy near, no blows) before he puts the sword away
const THREAT_RANGE := 6.0 # an enemy winding up this close makes him draw
const HEAVY_HOLD := 0.4 # hold attack this long for the charged slash
const DASH_ATTACK_WINDOW := 0.3 # attack within this long after a Blood Dash ends: the thrust
const PARRY_WINDOW := 0.3 # seconds a parry press catches an enemy's wind-up
const COMBAT_RANGE := 10.0 # enemies this close put Sol in his combat stance
const ATTACK_BUFFER := 0.2 # an attack pressed this long before Sol can swing again still comes out
const ACCEL_TIME := 0.08 # seconds from standing to full speed
const STOP_TIME := 0.12 # seconds from full run to a stop
const CAM_RADIUS := 0.42 # the camera's collision sphere (keeps the lens out of trunks, posts and walls)
## ROUND 5 COMBAT CAMERA (player.gd _camera_tick): the street arm is cam_arm (4.8 m); a fight (an
## enemy within COMBAT_CAM_RANGE, a lock-on, a hit given or taken) eases the arm in to COMBAT_ARM and
## drops the pitch a touch, so Sol fills a third of the frame (Blade's fights are shot close). A boss
## eases it back out to frame him. After COMBAT_CALM s with no fight it eases back out. Interiors
## keep their own shorter arm (cam_arm, arm_cap). Heavy connects punch in (cam_punch_in).
const COMBAT_ARM := 3.6
const COMBAT_CAM_RANGE := 7.5
const COMBAT_CALM := 1.6
const COMBAT_PITCH := 0.07 # radians the pitch rises toward level while fighting (a lower camera)
const CAM_SHOULDER := 0.55 # the over-the-shoulder offset (shrinks against a wall at his right)
const CAM_MIN_ARM := 0.35 # the shortest arm the clearance pass leaves (right behind his head)
const CAM_LENS := 0.16 # the lens's own clearance from any collider (near plane plus a margin)
## OVER-THE-SHOULDER CAMERA (the owner's Resident Evil remake references; Settings.camera_mode 0, the
## default): the lens close behind Sol at head height, offset over his right shoulder and toed in a
## touch so he fills the left third and the street (or the fight) fills the centre and the right.
## The arm is OTS_ARM x Settings.camera_distance exploring, OTS_FIGHT in a fight, longer for a boss,
## and pulls out a little for the big moves (cam_pull_out: kicks, Arts) so they read. The shoulder
## swaps with G / mouse button 4 (shoulder_swap). Classic (mode 1) is the round-5 chase camera.
## WORLD SCALE: the arm lengths live in scripts/world_scale.gd with the rest of the human-scale
## numbers (the reference frames Leon head to thigh, his back a third of the frame wide).
const WS = preload("res://scripts/world_scale.gd")
const OTS_ARM: float = WS.OTS_ARM
const OTS_FIGHT: float = WS.OTS_FIGHT
const OTS_SHOULDER := 0.6
const OTS_TOE := 0.15 # radians the lens turns away from the shoulder side (Sol to the left third)
const OTS_PIVOT := 1.62 # head height (the classic pivot rides at CAM_STAND, above his head)
const OTS_PIVOT_CROUCH := 1.15
const OTS_PITCH := Vector2(-0.75, 0.45) # never overhead
const OTS_PULL := 0.8 # metres the arm backs off for a big move
## The coat at runtime: matte black leather (the generated texture's metal map made it read silver).
const COAT_DARKEN := 0.35
const COAT_ROUGHNESS := 0.62
const COAT_SPECULAR := 0.3

const WALK := 7.5
const SPRINT := 13.0
const JUMP := 9.5
const GRAVITY := 26.0
const DASH_SPEED := 34.0
const DASH_TIME := 0.16
const MAX_DASH := 3.0
const BITE_RANGE := 2.6
const SUN_HEAL := 1.0 # HP/s in daylight while Hunger is low and out of combat
const GHOST_POOL := 6

# progression hooks: progression.gd / fx.gd listen to these
signal attacked(combo: int, fwd: Vector3)
signal hit_enemy(enemy: Node, dmg: float)
signal bit_enemy(enemy: Node, blood: int)
signal dashed(dir: Vector3)
signal hurt(amount: float, src)
signal parried(enemy: Node)
signal special_move(name: String) # charged / dash / sprint / finisher / parry started

var main
var max_hp := 100.0
var hp := 100.0
var hunger := 10.0
var dead := false
var dash_charges := 3.0
var dash_t := 0.0
var dash_dir := Vector3.FORWARD
var invuln_t := 0.0
var jumps_left := 2
var attack_cd := 0.0
var combo := 0
var combo_t := 0.0
var swing_t := 0.0
var lunge_t := 0.0
var bite_t := 0.0
var speed_boost_t := 0.0
var rage_t := 0.0
var burn_t := 0.0
var frenzy_t := 0.0
var shake := 0.0
var punch := Vector2.ZERO # a directional camera kick (vfx_kit.gd punch): springs back in ~0.15 s
var combat_k := 0.0 # 0 calm .. 1 fighting: eases the combat camera in and out (_camera_tick)
var _combat_hold := 0.0 # seconds the camera stays in after the last sign of a fight
var _punch_in := 0.0 # 0..1 camera punch-in on a heavy connect (cam_punch_in), decays in ~0.3 s
var _arm_cur := 4.8 # the camera arm before the punch-in and the clearance pass
var look_hint: Node3D = null # INTERIOR HOOK: someone the idle camera turns to keep in frame (the office's watchman)
var _look_idle := 9.0 # seconds since the last mouse / right-stick look
var shoulder_side := 1.0 # 1 right shoulder (Sol on the left of the frame), -1 the left (shoulder_swap)
var _pull_k := 0.0 # 0..1 the big-move pull-out (cam_pull_out)
## SMOOTHER GAMEPLAY 2: render interpolation. The body moves on physics ticks (60/s) but frames come at
## the screen's rate (144 Hz on a desktop, uneven on the web): Sol and the camera stepped together, so
## the whole street juddered. Each frame his visual and the camera pivot ride at the point between the
## last two ticks (Engine.get_physics_interpolation_fraction), and go back to the true spot for the
## physics tick (hits, the foot lock and the spring cast see the real body).
static var interp_on := true # tests/camera_smooth_checks.gd turns it off for the "before" numbers
var _ip_prev := Vector3.ZERO # the body at the start of the last physics tick
var _ip_ticks := 0
var _ip_seen_ticks := -1
var _ip_proc_pos := Vector3.ZERO
var _ip_off := Vector3.ZERO # the current render offset (interpolated - true)
var _pivot_y := 1.8 # the pivot's own height (the offset rides on top of it)
var _shake_t := 0.0 # the shake's noise clock
var _shake_amp := 0.0
var _punch_cur := Vector2.ZERO # the punch as the lens shows it (eased toward `punch`)
var _clear_len := -1.0 # the comfort pass's eased arm (_camera_obstruction)
var _pull_hold := 0.0
var cam_self_fade := 0.0 # Sol fades when the lens is right behind his head (tight interiors)
var ghost_t := 0.0
var facing := PI
var sprinting := false
var prompt_text := ""
var cam_yaw := 0.0
var cam_pitch := -0.25
var since_dash := 99.0 # game seconds since the last Blood Dash started
var since_hurt := 99.0
var attack_block_until := 0 # ms; swallows the click that captures the mouse
var ghosts: Array[Node3D] = []
var ghost_mats: Array[Material] = [] # ShaderMaterial (Sol's silhouette) or StandardMaterial3D (primitive fallback)
var ghost_skels: Array[Skeleton3D] = [] # per ghost: its own frozen copy of Sol's skeleton (modular model only)
var ghost_rigid: Array = [] # per ghost: pooled MeshInstance3Ds for the rigid parts (head, hands, sword, hat...)
var ghost_skinned: Array = [] # per ghost: [[ghost MeshInstance3D, live MeshInstance3D], ...] (body, coat)
var ghost_tweens: Array = []
var ghost_next := 0
# ---- RE-STYLE INTERACTION (owner backlog #1) ----
# Stagger-then-finish: a staggered enemy (heavy hit, kick, parry, guard break), one knocked flat, or a
# boss in his big reel shows "[E] Finish"; a tap of E bites what can be bitten, holding E (BITE_HOLD)
# plays a contextual finisher (finisher_move: the blade execution, the spinning heel, the two-handed
# chop, the stomp on a downed body); with nothing to bite a tap finishes. Attack on a staggered target
# finishes too. One unified path: _finisher().
const BITE_HOLD := 0.3 # seconds E is held for the finisher instead of the bite (a tap bites)
const BOSS_FINISH := 0.09 # share of a boss's max blood one finisher takes in his big reel
var finisher_move := "finisher" # the row (sol_moves.gd) the current finisher plays
var finishers := 0 # finishers performed (variety; smoke test)
var finish_ready := false # a finisher target is in reach
var _e_hold := 0.0
# Melee sharpness: the blade dulls a little with every blade hit (never breaks), costing damage and
# parry window; a whetstone (world/searchable.gd) or Nia's bench in the lair hones it. Carried between
# Hunts in hunt_meta.gd "edge".
const EDGE_PER_HIT := 0.011
const EDGE_DMG_MIN := 0.72 # damage share at a fully dull edge
const EDGE_PARRY_MIN := 0.55 # parry window share at a fully dull edge
var edge := 1.0
# A picked-up enemy weapon (cleaver, pipe, machete): heavy swings until it breaks; his own blade waits
# in its scabbard. borrowed = {} when he has none.
var borrowed := {}
var borrowed_swings := 0
var borrowed_breaks := 0
var bite_ready := false # a staggered enemy is in bite reach (the bite owns E / Y then)
var weapon_visual: Node3D # set_weapon_visual()
var weapon_item := {} # the equipped blade (picks the combo chain)
# sword moves (scripts/sol_moves.gd)
var move_name := "" # the move last started
var hold_t := -1.0 # seconds attack has been held since the press that started a combo (-1: not held)
var pending := {} # a strike waiting for its clip's strike frame: {t, move, target}
var lunge_speed := 9.0
var lunge_len := 0.1
var _lunge_peak := 0.0
const LUNGE_STAND := 2.2 # a swing only glides to close on a target farther than this (smoother gameplay)
var parry_t := 0.0
var parry_cd := 0.0
var finisher_t := 0.0
var attack_buffer_t := 0.0 # > 0: an attack press is waiting for the cooldown to end
var last_safe := Vector3.ZERO # the last open ground Sol stood on (fall recovery)
var has_safe := false
var safe_check_t := 0.0
var falls := 0 # times he was pulled back out of the world
const FALL_COST := 0.1 # share of max blood a fall-out recovery costs
var walk_vel := Vector3.ZERO # the ramped run velocity (acceleration / stop), before dash and lunge

var pivot: Node3D
var spring: SpringArm3D
var camera: Camera3D
var visual: Node3D
var coat: MeshInstance3D # primitive fallback only
var arm_pivot: Node3D # swing driver; drawn directly only by the primitive fallback
var mod_anim: SolModularAnim # clip blending for the modular model (null otherwise)
var arsenal: Node # items/arsenal.gd: weapon types, Weapon Arts, special combos, bleed / stagger, trails
var sheath: SolSheath # the back scabbard and the draw (null on the older bodies: always in hand)
var model_root: Node3D # the instanced sol_modular.scn (null on the primitive fallback)
## LAIR: true in Sol's lair (scripts/lair/lair_hub.gd): he walks, runs, crouches, jumps and dodges,
## but never draws, swings, parries, bites or locks on; the sword stays on his back.
var peaceful := false
var cam_arm := 4.8
var arm_cap := 0.0 # MANOR HOOK: indoors (map/manor.gd) the camera arm is held this short (0 = off)
var no_jump := false # LAIR: pad A uses a station when one is in reach, so it doesn't jump then # the camera arm's resting length (the lair's low vault wants it shorter)
# ---- stamina (round 3, G4): light and fast. Dashes, sprinting, swings and the parry spend it; it comes
# back after STAMINA_DELAY at stamina_regen/s. Spent to zero he is EXHAUSTED: no sprint, dash or swing
# until it is back to EXHAUST_RECOVER, refilling slower. A move's cost is its sol_moves.gd "stamina".
# BLOOD RITE / PROGRESSION HOOKS: stamina_max and stamina_regen are plain fields a boon may raise, and
# stat("stamina") / stat("stamina_regen") / stat("stamina_cost") add on top (see max_stamina()).
var stamina_max := 100.0
var stamina_regen := 65.0 # per second
var stamina := 100.0
var exhausted := false
var _stamina_wait := 0.0
const STAMINA_DELAY := 0.4
const EXHAUST_DELAY := 0.9
const EXHAUST_RECOVER := 30.0
const DASH_STAMINA := 16.0
const SPRINT_STAMINA := 9.0 # per second at a sprint
# ---- Frenzy (round 3, G3): no longer free. While it runs: x frenzy_dmg_mult damage, +25% speed and no
# stamina cost, but blood drains frenzy_drain/s (never below FRENZY_FLOOR of max), he takes
# frenzy_dmg_taken more damage, and the beast neither parries nor stops to bite; every blow that lands gives back
# FRENZY_LEECH. Parries and executions feed the hunger (FRENZY_FEED), so it is earned by fighting well.
# BLOOD RITE HOOKS: frenzy_drain, frenzy_dmg_taken and frenzy_dmg_mult are fields a boon may change.
var frenzy_drain := 2.5
var frenzy_dmg_taken := 0.25
var frenzy_dmg_mult := 2.0
const FRENZY_FLOOR := 0.12
const FRENZY_LEECH := 1.5
const FRENZY_FEED := {"parry": 8.0, "finisher": 6.0}
var calm_t := 0.0 # seconds without combat (enemies near, swings, blows)
var auto_sheathe := true # false: keep the sword out (tests)
var _threat_t := 0.0
var _sprint_toggle := false
var _sprint_toggle_t := 0.0
var _sprint_latched := false
# ---- crouch and walk (round 3 locomotion). Crouch: X (Ctrl too off the web) / D-pad down / CROUCH.
# Walk toggle: Alt / Z; a part-tilted stick walks anyway.
const STAND_HEIGHT := 1.85
const CROUCH_HEIGHT := 1.3
const CAM_STAND := 1.8
const CAM_CROUCH := 1.3
const CROUCH_DETECT := 0.5 # camps and stragglers notice a crouched Sol at this share of their range
var crouched := false
var walk_mode := false # the walk toggle
var col_shape: CollisionShape3D
var capsule: CapsuleShape3D
var _stand_probe: PhysicsShapeQueryParameters3D
var _hold_crouch_t := 0.0
var _hold_crouch := false


func _ready() -> void:
	collision_layer = 2
	collision_mask = 1 | 4
	var col := CollisionShape3D.new()
	var cap := CapsuleShape3D.new()
	cap.radius = 0.35
	cap.height = STAND_HEIGHT
	col.shape = cap
	col.position.y = STAND_HEIGHT * 0.5
	add_child(col)
	col_shape = col
	capsule = cap
	_build_body()
	_setup_combat_input()
	arsenal = preload("res://scripts/items/arsenal.gd").new()
	arsenal.name = "Arsenal"
	arsenal.player = self
	add_child(arsenal)
	pivot = Node3D.new()
	pivot.position.y = 1.8 # a touch higher: reads the street and the lights better
	_pivot_y = pivot.position.y
	var fc := FrameClock.new()
	fc.name = "FrameClock"
	fc.p = self
	fc.process_priority = 1 << 30 # after every other node's _process
	fc.process_mode = Node.PROCESS_MODE_ALWAYS
	add_child(fc)
	add_child(pivot)
	spring = SpringArm3D.new()
	spring.spring_length = 4.8
	# layer 1 is every static collider in the world: buildings, props, tree trunks and posts
	# (city.gd post_collider / box_collider). A sphere cast instead of a ray keeps the near plane
	# out of a trunk the ray only grazes.
	spring.collision_mask = 1 | 512 # + city.gd CAM_LAYER: camera-only blockers (awnings, overhangs)
	var cam_shape := SphereShape3D.new()
	cam_shape.radius = CAM_RADIUS
	spring.shape = cam_shape
	spring.add_excluded_object(get_rid())
	spring.margin = 0.12
	spring.position.x = CAM_SHOULDER
	pivot.add_child(spring)
	camera = Camera3D.new()
	camera.fov = Settings.fov
	camera.current = true
	spring.add_child(camera)
	visual.rotation.y = facing


func _build_body() -> void:
	visual = Node3D.new()
	add_child(visual)
	if ResourceLoader.exists(SOL_MODULAR) and _build_modular():
		return
	_build_primitive_body()


## The modular hero: skinned body, separate head, fists, sword and a spring-bone trenchcoat
## (built by tools/build_sol_modular.gd). Animated by clips (scripts/sol_modular_anim.gd).
func _build_modular() -> bool:
	var scene := load(SOL_MODULAR) as PackedScene
	if scene == null:
		return false
	var model := scene.instantiate() as Node3D
	var skel := model.get_node_or_null("Skeleton3D") as Skeleton3D
	if skel == null or skel.find_bone("RightHand") < 0 or model.find_child("Blade", true, false) == null:
		model.free()
		return false
	visual.add_child(model)
	model_root = model
	load("res://scripts/mobile_mode.gd").merge_meshes(model.find_child("Glasses", true, false) as Node3D) # MOBILE MODE: 7 draws -> 1-2
	var ma := SolModularAnim.new()
	if not ma.setup(model):
		model.queue_free()
		return false
	mod_anim = ma
	ma.body = self
	for mi in model.find_children("*", "MeshInstance3D", true, false):
		(mi as MeshInstance3D).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	matte_coat(model)
	Face.attach(model, "sol", "sol") # blinks, the voiced jaw, the mouth, the neck fix
	hurt.connect(func(_amount, _src): mod_anim.hit())
	sheath = SolSheath.new()
	if sheath.setup(model):
		sheath.sheathe(true) # he walks in with the sword on his back
	else:
		sheath = null
	# arm_pivot keeps the swing math alive; the clips draw the actual swing
	arm_pivot = Node3D.new()
	visual.add_child(arm_pivot)
	return true


## WARDROBE: dress Sol in an outfit {slot: id} (items/wardrobe_data.gd, scripts/sol_outfit.gd).
func apply_outfit(outfit: Dictionary) -> void:
	if model_root != null:
		SolOutfit.apply(model_root, outfit)


## The coat as darker, matte black leather: no metal map (it read as chrome under the rim light),
## albedo x0.35, roughness ~0.6, low specular. Static so the menu's Sol can use it too.
static func matte_coat(model: Node) -> void:
	var coat_mi := model.find_child("Coat", true, false) as MeshInstance3D
	if coat_mi == null or coat_mi.mesh == null:
		return
	var base := coat_mi.mesh.surface_get_material(0) as StandardMaterial3D
	if base == null:
		return
	var m := base.duplicate() as StandardMaterial3D
	m.metallic = 0.0
	m.metallic_texture = null
	m.metallic_specular = COAT_SPECULAR
	m.roughness = COAT_ROUGHNESS
	m.roughness_texture = null
	m.albedo_color = Color(COAT_DARKEN, COAT_DARKEN, COAT_DARKEN * 0.96)
	coat_mi.material_override = m


## Primitive-built fallback body (used if the generated model is missing).
func _build_primitive_body() -> void:
	var black := U.mat(Color(0.035, 0.035, 0.04), 0.6)
	var leather := U.mat(Color(0.025, 0.022, 0.022), 0.25, 0.2)
	var skin := U.mat(Color(0.33, 0.21, 0.14), 0.55)
	var hair := U.mat(Color(0.06, 0.04, 0.03), 0.85)
	var shades := U.mat(Color(0.01, 0.01, 0.01), 0.05, 0.9)
	# slim legs and torso
	U.part(visual, U.capsule(0.1, 0.95), black, Vector3(-0.12, 0.47, 0))
	U.part(visual, U.capsule(0.1, 0.95), black, Vector3(0.12, 0.47, 0))
	U.part(visual, U.capsule(0.21, 0.85), black, Vector3(0, 1.22, 0))
	# long black leather trenchcoat
	coat = U.part(visual, U.cyl(0.26, 0.46, 1.3), leather, Vector3(0, 0.98, -0.02))
	U.part(visual, U.cyl(0.19, 0.27, 0.2), leather, Vector3(0, 1.6, 0))
	# head
	U.part(visual, U.cyl(0.065, 0.075, 0.14), skin, Vector3(0, 1.67, 0))
	U.part(visual, U.sphere(0.155), skin, Vector3(0, 1.83, 0.01), Vector3.ZERO, Vector3(0.95, 1.12, 1.0))
	U.part(visual, U.box(Vector3(0.27, 0.055, 0.03)), shades, Vector3(0, 1.86, 0.15))
	U.part(visual, U.sphere(0.16), hair, Vector3(0, 1.89, -0.02), Vector3.ZERO, Vector3(1.02, 0.72, 1.02))
	# dreadlocks
	var loc_mesh := U.cyl(0.022, 0.028, 0.5)
	for i in range(15):
		var a := lerpf(-2.3, 2.3, i / 14.0)
		var pos := Vector3(sin(a) * 0.15, 1.66, -cos(a) * 0.14)
		U.part(visual, loc_mesh, hair, pos, Vector3(0.22 * cos(a), 0, 0.2 * sin(a)))
	# arms and silver blade
	U.part(visual, U.capsule(0.07, 0.72), leather, Vector3(-0.3, 1.2, 0), Vector3(0, 0, 0.1))
	arm_pivot = Node3D.new()
	arm_pivot.position = Vector3(0.3, 1.52, 0)
	visual.add_child(arm_pivot)
	U.part(arm_pivot, U.capsule(0.07, 0.72), leather, Vector3(0, -0.3, 0))
	U.part(arm_pivot, U.box(Vector3(0.035, 0.05, 1.05)), U.mat(Color(0.85, 0.88, 0.92), 0.12, 1.0), Vector3(0, -0.62, 0.5))
	U.part(arm_pivot, U.box(Vector3(0.14, 0.05, 0.05)), black, Vector3(0, -0.62, -0.02))


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.is_pressed() and Input.mouse_mode != Input.MOUSE_MODE_CAPTURED:
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
		get_viewport().set_input_as_handled()
		block_attack()
	elif event is InputEventMouseMotion and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		var mm := event as InputEventMouseMotion
		if lock_target != null:
			lock_flick(mm.relative.x) # locked: a mouse flick switches targets
			return
		cam_yaw -= mm.relative.x * Settings.mouse_look()
		cam_pitch = clampf(cam_pitch - mm.relative.y * Settings.mouse_look() * Settings.y_sign(), -1.1, 0.35)
		if mm.relative.length() > 0.5:
			manual_look()
	elif event.is_action_pressed("ui_cancel"):
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE


func _physics_process(delta: float) -> void:
	_interp_reset()
	if dead:
		velocity.x = 0.0
		velocity.z = 0.0
		velocity.y -= GRAVITY * delta
		move_and_slide()
		return
	_timers(delta)
	_sheath_tick(delta)
	var day: bool = main.is_day()

	var inp := Input.get_vector("move_left", "move_right", "move_forward", "move_back")
	_move_basis(inp)
	var dir := Basis(Vector3.UP, cam_yaw + _move_off) * Vector3(inp.x, 0.0, inp.y)
	if dir.length() > 1.0:
		dir = dir.normalized()
	var sprint_held := Input.is_action_pressed("sprint")
	if _sprint_toggle_t <= 0.0:
		_sprint_toggle_t = 1.0
		_sprint_toggle = bool(HFx.opt("toggle_sprint", false)) # settings: tap to toggle (polled 1/s)
	_sprint_toggle_t -= delta
	if _sprint_toggle:
		if Input.is_action_just_pressed("sprint"):
			_sprint_latched = not _sprint_latched
		if dir.length() <= 0.1 or exhausted:
			_sprint_latched = false # stopping (or running out of breath) ends the run
		sprint_held = _sprint_latched
	sprinting = sprint_held and dir.length() > 0.1 and (not exhausted or frenzy_t > 0.0)
	if sprinting and crouched and not set_crouch(false):
		sprinting = false # no room to stand: he stays low
	_crouch_input(delta)
	if Input.is_action_just_pressed("walk_toggle"):
		walk_mode = not walk_mode
	if sprinting and frenzy_t <= 0.0 and walk_vel.length() > WALK:
		_drain_stamina(SPRINT_STAMINA * delta, 0.25)
	_lock_tick(delta)
	# a part-tilted stick walks, a full push runs; the walk toggle and the crouch cap it
	var tilt := minf(dir.length(), 1.0)
	var cap_v := SolLoco.CROUCH_SPEED if crouched else (SolLoco.WALK_SPEED if walk_mode else INF)
	var spd := SPRINT if sprinting else SolLoco.speed_for_tilt(tilt, WALK, cap_v)
	if lock_target != null and not sprinting:
		spd = SolLoco.speed_for_tilt(tilt, WALK * LOCK_STRAFE, cap_v) # locked on: a measured strafe (sprint breaks into a run)
	if speed_boost_t > 0.0:
		spd *= 1.3
	if frenzy_t > 0.0:
		spd *= 1.25
	spd *= 1.0 + stat("speed") # PROGRESSION HOOK

	# Blood Dash (recharges faster in sunlight)
	dash_charges = minf(dash_charges + delta / (0.7 if day else 1.1) * (1.0 + stat("dash_rate")), MAX_DASH) # PROGRESSION HOOK
	if Input.is_action_just_pressed("dash") and dash_charges >= 1.0 and bite_t <= 0.0 and spend_stamina(DASH_STAMINA):
		set_crouch(false) # the dodge stands him up (unless a ceiling keeps him low)
		dash_charges -= 1.0
		dash_t = DASH_TIME
		since_dash = 0.0
		invuln_t = maxf(invuln_t, DASH_TIME + 0.12)
		dash_dir = dir.normalized() if dir.length() > 0.1 else _forward()
		collision_mask = 1 # phase through enemies
		dashed.emit(dash_dir)

	# jump / double jump
	if is_on_floor():
		jumps_left = 2
	else:
		velocity.y -= GRAVITY * delta
	if Input.is_action_just_pressed("jump") and not no_jump and jumps_left > 0 and bite_t <= 0.0 and set_crouch(false):
		velocity.y = JUMP if jumps_left == 2 else JUMP * 0.85
		jumps_left -= 1

	# the run ramps up over ACCEL_TIME and down over STOP_TIME (dash, lunge and the bite stay instant)
	var want := (dir / tilt if tilt > 0.001 else Vector3.ZERO) * spd
	# SMOOTHER GAMEPLAY: a swing roots him (it used to keep 30 % of the run under a planted-foot clip,
	# a slide); the step comes from the clip (foot lock below) and the lunge. Once the strike has landed
	# the stick cancels the follow-through back into the run.
	if swing_t > 0.0 or not pending.is_empty():
		want = Vector3.ZERO
	elif mod_anim != null and tilt > 0.1 and mod_anim.move_playing() and finisher_t <= 0.0 and dash_t <= 0.0:
		mod_anim.stop_moves()
	var ramp := spd / ACCEL_TIME if want.length() >= walk_vel.length() - 0.01 else maxf(walk_vel.length(), WALK) / STOP_TIME
	walk_vel = walk_vel.move_toward(want, ramp * delta)
	var hv := Vector3.ZERO
	if dash_t > 0.0:
		hv = dash_dir * DASH_SPEED
		velocity.y = maxf(velocity.y, 0.0)
		walk_vel = want # out of a dash at full stride
	elif bite_t > 0.0:
		hv = Vector3.ZERO
		walk_vel = Vector3.ZERO
	elif finisher_t > 0.0:
		hv = _forward() * lunge_speed if lunge_t > 0.0 else Vector3.ZERO # rooted in the execution
		walk_vel = Vector3.ZERO
	else:
		hv = walk_vel
		if lunge_t > 0.0:
			hv += _forward() * lunge_speed
	# SMOOTHER GAMEPLAY: the foot lock (sol_modular_anim.gd root_motion) moves him by the step the move
	# or hit clip takes, right after the tree poses him; not in the dash or the bite
	if mod_anim != null:
		mod_anim.rm_ok = dash_t <= 0.0 and bite_t <= 0.0
	velocity.x = hv.x
	velocity.z = hv.z
	move_and_slide()
	_track_safe_ground(delta)

	var strafing := false
	if dash_t > 0.0:
		facing = atan2(dash_dir.x, dash_dir.z)
	elif lock_target != null and not sprinting and bite_t <= 0.0:
		var tl: Vector3 = lock_target.global_position - global_position
		if Vector2(tl.x, tl.z).length() > 0.3:
			facing = atan2(tl.x, tl.z) # locked on: he keeps his chest on the target and strafes
		strafing = dir.length() > 0.1
	elif dir.length() > 0.1 and swing_t <= 0.0 and bite_t <= 0.0:
		facing = atan2(dir.x, dir.z)
	visual.rotation.y = lerp_angle(visual.rotation.y, facing, minf((TURN_FAST if swing_t > 0.0 else 16.0) * delta, 1.0))
	if mod_anim != null:
		mod_anim.set_strafe(atan2(dir.x, dir.z) - facing if strafing else 0.0, strafing and swing_t <= 0.0, delta)

	# actions
	if peaceful:
		prompt_text = "" # LAIR: no blade, no bite; the lair's stations own E / Y
		attack_buffer_t = 0.0
		return
	_combat_tick(delta)
	# input buffer: a press up to ATTACK_BUFFER s early (mid-swing, mid-bite) comes out the moment Sol can
	if Input.is_action_just_pressed("attack") and Time.get_ticks_msec() >= attack_block_until:
		attack_buffer_t = ATTACK_BUFFER
		set_crouch(false) # an attack stands him up (unless a ceiling keeps him low)
	if attack_buffer_t > 0.0:
		if attack_cd <= 0.0 and bite_t <= 0.0 and finisher_t <= 0.0 and (not exhausted or frenzy_t > 0.0) and _sword_ready():
			attack_buffer_t = 0.0
			_attack_pressed()
			if hold_t >= 0.0 and not Input.is_action_pressed("attack"):
				hold_t = -1.0 # a buffered tap, not a hold
		elif sheath == null or not sheath.busy():
			attack_buffer_t = maxf(attack_buffer_t - delta, 0.0) # (the draw holds the press until the grab)
	if Input.is_action_just_pressed("parry") and parry_cd <= 0.0 and bite_t <= 0.0 and finisher_t <= 0.0 and frenzy_t <= 0.0 \
			and spend_stamina(SolMoves.stamina_cost("parry")):
		draw_sword()
		_parry()
	var bite_target = _nearest_enemy(BITE_RANGE, 1)
	var fin = _finisher_target(true)
	finish_ready = fin != null
	bite_ready = bite_target != null or fin != null # E belongs to the finish / the bite then
	_finish_input(fin, bite_target, delta)
	var near_lair: bool = global_position.distance_to(main.lair_pos) < 3.5
	if Input.is_action_just_pressed("drink") and near_lair:
		main.drink_from_lair()

	prompt_text = ""
	var ek := "[Y]" if main.hud.using_pad else "[E]"
	if fin != null:
		prompt_text = (ek + "  Bite     hold  Finish") if bite_target != null and frenzy_t <= 0.0 else (ek + "  Finish")
	elif bite_target != null:
		prompt_text = ek + "  Bite"
	elif near_lair:
		if main.lair_stock > 0:
			prompt_text = ("[LB]" if main.hud.using_pad else "[F]") + "  DRINK BAGGED BLOOD  (%d left)" % main.lair_stock
		else:
			prompt_text = "BLOOD BANK EMPTY  —  restocks at sunrise"


# ---------------------------------------------------------------- the sword on his back (sol_sheath.gd)
## Can a swing start now? Sheathed: start the draw and say no (the buffered press fires on the grab).
func _sword_ready() -> bool:
	if sheath == null:
		return true
	if sheath.busy():
		return false
	if not sheath.drawn:
		sheath.draw()
		calm_t = 0.0
		return false
	return true


## Pull the sword if it is on his back (attack, parry, lock-on, an enemy winding up close by).
func draw_sword() -> void:
	calm_t = 0.0
	if sheath != null and (not sheath.drawn or sheath.phase == "stow"):
		sheath.draw()


## True while the sword rides in the scabbard (smoke test, HUD).
func sword_on_back() -> bool:
	return sheath != null and sheath.on_back()


func sword_in_hand() -> bool:
	return sheath == null or sheath.in_hand()


func _sheath_tick(delta: float) -> void:
	if sheath == null:
		return
	sheath.tick(delta)
	calm_t += delta
	if swing_t > 0.0 or since_hurt < 0.5 or finisher_t > 0.0:
		calm_t = 0.0
	_threat_t -= delta
	if _threat_t <= 0.0:
		_threat_t = 0.15
		var near := false
		for e in main.enemies_root.get_children():
			if e.get("dead") != false:
				continue
			var d2: float = e.global_position.distance_squared_to(global_position)
			if d2 > COMBAT_RANGE * COMBAT_RANGE:
				continue
			near = true
			if d2 < THREAT_RANGE * THREAT_RANGE and _winding_up(e):
				draw_sword()
				break
		if near:
			calm_t = 0.0
	if auto_sheathe and calm_t >= SHEATHE_AFTER and sheath.drawn and sheath.phase == "" and swing_t <= 0.0 and pending.is_empty() and not dead:
		sheath.sheathe()


static func _winding_up(e) -> bool:
	var w = e.get("windup_t")
	if w != null and float(w) > 0.0:
		return true
	var sp = e.get("special")
	if sp is String and (sp.ends_with("_windup") or sp == "claw"):
		return true
	return e.get("state") == "windup" # a boss


## QA2 #5: remember the last open ground Sol stood on; if he ever drops out of the world (a seam,
## a spawn inside a solid), put him back there (or on the nearest road) for a small blood cost.
func _track_safe_ground(delta: float) -> void:
	if main.below_world(global_position):
		recover_from_fall()
		return
	safe_check_t -= delta
	if safe_check_t <= 0.0 and is_on_floor():
		safe_check_t = 0.5
		if main.spot_clear(global_position):
			last_safe = global_position
			has_safe = true


func recover_from_fall() -> void:
	var to: Vector3 = main.safe_ground(last_safe if has_safe else global_position)
	global_position = to + Vector3(0, 0.3, 0)
	velocity = Vector3.ZERO
	walk_vel = Vector3.ZERO
	dash_t = 0.0
	collision_mask = 1 | 4
	hp = maxf(hp - max_hp * FALL_COST, 1.0)
	invuln_t = maxf(invuln_t, 1.0)
	shake = maxf(shake, 0.3)
	falls += 1
	main.hud.popup("You claw back out of the dark")


## ROUND 5 COMBAT CAMERA: the FOV (dash and sprint kicks, the punch-in), the arm (street, fight,
## boss, interior, execution), the over-the-shoulder offset against walls, and the clearance pass.
var _fov_base := 60.0
var _fight_arm := COMBAT_ARM
var _self_fade_nodes: Array = []


func _camera_tick(delta: float, real_dt: float) -> void:
	var rm: bool = Settings.reduce_motion
	var motion := 0.35 if rm else 1.0 # settings: reduce motion softens every camera kick
	var target_fov: float = Settings.fov # SETTINGS HOOK: field of view (the dash / sprint kicks ride on it)
	if dash_t > 0.0:
		target_fov += 20.0 * motion
	elif sprinting:
		target_fov += 8.0 * motion
	if finisher_t > 0.0:
		target_fov = 55.0 # the execution: the camera arm pulls in tight, then eases back out
	_fov_base = lerpf(_fov_base, target_fov, minf((8.0 if finisher_t > 0.0 else 10.0) * delta, 1.0))
	_punch_in = move_toward(_punch_in, 0.0, real_dt * 3.2)
	var pk := _punch_in * _punch_in * motion # sharp in, eased out
	camera.fov = _fov_base - 7.0 * pk
	# the fight: an enemy close, a lock-on; the camera stays in COMBAT_CALM s after the last one
	var locked: bool = lock_target != null and _lock_valid(lock_target)
	var foe = lock_target if locked else _combat_foe()
	if foe != null and not peaceful:
		_combat_hold = COMBAT_CALM
		_fight_arm = COMBAT_ARM
		if foe.has_method("parry_open"): # a boss: ease back out to frame him
			var br = foe.get("body_radius")
			_fight_arm = 4.4 + (clampf(float(br) * 0.9, 0.0, 1.6) if br != null else 0.0)
	else:
		_combat_hold = maxf(_combat_hold - real_dt, 0.0)
	var fighting := _combat_hold > 0.0
	combat_k = move_toward(combat_k, 1.0 if fighting else 0.0, real_dt * (1.5 if fighting else 0.8))
	var ek := combat_k * combat_k * (3.0 - 2.0 * combat_k)
	var ots := ots_camera()
	_pull_hold = maxf(_pull_hold - real_dt, 0.0)
	if _pull_hold <= 0.0:
		_pull_k = move_toward(_pull_k, 0.0, real_dt * 1.4)
	var arm: float
	if ots:
		cam_pitch = clampf(cam_pitch, OTS_PITCH.x, OTS_PITCH.y)
		pivot.rotation.x = cam_pitch
		var d: float = Settings.camera_distance
		var fight_ots: float = OTS_FIGHT * d if _fight_arm <= COMBAT_ARM else (2.4 + (_fight_arm - 4.4) * 0.7) * d
		arm = lerpf(OTS_ARM * d, fight_ots, ek)
		var pk2 := _pull_k * _pull_k * (3.0 - 2.0 * _pull_k)
		arm += OTS_PULL * pk2 * (0.5 if rm else 1.0)
		if arm_cap > 0.0 or cam_arm < COMBAT_ARM + 0.3: # an interior's arm caps it
			arm = minf(arm, cam_arm * (1.0 - 0.06 * ek))
		pk = 0.0 # over the shoulder, a connect kicks the FOV only (the arm is already close)
	else:
		pivot.rotation.x = cam_pitch + COMBAT_PITCH * ek
		arm = lerpf(cam_arm, _fight_arm, ek)
		if arm_cap > 0.0 or cam_arm < COMBAT_ARM + 0.3: # an interior keeps its own short arm (a touch shorter in a fight)
			arm = minf(arm, cam_arm * (1.0 - 0.06 * ek))
	if arm_cap > 0.0:
		arm = minf(arm, arm_cap) # MANOR HOOK
	if finisher_t > 0.0:
		arm = minf(arm, 2.7)
	_arm_goal = arm # the eased limits below aim at this, never at the arm as it is now (that would only ever ratchet in)
	_arm_hold = maxf(_arm_hold - real_dt, 0.0)
	if arm < _arm_cur or _arm_hold <= 0.0: # held a beat after a wall pulled it in: no creeping back into the wall every frame
		_arm_cur = lerpf(_arm_cur, arm, minf((7.0 if finisher_t > 0.0 else 3.0) * delta, 1.0))
	_shoulder_clear()
	spring.spring_length = _arm_cur
	_camera_obstruction() # may shorten spring_length (bodies, crowded lens, walls)
	if spring.spring_length < _arm_cur - 0.005:
		_arm_hold = ARM_HOLD
	_arm_cur = minf(_arm_cur, spring.spring_length) # ease back out from wherever a wall held it
	var final_len := maxf(spring.spring_length - 0.55 * pk, minf(spring.spring_length, CAM_MIN_ARM))
	var punch_amt := spring.spring_length - final_len # the punch-in's own pull (it stays sharp: _lens_ease leaves it out)
	spring.spring_length = final_len
	if final_len < CAM_MIN_ARM and _lens_q != null and not _lens_ok(spring.global_position + spring.global_transform.basis.z.normalized() * final_len, get_world_3d().direct_space_state):
		_shoulder_in() # even the shoulder is in the wall (a one-sided collider): the lens goes to his head
	# the spring places the lens on its next physics tick; place it now so a fast turn never shows a
	# frame from inside the wall
	# SMOOTHER GAMEPLAY 2: the arm's sphere cast again from where the pivot is this frame (the spring
	# casts on the physics tick, from the un-interpolated pivot: its hit lagged the lens by a tick and
	# the lens check below kept tripping and snapping the shoulder in)
	# A fatter cast (ARM_SOFT more) sees a door frame or a wall coming: the arm eases in ahead of it
	# (ARM_EASE m/s) rather than snapping in when the true cast touches, and whatever pulled it in, it
	# eases back out through _arm_cur
	var adir: Vector3 = spring.global_transform.basis.z.normalized()
	# LENS GUARD EASE: the instant limit is the lens's own clearance (LENS_HARD_R, well clear of the
	# near plane); the spring's fat CAM_RADIUS sphere is a comfort margin and only ever eases the arm in
	# (through _arm_ant below), so a door frame or a lintel brushing the fat sphere no longer snaps it
	var hard_len := _arm_cast(spring.global_position, adir, final_len, LENS_HARD_R)
	var goal := maxf(_arm_goal, final_len)
	var soft_len := _arm_cast(spring.global_position, adir, goal, CAM_RADIUS + ARM_SOFT)
	var la := _lookahead(spring.global_position)
	if la != Vector3.ZERO:
		soft_len = minf(soft_len, _arm_cast(spring.global_position + la, adir, goal, CAM_RADIUS))
	if _arm_ant < 0.0 or absf(_arm_ant - soft_len) > 3.0:
		_arm_ant = soft_len
	else:
		_arm_ant = move_toward(_arm_ant, soft_len, real_dt * (ARM_EASE if soft_len < _arm_ant else EASE_OUT))
	var lens_z: float = minf(hard_len, maxf(_arm_ant, minf(hard_len, CAM_MIN_ARM)))
	if _lens_q != null:
		# the last check on the lens itself: the spring's cast can start against a collider (the close
		# over-the-shoulder arm beside furniture, a manor corner) and its hit leave the lens inside it.
		# Then the lens goes in toward his head (he fades out there).
		var space := get_world_3d().direct_space_state
		var dirv: Vector3 = spring.global_transform.basis.z.normalized()
		if not _lens_ok(spring.global_position + dirv * lens_z, space):
			# first shorten the arm along the shoulder line (smooth); only when even the shortest arm
			# there is in the wall does the lens jump in to his head
			var along := _cam_search(spring.global_position, dirv, lens_z, space)
			if along >= CAM_MIN_ARM:
				lens_z = along
			else:
				_shoulder_in()
				if not _lens_ok(pivot.global_position + dirv * lens_z, space):
					lens_z = _cam_search(pivot.global_position, dirv, lens_z, space)
			spring.spring_length = lens_z # the spring's own physics tick places the lens no further out
	if lens_z < final_len - 0.01:
		if lens_z < _arm_cur - 0.005:
			_arm_hold = ARM_HOLD
		_arm_cur = minf(_arm_cur, lens_z)
	lens_z = _lens_ease(lens_z, punch_amt)
	_shoulder_in_apply()
	var toe: float = -OTS_TOE * shoulder_side * clampf(spring.position.x / OTS_SHOULDER, 0.0, 1.0) if ots else 0.0
	camera.transform = Transform3D(Basis(Vector3.UP, toe), Vector3(0.0, 0.0, lens_z))
	_self_fade()


var _arm_q: PhysicsShapeQueryParameters3D
var _arm_ant := -1.0
var _arm_hold := 0.0
var _arm_goal := 4.8
const ARM_HOLD := 0.35
const ARM_SOFT := 0.25
const ARM_EASE := 4.0
## LENS GUARD EASE: whatever pulls the lens in (a hard limit included), it gets there over a few frames
## instead of in one: an exponential ease at LENS_IN_K /s on real time (the same curve at 30, 60 or 144
## fps, however many physics ticks land in a frame), and it is never more than LENS_LAG_MAX behind
## (the lens keeps LENS_HARD_R of air at its limit and the near plane needs ~0.08 m, so for those few
## frames no wall shows). Out again at most LENS_OUT_MAX m/s (the eased limits upstream are slower).
const LENS_HARD_R := 0.22
const LENS_IN_K := 30.0
const LENS_LAG_MAX := 0.6
const LENS_OUT_MAX := 4.0
const SHOULDER_IN_K := 30.0
var _lens_s := -1.0
var _lens_piv := Vector3.ZERO


func _lens_ease(tgt: float, punch_amt: float) -> float:
	var dt := _real_dt()
	var raw := tgt + punch_amt # the geometry's limit without the punch-in (the punch stays sharp)
	var pp: Vector3 = pivot.global_position
	if _lens_s < 0.0 or pp.distance_to(_lens_piv) > INTERP_SNAP:
		_lens_s = raw # the first frame, or a teleport (a door, a cutscene)
	elif raw < _lens_s:
		_lens_s = maxf(raw + (_lens_s - raw) * exp(-LENS_IN_K * dt), raw)
		_lens_s = minf(_lens_s, raw + LENS_LAG_MAX)
	else:
		_lens_s = minf(raw, _lens_s + LENS_OUT_MAX * dt)
	_lens_piv = pp
	return maxf(_lens_s - punch_amt, 0.0)


## The shoulder comes in toward `to` (0: his head), eased over a few frames (see LENS_IN_K): a wall at
## his shoulder, or the last resort when even the shoulder point is in a wall. Several asks in a frame
## keep the tightest; _shoulder_in_apply eases toward it once a frame.
var _sx_in := INF


func _shoulder_in(to := 0.0) -> void:
	if absf(to) < absf(_sx_in):
		_sx_in = to


func _shoulder_in_apply() -> void:
	if _sx_in == INF:
		return
	var to := _sx_in
	_sx_in = INF
	var x: float = spring.position.x
	if absf(to) >= absf(x):
		return
	spring.position.x = to + (x - to) * exp(-SHOULDER_IN_K * _real_dt())


var _fit_q: PhysicsShapeQueryParameters3D
const FIT_RADII := [0.3, LENS_HARD_R, CAM_LENS, 0.08]


## The largest sphere (rmax, or one of FIT_RADII) that fits round `pt` without touching a collider; 0
## when even the smallest does not. A cast that starts already touching (a lintel just over his head, a
## door jamb at the shoulder) reports no room at all: the casts start with a sphere that fits instead.
func _fit_radius(pt: Vector3, rmax: float) -> float:
	if _fit_q == null:
		_fit_q = PhysicsShapeQueryParameters3D.new()
		_fit_q.shape = SphereShape3D.new()
		_fit_q.collision_mask = 1 | 512
		_fit_q.exclude = [get_rid()]
	var space := get_world_3d().direct_space_state
	var sh := _fit_q.shape as SphereShape3D
	_fit_q.transform = Transform3D(Basis(), pt)
	sh.radius = rmax
	if space.intersect_shape(_fit_q, 1).is_empty():
		return rmax
	for r in FIT_RADII:
		if r < rmax:
			sh.radius = r
			if space.intersect_shape(_fit_q, 1).is_empty():
				return r
	return 0.0


## How far the camera's sphere gets from `o` along `dirv` (SpringArm3D's own cast, run this frame).
func _arm_cast(o: Vector3, dirv: Vector3, length: float, radius: float) -> float:
	if not is_inside_tree():
		return length
	if _arm_q == null:
		_arm_q = PhysicsShapeQueryParameters3D.new()
		_arm_q.shape = SphereShape3D.new()
		_arm_q.collision_mask = spring.collision_mask
		_arm_q.exclude = [get_rid()]
	var r0 := _fit_radius(o, radius)
	if r0 <= 0.0:
		return 0.0
	(_arm_q.shape as SphereShape3D).radius = r0
	_arm_q.transform = Transform3D(Basis(), o)
	_arm_q.motion = dirv * length
	var r := get_world_3d().direct_space_state.cast_motion(_arm_q)
	if r.size() == 0 or r[0] >= 1.0:
		return length
	return maxf(length * r[0] - spring.margin, 0.0)


## Over the shoulder (the default) or the classic chase camera (Settings.camera_mode).
func ots_camera() -> bool:
	return int(Settings.camera_mode) == 0


## A big move (a kick, an Art): the over-the-shoulder arm backs off for `hold` s so it reads, then
## returns. (The classic camera is far enough out already.)
func cam_pull_out(k: float, hold := 0.6) -> void:
	_pull_k = clampf(maxf(_pull_k, k), 0.0, 1.0)
	_pull_hold = maxf(_pull_hold, hold)


## QA4 #3: in a small room an NPC (map/cemetery_office.gd sets look_hint to Lionel) drifts into frame
## when the player isn't steering the camera: the camera eases round behind Sol toward him.
func _look_hint_tick(dt: float) -> void:
	_look_idle += dt
	if look_hint == null or not is_instance_valid(look_hint) or (lock_target != null) or _look_idle < 1.0:
		return
	var to: Vector3 = look_hint.global_position - global_position
	to.y = 0.0
	if to.length() > 7.0 or to.length() < 0.3:
		return
	var want := atan2(-to.x, -to.z) + 0.18 # behind Sol, Lionel a touch left of him
	cam_yaw = lerp_angle(cam_yaw, want, minf(1.6 * dt, 1.0))
	cam_pitch = lerpf(cam_pitch, maxf(cam_pitch, -0.35), minf(1.6 * dt, 1.0))


## CAMERA FOLLOW (owner, Dec 17: "the camera should move with the character"): while Sol walks and
## nobody has steered the camera for FOLLOW_DELAY s, the yaw eases round behind his heading and the
## pitch drifts back to FOLLOW_PITCH_HOME. Calm and weighty: the turn rate is FOLLOW_K x the yaw error
## (gentle at a walk, firmer at a run), scaled by how sideways he is going (full to ~100 degrees off,
## none within ~15 degrees of straight at the lens, so backing up never spins it), capped, and the
## camera's own turn rate eases toward it over FOLLOW_TAU s (exponential on real time: the same curve at
## 30, 60 or 144 fps, no snap in or out). Off with a lock-on, in a fight's framing, in a cutscene (his
## physics off), with a look hint, mid-finisher / bite, and in Options (Settings.camera_follow). Mouse,
## right stick and touch look (manual_look) override at once and hold it off for FOLLOW_DELAY s; so does
## any other code that sets cam_yaw (a door, a cutscene, a test steering the view).
## No feedback loop: the stick moves him relative to cam_yaw + _move_off. The follow's own turn goes into
## _move_off the other way, so a held stick keeps him walking the same way in the world while the camera
## swings behind him (he does not run circles); turning the stick, or letting it go, hands the offset
## back (_move_basis), so once the camera is behind him "forward" is where he is going.
const FOLLOW_DELAY := 0.5
const FOLLOW_RAMP := 0.4 # s the follow fades in over once it may run
const FOLLOW_K_WALK := 1.7 # 1/s: turn rate per radian of error, a walk / the run
const FOLLOW_K_RUN := 2.6
const FOLLOW_RATE_WALK := 1.3 # rad/s: the fastest it turns at a walk / a sprint
const FOLLOW_RATE_RUN := 2.0
const FOLLOW_TAU := 0.18 # s: the turn rate eases toward its target over this
const FOLLOW_MIN_SPEED := 0.6 # m/s
const FOLLOW_PITCH_HOME := -0.2
const FOLLOW_PITCH_K := 0.9 # 1/s
var _fol_gain := 0.0
var _fol_v := 0.0 # rad/s: the follow's current turn rate
var _fol_ext_t := 9.0 # s since something other than the follow set cam_yaw
var _fol_yaw_seen := 0.0
var _move_off := 0.0 # radians: the stick's frame = cam_yaw + this
var _stick_prev := Vector2.ZERO
var follow_turned := 0.0 # radians the follow has turned the camera (tests)


## The player steered the camera (mouse, right stick, touch drag): the follow lets go at once.
func manual_look() -> void:
	_look_idle = 0.0
	_fol_gain = 0.0
	_fol_v = 0.0


## The stick's frame (physics tick): the follow's turn is held in _move_off while the stick stays where
## it is; as the stick turns (by up to as much as it turns) or is let go, the frame returns to the
## camera's. Moving the stick from "right" to "up" once the camera is behind him keeps him going
## straight; "down" turns him back toward the lens, as the screen says it should.
func _move_basis(inp: Vector2) -> void:
	if inp.length() < 0.15 or lock_target != null:
		_move_off = 0.0
		_stick_prev = Vector2.ZERO
		return
	if _stick_prev != Vector2.ZERO:
		_move_off = move_toward(_move_off, 0.0, absf(_stick_prev.angle_to(inp)))
	_stick_prev = inp


func _follow_tick(dt: float) -> void:
	if absf(wrapf(cam_yaw - _fol_yaw_seen, -PI, PI)) > 1e-5:
		_fol_ext_t = 0.0 # someone else turned the camera (a lock-on, a door, the look hint, a test)
	else:
		_fol_ext_t += dt
	if dt <= 0.0:
		return
	var hv := Vector2(walk_vel.x, walk_vel.z)
	var spd := hv.length()
	var steered := _look_idle < FOLLOW_DELAY or _fol_ext_t < FOLLOW_DELAY
	var ok: bool = Settings.camera_follow and is_physics_processing() and not dead and not steered \
		and lock_target == null and (look_hint == null or not is_instance_valid(look_hint)) \
		and combat_k < 0.05 and finisher_t <= 0.0 and bite_t <= 0.0 and spd > FOLLOW_MIN_SPEED
	if steered:
		_fol_gain = 0.0
		_fol_v = 0.0
		return
	_fol_gain = move_toward(_fol_gain, 1.0 if ok else 0.0, dt / FOLLOW_RAMP)
	var want := 0.0
	var run := clampf((spd - WALK) / (SPRINT - WALK), 0.0, 1.0)
	var pace := clampf(spd / WALK, 0.35, 1.0) # a slow walk turns it gently
	if _fol_gain > 0.0 and spd > 0.1:
		var err := wrapf(atan2(-hv.x, -hv.y) - cam_yaw, -PI, PI)
		var side := 1.0 - smoothstep(deg_to_rad(100.0), deg_to_rad(165.0), absf(err))
		var k: float = lerpf(FOLLOW_K_WALK, FOLLOW_K_RUN, run) * pace * side * _fol_gain * clampf(Settings.camera_follow_strength, 0.0, 2.0)
		var cap: float = lerpf(FOLLOW_RATE_WALK, FOLLOW_RATE_RUN, run) * pace
		want = clampf(err * k, -cap, cap)
	_fol_v = lerpf(want, _fol_v, exp(-dt / FOLLOW_TAU))
	if absf(_fol_v) < 1e-4 and want == 0.0:
		_fol_v = 0.0
	var d := _fol_v * dt
	if d != 0.0:
		cam_yaw += d
		_move_off = wrapf(_move_off - d, -PI, PI)
		follow_turned += absf(d)
	if _fol_gain > 0.0:
		var pk := 1.0 - exp(-FOLLOW_PITCH_K * pace * _fol_gain * clampf(Settings.camera_follow_strength, 0.0, 2.0) * dt)
		cam_pitch = lerpf(cam_pitch, FOLLOW_PITCH_HOME, pk)


## A heavy connect (a kick, a heavy or a finisher strike): a short punch-in of the arm and the FOV.
## `k` 0..1; reduce motion scales it down (_camera_tick).
func cam_punch_in(k: float) -> void:
	_punch_in = clampf(maxf(_punch_in, k), 0.0, 1.0)
	_combat_hold = COMBAT_CALM


## The nearest enemy close enough to put the camera in its fight framing (null when calm).
func _combat_foe():
	if main == null or main.enemies_root == null:
		return null
	var best = null
	var best_d := COMBAT_CAM_RANGE
	for e in main.enemies_root.get_children():
		if not (e is Node3D) or e.get("dead") == true or e.get("dormant") == true:
			continue
		var br = e.get("body_radius")
		var d: float = e.global_position.distance_to(global_position) - (float(br) if br != null else 0.0)
		if d < best_d:
			best_d = d
			best = e
	return best


## The over-the-shoulder offset shrinks when a wall is at his right (the arm would start inside it).
var _shoulder_q: PhysicsShapeQueryParameters3D


const SHOULDER_SOFT := 0.35


func _shoulder_clear() -> void:
	if not is_inside_tree():
		return
	var space := get_world_3d().direct_space_state
	if _shoulder_q == null:
		_shoulder_q = PhysicsShapeQueryParameters3D.new()
		var sh := SphereShape3D.new()
		sh.radius = CAM_RADIUS # the spring's own sphere: it must never start the cast already touching a wall
		_shoulder_q.shape = sh
		_shoulder_q.collision_mask = 1 | 512
		_shoulder_q.exclude = [get_rid()]
	var right: Vector3 = pivot.global_transform.basis.x.normalized()
	var full: float = (OTS_SHOULDER if ots_camera() else CAM_SHOULDER) * shoulder_side
	var sph := _shoulder_q.shape as SphereShape3D
	# LENS GUARD EASE: the instant limit keeps the lens's own clearance (LENS_HARD_R), from a sphere that
	# fits round his head (a lintel over it no longer reads as "no room at his shoulder"); the fatter
	# casts below ease the shoulder in
	var r_hard := _fit_radius(pivot.global_position, LENS_HARD_R)
	var hard := 0.0
	if r_hard > 0.0:
		sph.radius = r_hard
		_shoulder_q.transform = Transform3D(Basis(), pivot.global_position)
		_shoulder_q.motion = right * full
		var r := space.cast_motion(_shoulder_q)
		hard = full * (r[0] if r.size() > 0 else 1.0)
	# SMOOTHER GAMEPLAY 2: a second, fatter cast sees the wall coming (SHOULDER_SOFT m sooner), so the
	# shoulder eases in ahead of it instead of popping half a metre sideways in one frame; the hard
	# limit above still holds at once if a wall gets there first (a sharp turn into a corner)
	_shoulder_q.transform = Transform3D(Basis(), pivot.global_position)
	_shoulder_q.motion = right * full
	sph.radius = _fit_radius(pivot.global_position, CAM_RADIUS + SHOULDER_SOFT)
	var soft_k := 0.0
	if sph.radius > 0.0:
		var rs := space.cast_motion(_shoulder_q)
		soft_k = rs[0] if rs.size() > 0 else 1.0
	var la := _lookahead(pivot.global_position) # and from where he is walking to
	if la != Vector3.ZERO:
		sph.radius = _fit_radius(pivot.global_position + la, CAM_RADIUS)
		if sph.radius > 0.0:
			_shoulder_q.transform = Transform3D(Basis(), pivot.global_position + la)
			var rl := space.cast_motion(_shoulder_q)
			soft_k = minf(soft_k, rl[0] if rl.size() > 0 else 1.0)
	sph.radius = CAM_RADIUS
	var want: float = minf(absf(hard), absf(full) * soft_k) * signf(full)
	var dt := _real_dt()
	if absf(hard) < absf(spring.position.x) and signf(hard) != -signf(spring.position.x):
		_shoulder_in(hard) # eased over a few frames, not one (LENS_IN_K)
	elif absf(want) < absf(spring.position.x) and signf(want) == signf(spring.position.x):
		spring.position.x = move_toward(spring.position.x, want, dt * 5.0)
	else:
		spring.position.x = move_toward(spring.position.x, want, dt * (4.0 if signf(want) != signf(spring.position.x) else 1.5))


## Sol fades out when the lens is pressed right behind his head (a tight corner indoors).
func _self_fade() -> void:
	var d: float = camera.global_position.distance_to(pivot.global_position)
	var f := clampf((1.3 - d) / 0.6, 0.0, 1.0) * 0.8
	if absf(f - cam_self_fade) < 0.04 and not (f == 0.0 and cam_self_fade > 0.0):
		return
	if cam_self_fade == 0.0 and f > 0.0:
		_self_fade_nodes = visual.find_children("*", "GeometryInstance3D", true, false)
	cam_self_fade = f
	for n in _self_fade_nodes:
		if is_instance_valid(n):
			(n as GeometryInstance3D).transparency = f
	if f == 0.0:
		_self_fade_nodes.clear()


## QA2 #8: the lens never sits inside a body. A street enemy the camera is inside is hidden for
## those frames; a boss (too big to hide) pulls the camera arm in short of its body instead.
var cam_hidden := {} # enemy -> true while its visual is hidden from the lens


func _camera_obstruction() -> void:
	var o: Vector3 = spring.global_position
	var dirv: Vector3 = spring.global_transform.basis.z.normalized()
	var want: float = spring.spring_length
	if main == null or main.get("enemies_root") == null:
		# the lair (no enemies, no city): the hard lens guarantee still holds (WORLD SCALE: the
		# closer over-the-shoulder arm puts the lens beside the lair's furniture)
		want = minf(want, _cam_safe_length(o, dirv, want))
		if want < spring.spring_length:
			spring.spring_length = want
		if want < 0.05 and _lens_q != null and not _lens_ok(o, get_world_3d().direct_space_state):
			_shoulder_in()
		return
	var cp: Vector3 = camera.global_position
	for e in main.enemies_root.get_children():
		if not (e is Node3D) or e.get("dead") == true:
			continue
		var ep: Vector3 = e.global_position
		if ep.distance_squared_to(o) > 81.0:
			continue
		if e.has_method("parry_open"): # a boss
			var t := _ray_cylinder(o, dirv, ep, float(e.get("body_radius")) + 0.4, float(e.get("body_height")) + 0.3, want)
			if t >= 0.0:
				want = minf(want, maxf(t - 0.15, 0.9))
		else:
			var v = e.get("visual")
			if v is Node3D:
				var d := Vector2(cp.x - ep.x, cp.z - ep.z).length()
				if d < 0.8 and cp.y > ep.y - 0.3 and cp.y < ep.y + 2.7:
					_cam_hide(e, true)
	# SMOOTHER GAMEPLAY 2: the comfort pass (open air round the lens) is a preference, not a guarantee:
	# it eases the arm in (CLEAR_EASE m/s) instead of snapping it, so a post or a gallery column
	# sliding past, or its binary search stepping, no longer pops the lens. The hard checks below stay
	# instant.
	var goal := maxf(_arm_goal, want)
	var comfort := _cam_clear_length(o, dirv, goal)
	if _clear_len < 0.0 or absf(_clear_len - comfort) > 3.0:
		_clear_len = comfort
	else: # (out again gently too: a binary search stepping up and down must not flicker the arm)
		_clear_len = move_toward(_clear_len, comfort, _real_dt() * (CLEAR_EASE if comfort < _clear_len else EASE_OUT))
	want = minf(want, _clear_len)
	# the hard lens check, and the same check from where he will be in a moment (LOOKAHEAD): a door
	# frame or a corner he is walking into starts easing the arm in before it is needed (SAFE_EASE m/s),
	# so the hard check rarely has to snap it
	var safe := _cam_safe_length(o, dirv, want)
	var ahead := _lookahead(o)
	var pred := _cam_safe_length(o, dirv, goal) if goal > want + 0.01 else safe
	if ahead != Vector3.ZERO:
		pred = minf(pred, _cam_safe_length(o + ahead, dirv, goal))
	if _safe_ant < 0.0 or absf(_safe_ant - pred) > 3.0:
		_safe_ant = pred
	else:
		_safe_ant = move_toward(_safe_ant, pred, _real_dt() * (SAFE_EASE if pred < _safe_ant else EASE_OUT))
	want = minf(safe, maxf(minf(want, _safe_ant), minf(safe, CAM_MIN_ARM)))
	if want < spring.spring_length:
		spring.spring_length = want
	# the last resort: pressed so tight that even the shoulder point is in the wall (a manor corner,
	# smoke test 1 in 64 samples), the lens comes in to the middle of his head (he fades out there)
	if want < 0.05 and _lens_q != null and not _lens_ok(o, get_world_3d().direct_space_state):
		_shoulder_in()
	# give back the ones the lens has left
	cp = o + dirv * minf(spring.spring_length, spring.get_hit_length())
	for e in cam_hidden.keys():
		if not is_instance_valid(e):
			cam_hidden.erase(e)
			continue
		var ep: Vector3 = e.global_position
		var d := Vector2(cp.x - ep.x, cp.z - ep.z).length()
		if e.get("dead") == true or d >= 0.9 or cp.y <= ep.y - 0.4 or cp.y >= ep.y + 2.8:
			_cam_hide(e, false)


func _cam_hide(e, on: bool) -> void:
	var v = e.get("visual")
	if v is Node3D:
		v.visible = not on
	var bar = e.get("hp_bar") # its own visibility belongs to enemy.gd; fade it instead
	if bar is GeometryInstance3D:
		bar.transparency = 1.0 if on else 0.0
	if on:
		cam_hidden[e] = true
	else:
		cam_hidden.erase(e)


## QA2 #8: how far out the camera can sit along the arm with CAM_CLEAR of open air round the lens
## (the sphere cast only guards the line; posts, gallery columns and walls just beside it still
## filled the frame). Binary search, only when the full length is crowded.
const CAM_CLEAR := 0.6
const CLEAR_EASE := 3.0
const SAFE_EASE := 4.0
const EASE_OUT := 1.5 # m/s the eased limits let the arm back out
const LOOKAHEAD := 0.25 # s of his current velocity the camera looks ahead for walls (at most 0.8 m)
var _safe_ant := -1.0


## How far the camera's origin `o` will have moved in LOOKAHEAD s at his current ground speed (zero
## when standing), stopping short of a wall in the way (walking up to a wall never pulls the arm in).
func _lookahead(o: Vector3) -> Vector3:
	var v := Vector3(velocity.x, 0.0, velocity.z)
	if v.length() < 0.5 or not is_inside_tree():
		return Vector3.ZERO
	var la := (v * LOOKAHEAD).limit_length(0.8)
	if _lens_ray == null:
		return Vector3.ZERO
	var q := PhysicsRayQueryParameters3D.create(o, o + la * (1.0 + 0.45 / la.length()), 1 | 512, [get_rid()])
	var hit := get_world_3d().direct_space_state.intersect_ray(q)
	if not hit.is_empty():
		var room: float = o.distance_to(hit.position) - 0.45
		if room <= 0.05:
			return Vector3.ZERO
		la = la.limit_length(room)
	return la
var _cam_probe: PhysicsShapeQueryParameters3D


func _cam_crowded(pt: Vector3, space: PhysicsDirectSpaceState3D) -> bool:
	var above: float = pt.y - main.ground_y(pt.x, pt.z)
	var r := clampf(above - 0.15, 0.25, CAM_CLEAR) # never "crowded" by the street under it
	(_cam_probe.shape as SphereShape3D).radius = r
	_cam_probe.transform = Transform3D(Basis(), pt)
	return not space.intersect_shape(_cam_probe, 1).is_empty()


func _cam_clear_length(o: Vector3, dirv: Vector3, length: float) -> float:
	if not is_inside_tree() or length <= 1.0:
		return length
	var space := get_world_3d().direct_space_state
	if _cam_probe == null:
		_cam_probe = PhysicsShapeQueryParameters3D.new()
		_cam_probe.shape = SphereShape3D.new()
		_cam_probe.collision_mask = 1 | 512
		_cam_probe.exclude = [get_rid()]
	if not _cam_crowded(o + dirv * length, space):
		return length
	var lo := 1.0
	var hi := length
	for i in 5:
		var mid := (lo + hi) * 0.5
		if _cam_crowded(o + dirv * mid, space):
			hi = mid
		else:
			lo = mid
	return lo


## ROUND 5: the hard guarantee under the comfort pass above. The lens point needs CAM_LENS of open air
## and a clear line from Sol's head (the spring's sphere cast misses walls it starts inside, and thin
## or one-sided interior walls); otherwise the arm shortens, down to CAM_MIN_ARM.
var _lens_q: PhysicsShapeQueryParameters3D
var _lens_ray: PhysicsRayQueryParameters3D


func _lens_ok(pt: Vector3, space: PhysicsDirectSpaceState3D) -> bool:
	_lens_q.transform = Transform3D(Basis(), pt)
	if not space.intersect_shape(_lens_q, 1).is_empty():
		return false
	_lens_ray.from = pivot.global_position
	_lens_ray.to = pt
	return space.intersect_ray(_lens_ray).is_empty()


func _cam_safe_length(o: Vector3, dirv: Vector3, length: float) -> float:
	if not is_inside_tree():
		return length
	var space := get_world_3d().direct_space_state
	if _lens_q == null:
		_lens_q = PhysicsShapeQueryParameters3D.new()
		var sh := SphereShape3D.new()
		sh.radius = CAM_LENS
		_lens_q.shape = sh
		_lens_q.collision_mask = 1 | 512
		_lens_q.exclude = [get_rid()]
		_lens_ray = PhysicsRayQueryParameters3D.create(Vector3.ZERO, Vector3.ONE, 1 | 512, [get_rid()])
	# first ask for a roomier 0.32 m round the lens (a fridge door, a hanging bag or a door frame
	# filling half the frame reads as clipping too); fall back to the hard CAM_LENS
	(_lens_q.shape as SphereShape3D).radius = 0.32
	var soft := _cam_search(o, dirv, length, space)
	(_lens_q.shape as SphereShape3D).radius = CAM_LENS
	if soft > CAM_MIN_ARM + 0.4:
		return soft
	return maxf(soft, _cam_search(o, dirv, length, space))


func _cam_search(o: Vector3, dirv: Vector3, length: float, space: PhysicsDirectSpaceState3D) -> float:
	if _lens_ok(o + dirv * length, space):
		return length
	var lo := CAM_MIN_ARM
	if not _lens_ok(o + dirv * lo, space):
		lo = 0.0 # pressed into a corner: the lens sits at the (wall-clamped) shoulder
	var hi := length
	for i in 8: # (fine steps: a coarse search flickers the arm by its step as he moves)
		var mid := (lo + hi) * 0.5
		if _lens_ok(o + dirv * mid, space):
			lo = mid
		else:
			hi = mid
	return lo


## Distance along the ray (o, unit dir) to where it enters an upright cylinder at base c, or -1.
static func _ray_cylinder(o: Vector3, dir: Vector3, c: Vector3, r: float, h: float, max_t: float) -> float:
	var f := Vector2(o.x - c.x, o.z - c.z)
	var d := Vector2(dir.x, dir.z)
	var a := d.dot(d)
	var cc := f.dot(f) - r * r
	if cc <= 0.0:
		return 0.0 # the pivot itself is inside (pressed against it)
	if a < 1e-5:
		return -1.0
	var b := 2.0 * f.dot(d)
	var disc := b * b - 4.0 * a * cc
	if disc < 0.0:
		return -1.0
	var t := (-b - sqrt(disc)) / (2.0 * a)
	if t < 0.0 or t > max_t:
		return -1.0
	var y := o.y + dir.y * t
	if y < c.y - 0.2 or y > c.y + h:
		return -1.0
	return t


## Ignore attack input briefly (the click that starts the game or grabs the mouse).
func block_attack() -> void:
	attack_block_until = Time.get_ticks_msec() + 200


## True if Sol started a Blood Dash within the last `window` game seconds.
func dashed_recently(window: float = 0.22) -> bool:
	return since_dash <= window


func _forward() -> Vector3:
	return Vector3(sin(facing), 0.0, cos(facing))


func _timers(delta: float) -> void:
	if dash_t > 0.0:
		dash_t -= delta
		if dash_t <= 0.0:
			collision_mask = 1 | 4
	invuln_t = maxf(invuln_t - delta, 0.0)
	since_dash += delta
	since_hurt += delta
	attack_cd = maxf(attack_cd - delta, 0.0)
	combo_t = maxf(combo_t - delta, 0.0)
	swing_t = maxf(swing_t - delta, 0.0)
	_lunge_tick()
	_track_tick(delta)
	lunge_t = maxf(lunge_t - delta, 0.0)
	bite_t = maxf(bite_t - delta, 0.0)
	speed_boost_t = maxf(speed_boost_t - delta, 0.0)
	rage_t = maxf(rage_t - delta, 0.0)
	if burn_t > 0.0:
		burn_t -= delta
		hp -= 3.0 * delta
	_stamina_tick(delta)
	if frenzy_t > 0.0:
		frenzy_t -= delta
		# the cost: blood drains while the beast is loose (it never kills on its own)
		var floor_hp := max_hp * FRENZY_FLOOR
		if hp > floor_hp:
			hp = maxf(hp - frenzy_drain * delta, floor_hp)
		if frenzy_t <= 0.0:
			hunger = 55.0
			main.hud.popup("The frenzy fades...")
	else:
		hunger = maxf(hunger - 0.6 * delta, 0.0)
	# Daywalker: stay human and the sun slowly heals you (out of combat)
	if hunger < 30.0 and main.daylight() > 0.3 and since_hurt > 4.0:
		hp = minf(hp + SUN_HEAL * (1.0 + stat("sun_heal")) * delta, max_hp) # PROGRESSION HOOK
	if hp <= 0.0:
		_die()


## The edge's share of the blade's damage (1 sharp .. EDGE_DMG_MIN dull); a borrowed weapon doesn't dull.
func edge_mult() -> float:
	return 1.0 if not borrowed.is_empty() else lerpf(EDGE_DMG_MIN, 1.0, edge)


## A blade blow landed: the edge wears a little (never below 0, never breaks).
func dull(amount := EDGE_PER_HIT) -> void:
	if not borrowed.is_empty():
		return
	edge = maxf(edge - amount, 0.0)
	_store_edge()


func sharpen() -> void:
	edge = 1.0
	_store_edge()


func _store_edge() -> void:
	if main != null and main.get("hunt") != null:
		load("res://scripts/hunt/hunt_meta.gd").ensure()["edge"] = edge


## Pick up an enemy's dropped weapon: {id (item_db look), name, swings, dmg}. His own blade goes to its
## scabbard; the borrowed one swings heavy until it breaks.
func take_borrowed(w: Dictionary) -> void:
	if not borrowed.is_empty():
		_break_borrowed(false)
	borrowed = w.duplicate()
	borrowed_swings = int(w.get("swings", 6))
	set_weapon_visual(ItemDBR.make(String(w.id)))
	if sheath != null and main != null and main.get("inventory") != null:
		sheath.use_item(main.inventory.weapon) # his own sword's scabbard stays on his back
	if not attacked.is_connected(_on_borrowed_swing):
		attacked.connect(_on_borrowed_swing)
	draw_sword()


func _on_borrowed_swing(_combo: int, _fwd: Vector3) -> void:
	if borrowed.is_empty():
		return
	borrowed_swings -= 1
	if borrowed_swings <= 0:
		var b := borrowed
		get_tree().create_timer(0.45, false).timeout.connect(func():
			if is_same(borrowed, b):
				_break_borrowed(true))


## The borrowed weapon gives out (or is swapped): splinters, his own blade back in hand.
func _break_borrowed(snap: bool) -> void:
	if borrowed.is_empty():
		return
	borrowed = {}
	borrowed_swings = 0
	if snap:
		borrowed_breaks += 1
		var at := global_position + _forward() * 0.7 + Vector3(0, 1.1, 0)
		HFx.puff(main, at, Color(0.22, 0.2, 0.18), 6, 0.04, 1.6) # splinters
		Audio.play_at("kick_impact", at, -4.0, 0.2) # AUDIO HOOK: it snaps
	if main != null and main.get("inventory") != null:
		set_weapon_visual(main.inventory.weapon)


func damage_mult() -> float:
	var m := 1.0
	if rage_t > 0.0:
		m *= 1.5
	if hunger >= 60.0:
		m *= 1.25
	if frenzy_t > 0.0:
		m *= frenzy_dmg_mult
	# PROGRESSION HOOK: rank, Vows and charms
	m *= 1.0 + stat("dmg")
	if main != null and not main.is_day():
		m *= 1.0 + stat("night_dmg")
	return m


# ---------------------------------------------------------------- progression hooks
## A stat from progression.gd (rank + Vows + equipment); 0 when there is none.
func stat(key: String) -> float:
	if main == null or main.get("progression") == null:
		return 0.0
	return main.progression.stat(key)


## The equipped blade's numbers: {dmg, spd, reach}. Sol's own silver blade is 14 / 1.0 / 0.
func weapon_stats() -> Dictionary:
	if not borrowed.is_empty():
		var bw: Dictionary = ItemDBR.weapon_stats(ItemDBR.make(String(borrowed.id))).duplicate()
		bw.dmg = float(borrowed.get("dmg", bw.get("dmg", 20.0)))
		return bw
	if main == null or main.get("progression") == null:
		return {"dmg": 14.0 * edge_mult(), "spd": 1.0, "reach": 0.0}
	var w: Dictionary = main.progression.weapon_stats().duplicate()
	w.dmg = float(w.get("dmg", 14.0)) * edge_mult() # RE-style: a dull edge cuts less
	return w


## Extra damage against a kind of enemy (silver vs the Pack, sun-steel vs the Court).
func _vs_mult(e) -> float:
	var aff: float = arsenal.affinity_mult(e) if arsenal != null else 1.0 # silver / holy / fire (arsenal.gd)
	return (1.0 + (stat("vs_vamp") if e.kind == 0 else stat("vs_wolf"))) * aff


func _bite_mult() -> float:
	return 1.0 + stat("bite_heal")


## Show the equipped weapon in Sol's hand. Hides the default blade mesh and puts the
## item's blade (items/weapon_visual.gd — swap in a real sword model there) in its place.
## Round 5: a two-handed weapon (arsenal_data.gd "two_hand") tells the animation where its second grip
## is, in the RightHand bone's space: the grip socket (HandR/Blade) * the weapon * its GripL marker.
## sol_grip_ik.gd then closes the left fist there while he fights.
func _fit_two_hand(item: Dictionary) -> void:
	if mod_anim == null:
		return
	var two: bool = bool(WeaponVisual.type_data(item).get("two_hand", false))
	var gl: Node3D = weapon_visual.get_node_or_null("GripL") as Node3D if weapon_visual != null else null
	var socket: Node3D = sheath.hand_socket if sheath != null else visual.find_child("Blade", true, false) as Node3D
	if not two or gl == null or socket == null:
		mod_anim.set_two_hand(false)
		return
	mod_anim.set_two_hand(true, socket.transform * weapon_visual.transform * gl.transform)


## The fists round the grip (scripts/sol_hand_grip.gd: the rig has no finger bones, so the fist mesh's
## finger tunnel is opened to the weapon's grip instead of curling fingers). The right fist always; the
## left one is a closed fist (the mirrored right) for a weapon held in both hands or a pair, swapped in
## by sol_modular_anim.gd while the left hand grips.
func _fit_hands(item: Dictionary) -> void:
	var socket: Node3D = sheath.hand_socket if sheath != null else visual.find_child("Blade", true, false) as Node3D
	var hr := socket.get_parent() if socket != null else null
	var fist := hr.get_node_or_null("HandMesh") as MeshInstance3D if hr != null else null
	if fist == null:
		return
	if not fist.has_meta("src_mesh"):
		fist.set_meta("src_mesh", fist.mesh)
	var fit: Dictionary = weapon_visual.get_meta("grip_fit", {}) if weapon_visual != null else {}
	var r: float = float(fit.get("r", HandGrip.GRIP_R + 0.002)) # a hand-built grip: the forge's ~1.7 cm
	var sock_r: Transform3D = fist.transform.affine_inverse() * socket.transform # the tunnel in the fist mesh's own space
	fist.mesh = HandGrip.fist_mesh(fist.get_meta("src_mesh"), sock_r, r)
	var bl := visual.find_child("BladeL", true, false) as Node3D
	var hl := bl.get_parent() if bl != null else null
	var lfist := hl.get_node_or_null("HandMesh") as MeshInstance3D if hl != null else null
	if lfist == null or mod_anim == null:
		return
	var td := WeaponVisual.type_data(item)
	var left_r := r
	var lv: Node3D = arsenal.get("_left_visual") as Node3D if arsenal != null else null
	if lv != null and lv.has_meta("grip_fit"):
		left_r = float(lv.get_meta("grip_fit").r)
	mod_anim.set_left_fist(lfist, HandGrip.closed_left(fist.get_meta("src_mesh"), sock_r, lfist.transform.affine_inverse() * bl.transform, left_r),
		bool(td.get("dual", false)))


func set_weapon_visual(item: Dictionary) -> void:
	weapon_item = item
	if weapon_visual != null and is_instance_valid(weapon_visual):
		weapon_visual.queue_free()
		weapon_visual = null
	# modular model: "Blade" is the grip frame in the right fist; swap the sword scene under it
	var grip: Node = visual.find_child("Blade", true, false) if visual != null else null
	if sheath != null:
		grip = sheath.carrier # in the hand or on his back: the swap goes wherever the sword is
	if grip != null and not grip is MeshInstance3D:
		for c in grip.get_children():
			(c as Node3D).visible = false
		weapon_visual = preload("res://scripts/items/weapon_visual.gd").build(item, 0.014, true)
		grip.add_child(weapon_visual)
		if sheath != null:
			sheath.use_item(item) # its mount (back, belt: sol_sheath.gd MOUNTS) and a scabbard that fits it
		if arsenal != null:
			arsenal.on_weapon_changed(item) # the left-hand twin, the whip chain, the trail
		_fit_two_hand(item)
		_fit_hands(item)
		return
	var blade := _find_blade_mesh()
	if blade == null:
		return
	var size: Vector3 = (blade.mesh as BoxMesh).size
	blade.visible = false
	weapon_visual = preload("res://scripts/items/weapon_visual.gd").build(item, size.x)
	blade.get_parent().add_child(weapon_visual)
	# the default blade box is centred on its length; the new one starts at the hilt
	weapon_visual.transform = blade.transform
	weapon_visual.position = blade.position - blade.transform.basis.z * (size.z * 0.5)


## The default blade: a node tagged "blade" / named "Blade" if the body provides one,
## otherwise the long thin box mesh in Sol's hand.
func _find_blade_mesh() -> MeshInstance3D:
	if visual == null:
		return null
	for n in visual.find_children("*", "MeshInstance3D", true, false):
		if n.name == "Blade" or n.has_meta("blade"):
			return n
	for n in visual.find_children("*", "MeshInstance3D", true, false):
		if n.get_parent() == weapon_visual or (weapon_visual != null and weapon_visual.is_ancestor_of(n)):
			continue
		if n.mesh is BoxMesh and (n.mesh as BoxMesh).size.z > 0.9 and (n.mesh as BoxMesh).size.x < 0.06:
			return n
	return null


## staggered: 1 = only staggered enemies, -1 = skip staggered ones, 0 = any.
func _nearest_enemy(max_dist: float, staggered: int):
	var best = null
	var best_d := max_dist
	for e in main.enemies_root.get_children():
		if e.dead or (staggered == 1 and not e.staggered) or (staggered == -1 and e.staggered):
			continue
		var d: float = e.global_position.distance_to(global_position)
		if d < best_d:
			best_d = d
			best = e
	return best


## Who a swing turns to: the lock-on target when it is in reach, else the nearest fighting enemy.
func _swing_target():
	if lock_target != null and _lock_valid(lock_target) and lock_target.global_position.distance_to(global_position) < 6.0 \
			and lock_target.get("staggered") != true:
		return lock_target
	return _nearest_enemy(5.0, -1)


## SMOOTHER GAMEPLAY: turning onto a target at the start of a swing. A small correction snaps (it reads
## as part of the cut); a big one is left to the physics tick's quick turn (TURN_FAST) instead of
## spinning him on his planted feet in one frame.
const SNAP_TURN := 0.6
const TURN_FAST := 26.0


func _snap_turn() -> void:
	if absf(wrapf(facing - visual.rotation.y, -PI, PI)) < SNAP_TURN:
		visual.rotation.y = facing


func _attack() -> void:
	var chain := WeaponVisual.combo_for(weapon_item)
	combo = combo + 1 if (combo_t > 0.0 and combo < SolMoves.chain_len(chain)) else 1
	combo_t = 0.7
	move_name = SolMoves.combo_step(chain, combo)
	var step := SolMoves.move(move_name)
	spend_stamina(SolMoves.stamina_cost(move_name))
	attack_cd = float(step.cd) # 0.22, 0.22, 0.4 for the sword; each weapon type its own (arsenal_moves.gd)
	swing_t = 0.22
	# soft-lock prefers fighting enemies, so you don't kill the one you meant to bite
	var target = _swing_target() if Settings.aim_assist else null # SETTINGS HOOK: aim assist off = no soft lock
	if target == null and Settings.aim_assist:
		target = _nearest_enemy(5.0, 1)
	if target != null:
		var tt: Vector3 = target.global_position - global_position
		facing = atan2(tt.x, tt.z)
		_snap_turn()
	var fwd := _forward()
	# PROGRESSION HOOK: the equipped blade sets damage, swing speed and reach
	var w := weapon_stats()
	attack_cd /= maxf(w.spd, 0.3)
	attacked.emit(combo, fwd)
	Audio.swing(-2.0 if combo < 3 else 1.0) # AUDIO HOOK
	# the damage waits for the clip's strike frame (~0.1 s), like the special moves
	var delay := (float(step.hit) - float(step.from)) / (float(step.speed) * maxf(w.spd, 0.3))
	if mod_anim != null:
		delay = mod_anim.play_move(step, w.spd, combo == 2)
	_lunge(_attack_lunge(float(step.lunge), target), maxf(delay, 0.12)) # the step lands with the strike
	_flush_pending() # a strike still in flight from the last press lands now, not never
	pending = {"t": delay, "move": move_name, "target": target, "combo": combo}


## The combo's strike frame: damage, hit-stop, shake and rumble for step `n` (1..3) of the chain.
func _combo_strike(name: String, n: int, target) -> void:
	var m := SolMoves.move(name)
	var fwd := _forward()
	var w := weapon_stats() # PROGRESSION HOOK: blade damage and reach
	# the row's damage and reach (light 1 / 1 / 2 x, 2.7 / 2.7 / 3.3 m); the chain's last hit is the finisher
	var last := n >= SolMoves.chain_len(WeaponVisual.combo_for(weapon_item))
	var dmg: float = w.dmg * float(m.dmg) * ((1.0 + stat("finisher")) if last else 1.0) * damage_mult()
	var reach: float = float(m.reach) + w.reach
	var arc := float(m.get("arc", 0.3))
	var hit := false
	for e in main.enemies_root.get_children():
		if e.dead or (e.staggered and e != target):
			continue # a staggered enemy only dies to a swing aimed at it
		var to: Vector3 = e.global_position - global_position
		to.y = 0.0
		var d := to.length()
		if d < reach and (d < 0.9 or fwd.dot(to / d) > arc):
			var hd: float = dmg * _vs_mult(e)
			e.take_hit(hd, to.normalized() if d > 0.01 else fwd)
			hit_enemy.emit(e, hd)
			_on_blow_landed()
			Audio.blade_hit(e.global_position, 0.0 if n < 3 else 3.0) # AUDIO HOOK
			hit = true
	if hit:
		shake = maxf(shake, float(m.shake))
		main.rumble(0.4, 0.0 if n < 3 else 0.5, 0.08)
		main.set_slowmo(0.06, float(m.stop)) # hit-stop
		if last:
			cam_punch_in(0.45) # the chain's finisher lands closer


## Land a waiting strike right away (a new move is replacing it).
func _flush_pending() -> void:
	if pending.is_empty():
		return
	var p := pending
	pending = {}
	_resolve_pending(p)


func _resolve_pending(p: Dictionary) -> void:
	if p.has("combo"):
		_combo_strike(p.move, int(p.combo), p.target)
	else:
		_strike(p.move, p.target)


# ---------------------------------------------------------------- sword moves (sol_moves.gd)
## The combat bindings that live with the moves they drive (like atmosphere.gd's rain toggle):
##   parry    C / mouse side button, L3 on a pad (sprint keeps LT)
##   lock_on  Q / middle mouse, R3 on a pad (the soulslike layout). Q used to be a second Blood Dash
##            key: the dash keeps right mouse and gains K; on a pad it keeps B, and RB (also a dash
##            before) now takes quick-use slot 2, which R3 had.
func _setup_combat_input() -> void:
	_setup_locomotion_input()
	if InputMap.has_action("parry"):
		return
	InputMap.add_action("parry", 0.25)
	var k := InputEventKey.new()
	k.physical_keycode = KEY_C
	InputMap.action_add_event("parry", k)
	var mb := InputEventMouseButton.new()
	mb.button_index = MOUSE_BUTTON_XBUTTON1
	InputMap.action_add_event("parry", mb)
	var pb := InputEventJoypadButton.new()
	pb.button_index = JOY_BUTTON_LEFT_STICK
	InputMap.action_add_event("parry", pb)
	if InputMap.has_action("sprint"):
		for ev in InputMap.action_get_events("sprint"):
			if ev is InputEventJoypadButton and ev.button_index == JOY_BUTTON_LEFT_STICK:
				InputMap.action_erase_event("sprint", ev) # sprint is LT on a pad now
	if not InputMap.has_action("lock_on"):
		InputMap.add_action("lock_on", 0.25)
		var lk := InputEventKey.new()
		lk.physical_keycode = KEY_Q
		InputMap.action_add_event("lock_on", lk)
		var lm := InputEventMouseButton.new()
		lm.button_index = MOUSE_BUTTON_MIDDLE
		InputMap.action_add_event("lock_on", lm)
		var lp := InputEventJoypadButton.new()
		lp.button_index = JOY_BUTTON_RIGHT_STICK
		lp.device = -1
		InputMap.action_add_event("lock_on", lp)
	# shoulder_swap: G, or the mouse's back thumb button (every pad button is taken; the Options
	# camera setting covers a pad player who wants the classic camera)
	if not InputMap.has_action("shoulder_swap"):
		InputMap.add_action("shoulder_swap", 0.25)
		var sk := InputEventKey.new()
		sk.physical_keycode = KEY_G
		InputMap.action_add_event("shoulder_swap", sk)
		var sm := InputEventMouseButton.new()
		sm.button_index = MOUSE_BUTTON_XBUTTON1
		InputMap.action_add_event("shoulder_swap", sm)
	if InputMap.has_action("dash"):
		for ev in InputMap.action_get_events("dash"):
			if (ev is InputEventKey and ev.physical_keycode == KEY_Q) or (ev is InputEventJoypadButton and ev.button_index == JOY_BUTTON_RIGHT_SHOULDER):
				InputMap.action_erase_event("dash", ev)
		var dk := InputEventKey.new()
		dk.physical_keycode = KEY_K
		InputMap.action_add_event("dash", dk)
	if InputMap.has_action("quick_2"):
		for ev in InputMap.action_get_events("quick_2"):
			if ev is InputEventJoypadButton and ev.button_index == JOY_BUTTON_RIGHT_STICK:
				InputMap.action_erase_event("quick_2", ev)
		var qb := InputEventJoypadButton.new()
		qb.button_index = JOY_BUTTON_RIGHT_SHOULDER
		qb.device = -1
		InputMap.action_add_event("quick_2", qb)


## Crouch and walk bindings (round 3). C is the parry and B / R3 are taken (dash, lock-on), so:
##   crouch       X; Left Ctrl too on desktop builds (in a browser Ctrl+W would close the tab while W
##                is held); D-pad down on a pad (it no longer walks back: the stick does); CROUCH on touch
##   walk_toggle  Alt / Z (a pad or the touch stick walks when tilted part way)
static func _setup_locomotion_input() -> void:
	if InputMap.has_action("crouch"):
		return
	InputMap.add_action("crouch", 0.25)
	var keys := [KEY_X]
	if not OS.has_feature("web"):
		keys.append(KEY_CTRL)
	for kc in keys:
		var k := InputEventKey.new()
		k.physical_keycode = kc
		InputMap.action_add_event("crouch", k)
	var pb := InputEventJoypadButton.new()
	pb.button_index = JOY_BUTTON_DPAD_DOWN
	pb.device = -1
	InputMap.action_add_event("crouch", pb)
	if InputMap.has_action("move_back"):
		for ev in InputMap.action_get_events("move_back"):
			if ev is InputEventJoypadButton and ev.button_index == JOY_BUTTON_DPAD_DOWN:
				InputMap.action_erase_event("move_back", ev)
	if not InputMap.has_action("walk_toggle"):
		InputMap.add_action("walk_toggle", 0.25)
		for kc in [KEY_ALT, KEY_Z]:
			var k := InputEventKey.new()
			k.physical_keycode = kc
			InputMap.action_add_event("walk_toggle", k)


# ---------------------------------------------------------------- crouch
## Toggle (or, with the settings' hold_crouch, hold) the crouch. Only on the ground, not mid-bite or
## mid-execution. Pressing again stands, unless something low is overhead.
func _crouch_input(delta: float) -> void:
	_hold_crouch_t -= delta
	if _hold_crouch_t <= 0.0:
		_hold_crouch_t = 1.0
		_hold_crouch = bool(HFx.opt("hold_crouch", false)) # settings may add a hold option (polled 1/s)
	var busy := bite_t > 0.0 or finisher_t > 0.0 or dash_t > 0.0
	if _hold_crouch:
		var want := Input.is_action_pressed("crouch") and is_on_floor() and not busy
		if want != crouched and (want or not sprinting):
			set_crouch(want)
	elif Input.is_action_just_pressed("crouch") and not busy:
		if crouched:
			if not set_crouch(false) and main != null and main.hud != null:
				main.hud.popup("NO ROOM TO STAND")
		elif is_on_floor():
			set_crouch(true)


## Crouch or stand. Standing fails (returns false) under anything lower than his full height.
func set_crouch(on: bool) -> bool:
	if on == crouched:
		return true
	if not on and not can_stand():
		return false
	crouched = on
	capsule.height = CROUCH_HEIGHT if on else STAND_HEIGHT
	col_shape.position.y = capsule.height * 0.5
	if on:
		sprinting = false
	return true


## Is there room over a crouched Sol to stand up (the world's static colliders, layer 1)?
func can_stand() -> bool:
	if not is_inside_tree():
		return true
	if _stand_probe == null:
		var sh := CapsuleShape3D.new()
		sh.radius = 0.3
		sh.height = STAND_HEIGHT - CROUCH_HEIGHT + 0.6
		_stand_probe = PhysicsShapeQueryParameters3D.new()
		_stand_probe.shape = sh
		_stand_probe.collision_mask = 1
		_stand_probe.exclude = [get_rid()]
	var h: float = (_stand_probe.shape as CapsuleShape3D).height
	_stand_probe.transform = Transform3D(Basis(), global_position + Vector3(0, STAND_HEIGHT - h * 0.5 - 0.02, 0))
	return get_world_3d().direct_space_state.intersect_shape(_stand_probe, 1).is_empty()


func _force_stand() -> void:
	crouched = false
	if capsule != null:
		capsule.height = STAND_HEIGHT
		col_shape.position.y = STAND_HEIGHT * 0.5


## How far idle enemies notice Sol, as a share of their range (hunt_director.gd aggro_range, poi.gd).
func detect_mult() -> float:
	var k := 1.0 + stat("notice") # WARDROBE: soft soles, a hood... (capped in progression.gd)
	return (CROUCH_DETECT if crouched and not dead else 1.0) * clampf(k, 0.3, 2.0)


# ---------------------------------------------------------------- lock-on
## Q / middle mouse / R3 / the touch LOCK button toggles it. Locked: the camera frames Sol and the
## target, he faces it and strafes (sol_strafe.gd turns the legs), attacks go to it, and a flick of
## the mouse or right stick (a swipe on touch) switches to the next target on that side. It breaks on
## distance, on the target's death, or after LOCK_LOS_GRACE s without line of sight.
const LOCK_RANGE := 18.0
const LOCK_BREAK := 24.0
const LOCK_LOS_GRACE := 1.0
const LOCK_STRAFE := 0.8 # walk speed share while strafing locked on
const FLICK_PX := 70.0 # mouse pixels in a quick flick that switch the target
var lock_target = null
var lock_reticle: MeshInstance3D
var locks := 0 # targets acquired (smoke test)
var _lock_los_t := 0.0
var _lock_check_t := 0.0
var _flick_x := 0.0
var _flick_cd := 0.0
var _stick_armed := true


func _lock_tick(delta: float) -> void:
	if Input.is_action_just_pressed("lock_on") and not peaceful:
		toggle_lock()
	_flick_cd = maxf(_flick_cd - delta, 0.0)
	_flick_x = move_toward(_flick_x, 0.0, 400.0 * delta) # a slow drag never adds up to a flick
	if lock_target == null:
		return
	if not _lock_valid(lock_target):
		release_lock()
		return
	var d: float = lock_target.global_position.distance_to(global_position)
	if d > LOCK_BREAK:
		release_lock()
		return
	_lock_check_t -= delta
	if _lock_check_t <= 0.0:
		_lock_check_t = 0.15
		if _sees(lock_target):
			_lock_los_t = 0.0
		else:
			_lock_los_t += 0.15
			if _lock_los_t >= LOCK_LOS_GRACE:
				release_lock()
				return
	# right stick flick
	var lx := Input.get_axis("look_left", "look_right")
	if _stick_armed and absf(lx) > 0.75:
		_stick_armed = false
		switch_lock(signf(lx))
	elif absf(lx) < 0.3:
		_stick_armed = true


func toggle_lock() -> void:
	if lock_target != null:
		release_lock()
		return
	var t = _pick_lock(0.0)
	if t == null:
		cam_yaw = facing + PI # nothing to lock: recentre the camera behind him
		return
	_set_lock(t)


func _set_lock(t) -> void:
	lock_target = t
	locks += 1
	_lock_los_t = 0.0
	_lock_check_t = 0.0
	draw_sword()
	if lock_reticle == null:
		_build_reticle()
	lock_reticle.visible = true


func release_lock() -> void:
	lock_target = null
	if lock_reticle != null:
		lock_reticle.visible = false


## Mouse x (or a touch swipe) while locked: a quick flick past FLICK_PX switches to that side.
func lock_flick(dx: float) -> void:
	_flick_x += dx
	if absf(_flick_x) >= FLICK_PX and _flick_cd <= 0.0:
		switch_lock(signf(_flick_x))
		_flick_x = 0.0
		_flick_cd = 0.3


## The next target to the right (side 1) or left (-1) of the current one on screen.
func switch_lock(side: float) -> void:
	if lock_target == null:
		return
	var t = _pick_lock(side)
	if t != null:
		lock_target = t
		_lock_los_t = 0.0


func _lock_valid(e) -> bool:
	if e == null or not is_instance_valid(e) or not e.is_inside_tree() or e.get("dead") != false:
		return false
	return e.get("dormant") != true


## side 0: the best new target (near the screen centre, close); +-1: the nearest on that side of the
## current target in screen x.
func _pick_lock(side: float):
	if main == null or main.enemies_root == null:
		return null
	var cam_fwd := -camera.global_transform.basis.z
	cam_fwd.y = 0.0
	cam_fwd = cam_fwd.normalized() if cam_fwd.length() > 0.01 else _forward()
	var cur_x := 0.0
	if side != 0.0 and lock_target != null:
		cur_x = camera.unproject_position(_lock_point(lock_target)).x
	var best = null
	var best_s := INF
	for e in main.enemies_root.get_children():
		if not _lock_valid(e) or e == lock_target or not (e is Node3D):
			continue
		var to: Vector3 = e.global_position - global_position
		to.y = 0.0
		var d := to.length()
		if d > LOCK_RANGE:
			continue
		var ang := acos(clampf(cam_fwd.dot(to / maxf(d, 0.01)), -1.0, 1.0))
		var s := 0.0
		if side == 0.0:
			if ang > deg_to_rad(80.0) and d > 4.0:
				continue # behind the camera and not right on top of him
			s = ang * 6.0 + d * 0.25
		else:
			if camera.is_position_behind(_lock_point(e)):
				continue
			var dx: float = (camera.unproject_position(_lock_point(e)).x - cur_x) * side
			if dx <= 4.0:
				continue
			s = dx + d * 4.0
		if s < best_s and _sees(e):
			best_s = s
			best = e
	return best


## Where the camera and the reticle look on a target: chest height (bosses: their own body height).
func _lock_point(e) -> Vector3:
	var h := 1.25
	var bh = e.get("body_height")
	if bh != null:
		h = float(bh) * 0.62
	elif e.get("model_name") == "werewolf":
		h = 1.7
	return e.global_position + Vector3(0, h, 0)


## Line of sight from Sol's chest to the target's chest, against the world (layer 1).
func _sees(e) -> bool:
	if not is_inside_tree():
		return true
	var q := PhysicsRayQueryParameters3D.create(global_position + Vector3(0, 1.4, 0), _lock_point(e), 1)
	q.exclude = [get_rid()]
	return get_world_3d().direct_space_state.intersect_ray(q).is_empty()


func _build_reticle() -> void:
	var sh := Shader.new()
	sh.code = """
shader_type spatial;
render_mode unshaded, cull_disabled, depth_test_disabled, shadows_disabled, blend_mix;
uniform vec4 col : source_color = vec4(0.95, 0.78, 0.45, 0.95);
void vertex() {
	MODELVIEW_MATRIX = VIEW_MATRIX * mat4(INV_VIEW_MATRIX[0], INV_VIEW_MATRIX[1], INV_VIEW_MATRIX[2], MODEL_MATRIX[3]);
}
void fragment() {
	vec2 p = abs(UV - 0.5) * 2.0;
	float d = p.x + p.y; // a diamond
	float ring = smoothstep(0.62, 0.7, d) * (1.0 - smoothstep(0.86, 0.94, d));
	float dot_ = 1.0 - smoothstep(0.16, 0.24, d);
	float a = max(ring, dot_ * 0.9);
	if (a < 0.02) discard;
	ALBEDO = mix(col.rgb, vec3(0.8, 0.05, 0.06), dot_);
	ALPHA = a * col.a;
}
"""
	var m := ShaderMaterial.new()
	m.shader = sh
	m.render_priority = 4
	var q := QuadMesh.new()
	q.size = Vector2(0.26, 0.26)
	lock_reticle = MeshInstance3D.new()
	lock_reticle.name = "LockReticle"
	lock_reticle.mesh = q
	lock_reticle.material_override = m
	lock_reticle.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	lock_reticle.top_level = true
	lock_reticle.extra_cull_margin = 2.0
	add_child(lock_reticle)


## Attack pressed: an execution on a staggered enemy in reach, the thrust out of a Blood Dash, the
## running slash while sprinting, else the next step of the combo (held on, it becomes the charged slash).
func _attack_pressed() -> void:
	hold_t = -1.0
	if arsenal != null and arsenal.attack_pressed():
		return # the riposte, the jump cut (arsenal.gd)
	var fin = _finisher_target()
	if fin != null:
		_finisher(fin)
	elif dash_t > 0.0 or dashed_recently(DASH_TIME + DASH_ATTACK_WINDOW):
		_special("dash")
	elif sprinting and Vector2(velocity.x, velocity.z).length() > WALK + 1.0:
		_special("sprint")
	else:
		_attack()
		hold_t = 0.0


func _lunge(dist: float, t: float) -> void:
	lunge_t = t
	lunge_len = maxf(t, 0.02)
	lunge_speed = dist / lunge_len
	_lunge_peak = lunge_speed


## SMOOTHER GAMEPLAY: the lunge eases in and out (a bell over its time, peak 1.5x the mean) instead of a
## flat glide that starts and stops dead under planted feet.
func _lunge_tick() -> void:
	if lunge_t <= 0.0:
		return
	if _lunge_peak * lunge_len > 1.0:
		return # a rush or a dash-in (over a metre): the flat glide it was built on (it reads as a rush)
	var x := clampf(1.0 - lunge_t / lunge_len, 0.0, 1.0)
	lunge_speed = _lunge_peak * 6.0 * x * (1.0 - x) + _lunge_peak * 0.05


## SMOOTHER GAMEPLAY: through a swing's windup Sol keeps turning onto his target (a capped turn rate),
## so a rooted swing still meets an enemy that steps or reels aside instead of cutting empty air.
const TRACK_RATE := 5.0 # rad/s

func _track_tick(delta: float) -> void:
	var t = null
	if pending.has("target") and float(pending.get("t", 0.0)) > 0.0:
		t = pending.target
	elif arsenal != null:
		for ev in arsenal._events:
			if ev.kind == "strike" and ev.get("target") != null:
				t = ev.target
				break
	if t == null or not is_instance_valid(t) or t.dead:
		return
	var to: Vector3 = t.global_position - global_position
	to.y = 0.0
	if to.length() < 0.3:
		return
	var step := TRACK_RATE * delta
	facing += clampf(wrapf(atan2(to.x, to.z) - facing, -PI, PI), -step, step)


## The light combo's lunge only closes on a target out of the step's reach (the clip's own step, the
## foot lock, carries the rest); within reach, or with nothing to close on, there is no glide at all.
func _attack_lunge(step_lunge: float, target) -> float:
	if target == null or not is_instance_valid(target):
		return 0.0 # the clip's own step (the foot lock) is the whole of it
	var to: Vector3 = target.global_position - global_position
	to.y = 0.0
	return clampf(to.length() - LUNGE_STAND, 0.0, step_lunge)


## Heavy-blade family swords (the cleavers) swing the heavy combo.
func _combo_chain() -> String:
	return WeaponVisual.combo_for(weapon_item)


## The charged / dash / sprint moves: play the clip now, strike on its strike frame.
func _special(name: String) -> void:
	var m := SolMoves.move(name)
	spend_stamina(SolMoves.stamina_cost(name))
	move_name = name
	combo = 0
	combo_t = 0.0
	hold_t = -1.0
	var target = _swing_target()
	if target != null:
		var tt: Vector3 = target.global_position - global_position
		facing = atan2(tt.x, tt.z)
		_snap_turn()
	# PROGRESSION HOOK: the blade's speed scales the move like the combo
	var w := weapon_stats()
	attack_cd = float(m.cd) / maxf(w.spd, 0.3)
	swing_t = float(m.lock)
	var delay := (float(m.hit) - float(m.from)) / (float(m.speed) * maxf(w.spd, 0.3))
	if mod_anim != null:
		delay = mod_anim.play_move(m, w.spd)
	var lunge := float(m.lunge)
	if name == "charged" or name == "sprint":
		lunge = _attack_lunge(lunge, target) # rooted swings: no glide unless there is ground to close
	_lunge(lunge, maxf(delay, 0.1))
	var heavy: bool = name == "charged" or m.get("heavy", false) # every weapon type's held heavy (arsenal_moves.gd)
	if heavy and pending.has("combo"):
		pending = {} # the held press's light strike became this charge: one heavy hit (QA2 #10)
	_flush_pending()
	pending = {"t": delay, "move": name, "target": target}
	attacked.emit(3 if heavy else 1, _forward())
	special_move.emit(name)
	Audio.swing(1.0 if heavy else -1.0) # AUDIO HOOK


## The finisher target: a staggered enemy close in front or a boss in his big reel (boss_base.gd
## finish_open); with downed, also one knocked flat. Nearer than any enemy still fighting.
func _finisher_target(downed := false):
	var best = null
	var bd := 99.0
	for e in main.enemies_root.get_children():
		if e.dead:
			continue
		var ok: bool = e.staggered or (e.has_method("finish_open") and e.finish_open()) \
			or (downed and e.get("downed") == true and String(e.get("down_phase")) == "down")
		if not ok:
			continue
		var to: Vector3 = e.global_position - global_position
		to.y = 0.0
		var br = e.get("body_radius")
		var d := to.length() - (float(br) if br != null else 0.0)
		if d < 3.0 and d < bd:
			bd = d
			best = e
	if best == null:
		return null
	for f in main.enemies_root.get_children():
		if f == best or f.dead or f.staggered or f.get("downed") == true or f.has_method("finish_open"):
			continue
		if f.global_position.distance_to(global_position) < bd:
			return null # someone still fighting is closer
	return best


## Tap E: the bite (owner, playtest: the bite is the normal press again); hold E for BITE_HOLD: the
## finisher. With nothing to bite (a boss, a body on the ground, or Sol in a frenzy) a tap finishes.
func _finish_input(fin, bite_target, delta: float) -> void:
	if fin == null and bite_target == null:
		_e_hold = 0.0
		return
	var can_bite: bool = bite_target != null and bite_t <= 0.0 and frenzy_t <= 0.0 and finisher_t <= 0.0
	if Input.is_action_just_pressed("bite"):
		if fin == null:
			_e_hold = 0.0
			if can_bite:
				_bite(bite_target) # nothing to finish: no reason to wait for the release
			return
		_e_hold = 0.0001
	if _e_hold <= 0.0:
		return
	if Input.is_action_pressed("bite"):
		_e_hold += delta
		if _e_hold >= BITE_HOLD:
			_e_hold = 0.0
			if fin != null and bite_t <= 0.0 and finisher_t <= 0.0:
				draw_sword()
				_finisher(fin)
		return
	_e_hold = 0.0 # released before BITE_HOLD: a tap
	if can_bite:
		_bite(bite_target)
	elif fin != null and bite_t <= 0.0 and finisher_t <= 0.0:
		draw_sword()
		_finisher(fin)


## Which finisher fits: the stomp on a body on the ground, the two-handed chop for the great weapons
## and a borrowed one, the spinning heel now and then (and on a boss's reel), else the blade execution.
func _pick_finisher(e) -> String:
	if e.get("downed") == true and not e.staggered:
		return "fin_stomp"
	if not borrowed.is_empty() or (mod_anim != null and mod_anim.two_hand):
		return "fin_chop"
	if e.has_method("finish_open"):
		return "fin_heel" if finishers % 2 == 1 else "finisher"
	return "fin_heel" if finishers % 3 == 2 else "finisher"


## The finisher (Sword Judgment and its siblings): Sol closes in and ends a staggered / downed enemy
## (the kill and its drops come from the enemy's own death path on the strike frame), or carves a
## chunk out of a reeling boss. Rooted, untouchable, a camera punch on the blow.
func _finisher(e) -> void:
	finisher_move = _pick_finisher(e)
	if not SolMoves.has_move(finisher_move):
		finisher_move = "finisher"
	var m := SolMoves.move(finisher_move)
	move_name = "finisher"
	finishers += 1
	combo = 0
	combo_t = 0.0
	var to: Vector3 = e.global_position - global_position
	to.y = 0.0
	facing = atan2(to.x, to.z)
	visual.rotation.y = facing
	if e.staggered:
		e.stagger_t = maxf(e.stagger_t, float(m.lock) + 0.5) # he stays down for it
	finisher_t = float(m.lock)
	swing_t = float(m.lock)
	invuln_t = maxf(invuln_t, float(m.lock))
	attack_cd = float(m.lock) + float(m.cd)
	var delay := (float(m.hit) - float(m.from)) / float(m.speed)
	if mod_anim != null:
		delay = mod_anim.play_move(m, 1.0)
	var br = e.get("body_radius")
	var stand := 1.2 + (float(br) if br != null else 0.0)
	_lunge(maxf(to.length() - stand, 0.0), maxf(delay * 0.7, 0.1))
	_flush_pending()
	pending = {"t": delay, "move": "finisher", "target": e}
	if e.has_method("finish_open"):
		e.hold_reel(delay + 0.5) # the boss stays open for it
	elif e.get("downed") == true and not e.staggered:
		e.down_t = maxf(float(e.down_t), delay + 0.4) # he stays flat for the stomp
	elif e.has_method("execution_victim"):
		e.execution_victim(self, delay) # faces Sol, reels on the first cut, dies on the strike frame
	attacked.emit(1, _forward())
	special_move.emit("finisher")
	Audio.swing(0.0) # AUDIO HOOK


## The strike frame of a delayed move: damage, hit-stop, shake (the same rules as the combo).
func _strike(name: String, target) -> void:
	var m := SolMoves.move(name)
	var fwd := _forward()
	var w := weapon_stats()
	if name == "finisher":
		if target == null or not is_instance_valid(target) or target.dead:
			return
		m = SolMoves.move(finisher_move)
		var fd: float = w.dmg * 2.0 * (1.0 + stat("finisher")) * damage_mult() * _vs_mult(target)
		if target.has_method("finish_open"):
			# a boss: a heavy chunk, only in his big reel (once per reel)
			fd = maxf(float(target.max_hp) * BOSS_FINISH, fd * 2.0)
			target.take_hit(fd, fwd)
			target.finish_used = true
		else:
			if not target.staggered:
				fd = maxf(fd, float(target.hp) + 1.0) # on the ground: the stomp ends him
			target.take_hit(fd, fwd) # staggered: this is the kill (death, drops and Tithe as usual)
			if target.has_method("execution_death") and target.dead and finisher_move != "fin_stomp":
				target.execution_death(fwd) # thrown back along Sol's cut, with a blood burst
		if m.get("kick", false): # AUDIO HOOK
			Audio.kick_hit(target.global_position, 4.0)
		else:
			Audio.blade_hit(target.global_position, 4.0)
		cam_punch_in(1.0) # the camera punches in on the blow
		hit_enemy.emit(target, fd)
		_on_blow_landed()
		add_hunger(float(FRENZY_FEED.finisher)) # an execution feeds the beast
		shake = maxf(shake, float(m.shake))
		main.rumble(0.6, 0.9, 0.2)
		main.set_slowmo(0.15, float(m.stop) * 2.0)
		return
	var heavy: bool = name == "charged" or m.get("heavy", false)
	var dmg: float = w.dmg * float(m.dmg) * damage_mult()
	if heavy:
		dmg *= 1.0 + stat("finisher") # PROGRESSION HOOK: the heavy hit counts as a finisher
	var reach: float = float(m.reach) + w.reach
	var arc := float(m.get("arc", 0.3)) # the cone (arsenal_moves.gd: spins hit all round)
	var hit := false
	for e in main.enemies_root.get_children():
		if e.dead or (e.staggered and e != target):
			continue
		var to: Vector3 = e.global_position - global_position
		to.y = 0.0
		var d := to.length()
		if d < reach and (d < 0.9 or fwd.dot(to / d) > arc):
			var hd: float = dmg * _vs_mult(e)
			e.take_hit(hd, to.normalized() if d > 0.01 else fwd)
			if m.has("push") and arsenal != null:
				arsenal._shove(e, to.normalized() if d > 0.01 else fwd, m) # the two-handed finishers send them
			hit_enemy.emit(e, hd)
			_on_blow_landed()
			hit = true
			Audio.blade_hit(e.global_position, 3.0 if heavy else 0.0) # AUDIO HOOK
			if (name == "charged" or m.get("knock", false)) and not e.dead:
				_stagger_enemy(e, 2.5) # the heavy hit knocks them reeling
	if hit:
		shake = maxf(shake, float(m.shake))
		main.rumble(0.5, 0.6, 0.12)
		main.set_slowmo(0.06, float(m.stop))
		cam_punch_in(0.8 if heavy else 0.35) # the camera punches in on the connect


## Parry: a short guard; an enemy whose wind-up is under way in reach is turned aside.
func _parry() -> void:
	# a two-handed weapon guards high with both hands (Two_Handed_Parry); the window is the same
	var two: bool = mod_anim != null and mod_anim.two_hand and SolMoves.has_move("parry_2h")
	var m := SolMoves.move("parry_2h" if two else "parry")
	move_name = "parry"
	parry_t = PARRY_WINDOW * (lerpf(EDGE_PARRY_MIN, 1.0, edge) if borrowed.is_empty() else 0.8) # a dull edge catches less
	parry_cd = float(m.cd)
	swing_t = float(m.lock)
	if mod_anim != null:
		mod_anim.play_move(m, 1.0)
	special_move.emit("parry")


func _parry_success(e) -> void:
	parry_t = 0.0
	parry_cd = 0.0
	var to: Vector3 = e.global_position - global_position
	facing = atan2(to.x, to.z)
	_stagger_enemy(e, 2.5)
	shake = maxf(shake, 0.25)
	main.rumble(0.6, 0.4, 0.15)
	main.set_slowmo(0.25, 0.45)
	# (no "PARRY" caption: the owner wants no move names on screen; the clang and slow-mo sell it)
	var cdir := to.normalized() if to.length() > 0.01 else _forward()
	Vfx.clash(main, global_position + cdir * minf(to.length() * 0.5, 0.9) + Vector3(0, 1.3, 0), cdir) # VFX: sparks, streak, light pop, ring
	add_hunger(float(FRENZY_FEED.parry)) # a clean parry feeds the beast
	parried.emit(e)
	Audio.blade_hit(e.global_position, 2.0) # AUDIO HOOK


## Put an enemy into its stagger (the state the bite and the execution need), from outside enemy.gd.
func _stagger_enemy(e, t: float) -> void:
	if e.dead:
		return
	if e.has_method("on_parried"):
		e.on_parried(t) # bosses never stagger: the parry breaks the attack and opens a punish window
		return
	if e.get("windup_t") == null:
		return
	e.windup_t = 0.0
	main.release_attack_token(e)
	e.staggered = true
	e.stagger_t = maxf(e.stagger_t, t)
	if e.marker != null:
		e.marker.visible = true
	if e.has_method("_anim_hit"):
		e._anim_hit()


## Per physics frame: the charge hold, the pending strike, the parry window and the move timers.
func _combat_tick(delta: float) -> void:
	parry_cd = maxf(parry_cd - delta, 0.0)
	finisher_t = maxf(finisher_t - delta, 0.0)
	if hold_t >= 0.0:
		if Input.is_action_pressed("attack"):
			hold_t += delta
			if hold_t >= HEAVY_HOLD:
				if exhausted and frenzy_t <= 0.0:
					hold_t = -1.0 # no breath left for the heavy cut: the light one stands
				else:
					# the weapon type's heavy; the third press of a chain held is the L-L-H finisher (arsenal.gd)
					var hv: String = arsenal.heavy_move() if arsenal != null else "charged"
					if hv.begins_with("@"):
						arsenal.perform(hv.substr(1))
					else:
						_special(hv)
		else:
			hold_t = -1.0
	if not pending.is_empty():
		pending.t -= delta
		# QA2 #10: while the press that swung it is still held, the light strike waits: it may yet
		# become the charged slash (which drops it), else it lands on release
		var held: bool = pending.has("combo") and hold_t >= 0.0 and Input.is_action_pressed("attack")
		if pending.t <= 0.0 and not held:
			var p := pending
			pending = {}
			_resolve_pending(p)
	if parry_t > 0.0:
		parry_t -= delta
		for e in main.enemies_root.get_children():
			if not _parryable(e):
				continue
			var to: Vector3 = e.global_position - global_position
			to.y = 0.0
			if to.length() < _parry_reach(e):
				_parry_success(e)
				break


## Is this enemy (street enemy or boss) in an attack the parry can turn aside right now?
func _parryable(e) -> bool:
	if e == null or not is_instance_valid(e) or e.get("dead") != false:
		return false
	if e.has_method("parry_open"):
		return e.parry_open() # bosses: the last part of a swipe or dash wind-up, or the dash itself
	var w = e.get("windup_t")
	if w != null and float(w) > 0.0:
		return true
	var sp = e.get("special") # the lunge / leap wind-up and the lunge itself
	return sp is String and (sp.ends_with("_windup") or sp == "lunge")


## How close (flat metres) an enemy in a parryable attack must be for the parry to catch it.
func _parry_reach(e) -> float:
	if e.has_method("parry_reach"):
		return e.parry_reach()
	var sp = e.get("special")
	if sp is String and sp != "" and not sp.ends_with("_recover"):
		return 3.0 # the lunge / leap closes the gap itself
	var r = e.get("attack_range")
	return (float(r) if r != null else 1.5) + 1.4


func _bite(target) -> void:
	var to: Vector3 = target.global_position - global_position
	facing = atan2(to.x, to.z)
	visual.rotation.y = facing
	bite_t = 0.55
	shake = 0.22
	Face.react(model_root, "bite") # the jaw opens wide into the lean, clamps on the throat, lets go
	var blood: int = target.drain()
	match blood:
		0:
			heal(40.0 * _bite_mult())
			add_hunger(24.0)
			main.hud.popup("HUMAN BLOOD  +40\nthe hunger grows")
		1:
			heal(25.0 * _bite_mult())
			add_hunger(10.0)
			speed_boost_t = 6.0
			main.hud.popup("VAMPIRE BLOOD  +25\nSPEED UP")
		2:
			heal(18.0 * _bite_mult())
			add_hunger(14.0)
			rage_t = 7.0
			burn_t = 3.0
			main.hud.popup("WEREWOLF BLOOD  +18\nRAGE  (it burns)")
	main.set_slowmo(0.35, 0.35)
	main.rumble(0.3, 0.6, 0.25)
	bit_enemy.emit(target, blood)
	Audio.play("bite"); Dialogue.play_group("bark_bite_") # AUDIO HOOK


func heal(v: float) -> void:
	hp = minf(hp + v, max_hp)


# ---------------------------------------------------------------- stamina
func max_stamina() -> float:
	return maxf(stamina_max + stat("stamina"), 20.0) # PROGRESSION / BLOOD RITE HOOK


## Spend `cost` for an action. False (and nothing spent) while exhausted. Frenzy pays nothing.
func spend_stamina(cost: float) -> bool:
	if frenzy_t > 0.0 or cost <= 0.0:
		return true
	if exhausted:
		return false
	_drain_stamina(cost * maxf(1.0 + stat("stamina_cost"), 0.2), STAMINA_DELAY) # PROGRESSION HOOK
	return true


func _drain_stamina(v: float, wait: float) -> void:
	stamina -= v
	_stamina_wait = maxf(_stamina_wait, wait)
	if stamina <= 0.0:
		stamina = 0.0
		exhausted = true
		_stamina_wait = EXHAUST_DELAY


func _stamina_tick(delta: float) -> void:
	var top := max_stamina()
	if _stamina_wait > 0.0:
		_stamina_wait -= delta
	elif stamina < top:
		stamina = minf(stamina + stamina_regen * (1.0 + stat("stamina_regen")) * (0.65 if exhausted else 1.0) * delta, top)
	if exhausted and stamina >= EXHAUST_RECOVER:
		exhausted = false
	stamina = minf(stamina, top)


## A blow landed: Frenzy feeds on it.
func _on_blow_landed() -> void:
	dull()
	if frenzy_t > 0.0:
		heal(FRENZY_LEECH)


func add_hunger(v: float) -> void:
	hunger = minf(hunger + v, 100.0)
	if hunger >= 100.0 and frenzy_t <= 0.0:
		frenzy_t = 8.0 * (1.0 + stat("frenzy_time")) # PROGRESSION HOOK
		# (no "FRENZY" banner: the owner wants no text for moves; the red aura, veins and heartbeat show it)
		Dialogue.play("bark_frenzy") # AUDIO HOOK


func take_damage(amount: float, _src) -> void:
	if dead:
		return
	if dash_t > 0.0:
		main.perfect_dodge()
		return
	if invuln_t > 0.0:
		return
	if parry_t > 0.0 and _src != null and is_instance_valid(_src) and (_src.get("windup_t") != null or (_src.has_method("parry_open") and _src.parry_open())):
		_parry_success(_src) # the strike landed inside the parry window: turned aside
		return
	if frenzy_t > 0.0:
		amount *= 1.0 + frenzy_dmg_taken # the beast doesn't guard
	amount *= maxf(1.0 + stat("dmg_taken"), 0.2) # PROGRESSION HOOK
	hp -= amount
	hurt.emit(amount, _src)
	var hdir := Vector3.ZERO
	if _src != null and is_instance_valid(_src) and _src is Node3D:
		hdir = global_position - (_src as Node3D).global_position
	Vfx.player_hit(main, amount, hdir) # VFX: edge vignette, shake by damage, blood burst
	Audio.on_player_hurt(amount) # AUDIO HOOK: the blow lands
	if hp > 0.0:
		Face.react(model_root, "pain")
	Dialogue.on_player_hurt(hp / max_hp) # AUDIO HOOK
	since_hurt = 0.0
	invuln_t = 0.4
	shake = maxf(shake, 0.32)
	main.hud.on_damage()
	main.rumble(0.5, 0.8, 0.2)
	if hp <= 0.0:
		_die()


func _die() -> void:
	if dead:
		return
	dead = true
	hp = 0.0
	_force_stand()
	Face.react(model_root, "death") # the jaw goes slack
	Audio.on_player_died() # AUDIO HOOK
	if mod_anim != null:
		mod_anim.die()
		visual.rotation.x = 0.0
	else:
		var tw := create_tween()
		tw.tween_property(visual, "rotation:x", -1.45, 0.6).set_ease(Tween.EASE_IN)
	main.on_player_died()


func _process(delta: float) -> void:
	# controller right stick camera (unscaled so it stays responsive in slow-mo)
	var real_dt := delta / maxf(_ts_frame, 0.01)
	var look := Input.get_vector("look_left", "look_right", "look_up", "look_down")
	if lock_target != null and _lock_valid(lock_target):
		_lock_camera(real_dt) # the stick flicks between targets instead (_lock_tick)
	else:
		_lock_yaw_v = 0.0
	if lock_target != null and _lock_valid(lock_target):
		pass
	elif look.length() > 0.0:
		manual_look()
		var curve := look * look.length() # finer control near center
		cam_yaw -= curve.x * Settings.pad_yaw() * real_dt
		cam_pitch = clampf(cam_pitch - curve.y * Settings.pad_pitch() * Settings.y_sign() * real_dt, -1.1, 0.35)
	_follow_tick(real_dt)
	_look_hint_tick(real_dt)
	_fol_yaw_seen = cam_yaw
	pivot.rotation = Vector3(cam_pitch, cam_yaw, 0.0)
	if ots_camera():
		_pivot_y = move_toward(_pivot_y, OTS_PIVOT_CROUCH if crouched else OTS_PIVOT, delta * 3.0)
	else:
		_pivot_y = move_toward(_pivot_y, CAM_CROUCH if crouched else CAM_STAND, delta * 3.0)
	_interp_apply()
	if InputMap.has_action("shoulder_swap") and Input.is_action_just_pressed("shoulder_swap"):
		shoulder_side = -shoulder_side
	# SMOOTHER GAMEPLAY 2: the shake is smooth noise (a few incommensurate sines at ~6-11 Hz) instead of
	# a fresh random offset each frame, which buzzed at the frame rate (worse the higher it ran); and
	# shake + punch together are capped so stacked hits never throw the lens off Sol
	# SMOOTH SHAKE: everything here runs on a clamped step (sdt), and the lens moves toward the shake's
	# target at most SHAKE_SPEED m/s and never more than SHAKE_STEP m in one frame, so a slow frame
	# (a phone hitching mid-fight) never turns into one big jump of the lens: the noise and the punch
	# just carry on from where the lens is. At normal frame rates the cap sits above the shake's own
	# speed and it looks as before.
	var sdt := minf(real_dt, SHAKE_DT_MAX)
	var off := Vector2.ZERO
	if shake > 0.0:
		_shake_t += sdt
		_shake_amp = move_toward(_shake_amp, shake * 0.25 * HFx.shake_scale(), sdt * 1.5) # settings: reduced camera shake
		var sk := _shake_amp # eased in: a hit's shake starts from where the lens is
		var t := _shake_t * TAU
		off = Vector2(sin(t * 7.1) * 0.6 + sin(t * 11.3 + 1.3) * 0.4, sin(t * 5.9 + 0.7) * 0.6 + sin(t * 9.7 + 2.1) * 0.4) * sk
		shake = maxf(shake - delta * 1.6, 0.0)
	else:
		_shake_amp = 0.0
	if punch != Vector2.ZERO: # the VFX kit's camera punch, on top of the shake (real time: it lands in hit-stop)
		punch = punch.limit_length(SHAKE_MAX) # vfx_kit.gd punch adds up: a flurry of hits no longer stacks it
		_punch_cur = _punch_cur.lerp(punch, minf(sdt * 30.0, 1.0)) # the kick lands over a few frames, not 1
		punch = punch.lerp(Vector2.ZERO, minf(sdt * 18.0, 1.0))
		if punch.length() < 0.002:
			punch = Vector2.ZERO
	else:
		_punch_cur = _punch_cur.lerp(Vector2.ZERO, minf(sdt * 30.0, 1.0))
	off += _punch_cur * HFx.shake_scale()
	_shake_lens = _shake_lens.move_toward(off.limit_length(SHAKE_MAX), minf(SHAKE_SPEED * sdt, SHAKE_STEP))
	camera.h_offset = _shake_lens.x
	camera.v_offset = _shake_lens.y
	_camera_tick(delta, real_dt)
	if dead:
		return

	var hs := Vector2(velocity.x, velocity.z).length()
	var flare := clampf(hs / 14.0, 0.0, 1.0)
	if coat != null:
		coat.scale = Vector3(1.0 + flare * 0.2, 1.0, 1.0 + flare * 0.35)
		coat.rotation.x = flare * 0.22

	if swing_t > 0.0:
		var k := 1.0 - swing_t / 0.22
		if combo == 3:
			arm_pivot.rotation = Vector3(lerpf(-2.9, -0.5, k), 0.0, 0.0)
		else:
			var side := 1.0 if combo == 1 else -1.0
			arm_pivot.rotation = Vector3(-1.45, lerpf(1.4 * side, -1.4 * side, k), 0.0)
	else:
		arm_pivot.rotation = arm_pivot.rotation.lerp(Vector3(-0.35, 0.0, 0.08), minf(12.0 * delta, 1.0))

	var lean := flare * 0.12
	if bite_t > 0.0:
		lean = 0.6
	elif dash_t > 0.0:
		lean = 0.35
	if mod_anim != null:
		lean *= 0.5 # small additive tilt on top of the clips (dash lunge, bite lean)
		mod_anim.armed = sheath == null or sheath.drawn
		mod_anim.relaxed = sheath != null and (not sheath.drawn or sheath.phase == "reach") # the hand is empty
		mod_anim.crouching = crouched
		mod_anim.grip_ready = sheath == null or sheath.in_hand() # the two-handed grip waits for the weapon in the fist
		mod_anim.in_combat = mod_anim.armed and _nearest_enemy(COMBAT_RANGE, 0) != null # the sword stance needs the sword
		mod_anim.update(delta, {"speed": hs, "on_floor": is_on_floor()})
	visual.rotation.x = lerpf(visual.rotation.x, lean, minf(12.0 * delta, 1.0)) # a hitch never overshoots

	if dash_t > 0.0 or (frenzy_t > 0.0 and hs > 3.0):
		ghost_t -= delta
		if ghost_t <= 0.0:
			# fewer ghosts on low VFX settings, spread out so the trail keeps its length
			ghost_t = (0.025 if dash_t > 0.0 else 0.09) * float(GHOST_POOL) / float(ghost_count())
			_spawn_ghost()


const LOCK_W := 9.0 # the lock-on swing's spring (rad/s): settles in ~0.4 s
var _lock_yaw_v := 0.0
const SHAKE_MAX := 0.16 # metres: the most the shake and the punch together move the lens
const SHAKE_DT_MAX := 1.0 / 30.0 # s: the longest step the shake's clocks take in one frame
const SHAKE_SPEED := 7.0 # m/s: the fastest the lens follows the shake (a hard hit's noise peaks ~4-5)
const SHAKE_STEP := 0.05 # metres: the most the lens moves for the shake in any one frame, however long
var _shake_lens := Vector2.ZERO # the shake + punch offset as the lens shows it
const INTERP_SNAP := 1.0
const FOLLOW_W := 18.0 # rad/s: the camera's follow spring (settles in ~0.25 s, lags a sprint ~0.3 m)
const FOLLOW_MAX := 0.45 # metres: never further behind than this
var _follow_pos := Vector3.ZERO
var _follow_v := Vector3.ZERO
var _follow_last := Vector3.ZERO
var _follow_init := false # a tick that moved him further than this was a teleport: no blend


## The time scale this frame's delta was scaled by: the one in force when the frame began (a hit-stop
## set during the frame's physics doesn't apply to its delta yet; dividing by it made one frame look
## 16x longer and the camera springs jumped). FrameClock records it as the very last thing each frame.
var _ts_frame := 1.0


class FrameClock extends Node:
	var p
	func _process(_d: float) -> void:
		p._ts_frame = Engine.time_scale


func _real_dt() -> float:
	return get_process_delta_time() / maxf(_ts_frame, 0.01)


func _interp_reset() -> void:
	_ip_ticks += 1
	_ip_prev = global_position
	if _ip_off != Vector3.ZERO and visual != null:
		visual.position = Vector3.ZERO
		_ip_off = Vector3.ZERO
	if pivot != null:
		pivot.position = Vector3(0.0, _pivot_y, 0.0)


func _interp_apply() -> void:
	var cur := global_position
	var off := Vector3.ZERO
	if _ip_ticks == _ip_seen_ticks and not cur.is_equal_approx(_ip_proc_pos):
		_ip_prev = cur # moved outside the physics tick (a door, a cutscene): no blend
	if interp_on and not Engine.is_in_physics_frame():
		var f := clampf(Engine.get_physics_interpolation_fraction(), 0.0, 1.0)
		var d := cur - _ip_prev
		if d.length() < INTERP_SNAP:
			off = d * (f - 1.0) # = prev.lerp(cur, f) - cur
	_ip_seen_ticks = _ip_ticks
	_ip_proc_pos = cur
	_ip_off = off
	var lo := global_basis.inverse() * off
	if visual != null:
		visual.position = lo
	# the camera follows that point through a stiff critically damped spring: a lunge, a hit-react's
	# shove, a foot-lock step or a stair riser starts and stops the view over a few frames, not in one
	var target := cur + off
	var h := minf(_real_dt(), 0.05)
	if not interp_on or _follow_init == false or target.distance_to(_follow_last) > INTERP_SNAP or h <= 0.0:
		_follow_pos = target
		_follow_v = Vector3.ZERO
		_follow_init = true
	else:
		var x := FOLLOW_W * h
		var ex := 1.0 / (1.0 + x + 0.48 * x * x + 0.235 * x * x * x)
		var change := _follow_pos - target
		var tmp := (_follow_v + FOLLOW_W * change) * h
		_follow_v = (_follow_v - FOLLOW_W * tmp) * ex
		_follow_pos = target + ((change + tmp) * ex).limit_length(FOLLOW_MAX)
	_follow_last = target
	var fo := global_basis.inverse() * (_follow_pos - cur)
	pivot.position = Vector3(fo.x, _pivot_y + fo.y, fo.z)


## Locked on: the camera swings behind Sol to look past him at the target, pitched to keep both in
## frame (lower for a tall boss close by), and the reticle sits on the target's chest.
func _lock_camera(dt: float) -> void:
	var lp := _lock_point(lock_target)
	var to := lp - pivot.global_position
	var flat := Vector2(to.x, to.z).length()
	var want_yaw := atan2(-to.x, -to.z)
	# SMOOTHER GAMEPLAY 2: a critically damped spring, not a lerp: a target swap (or a target dashing
	# across) starts the swing from the camera's own turn rate instead of jumping to full speed
	var h := minf(dt, 0.05)
	var err := wrapf(want_yaw - cam_yaw, -PI, PI)
	_lock_yaw_v += (LOCK_W * LOCK_W * err - 2.0 * LOCK_W * _lock_yaw_v) * h
	cam_yaw += _lock_yaw_v * h
	var want_pitch := clampf(atan2(to.y, maxf(flat, 0.5)) * 0.6 - 0.2, -0.45, 0.15) # QA4: never overhead
	if ots_camera():
		want_pitch = clampf(atan2(to.y - 0.3, maxf(flat, 0.5)) * 0.5 - 0.1, -0.35, 0.3) # over the shoulder: head height, looking at him
	cam_pitch = lerpf(cam_pitch, want_pitch, minf(5.0 * dt, 1.0))
	if lock_reticle != null:
		lock_reticle.global_position = lp


## DASH AFTERIMAGES: a pool of frozen silhouettes of Sol himself. Each ghost holds its own
## Skeleton3D (bones copied from the live one) carrying MeshInstance3Ds that share the live body's
## and coat's Mesh and Skin resources, plus pooled MeshInstance3Ds for the rigid parts (head, hands,
## sword, hat, scarf, boots...). At spawn every bone pose is copied from the live skeleton (the coat
## chains as the cloth sim left them) and the rigid parts are placed where they are on Sol, then the
## ghost is frozen: no AnimationPlayer, no coat sim, nothing per frame but the fade tween. One
## translucent rim-lit material per ghost, no shadows. Built once (GHOST_POOL dash ghosts + one for the
## Red Afterimage Rite), reused forever; the pool only grows if the outfit gains rigid pieces.
## Without the modular model the old primitive silhouettes stand in.
const GHOST_SHADER := """
shader_type spatial;
render_mode unshaded, cull_back, depth_draw_always, shadows_disabled;
uniform vec4 col : source_color = vec4(0.08, 0.06, 0.12, 1.0);
uniform vec4 rim_col : source_color = vec4(0.62, 0.8, 1.0, 1.0);
uniform float alpha = 0.45;
void fragment() {
	// ROUND 5 (V10): a dark body that reads as a silhouette on a pale floor, edged with a bright cold
	// fresnel rim that reads on a black street
	float rim = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 2.2);
	ALBEDO = mix(col.rgb, rim_col.rgb * 1.9, rim);
	ALPHA = clamp(alpha * (0.62 + 0.75 * rim), 0.0, 1.0);
}
"""
static var _ghost_shader: Shader
const GHOST_RITE := GHOST_POOL # the extra slot the Red Afterimage uses (outside the dash rotation)


func _build_ghosts() -> void:
	var live_skel: Skeleton3D = model_root.get_node_or_null("Skeleton3D") as Skeleton3D if model_root != null else null
	if live_skel == null:
		_build_primitive_ghosts()
		return
	if _ghost_shader == null:
		_ghost_shader = Shader.new()
		_ghost_shader.code = GHOST_SHADER
	for i in range(GHOST_POOL + 1):
		var m := ShaderMaterial.new()
		m.shader = _ghost_shader
		var g := Node3D.new()
		g.name = "Afterimage%d" % i
		g.top_level = true
		g.visible = false
		var sk := Skeleton3D.new()
		sk.name = "Skeleton3D"
		for b in live_skel.get_bone_count():
			sk.add_bone(live_skel.get_bone_name(b))
		for b in live_skel.get_bone_count():
			sk.set_bone_parent(b, live_skel.get_bone_parent(b))
			sk.set_bone_rest(b, live_skel.get_bone_rest(b))
		g.add_child(sk)
		var skinned := []
		for c in live_skel.get_children():
			var lm := c as MeshInstance3D
			if lm == null or lm.skin == null or lm.mesh == null:
				continue
			var gm := MeshInstance3D.new()
			gm.name = lm.name
			gm.mesh = lm.mesh
			gm.skin = lm.skin
			gm.transform = lm.transform
			gm.material_override = m
			gm.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			sk.add_child(gm)
			gm.skeleton = NodePath("..")
			skinned.append([gm, lm])
		add_child(g)
		ghosts.append(g)
		ghost_mats.append(m)
		ghost_skels.append(sk)
		ghost_rigid.append([])
		ghost_skinned.append(skinned)
		ghost_tweens.append(null)
		_ghost_rigid_slots(i, 12)


## Make sure ghost `i` has at least `n` pooled rigid MeshInstance3Ds (allocates only when it grows).
func _ghost_rigid_slots(i: int, n: int) -> void:
	var arr: Array = ghost_rigid[i]
	while arr.size() < n:
		var mi := MeshInstance3D.new()
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mi.material_override = ghost_mats[i]
		mi.visible = false
		ghosts[i].add_child(mi)
		arr.append(mi)


## The rigid (non-skinned) meshes Sol shows right now: head, hands, sword, scabbard, outfit pieces.
## Trails and other see-through effects are left out.
func _ghost_rigid_sources() -> Array:
	var out := []
	for n in model_root.find_children("*", "MeshInstance3D", true, false):
		var mi := n as MeshInstance3D
		if mi.mesh == null or mi.skin != null or mi.top_level or not mi.is_visible_in_tree() or mi.mesh is ImmediateMesh:
			continue
		var mat: Material = mi.material_override if mi.material_override != null else mi.get_active_material(0)
		if mat is BaseMaterial3D and (mat as BaseMaterial3D).transparency != BaseMaterial3D.TRANSPARENCY_DISABLED:
			continue
		out.append(mi)
	return out


func _build_primitive_ghosts() -> void:
	var body := U.capsule(0.22, 1.85)
	var coat_mesh := U.cyl(0.26, 0.5, 1.3)
	var head := U.sphere(0.17)
	for i in range(GHOST_POOL + 1):
		var m := StandardMaterial3D.new()
		m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		var g := Node3D.new()
		g.top_level = true
		g.visible = false
		for part in [[body, Vector3(0, 0.95, 0)], [coat_mesh, Vector3(0, 0.98, -0.02)], [head, Vector3(0, 1.85, 0)]]:
			var mi := U.part(g, part[0], m, part[1])
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(g)
		ghosts.append(g)
		ghost_mats.append(m)
		ghost_skels.append(null)
		ghost_rigid.append([])
		ghost_skinned.append([])
		ghost_tweens.append(null)


## How many of the pool's dash ghosts the VFX setting allows (2 on Very Low .. all 6 on Ultra).
func ghost_count() -> int:
	return clampi(roundi(GHOST_POOL * Settings.vfx_amount), 2, GHOST_POOL)


func _spawn_ghost() -> void:
	if ghosts.is_empty():
		_build_ghosts()
	var n := ghost_count()
	var i := ghost_next % n
	ghost_next = (i + 1) % n
	var hot := frenzy_t > 0.0 or rage_t > 0.0
	spawn_afterimage(i, Color(0.7, 0.0, 0.05) if hot else Color(0.06, 0.035, 0.09), 0.4 if hot else 0.5, 0.0, 0.25)


## Red Afterimage (blood_rite.gd): a crimson Sol left where the dash began, holding until it bursts.
func spawn_rite_afterimage(hold: float) -> void:
	if ghosts.is_empty():
		_build_ghosts()
	spawn_afterimage(GHOST_RITE, Color(0.85, 0.02, 0.06), 0.55, hold, 0.2)


## Freeze ghost `i` as Sol is right now: copy the pose (every bone, the coat chains included) and the
## rigid parts, then hold `hold` s and fade the alpha out over `fade` s.
func spawn_afterimage(i: int, col: Color, alpha: float, hold: float, fade: float) -> void:
	var g := ghosts[i]
	var m := ghost_mats[i]
	if ghost_tweens[i] != null:
		(ghost_tweens[i] as Tween).kill()
	var sk: Skeleton3D = ghost_skels[i]
	if sk != null:
		g.global_transform = model_root.global_transform
		var live: Skeleton3D = model_root.get_node("Skeleton3D")
		sk.transform = live.transform
		# global poses (what is on screen, IK and limits included) turned back into local poses
		for b in live.get_bone_count():
			var gp := live.get_bone_global_pose(b)
			var par := live.get_bone_parent(b)
			var lp := live.get_bone_global_pose(par).affine_inverse() * gp if par >= 0 else gp
			sk.set_bone_pose_position(b, lp.origin)
			sk.set_bone_pose_rotation(b, lp.basis.get_rotation_quaternion())
			sk.set_bone_pose_scale(b, lp.basis.get_scale())
		for pair in ghost_skinned[i]:
			(pair[0] as MeshInstance3D).visible = (pair[1] as MeshInstance3D).is_visible_in_tree()
		var src := _ghost_rigid_sources()
		_ghost_rigid_slots(i, src.size())
		var inv := model_root.global_transform.affine_inverse()
		var slots: Array = ghost_rigid[i]
		for k in slots.size():
			var gm := slots[k] as MeshInstance3D
			if k < src.size():
				var lm := src[k] as MeshInstance3D
				gm.mesh = lm.mesh
				gm.transform = inv * lm.global_transform
				gm.visible = true
			else:
				gm.visible = false
		m.set_shader_parameter("col", col)
		m.set_shader_parameter("rim_col", Color(1.0, 0.32, 0.18) if col.r > 0.4 else Color(0.62, 0.8, 1.0)) # hot ghosts rim crimson-orange
		m.set_shader_parameter("alpha", alpha)
	else:
		g.global_transform = visual.global_transform
		(m as StandardMaterial3D).albedo_color = Color(col, alpha)
	g.visible = true
	var tw := create_tween()
	if hold > 0.0:
		tw.tween_interval(hold)
	if sk != null:
		tw.tween_method(func(a: float): m.set_shader_parameter("alpha", a), alpha, 0.0, fade)
	else:
		tw.tween_property(m, "albedo_color:a", 0.0, fade)
	tw.tween_callback(g.hide)
	ghost_tweens[i] = tw
