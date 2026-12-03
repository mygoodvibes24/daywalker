extends Node
## Sound (autoload "Audio"): one-shot SFX from a small player pool with random pitch,
## 3D positional SFX for world events, the rain bed with distant thunder, footsteps, and
## music that crossfades by context: "menu", "explore", "combat", "boss", the boss themes
## (BOSS_THEMES) and "rival_crowe" ("" = silence). Every music player is on the Music bus.
##
## In the game, main.gd calls `Audio.attach_world(self)`; from then on the music follows
## the fight on its own (enemies near and alive -> combat, none for a few seconds ->
## explore, `set_boss(true)` -> boss). Browsers block audio until the first user input, so
## nothing plays before `unlock()` (any key / click / button press calls it on the web).

const DIR := "res://assets/audio/"
const SFX := {
	"sword_swing": ["sfx/sword_swing_1", "sfx/sword_swing_2"],
	"sword_hit": ["sfx/sword_hit_1", "sfx/sword_hit_2"],
	"bite": ["sfx/bite"],
	"blood_dash": ["sfx/blood_dash"],
	"perfect_dodge": ["sfx/perfect_dodge"],
	"level_up": ["sfx/level_up"],
	"loot_pickup": ["sfx/loot_pickup"],
	"loot_rare_hum": ["sfx/loot_rare_hum"],
	"tithe_collect": ["sfx/tithe_collect"],
	"wolf_transform": ["sfx/wolf_transform"],
	"wolf_growl": ["sfx/wolf_growl"],
	"wolf_howl": ["sfx/wolf_howl"],
	"vamp_hiss": ["sfx/vamp_hiss", "sfx/vampire_hiss"],
	"vamp_burn": ["sfx/vamp_burn"],
	"death": ["sfx/death"],
	"rain_loop": ["sfx/rain_loop"],
	"thunder": ["sfx/thunder"],
	"step": ["sfx/step_wet_1", "sfx/step_wet_2"],
	"ui_hover": ["sfx/ui_hover"],
	"ui_click": ["sfx/ui_click"],
	# bosses (hunt/bosses/boss_base.gd)
	"boss_slam": ["sfx/boss_slam"],
	"boss_slam_impact": ["sfx/boss_slam_impact"], # the Abomination's slam and throw
	"boss_swipe": ["sfx/boss_swipe"],
	"blood_bolt": ["sfx/blood_bolt"],
	"boss_blink": ["sfx/boss_blink"],
	# the Red Curfew wall (a 3D loop, hunt/curfew_ring.gd)
	"curfew_drone": ["sfx/curfew_drone"],
	# the Descent (played from hunt_director.gd)
	"manhole_clank": ["sfx/manhole_clank"],
	"land_thud": ["sfx/land_thud"],
	# a successful parry (player.parried, connected in attach_world)
	"parry_clang": ["sfx/parry_clang"],
	"metal_ring": ["sfx/metal_ring"], # VFX: the ring of a sword clash (ffmpeg-synthesised)
	"heartbeat": ["sfx/heartbeat"], # VFX: Frenzy and the heal (ffmpeg-synthesised)
	"pill_pop": ["sfx/pill_pop"], # a Blood Tablet / Capsule popped (ffmpeg-synthesised)
	# creatures (asset round 3), timed to the creature clips from enemy_bark / on_enemy_died
	"wolf_roar": ["sfx/werewolf_roar"],
	"claw_swipe": ["sfx/claw_swipe"],
	"pounce_whoosh": ["sfx/pounce_whoosh"],
	"lunge_whoosh": ["sfx/vampire_lunge_whoosh"],
	"body_fall": ["sfx/body_fall"],
	# a kick landing (round 5, items/arsenal.gd _kick_impact): a thud and a dull slap, made from land_thud / body_fall
	"kick_impact": ["sfx/kick_impact_1", "sfx/kick_impact_2"],
}
const MUSIC := {
	"menu": "music/menu_lair",
	"explore": "music/explore",
	"combat": "music/combat",
	# the shared boss track: field bosses (Landmark guardians) and any boss without a theme
	"boss": "music/boss_shared",
	# boss themes (round 4: dark vampire-hunter hip-hop fused with industrial and techno), see BOSS_THEMES
	"boss_marcus": "music/boss_marcus",
	"boss_abomination": "music/boss_abomination",
	"boss_knight": "music/boss_knight",
	"boss_hollow": "music/boss_hollow",
	# Silas Crowe's duel in the Undercroft Depths (map/undercroft_rival.gd)
	"rival_crowe": "music/rival_crowe",
}
## Per-track gain, balanced by measured loudness (ffmpeg ebur128, QA4 #14): explore sits at about
## -26 LUFS after gain, the menu at -22; the fight tracks were mastered ~8 dB hotter than explore
## and peaked the output at 0.23 RMS, so they now land near -21 LUFS: louder than exploring, not a
## jump scare. The Master bus's compressor and limiter (default_bus_layout.tres) catch the stacks.
const MUSIC_DB := {"menu": -4.0, "explore": -6.0, "combat": -9.2, "boss": -7.3, "boss_marcus": -9.0, "boss_abomination": -8.2, "boss_knight": -8.4, "boss_hollow": -8.1, "rival_crowe": -7.7}
## Boss id (hunt_config.gd) -> its music context; a boss not listed here plays "boss".
const BOSS_THEMES := {"marcus": "boss_marcus", "abomination": "boss_abomination", "knight": "boss_knight", "alpha": "boss_hollow"}
## A duel (a woken field boss, the Undercroft rival) keeps its music while Sol is this close.
const DUEL_RADIUS := 40.0
## Creature SFX timing (seconds into the move), from the clip manifest and enemy.gd's SPECIALS.
const POUNCE_DELAY := 0.5 # the leap's wind-up: the spring
const LUNGE_DELAY := 0.55 # the lunge's wind-up: the dash
const WOLF_FALL_DELAY := 1.3 # werewolf_anim_death_heavy lands at 1.6 s, played at 1.25x
const CIVILIAN_FALL_DELAY := 1.0
const POOL_2D := 12
const POOL_3D := 10
const COMBAT_RADIUS := 16.0
const COMBAT_HOLD := 5.0 # seconds of calm before the music drops back to explore

