extends Node
## Sound (autoload "Audio"). The owner's rule: the street has no score. Walking and ordinary
## fights sound like the place: Sol's footsteps, the blades, the kicks and the enemies' attacks over
## the ambience of where he is (traffic and a far siren on the busy streets, drips in the alleys,
## crickets and wind in the trees at the cemetery and in the pines, room tone and creaks indoors, a
## drone and drips underground), a light rain bed when rain is on (muffled indoors, drumming under
## an awning) and a gust of wind now and then.
##
## Music plays only:
##   - in the lair (the basement hub, before a Hunt) and the main menu: "menu"
##   - in a boss fight: a night boss's theme once the fight is on (set_boss), a woken field boss or
##     the Undercroft rival (engage); it fades in at the fight and out on the kill or when Sol leaves
##   - for a story cue: play_cue(name) / stop() (cutscenes; any MUSIC key)
## Diegetic music in the world (the club's speakers) is a positional sound on the SFX bus, not score.
##
## In the game, main.gd calls `Audio.attach_world(self)`; from then on the boss music follows the
## fight and the ambience follows Sol. Browsers block audio until the first user input, so nothing
## plays before `unlock()` (any key / click / button press calls it on the web).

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
	# ---- the soundscape round (tools/build_soundscape.py synthesises all of these offline)
	# footsteps, one clip per surface family (one hit each: the one-step-per-plant rule)
	"step": ["sfx/step_wet_1", "sfx/step_wet_2"], # wet pavement (rain on)
	"step_stone": ["sfx/step_stone_1", "sfx/step_stone_2", "sfx/step_stone_3"],
	"step_wood": ["sfx/step_wood_1", "sfx/step_wood_2", "sfx/step_wood_3"],
	"step_grass": ["sfx/step_grass_1", "sfx/step_grass_2", "sfx/step_grass_3"],
	"step_gravel": ["sfx/step_gravel_1", "sfx/step_gravel_2", "sfx/step_gravel_3"],
	"step_metal": ["sfx/step_metal_1", "sfx/step_metal_2", "sfx/step_metal_3"],
	"step_mud": ["sfx/step_mud_1", "sfx/step_mud_2", "sfx/step_mud_3"],
	# the fight without a score: blade whooshes by weight, a body taking a blow, a block, a grunt
	"knife_slash": ["sfx/knife_slash_1", "sfx/knife_slash_2"],
	"heavy_whoosh": ["sfx/heavy_whoosh_1", "sfx/heavy_whoosh_2"],
	"flesh_hit": ["sfx/flesh_hit_1", "sfx/flesh_hit_2", "sfx/flesh_hit_3"],
	"block_hit": ["sfx/block_hit_1", "sfx/block_hit_2"],
	"grunt": ["sfx/grunt_1", "sfx/grunt_2", "sfx/grunt_3"],
	# ambience beds (seamless loops) and the far events over them
	"amb_street": ["amb/street"],
	"amb_alley": ["amb/alley"],
	"amb_park": ["amb/park"],
	"amb_bayou": ["amb/bayou"],
	"amb_docks": ["amb/docks"],
	"amb_room": ["amb/room"],
	"rain_muffled": ["amb/rain_muffled"],
	"rain_patter": ["amb/rain_patter"],
	"siren_far": ["amb/siren_far"],
	"dog_far": ["amb/dog_far_1", "amb/dog_far_2"],
	"car_pass": ["amb/car_pass"],
	"foghorn_far": ["amb/foghorn_far"],
	"wind_gust": ["amb/wind_gust_1", "amb/wind_gust_2", "amb/wind_gust_3"],
	"drip": ["amb/drip_1", "amb/drip_2", "amb/drip_3"],
	"creak": ["amb/creak_1", "amb/creak_2", "amb/creak_3"],
}
const MUSIC := {
	"menu": "music/menu_lair",
	# not played by the game any more (owner: no music in the street); kept as story cues (play_cue)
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
## Per-track gain, balanced by measured loudness (ffmpeg ebur128, QA4 #14): the menu at -22 LUFS, the
## fight tracks near -21 LUFS. The Master bus's compressor and limiter (default_bus_layout.tres)
## catch the stacks.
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
const POOL_2D := 14
const POOL_3D := 14
const COMBAT_RADIUS := 16.0
const COMBAT_HOLD := 5.0 # seconds of calm before a street fight counts as over

var unlocked := not OS.has_feature("web")
var context := "" # the music context playing (or waiting for the unlock); "" = no music
var cue := "" # a story / hub cue (play_cue): plays when no boss fight claims the music
var boss_active := false
var boss_id := "" # the boss fight playing (its theme, if it has one)
var boss_node: Node = null # the night boss whose fight gates its theme (set_boss)
var duel: Node3D = null # a field boss or the rival fighting Sol (engage()), not a night boss
var duel_ctx := ""
var world: Node = null # main.gd (or the lair hub) while a scene with Sol is running
var base_place := "" # attach_world's place for the whole scene ("lair": the basement hub)
var _streams := {}
var _pool: Array[AudioStreamPlayer] = []
var _pool3d: Array[AudioStreamPlayer3D] = []
var _music: Array[AudioStreamPlayer] = []
var _music_cur := 0
var _music_tween: Tween
var crypt := false # Sol is down in the Undercroft Depths or the subway (map/undercroft.gd, vesper_subway.gd)
var _thunder_t := 25.0
var _calm_t := 99.0 # seconds since an enemy was near Sol (a street fight is on while < COMBAT_HOLD)
var _poll_t := 0.0
var _step_t := 0.0
var _step_lead := 0 # which foot is down: -1 left, 1 right, 0 unknown (foot-plant footsteps)
var _step_gap := 0.0 # seconds since the last footstep
var steps_played := 0 # smoke test: footsteps heard
var last_step := "" # smoke test: the surface clip of the last footstep
var impacts_played := 0 # smoke test: blows, kicks and blocks heard (IMPACTS)
var _unlock_poll_t := 0.0
var _music_check_t := 0.0
var _last_play := {} # name -> msec, to stop machine-gun repeats
const IMPACTS := ["sword_hit", "kick_impact", "flesh_hit", "block_hit", "parry_clang", "boss_slam_impact"]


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
		p.max_distance = 90.0
		p.attenuation_filter_cutoff_hz = 9000.0
		add_child(p)
		_pool3d.append(p)
	for i in 2:
		var m := AudioStreamPlayer.new()
		m.bus = "Music"
		m.volume_db = -80.0
		add_child(m)
		_music.append(m)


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
## FIGHT SMOOTH 3: the fight's short one-shots (swings, hits, grunts, steps) also ship as IMA-ADPCM
## .wav (tools/sfx_to_wav.sh): every play() of an Ogg Vorbis clip set up a new decoder (its codebooks
## parsed again: 0.36 ms natively, a few ms on a phone, two or three times a hit). A .wav next to the
## .ogg wins.
## iPHONE CRASH FIX: not on the web. There Godot 4.3 plays every AudioStreamWAV as a Web Audio
## *sample* (audio/general/default_playback_type.web), decoding each whole clip into float buffers in
## the engine and the browser: a path this game never used for its imported clips before (Ogg can't
## be a sample) and the build the iPhone first crashed on. The web keeps the Ogg twins (the .wav files
## are also left out of the Web export: export_presets.cfg exclude_filter).
const WAV_ON_WEB := false


static func use_wav() -> bool:
	return WAV_ON_WEB or not OS.has_feature("web")


func stream(path: String) -> AudioStream:
	if not _streams.has(path):
		var wav := DIR + path + ".wav"
		var s = load(wav) if use_wav() and ResourceLoader.exists(wav) else load(DIR + path + ".ogg")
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
	if name in IMPACTS:
		impacts_played += 1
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
	if name in IMPACTS:
		impacts_played += 1
	return p


# ---------------------------------------------------------------- the fight, without a score
## Sol's blade cutting the air, by its weight: the stakes and the katana slash thin and fast, the
## great weapons rush deep, the swords and cleavers keep the sword swing. (With no fight music the
## swing sits a little higher in the mix than it used to.)
func swing(volume_db := 0.0) -> void:
	match weapon_type():
		"daggers", "katana":
			play("knife_slash", volume_db + 1.0, 0.1)
		"greatsword", "hammer", "halberd", "scythe":
			play("heavy_whoosh", volume_db + 2.0, 0.08)
			play("sword_swing", volume_db - 7.0, 0.1)
		_:
			play("sword_swing", volume_db + 1.0, 0.1)


## The equipped weapon's type (items/arsenal_data.gd TYPES), "" outside a game.
func weapon_type() -> String:
	var p = world.get("player") if _world_ok() else null
	if p == null:
		return ""
	var inst = p.get("weapon_item")
	if not (inst is Dictionary):
		return ""
	return String(load("res://scripts/items/weapon_visual.gd").type_for(inst))


## A blade landing on a body: the steel, and under it the meat of the blow.
func blade_hit(pos: Vector3, volume_db := 0.0) -> void:
	play_at("sword_hit", pos, volume_db + 1.5)
	play_at("flesh_hit", pos, volume_db - 4.0, 0.12)


## A kick landing: the boot's thud (kick_impact) and the body taking it.
func kick_hit(pos: Vector3, volume_db := 0.0) -> void:
	play_at("kick_impact", pos, volume_db + 1.0, 0.1)
	play_at("flesh_hit", pos, volume_db - 5.0, 0.12)


## A guard knocked aside or a blow turned (guard breaks, the stagger break): steel on a forearm.
func block(pos: Vector3, volume_db := 0.0) -> void:
	play_at("block_hit", pos, volume_db, 0.1)


## Sol takes a blow: the body impact under the vignette (his own voice is Dialogue's).
func on_player_hurt(amount: float) -> void:
	play("flesh_hit", -2.0 if amount < 20.0 else 1.0, 0.1)


## An enemy takes a blow: a man grunts now and then, a wolf snarls.
func on_enemy_hurt(e: Node3D) -> void:
	if not unlocked or not _rate_ok("enemy_hurt", 220):
		return
	var wolf: bool = e.get("kind") == 1 and e.get("transformed") == true
	if wolf:
		if randf() < 0.3:
			play_at("wolf_growl", e.global_position, -4.0, 0.1)
	elif randf() < 0.45:
		FaceAnim.follow(e, play_at("grunt", e.global_position + Vector3(0, 1.5, 0), -5.0, 0.12), "grunt") # his jaw rides the grunt


# ---------------------------------------------------------------- music
## Crossfade to a context ("menu", a boss context, a cue, or "" for silence). Low level: in a
## running scene the fight state decides (_update_context); use play_cue / stop to score a scene.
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
	nxt.play()
	_music_tween.tween_property(nxt, "volume_db", MUSIC_DB[ctx], fade * 0.8)


## Score a scene (a story cutscene, the lair): `name` is a MUSIC key. A boss fight still takes the
## music while it is on; the cue comes back after it. An unknown name is silence.
func play_cue(name: String, fade := 2.0) -> void:
	cue = name if MUSIC.has(name) else ""
	_refresh_music(fade)


## End the cue: back to silence (or to the boss fight, if one is on).
func stop(fade := 2.0) -> void:
	cue = ""
	_refresh_music(fade)


func _refresh_music(fade: float) -> void:
	if _world_ok():
		_update_context(fade)
	else:
		set_music(cue, fade)


## True while any music is coming out: a track on the Music bus playing above a whisper.
func music_on() -> bool:
	for m in _music:
		if m.playing and m.volume_db > -45.0 and MUSIC.has(context):
			return true
	return false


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
## then fades out on its own.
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


## A street fight is on: an enemy has been near Sol within the last few seconds. (No music for it:
## the owner's rule. The ambience and the tests read it.)
func in_street_fight() -> bool:
	return _calm_t < COMBAT_HOLD


# ---------------------------------------------------------------- the world
## main.gd (or the lair hub) hands itself over; boss music, the ambience, footsteps and the dash
## whoosh follow it. `place`: a fixed place for the whole scene ("lair": the basement hub).
func attach_world(w: Node, place_ := "") -> void:
	world = w
	base_place = place_
	boss_active = false
	boss_id = ""
	duel = null
	cue = ""
	_calm_t = 99.0
	_classify_t = 0.0
	var p = w.get("player")
	if p != null and p.has_signal("dashed") and not p.dashed.is_connected(_on_dashed):
		p.dashed.connect(_on_dashed)
	if p != null and p.has_signal("parried") and not p.parried.is_connected(_on_parried):
		p.parried.connect(_on_parried)
	if not w.tree_exiting.is_connected(_on_world_exit):
		w.tree_exiting.connect(_on_world_exit.bind(w), CONNECT_ONE_SHOT)
	set_music("", 2.0) # owner: the street has no score


func _on_world_exit(w: Node) -> void:
	if world == w:
		crypt = false
		club = false
		world = null
		base_place = ""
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


## Who has the music: a boss fight that is on, else a duel, else the cue; otherwise silence.
func _update_context(fade := -1.0) -> void:
	if not _world_ok():
		return
	var p = world.get("player")
	var want := cue
	var f := 3.0 # a boss down or out of reach: its music fades out
	if p != null and p.dead:
		f = 4.0 # Sol fell: the fight music sinks until he rises
	elif boss_engaged():
		want = boss_context()
		f = 1.2
	else:
		var dc := duel_context()
		if dc != "":
			want = dc
			f = 1.2
	set_music(want, fade if fade >= 0.0 else f)


## Called when Sol falls: a death sting and the music sinks.
func on_player_died() -> void:
	play("death", -2.0, 0.02)
	set_music(cue, 4.0)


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
		FaceAnim.follow(e, play_at("vamp_hiss", e.global_position, -3.0), "hiss")
		FaceAnim.react(e, "snarl")
		_later_on(LUNGE_DELAY, e, "lunge_whoosh", 0.0)
		return
	elif e.get("windup_t") != null and float(e.get("windup_t")) > 0.0:
		_later_on(float(e.get("windup_t")), e, "claw_swipe", -1.0 if wolf else -4.0) # the strike frame
		if not wolf: # a vampire's slash: the thin edge of it cutting the air (no fight music over it now)
			_later_on(maxf(float(e.get("windup_t")) - 0.03, 0.01), e, "knife_slash", -3.0)
	if wolf:
		if e.get("transformed") == true and randf() < 0.35:
			play_at("wolf_growl", e.global_position, -2.0)
		return
	if randf() < 0.3:
		FaceAnim.follow(e, play_at("vamp_hiss", e.global_position, -4.0), "hiss")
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
## Footstep gain by surface clip (the synthesised clips' loudness differs a little), on STEP_DB.
const STEP_TRIM := {"step": 1.0, "step_stone": 0.0, "step_wood": 0.0, "step_grass": 2.0, "step_gravel": 1.0, "step_metal": -1.5, "step_mud": -1.0}
const STEP_DB := -7.0 # walking; a run is 3 dB louder (owner: clear footsteps, the street has no music over them)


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
	last_step = surface()
	play(last_step, STEP_DB + float(STEP_TRIM.get(last_step, 0.0)) + (3.0 if spd >= 9.0 else 0.0), 0.12)


## The footstep clip for where Sol stands: wet pavement in the rain (dry stone without), gravel on
## the cemetery paths, leaves and grass in the pines, mud in the bayou, boards indoors, stone below.
func surface() -> String:
	var settings = load("res://scripts/settings.gd")
	var pave := "step" if settings.rain else "step_stone"
	var k: String = PLACES.get(place, {}).get("step", "pave")
	if k == "pave":
		return pave
	if k == "grass" and covered:
		return pave # a porch or a shelter in the woods: boards or stone, not leaves
	return "step_" + k


func _player_skeleton(p: Node) -> Skeleton3D:
	var m = p.get("model_root")
	if m is Node3D and is_instance_valid(m):
		return (m as Node3D).get_node_or_null("Skeleton3D") as Skeleton3D
	return null


## VELVET UNDER HOOK: Sol is inside Sanguine (map/velvet_club.gd): its own loop plays from the DJ
## booth as a positional world sound, so the street's ambience and the rain stay out.
var club := false


## The crypt: no rain down there, a drone-and-drip bed instead.
func set_crypt(on: bool) -> void:
	crypt = on


const CRYPT_DB := -13.0 # QA4 #14: a bed, not a lead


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




# ================================================================ the soundscape
## Places: the ambience beds (looping, crossfaded) and their gains, the outdoor rain's offset (null:
## no outdoor rain heard), the wind gusts' gain (null: none), the footstep surface, and the far
## events [name, min s, max s, dB, distance m (0: everywhere, not positional)].
## The busy street is the loudest place; an alley, the park and indoors are noticeably quieter.
const PLACES := {
	"street": {"beds": {"amb_street": -10.0}, "rain": 0.0, "wind": -14.0, "step": "pave",
		"events": [["car_pass", 12.0, 35.0, -2.0, 18.0], ["siren_far", 45.0, 110.0, 3.0, 45.0], ["dog_far", 30.0, 80.0, 0.0, 30.0]]},
	"alley": {"beds": {"amb_alley": -11.0, "amb_street": -26.0}, "rain": -3.0, "wind": -20.0, "step": "pave",
		"events": [["drip", 2.5, 7.0, -9.0, 3.0], ["dog_far", 40.0, 100.0, -2.0, 30.0], ["siren_far", 80.0, 180.0, 0.0, 55.0]]},
	"park": {"beds": {"amb_park": -12.0}, "rain": -1.0, "wind": -9.0, "step": "gravel",
		"events": [["dog_far", 60.0, 140.0, -4.0, 45.0]]},
	"woods": {"beds": {"amb_park": -11.0}, "rain": -1.0, "wind": -8.0, "step": "grass", "events": []},
	"bayou": {"beds": {"amb_bayou": -11.0}, "rain": -1.0, "wind": -10.0, "step": "mud", "events": []},
	"docks": {"beds": {"amb_docks": -10.0, "amb_street": -26.0}, "rain": 0.0, "wind": -9.0, "step": "pave",
		"events": [["foghorn_far", 60.0, 150.0, 2.0, 70.0], ["creak", 14.0, 35.0, -10.0, 6.0]]},
	"interior": {"beds": {"amb_room": -10.0}, "wind": -30.0, "step": "wood",
		"events": [["creak", 9.0, 26.0, -10.0, 5.0]]},
	"underground": {"beds": {"crypt": CRYPT_DB}, "step": "stone",
		"events": [["drip", 3.0, 9.0, -8.0, 5.0]]},
	"club": {"beds": {"amb_room": -24.0}, "step": "stone", "events": []},
	"lair": {"beds": {"amb_room": -13.0}, "step": "stone",
		"events": [["drip", 8.0, 20.0, -12.0, 5.0], ["creak", 25.0, 60.0, -14.0, 6.0]]},
}
## Each bed file's RMS as tools/build_soundscape.py normalised it (dBFS), so a place's loudness is its
## gain plus this.
const BED_RMS := {"amb_street": -22.0, "amb_alley": -26.0, "amb_park": -24.0, "amb_bayou": -24.0, "amb_docks": -24.0, "amb_room": -30.0, "crypt": -18.0}
const RAIN_DB := -17.0 # the outdoor rain bed: light, constant
const RAIN_IN_DB := -13.0 # the rain through walls and a roof (rain_muffled; the lair a little less)
const RAIN_COVER_DB := -9.0 # the patter on an awning or a porch roof right overhead
const GUST_GAP := Vector2(22.0, 65.0) # s between gusts: now and then, never a constant wind
const BED_FADE := 1.4 # s for a bed to cross from silent to full

const MapLayout = preload("res://scripts/map/map_layout.gd")
const FaceAnim = preload("res://scripts/face_anim.gd") # mouths that move with the sounds they make

var place := "" # where Sol is ("" = no scene with Sol, nothing plays)
var covered := false # a roof right overhead out in the street (an awning, a porch, a gallery)
var _classify_t := 0.0
var _beds := {} # bed name -> AudioStreamPlayer (SFX bus)
var _bed_gain := {} # bed name -> linear gain now (faded toward the target)
var _event_t := {} # event name -> seconds to its next play
var _gust_t := 30.0
var rain_debug := {} # smoke test: the last frame's rain targets


## The beds that should be heard now, name -> dB.
func bed_targets() -> Dictionary:
	var out := {}
	if not unlocked or place == "" or not _world_ok():
		return out
	var def: Dictionary = PLACES.get(place, {})
	for b in def.get("beds", {}):
		out[b] = float(def.beds[b])
	var settings = load("res://scripts/settings.gd")
	if settings.rain:
		var p = world.get("player")
		var high: bool = p == null or p.global_position.y > -1.6
		if def.has("rain"):
			out["rain"] = RAIN_DB + float(def.rain) - (4.0 if covered else 0.0)
			if covered:
				out["rain_patter"] = RAIN_COVER_DB
		elif place == "interior" or (place == "club" and high):
			out["rain_muffled"] = RAIN_IN_DB - (0.0 if place == "interior" else 8.0)
		elif place == "lair":
			out["rain_muffled"] = RAIN_IN_DB - 5.0
	rain_debug = out
	return out


func _bed_stream(name: String) -> AudioStream:
	if name == "crypt":
		return crypt_stream()
	var s := stream(SFX["rain_loop"][0] if name == "rain" else SFX[name][0])
	if s is AudioStreamOggVorbis:
		s.loop = true
	return s


func _ambience(dt: float) -> void:
	_classify_t -= dt
	if _classify_t <= 0.0:
		_classify_t = 0.3
		_classify()
	var want := bed_targets()
	for b in want:
		if not _beds.has(b):
			var pl := AudioStreamPlayer.new()
			pl.name = "Bed_" + b
			pl.bus = "SFX"
			pl.volume_db = -80.0
			add_child(pl)
			_beds[b] = pl
			_bed_gain[b] = 0.0
	for b in _beds:
		var pl: AudioStreamPlayer = _beds[b]
		var target := db_to_linear(float(want[b])) if want.has(b) else 0.0
		var g: float = move_toward(float(_bed_gain[b]), target, dt * maxf(maxf(target, float(_bed_gain[b])), 0.15) / BED_FADE)
		_bed_gain[b] = g
		if g <= 0.0005 and not want.has(b):
			if pl.playing:
				pl.stop()
			continue
		if not pl.playing:
			pl.stream = _bed_stream(b)
			pl.play(randf() * 4.0 if b != "crypt" else 0.0) # different places don't start in step
		pl.volume_db = linear_to_db(maxf(g, 0.00001))
	if want.is_empty():
		return
	_events(dt)


## The far sounds over the bed: each place's events at uneven times, gusts now and then outdoors,
## thunder in the rain.
func _events(dt: float) -> void:
	var def: Dictionary = PLACES.get(place, {})
	var p = world.get("player")
	if p == null:
		return
	var at: Vector3 = p.global_position
	for ev in def.get("events", []):
		var n: String = ev[0]
		if not _event_t.has(n):
			_event_t[n] = randf_range(float(ev[1]) * 0.3, float(ev[2]))
		_event_t[n] = float(_event_t[n]) - dt
		if float(_event_t[n]) <= 0.0:
			_event_t[n] = randf_range(float(ev[1]), float(ev[2]))
			var dist := float(ev[4])
			if dist <= 0.0:
				play(n, float(ev[3]), 0.08)
			else:
				var a := randf() * TAU
				play_at(n, at + Vector3(cos(a) * dist, 2.0, sin(a) * dist), float(ev[3]) + 20.0 * log(dist / 7.0) / log(10.0) * 0.6, 0.08)
	if def.has("wind") and def.wind != null:
		_gust_t -= dt
		if _gust_t <= 0.0:
			_gust_t = randf_range(GUST_GAP.x, GUST_GAP.y) * (0.75 if float(def.wind) > -10.0 else 1.0)
			play("wind_gust", float(def.wind), 0.1)
	var settings = load("res://scripts/settings.gd")
	if settings.rain and (def.has("rain") or place in ["interior", "lair"]):
		_thunder_t -= dt
		if _thunder_t <= 0.0:
			_thunder_t = randf_range(28.0, 70.0)
			play("thunder", randf_range(-12.0, -6.0) - (0.0 if def.has("rain") else 6.0), 0.1)


## Where Sol is: a fixed place for the scene (the lair), the club, underground, indoors (a roof and
## walls round him), else by district, with the Old Quarter's and the Mile's back alleys apart from
## their streets. Five short rays every 0.3 s.
func _classify() -> void:
	if not _world_ok():
		place = ""
		covered = false
		return
	if base_place != "":
		place = base_place
		covered = false
		return
	var p = world.get("player")
	if p == null or not (p is Node3D) or not p.is_inside_tree():
		place = ""
		return
	var pos: Vector3 = p.global_position
	covered = false
	if club:
		place = "club"
		return
	if crypt or pos.y < -1.6:
		place = "underground"
		return
	var sh := _shelter(p, pos)
	if int(sh["walls"]) >= 3 and bool(sh["roof"]):
		place = "interior"
		return
	covered = bool(sh["roof"])
	var d := MapLayout.district_at(pos.x, pos.z)
	match d:
		"cemetery":
			place = "park"
		"pines":
			place = "woods"
		"bayou":
			place = "bayou"
		"docks":
			place = "docks"
		_:
			place = "alley" if (bool(sh["narrow"]) or _in_alley(pos)) else "street"


## Rays from Sol: a roof within 14 m overhead (an awning counts: city.gd's camera-only layer), and
## walls within 7 m on each side; `narrow`: walls close on both sides of one axis (an alley).
func _shelter(p: Node3D, pos: Vector3) -> Dictionary:
	var out := {"roof": false, "walls": 0, "narrow": false}
	var w3 := p.get_world_3d()
	if w3 == null:
		return out
	var space := w3.direct_space_state
	if space == null:
		return out
	var ex: Array[RID] = []
	if p is CollisionObject3D:
		ex.append((p as CollisionObject3D).get_rid())
	var head := pos + Vector3(0, 1.6, 0)
	var q := PhysicsRayQueryParameters3D.create(head, head + Vector3(0, 14.0, 0), 1 | 512, ex)
	out["roof"] = not space.intersect_ray(q).is_empty()
	var mid := pos + Vector3(0, 1.2, 0)
	var hits := []
	for dv in [Vector3(1, 0, 0), Vector3(-1, 0, 0), Vector3(0, 0, 1), Vector3(0, 0, -1)]:
		var r := space.intersect_ray(PhysicsRayQueryParameters3D.create(mid, mid + dv * 7.0, 1, ex))
		hits.append(-1.0 if r.is_empty() else mid.distance_to(r.position))
	for h in hits:
		if h >= 0.0:
			out["walls"] = int(out["walls"]) + 1
	out["narrow"] = (hits[0] >= 0.0 and hits[1] >= 0.0 and hits[0] + hits[1] < 5.5) or (hits[2] >= 0.0 and hits[3] >= 0.0 and hits[2] + hits[3] < 5.5)
	return out


## Inside one of city.gd's back alleys (a 2.8 m gap through a block, 12.5 m long).
func _in_alley(pos: Vector3) -> bool:
	var city = world.get("city")
	if city == null or not is_instance_valid(city):
		return false
	var list = city.get("alleys")
	if not (list is Array):
		return false
	for a in list:
		var c: Vector3 = a[0]
		var along: Vector3 = a[1]
		var d := pos - c
		d.y = 0.0
		var u := absf(d.dot(along))
		var v := absf(d.dot(Vector3(along.z, 0, -along.x)))
		if u < 7.0 and v < 2.4:
			return true
	return false


## How loud a place's beds are (dBFS RMS, rain aside): the busy street is the loudest.
func place_loudness(pl: String) -> float:
	var e := 0.0
	var beds: Dictionary = PLACES.get(pl, {}).get("beds", {})
	for b in beds:
		e += db_to_linear(float(beds[b]) + float(BED_RMS.get(b, -24.0))) ** 2
	return linear_to_db(sqrt(maxf(e, 1e-12)))


## The place's name for the HUD / debug overlay and the tests.
func place_now() -> String:
	return place