var unlocked := not OS.has_feature("web")
var context := "" # the music context playing (or waiting for the unlock)
var boss_active := false
var boss_id := "" # the boss fight playing (its theme, if it has one)
var boss_node: Node = null # the night boss whose fight gates its theme (set_boss)
var duel: Node3D = null # a field boss or the rival fighting Sol (engage()), not a night boss
var duel_ctx := ""
var world: Node = null # main.gd while a game is running
var _streams := {}
var _pool: Array[AudioStreamPlayer] = []
var _pool3d: Array[AudioStreamPlayer3D] = []
var _music: Array[AudioStreamPlayer] = []
var _music_cur := 0
var _music_tween: Tween
var _rain: AudioStreamPlayer
var _crypt: AudioStreamPlayer # QA3 #9: the Undercroft's ambience bed (synthesised, no new asset)
var crypt := false # Sol is down in the Undercroft Depths (map/undercroft.gd _set_inside)
var _thunder_t := 25.0
var _calm_t := 99.0
var _poll_t := 0.0
var _step_t := 0.0
var _step_lead := 0 # which foot is down: -1 left, 1 right, 0 unknown (foot-plant footsteps)
var _step_gap := 0.0 # seconds since the last footstep
var steps_played := 0 # smoke test: footsteps heard
var _unlock_poll_t := 0.0
var _music_check_t := 0.0
var _last_play := {} # name -> msec, to stop machine-gun repeats


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	var settings = load("res://scripts/settings.gd")
	settings.ensure_buses()
	for i in POOL_2D:
		var p := AudioStreamPlayer.new()
		p.bus = "SFX"
		add_child(p)
		_pool.append(p)
	for i in POOL_3D:
		var p := AudioStreamPlayer3D.new()
		p.bus = "SFX"
		p.unit_size = 7.0
		p.max_distance = 70.0
		p.attenuation_filter_cutoff_hz = 9000.0
		add_child(p)
		_pool3d.append(p)
	for i in 2:
		var m := AudioStreamPlayer.new()
		m.bus = "Music"
		m.volume_db = -80.0
		add_child(m)
		_music.append(m)
	_rain = AudioStreamPlayer.new()
	_rain.bus = "SFX"
	_rain.volume_db = -17.0
	add_child(_rain)
	_crypt = AudioStreamPlayer.new()
	_crypt.bus = "SFX"
	_crypt.volume_db = CRYPT_DB
	add_child(_crypt)


## The first user gesture: start whatever was waiting (browsers require this).
func unlock() -> void:
	if unlocked:
		return
	unlocked = true
	var want := context
	context = ""
	set_music(want)


func _input(event: InputEvent) -> void:
	if not unlocked and event.is_pressed() and (event is InputEventKey or event is InputEventMouseButton or event is InputEventJoypadButton or event is InputEventScreenTouch):
		unlock()


## Web: the touch controls consume ScreenTouch events in play before this autoload's _input
## sees them, so also ask the browser directly. The page shell (web/shell.html) tracks the
## engine's AudioContexts and resumes them on any gesture; once one runs, audio is allowed.
func _web_context_running() -> bool:
	if not OS.has_feature("web") or not Engine.has_singleton("JavaScriptBridge"):
		return false
	return bool(JavaScriptBridge.eval("(window.dwAudioContexts || []).some(function (c) { return c.state === 'running'; })", true))


# ---------------------------------------------------------------- streams
func stream(path: String) -> AudioStream:
	if not _streams.has(path):
		var s = load(DIR + path + ".ogg")
		_streams[path] = s
	return _streams[path]


func _pick(name: String) -> AudioStream:
	var list: Array = SFX.get(name, [])
	if list.is_empty():
		return null
	return stream(list.pick_random())


func _free_player(pool: Array):
	for p in pool:
		if not p.playing:
			return p
	return pool[0] # all busy: steal the oldest slot


func _rate_ok(name: String, min_ms: int) -> bool:
	var now := Time.get_ticks_msec()
	if now - int(_last_play.get(name, -100000)) < min_ms:
		return false
	_last_play[name] = now
	return true


# ---------------------------------------------------------------- one-shots
## Play a non-positional sound by name (see SFX), with a little random pitch.
func play(name: String, volume_db := 0.0, pitch_var := 0.07) -> AudioStreamPlayer:
	if not unlocked or not _rate_ok(name, 40):
		return null
	var s := _pick(name)
	if s == null:
		return null
	var p: AudioStreamPlayer = _free_player(_pool)
	p.stream = s
	p.volume_db = volume_db
	p.pitch_scale = 1.0 + randf_range(-pitch_var, pitch_var)
	p.play()
	return p


## Play a sound at a world position (enemy hits, howls, transforms).
func play_at(name: String, pos: Vector3, volume_db := 0.0, pitch_var := 0.08) -> AudioStreamPlayer3D:
	if not unlocked or not _rate_ok(name + "@3d", 30):
		return null
	var s := _pick(name)
	if s == null:
		return null
	var p: AudioStreamPlayer3D = _free_player(_pool3d)
	p.stream = s
	p.volume_db = volume_db
	p.pitch_scale = 1.0 + randf_range(-pitch_var, pitch_var)
	p.global_position = pos
	p.play()
	return p


# ---------------------------------------------------------------- music
## Crossfade to a context ("menu", "explore", "combat", "boss", or "" for silence).
func set_music(ctx: String, fade := 2.0) -> void:
	if ctx == context:
		return
	context = ctx
	if not unlocked:
		return # unlock() starts it
	var old := _music[_music_cur]
	if _music_tween != null and _music_tween.is_valid():
		_music_tween.kill()
	_music_tween = create_tween().set_parallel(true)
	if old.playing:
		_music_tween.tween_property(old, "volume_db", -60.0, fade)
		_music_tween.chain().tween_callback(old.stop)
	if ctx == "" or not MUSIC.has(ctx):
		return
	var s = stream(MUSIC[ctx])
	if s is AudioStreamOggVorbis:
		s.loop = true
	_music_cur = 1 - _music_cur
	var nxt := _music[_music_cur]
	nxt.stream = s
	nxt.volume_db = -50.0
	# boss and combat share a track: keep the place when switching between them
	nxt.play()
	_music_tween.tween_property(nxt, "volume_db", MUSIC_DB[ctx], fade * 0.8)


## `node`: the night boss. Its theme waits until the fight is actually on (node.fighting, owner's
## rule: no hip-hop while walking up or on a wake at range); without a node it plays at once.
func set_boss(on: bool, id := "", node: Node = null) -> void:
	boss_active = on
	boss_id = id if on else ""
	boss_node = node if on else null
	_update_context()


## A night boss is up and the fight with it is on.
func boss_engaged() -> bool:
	if not boss_active:
		return false
	if boss_node == null:
		return true
	if not is_instance_valid(boss_node) or boss_node.get("dead") == true:
		return false
	return boss_node.get("fighting") != false


## The music context for the boss fight playing: its own theme if it has one.
func boss_context() -> String:
	return theme_for(boss_id)


## A boss id's music context ("boss" = the shared boss track).
static func theme_for(id: String) -> String:
	var t: String = BOSS_THEMES.get(id, "")
	return t if MUSIC.has(t) else "boss"


## A fight that is not a night boss: a woken field boss ("boss") or the Undercroft rival
## ("rival_crowe"). The music holds `ctx` while `n` lives, is engaged and Sol is near it,
## then drops back to combat / explore on its own.
func engage(n: Node3D, ctx: String) -> void:
	duel = n
	duel_ctx = ctx
	_update_context()


## The duel's music context, or "" when there is no live duel.
func duel_context() -> String:
	if duel == null or not is_instance_valid(duel) or not duel.is_inside_tree() or duel.get("dead") == true:
		duel = null
		return ""
	if duel.get("engaged") == false or duel.get("dormant") == true or duel.get("fighting") == false:
		return ""
	var p = world.get("player") if _world_ok() else null
	if p != null and (p.dead or p.global_position.distance_to(duel.global_position) > DUEL_RADIUS):
		return ""
	return duel_ctx if MUSIC.has(duel_ctx) else "boss"


# ---------------------------------------------------------------- the world
## main.gd hands itself over; music, rain, footsteps and the dash whoosh follow it.
func attach_world(w: Node) -> void:
	world = w
	boss_active = false
	boss_id = ""
	duel = null
	_calm_t = 99.0
	var p = w.get("player")
	if p != null and p.has_signal("dashed") and not p.dashed.is_connected(_on_dashed):
		p.dashed.connect(_on_dashed)
	if p != null and p.has_signal("parried") and not p.parried.is_connected(_on_parried):
		p.parried.connect(_on_parried)
	if not w.tree_exiting.is_connected(_on_world_exit):
		w.tree_exiting.connect(_on_world_exit.bind(w), CONNECT_ONE_SHOT)
	set_music("explore")


func _on_world_exit(w: Node) -> void:
	if world == w:
		crypt = false
		world = null
		boss_active = false
		boss_id = ""
		duel = null


func _on_dashed(_dir: Vector3) -> void:
	play("blood_dash", -3.0, 0.1)


## A parry: a bright steel clang on top of the hit, so the window teaches itself.
func _on_parried(_e) -> void:
	play("parry_clang", 1.0, 0.05)


## A looping 3D player (the Curfew wall's drone): not from the pool, owned by `parent`.
func loop_3d(name: String, parent: Node3D, volume_db := 0.0) -> AudioStreamPlayer3D:
	var list: Array = SFX.get(name, [])
	if list.is_empty():
		return null
	var s = stream(list[0])
	if s is AudioStreamOggVorbis:
		s.loop = true
	var p := AudioStreamPlayer3D.new()
	p.bus = "SFX"
	p.stream = s
	p.volume_db = volume_db
	p.unit_size = 10.0
	p.max_distance = 60.0
	p.attenuation_filter_cutoff_hz = 6000.0
	parent.add_child(p)
	return p


func _world_ok() -> bool:
	return world != null and is_instance_valid(world) and world.is_inside_tree()


func _update_context() -> void:
	if not _world_ok():
		return
	var p = world.get("player")
	if p != null and p.dead: # Sol fell: the fight music sinks (on_player_died) until he rises
		set_music("explore", 4.0)
		return
	var dc := duel_context()
	if boss_engaged():
		set_music(boss_context(), 1.2)
	elif dc != "":
		set_music(dc, 1.2)
	elif _calm_t < COMBAT_HOLD:
		set_music("combat", 1.2)
	elif club:
		set_music("", 2.0)
	else:
		set_music("explore", 3.0)


## Called when Sol falls: a death sting and the music sinks.
func on_player_died() -> void:
	play("death", -2.0, 0.02)
	set_music("explore", 4.0)


## An enemy changed into a wolf.
func on_wolf_transform(pos: Vector3) -> void:
	play_at("wolf_transform", pos, 2.0)
	if randf() < 0.6:
		var cry := "wolf_roar" if randf() < 0.6 else "wolf_howl"
		get_tree().create_timer(1.3, true, false, true).timeout.connect(func(): play_at(cry, pos, 0.0))


## Enemy died: vampires in the sun burn, the rest fall; Sol sometimes says something.
func on_enemy_died(e: Node3D) -> void:
	var burning: bool = e.get("burning") == true
	play_at("vamp_burn" if burning else "death", e.global_position, -4.0 if not burning else 0.0)
	if not burning and e.get("kind") == 1: # wolves and people hit the ground (the heavy fall clip)
		_later(WOLF_FALL_DELAY if e.get("transformed") == true else CIVILIAN_FALL_DELAY, e.global_position, "body_fall", -2.0)
	if randf() < 0.22:
		get_node("/root/Dialogue").play_group("bark_kill_")


## Loot hit the street: Eclipse-tier (rarity 3) drops hum in their beam.
func on_loot_dropped(rarity: int, pos: Vector3) -> void:
	if rarity >= 3:
		play_at("loot_rare_hum", pos, -1.0, 0.0)


## Loot picked up; an Eclipse item gets a word from Sol.
func on_loot_picked(rarity: int) -> void:
	play("loot_pickup", -2.0 if rarity < 2 else 1.0)
	if rarity >= 3:
		get_node("/root/Dialogue").play("bark_eclipse")


## An enemy winds up a strike: hisses, growls, and now and then a taunt.
func enemy_bark(e: Node3D) -> void:
	var wolf: bool = e.get("kind") == 1
	var sp: String = str(e.get("special")) if e.get("special") != null else ""
	if sp.begins_with("leap"):
		_later_on(POUNCE_DELAY, e, "pounce_whoosh", 0.0)
	elif sp.begins_with("lunge"):
		play_at("vamp_hiss", e.global_position, -3.0)
		_later_on(LUNGE_DELAY, e, "lunge_whoosh", 0.0)
		return
	elif e.get("windup_t") != null and float(e.get("windup_t")) > 0.0:
		_later_on(float(e.get("windup_t")), e, "claw_swipe", -1.0 if wolf else -4.0) # the strike frame
	if wolf:
		if e.get("transformed") == true and randf() < 0.35:
			play_at("wolf_growl", e.global_position, -2.0)
		return
	if randf() < 0.3:
		play_at("vamp_hiss", e.global_position, -4.0)
	if randf() < 0.1 and not boss_active and duel_context() == "": # no street taunts over a boss fight's adds (QA2 #17)
		get_node("/root/Dialogue").play_group("court_taunt_" if randf() < 0.4 else "vamp_taunt_")


## A positional one-shot `delay` seconds from now, following a node if it is still around.
func _later_on(delay: float, n: Node3D, name: String, db: float) -> void:
	var wr: WeakRef = weakref(n) # QA3 #16: a captured node freed before the timer fired logged "Lambda capture ... freed"
	get_tree().create_timer(delay, false).timeout.connect(func():
		var nn = wr.get_ref()
		if nn != null and nn.is_inside_tree():
			play_at(name, nn.global_position, db))


func _later(delay: float, pos: Vector3, name: String, db: float) -> void:
	get_tree().create_timer(delay, false).timeout.connect(func(): play_at(name, pos, db))


## A boss went down: the heavy bodies hit the ground on their fall clip's impact frame.
func on_boss_died(id: String, pos: Vector3) -> void:
	var t := {"marcus": 2.9 / 0.9, "abomination": 1.6, "alpha": 2.0, "knight": 1.6}
	if t.has(id):
		_later(float(t[id]), pos, "body_fall", 4.0)


func _process(delta: float) -> void:
	var real_dt := delta / maxf(Engine.time_scale, 0.01)
	if not unlocked:
		_unlock_poll_t -= real_dt
		if _unlock_poll_t <= 0.0:
			_unlock_poll_t = 0.25
			if _web_context_running():
				unlock()
	else:
		_music_watchdog(real_dt)
	_ambience(real_dt)
	if not _world_ok():
		return
	_poll_t -= real_dt
	if _poll_t <= 0.0:
		_poll_t = 0.4
		var engaged := false
		var p = world.get("player")
		var root = world.get("enemies_root")
		if p != null and root != null and not world.get("game_over") and world.get("started"):
			for e in root.get_children():
				if e is Node3D and e.get("dead") == false and e.global_position.distance_to(p.global_position) < COMBAT_RADIUS:
					engaged = true
					break
		_calm_t = 0.0 if engaged else _calm_t + 0.4
		_update_context()
	_footsteps(real_dt)


## Retry the music: if the track for the current context is not playing (it was started
## before the browser let audio run, or the OS interrupted the page), start it again.
func _music_watchdog(dt: float) -> void:
	_music_check_t -= dt
	if _music_check_t > 0.0:
		return
	_music_check_t = 1.5
	if not MUSIC.has(context) or _music[_music_cur].playing:
		return
	if _music_tween != null and _music_tween.is_running():
		return
	var want := context
	context = ""
	set_music(want, 0.8)


## One footstep per foot plant. With Sol's rig the plant is read off the skeleton: the step sounds
## when the other foot drops below the one that was down (a few cm of hysteresis, so a foot sliding
## or a stance shuffle can't trigger a second one). Owner bug: walking played a step and then another
## sound, as the old step clips held two or three splashes each and a fixed timer fired them out of
## time with the feet. Without a skeleton (the primitive fallback) a speed-based timer stands in.
const STEP_HYST := 0.025 # m one foot must sit below the other before it counts as planted
const STEP_MIN_GAP := 0.16 # s between footsteps at most


func _footsteps(dt: float) -> void:
	var p = world.get("player")
	_step_gap += dt
	if p == null or p.dead or world.get_tree().paused or not p.is_on_floor():
		_step_t = 0.0
		_step_lead = 0
		return
	var v: Vector3 = p.velocity
	var spd := Vector2(v.x, v.z).length()
	var skel := _player_skeleton(p)
	if skel != null:
		var lf := skel.find_bone("LeftFoot")
		var rf := skel.find_bone("RightFoot")
		if lf >= 0 and rf >= 0:
			var dy := skel.get_bone_global_pose(lf).origin.y - skel.get_bone_global_pose(rf).origin.y
			var down := _step_lead
			if dy < -STEP_HYST:
				down = -1
			elif dy > STEP_HYST:
				down = 1
			if down != _step_lead:
				var was := _step_lead
				_step_lead = down
				if was != 0 and spd >= 1.5 and _step_gap >= STEP_MIN_GAP:
					_play_step(spd)
			return
	if spd < 1.5:
		_step_t = 0.0
		return
	_step_t -= dt
	if _step_t <= 0.0:
		_step_t = clampf(2.6 / spd, 0.2, 0.55)
		_play_step(spd)


func _play_step(spd: float) -> void:
	_step_gap = 0.0
	steps_played += 1
	play("step", -13.0 if spd < 9.0 else -10.0, 0.12)


func _player_skeleton(p: Node) -> Skeleton3D:
	var m = p.get("model_root")
	if m is Node3D and is_instance_valid(m):
		return (m as Node3D).get_node_or_null("Skeleton3D") as Skeleton3D
	return null


## The crypt: no rain down there, a drone-and-drip bed instead.
## VELVET UNDER HOOK: Sol is inside Sanguine (map/velvet_club.gd): its own loop plays from the
## DJ booth, so the street's explore music and the rain stay off (a fight still brings the combat track).
var club := false


func set_crypt(on: bool) -> void:
	crypt = on


const CRYPT_DB := -13.0 # QA4 #14: the drone plus the music peaked the crypt walk; a bed, not a lead


## A 12 s seamless loop, built once in code (no new file, no credits): a low drone on A1 / E2 with a
## slow swell, a faint 50 Hz hum of the old wiring, filtered stone-room air, and water drips at
## uneven times, each with a short echo.
static var _crypt_wav: AudioStreamWAV


static func crypt_stream() -> AudioStreamWAV:
	if _crypt_wav != null:
		return _crypt_wav
	var rate := 22050
	var n := rate * 12
	var buf := PackedFloat32Array()
	buf.resize(n)
	var rng := RandomNumberGenerator.new()
	rng.seed = 1931
	var lp := 0.0
	var lp2 := 0.0
	for i in n:
		var t := float(i) / rate
		var swell := 0.75 + 0.25 * sin(TAU * t / 12.0) # one breath per loop: seamless
		var drone := 0.16 * sin(TAU * 55.0 * t) + 0.09 * sin(TAU * 82.5 * t + 0.6) + 0.05 * sin(TAU * 110.0 * t + 1.3 * sin(TAU * t / 6.0))
		var hum := 0.025 * sin(TAU * 50.0 * t) + 0.012 * sin(TAU * 150.0 * t)
		lp += (rng.randf_range(-1.0, 1.0) - lp) * 0.02 # dark air
		lp2 += (lp - lp2) * 0.05
		buf[i] = drone * swell + hum + lp2 * 0.9
	# drips: a falling sine blip, then a quieter echo off the vault
	for d in [[0.7, 1900.0], [2.9, 1500.0], [4.15, 2300.0], [6.8, 1700.0], [8.3, 2000.0], [10.6, 1400.0]]:
		for e in [[0.0, 0.32], [0.23, 0.11], [0.47, 0.05]]:
			var start := int((float(d[0]) + float(e[0])) * rate)
			var len := int(0.09 * rate)
			for k in len:
				var tt := float(k) / rate
				var f: float = float(d[1]) * (1.0 - 0.45 * tt / 0.09)
				var idx := (start + k) % n
				buf[idx] += float(e[1]) * sin(TAU * f * tt) * exp(-tt * 55.0)
	var bytes := PackedByteArray()
	bytes.resize(n * 2)
	for i in n:
		bytes.encode_s16(i * 2, int(clampf(buf[i], -1.0, 1.0) * 32000.0))
	var w := AudioStreamWAV.new()
	w.format = AudioStreamWAV.FORMAT_16_BITS
	w.mix_rate = rate
	w.stereo = false
	w.data = bytes
	w.loop_mode = AudioStreamWAV.LOOP_FORWARD
	w.loop_begin = 0
	w.loop_end = n
	_crypt_wav = w
	return w


func _ambience(dt: float) -> void:
	var settings = load("res://scripts/settings.gd")
	var want_crypt: bool = unlocked and crypt and context != "" and _world_ok()
	if want_crypt and not _crypt.playing:
		_crypt.stream = crypt_stream()
		_crypt.play()
	elif not want_crypt and _crypt.playing:
		_crypt.stop()
	var want_rain: bool = unlocked and settings.rain and context != "" and not want_crypt and not club
	if want_rain and not _rain.playing:
		var s = stream(SFX.rain_loop[0])
		if s is AudioStreamOggVorbis:
			s.loop = true
		_rain.stream = s
		_rain.play()
	elif not want_rain and _rain.playing:
		_rain.stop()
	if want_rain:
		_thunder_t -= dt
		if _thunder_t <= 0.0:
			_thunder_t = randf_range(28.0, 70.0)
			play("thunder", randf_range(-12.0, -6.0), 0.1)
