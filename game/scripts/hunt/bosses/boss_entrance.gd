extends Node
## Staged boss entrances (round 5, Group K; critic R4 S1 "bosses still pop in with a puff").
## Built on the reusable cutscene helper (cutscene/cutscene.gd): letterbox, a short shot list
## framed so heads stay in the frame, the boss arriving with an action of its own, one subtitled
## line, ONE small name card (ui/boss_name_card.gd), skippable after 0.5 s. The boss's music
## starts as the entrance ends (the boss sets `fighting` in end_entrance()).
##   stair  Marcus Crane descends a stone stoop behind his mark, taking his time.
##   leap   the Hollow Alpha howls from a rooftop over the arena, then leaps down into it.
##   draw   Cassius Vane, the Blood Knight, draws his greatsword from his hip.
##   burst  the Final Night: Seraphine watches from a rooftop in the moonlight (the story's unseen
##          antagonist, a silhouette, never fought), then her Abomination bursts through the Curfew.
##   rival  Silas Crowe turns from his post on the crypt water and takes his stance.
##   field  a Landmark guardian wakes: a short beat (about 5 s).
## Options > Boss entrances: Always / First time only (default, remembered per save) / Off.
## Off (or skipped as "seen"): no cutscene, but the card and the line still play once.

const Cutscene = preload("res://scripts/cutscene/cutscene.gd")
const NameCard = preload("res://scripts/ui/boss_name_card.gd")
const HFx = preload("res://scripts/hunt/hunt_fx.gd")
const U = preload("res://scripts/util.gd")

## Tests / screenshots: -1 follows Settings.boss_entrances; 0 Always, 1 First time only, 2 Off.
static var force_mode := -1
## Headless runs (CI, the smoke test) skip entrances unless a test asks for them.
static var allow_headless := false
## Where "seen" is remembered ("" = the save slot's story file, hunt_story.gd seen_path).
static var seen_path := ""
static var played := {} # entrance id -> count (tests)
static var last: Node = null # the entrance playing / last played (tests, screenshots)

var boss: Node3D
var main
var style := ""
var entrance_id := ""
var line_id := ""
var card_name := ""
var card_title := ""
var cs: Cutscene
var card_shown := false
var music_started := false
var end_pos := Vector3.ZERO
var end_facing := 0.0
var done := false
var skipped := false
var _extras: Array[Node] = [] # temporary set pieces (Seraphine, a perch), freed at the end
var _keep: Array[Node] = [] # set pieces that stay (Marcus's stoop)
var _hud_state: Array = []
var _player_was_proc := true
var _was_peaceful := false
var seraphine: Node3D # the silhouette (tests)
var _moon_behind := false
var stoop: Node3D


# ---------------------------------------------------------------- the toggle
static func mode() -> int:
	if force_mode >= 0:
		return force_mode
	var st = load("res://scripts/settings.gd")
	return clampi(int(st.boss_entrances), 0, 2)


static func _seen_file() -> String:
	if seen_path != "":
		return seen_path
	var hs = load("res://scripts/hunt/hunt_story.gd")
	return String(hs.seen_path)


static func seen(id: String) -> bool:
	var cf := ConfigFile.new()
	if cf.load(_seen_file()) != OK:
		return false
	return bool(cf.get_value("boss_entrances", id, false))


static func mark_seen(id: String) -> void:
	var cf := ConfigFile.new()
	var path := _seen_file()
	cf.load(path)
	cf.set_value("boss_entrances", id, true)
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(path.get_base_dir()))
	cf.save(path)


## Should this boss get its staged entrance now?
static func wanted(id: String) -> bool:
	if DisplayServer.get_name() == "headless" and not allow_headless:
		return false
	match mode():
		2:
			return false
		1:
			return not seen(id)
	return true


## The one entry point. Plays the entrance (or, when unwanted, just the card and the line) and
## calls boss.end_entrance() when it is over. Returns the entrance node, or null if none played.
static func run(boss_: Node3D, main_, style_: String, id: String, line: String, name_: String, title: String) -> Node:
	if not wanted(id):
		NameCard.show_card(main_, name_, title)
		_say(main_, line)
		return null
	var e = load("res://scripts/hunt/bosses/boss_entrance.gd").new()
	e.boss = boss_
	e.main = main_
	e.style = style_
	e.entrance_id = id
	e.line_id = line
	e.card_name = name_
	e.card_title = title
	e.name = "BossEntrance"
	main_.add_child(e)
	e._start()
	return e


static func _say(host: Node, id: String) -> void:
	if id == "" or host == null or not host.is_inside_tree():
		return
	var d = host.get_node_or_null("/root/Dialogue")
	if d != null and d.has_line(id):
		d.play(id)


# ---------------------------------------------------------------- staging
func _start() -> void:
	played[entrance_id] = int(played.get(entrance_id, 0)) + 1
	last = self
	process_mode = Node.PROCESS_MODE_ALWAYS
	end_pos = boss.global_position
	var p = main.player
	var to: Vector3 = p.global_position - end_pos
	to.y = 0.0
	end_facing = atan2(to.x, to.z) if to.length() > 0.01 else boss.get("facing")
	cs = Cutscene.new()
	cs.name = "EntranceCutscene"
	cs.dof = false
	add_child(cs)
	match style:
		"stair":
			_stage_stair()
		"leap":
			_stage_leap()
		"draw":
			_stage_draw()
		"burst":
			_stage_burst()
		"rival":
			_stage_rival()
		_:
			_stage_field()
	# throughout: Sol stands his ground, idle, facing the boss; nothing can hurt him
	cs.action(0.0, cs.length, func(_k, dt): _hold_player(dt))
	cs.finished.connect(_finish)
	_freeze_player(true)
	_hud(false)
	cs.play()


## Dimensions of the shot grammar.
func _h() -> float:
	return float(boss.call("entrance_height")) if boss.has_method("entrance_height") else 2.2


func _fwd() -> Vector3: # from the boss towards Sol
	return Vector3(sin(end_facing), 0, cos(end_facing))


func _side() -> Vector3:
	var f := _fwd()
	return Vector3(f.z, 0, -f.x)


func _ppos() -> Vector3:
	return main.player.global_position


## Over Sol's shoulder onto the boss: the last shot of every entrance, close to where the
## gameplay camera will pick up.
func _over_shoulder(t0: float, t1: float) -> void:
	var f := _fwd()
	var s := _side()
	var pp := _ppos()
	var h := _h()
	var look := end_pos + Vector3(0, h * 0.62, 0)
	cs.shot(t0, t1, [pp + f * 2.4 + s * 0.9 + Vector3(0, 1.95, 0), look, 48.0], [pp + f * 3.1 + s * 0.75 + Vector3(0, 2.1, 0), look, 52.0])


func _card_at(t: float) -> void:
	cs.at(t, _show_card)


func _show_card() -> void:
	if card_shown:
		return
	card_shown = true
	NameCard.show_card(main, card_name, card_title)


func _play(clip: String, blend := 0.15, spd := 1.0, from := -1.0) -> void:
	if boss.has_method("_play_all"):
		boss.call("_play_all", clip, blend, spd, from)


func _sfx(n: String, pos: Vector3, db := 0.0) -> void:
	var a := get_node_or_null("/root/Audio")
	if a != null:
		a.play_at(n, pos, db)


func _set_boss(pos: Vector3, yaw: float) -> void:
	boss.global_position = pos
	boss.set("facing", yaw)
	var v: Node3D = boss.get("visual")
	if v != null:
		v.rotation.y = yaw


# --- Marcus Crane: down the stoop
func _stage_stair() -> void:
	var f := _fwd()
	var s := _side()
	var h := _h()
	var back := -f # the stoop rises away from Sol
	var base := end_pos + back * 1.4
	var steps := 5
	var rise := 0.21
	var run := 0.42
	stoop = _build_stoop(base, back, steps, rise, run)
	_keep.append(stoop)
	var top := base + back * (run * steps + 0.5) + Vector3(0, rise * steps, 0)
	_set_boss(top, end_facing)
	_play("idle", 0.0)
	# 0.0-3.6: low and wide from the side: a man in a velvet coat at the top of the stair
	var mid := end_pos.lerp(top, 0.5)
	var cam0 := mid + s * 5.8 + f * 2.6 + Vector3(0, 0.55, 0)
	cs.shot(0.0, 3.6, [cam0, top + Vector3(0, h * 0.7, 0), 44.0], [cam0 + f * 0.8 + Vector3(0, 0.15, 0), mid + Vector3(0, h * 0.62, 0), 42.0])
	# 0.9-3.9: he walks down, step by step
	var walk_t0 := 0.9
	var walk_t1 := 3.9
	cs.at(walk_t0, func(): _play("run", 0.25, 0.5))
	cs.action(walk_t0, walk_t1, func(k, _dt):
		var pos := top.lerp(end_pos, k)
		var along := (top - pos).dot(back) # metres from the top, along the stair
		var off_stair := (top - base).dot(back) - along
		var y := clampf(ceil(off_stair / run - 0.2) * rise, 0.0, rise * steps) if off_stair > 0.0 else 0.0
		pos.y = end_pos.y + y
		_set_boss(pos, end_facing))
	cs.at(walk_t1, func():
		_play("boss/stance", 0.2, 0.6)
		_flare())
	cs.line(1.6, line_id)
	# 3.6-6.6: a slow push in on him at the foot of the stair, head and shoulders
	cs.shot(3.6, 6.6, [end_pos + f * 4.2 + s * 1.1 + Vector3(0, h * 0.6, 0), end_pos + Vector3(0, h * 0.66, 0), 40.0],
		[end_pos + f * 3.5 + s * 0.9 + Vector3(0, h * 0.62, 0), end_pos + Vector3(0, h * 0.68, 0), 38.0])
	_card_at(4.4)
	_over_shoulder(6.6, 8.6)


## A short flight of stone steps (a brownstone stoop) that stays in the arena.
func _build_stoop(base: Vector3, dir: Vector3, steps: int, rise: float, run: float) -> Node3D:
	var root := StaticBody3D.new()
	root.name = "MarcusStoop"
	root.collision_layer = 1
	main.add_child(root)
	root.global_position = base
	root.rotation.y = atan2(dir.x, dir.z)
	var stone := StandardMaterial3D.new()
	stone.albedo_color = Color(0.17, 0.155, 0.15)
	stone.roughness = 0.9
	var lip := StandardMaterial3D.new()
	lip.albedo_color = Color(0.24, 0.22, 0.2)
	lip.roughness = 0.75
	var width := 2.6
	for i in steps:
		var z := run * (i + 0.5)
		var hgt := rise * (i + 1)
		var bm := BoxMesh.new()
		bm.size = Vector3(width, hgt, run)
		var mi := MeshInstance3D.new()
		mi.mesh = bm
		mi.material_override = stone
		mi.position = Vector3(0, hgt * 0.5, z)
		root.add_child(mi)
		var lm := BoxMesh.new()
		lm.size = Vector3(width + 0.04, 0.035, 0.07)
		var l := MeshInstance3D.new()
		l.mesh = lm
		l.material_override = lip
		l.position = Vector3(0, hgt - 0.017, z - run * 0.5 + 0.03)
		root.add_child(l)
		var col := CollisionShape3D.new()
		var bs := BoxShape3D.new()
		bs.size = bm.size
		col.shape = bs
		col.position = mi.position
		root.add_child(col)
	# the landing at the top and two iron railings
	var land := BoxMesh.new()
	land.size = Vector3(width, rise * steps, 1.0)
	var lmi := MeshInstance3D.new()
	lmi.mesh = land
	lmi.material_override = stone
	lmi.position = Vector3(0, rise * steps * 0.5, run * steps + 0.5)
	root.add_child(lmi)
	var lcol := CollisionShape3D.new()
	var lbs := BoxShape3D.new()
	lbs.size = land.size
	lcol.shape = lbs
	lcol.position = lmi.position
	root.add_child(lcol)
	var iron := U.mat(Color(0.03, 0.03, 0.035), 0.4, 0.8)
	for sx in [-1.0, 1.0]:
		var len := Vector2(run * steps, rise * steps).length()
		var rail := MeshInstance3D.new()
		var rm := BoxMesh.new()
		rm.size = Vector3(0.04, 0.04, len)
		rail.mesh = rm
		rail.material_override = iron
		rail.position = Vector3(sx * (width * 0.5 - 0.05), rise * steps * 0.5 + 0.9, run * steps * 0.5)
		rail.rotation.x = -atan2(rise * steps, run * steps)
		root.add_child(rail)
		for j in 4:
			var post := MeshInstance3D.new()
			var pm := BoxMesh.new()
			pm.size = Vector3(0.03, 0.9, 0.03)
			post.mesh = pm
			post.material_override = iron
			var zz := run * steps * (float(j) / 3.0)
			post.position = Vector3(sx * (width * 0.5 - 0.05), rise * steps * (float(j) / 3.0) + 0.45, zz)
			root.add_child(post)
	return root


# --- the Hollow Alpha: the rooftop leap
func _stage_leap() -> void:
	var f := _fwd()
	var s := _side()
	var h := _h()
	var perch := _find_perch(-f, 9.0, 22.0, 3.5, 16.0)
	if perch == Vector3.INF: # no roof near this arena (the bayou): out of the treeline instead
		perch = end_pos - f * 13.0
		perch.y = main.ground_y(perch.x, perch.z) if main.has_method("ground_y") else end_pos.y
	var yaw := atan2(f.x, f.z)
	_set_boss(perch, yaw)
	boss.set("in_air", true)
	_play("idle", 0.0)
	# 0.0-3.0: from the street, looking up at him on the roof edge against the night
	var cam0 := _ppos() - f * 0.5 + s * 1.2 + Vector3(0, 0.45, 0)
	cs.shot(0.0, 3.0, [cam0, perch + Vector3(0, h * 0.55, 0), 40.0], [cam0 + Vector3(0, 0.1, 0), perch + Vector3(0, h * 0.62, 0), 34.0])
	cs.at(0.5, func():
		_play("boss/roar", 0.2, 0.9)
		_sfx("wolf_howl", perch, 6.0))
	cs.line(1.0, line_id)
	# 3.0-4.2: the leap, tracked from the side
	var leap0 := 3.0
	var leap1 := 4.2
	cs.at(leap0, func(): _play("jump", 0.08, 1.2, 0.15))
	cs.action(leap0, leap1, func(k, _dt):
		var pos := perch.lerp(end_pos, k)
		pos.y = lerpf(perch.y, end_pos.y, k * k) + sin(k * PI) * (2.5 if perch.y > end_pos.y + 2.0 else 4.5)
		_set_boss(pos, yaw))
	var midp := perch.lerp(end_pos, 0.5)
	cs.shot(leap0, leap1, [midp + s * 11.0 + f * 3.0 + Vector3(0, 2.4, 0), func(): return boss.global_position + Vector3(0, h * 0.5, 0), 50.0],
		[midp + s * 10.0 + f * 4.0 + Vector3(0, 1.6, 0), func(): return boss.global_position + Vector3(0, h * 0.55, 0), 52.0])
	cs.at(leap1, func():
		boss.set("in_air", false)
		_set_boss(end_pos, yaw)
		_play("hit", 0.05, 0.8, 0.0)
		HFx.explosion(main, end_pos, 7.0, Color(0.55, 0.5, 0.45), "dust", 1.2) # VFX: the landing
		HFx.puff(main, end_pos + Vector3(0, 0.3, 0), Color(0.3, 0.27, 0.25), 14, 0.3, 3.5)
		_sfx("boss_slam", end_pos, 4.0)
		_sfx("land_thud", end_pos, 6.0)
		_flare()
		main.player.shake = maxf(main.player.shake, 0.5)
		main.rumble(0.6, 1.0, 0.4))
	# 4.2-7.2: low and close as he rises out of the landing and roars at Sol
	cs.shot(leap1, 7.2, [end_pos + f * 6.2 + s * 2.0 + Vector3(0, 1.0, 0), end_pos + Vector3(0, h * 0.62, 0), 44.0],
		[end_pos + f * 5.4 + s * 1.7 + Vector3(0, 1.1, 0), end_pos + Vector3(0, h * 0.66, 0), 42.0])
	cs.at(4.9, func():
		_play("boss/roar", 0.25, 1.0)
		_sfx("wolf_roar", end_pos, 3.0))
	_card_at(5.2)
	_over_shoulder(7.2, 8.8)


## A real rooftop near the arena: the highest roof edge in the boss's half, `rmin`..`rmax` metres
## from the arena, `hmin`..`hmax` above it. Vector3.INF if there is none.
func _find_perch(dir: Vector3, rmin: float, rmax: float, hmin: float, hmax: float) -> Vector3:
	var space: PhysicsDirectSpaceState3D = main.get_world_3d().direct_space_state if main.get_world_3d() != null else null
	if space == null:
		return Vector3.INF
	var best := Vector3.INF
	var best_score := -1e9
	var base_a := atan2(dir.x, dir.z)
	for i in 13:
		var a := base_a + (float(i) / 12.0 - 0.5) * 1.6
		for r in [rmin, (rmin + rmax) * 0.5, rmax]:
			var xz: Vector3 = end_pos + Vector3(sin(a), 0, cos(a)) * float(r)
			var q := PhysicsRayQueryParameters3D.create(Vector3(xz.x, end_pos.y + 40.0, xz.z), Vector3(xz.x, end_pos.y - 2.0, xz.z), 1)
			var hit := space.intersect_ray(q)
			if hit.is_empty():
				continue
			var y: float = hit.position.y - end_pos.y
			if y < hmin or y > hmax or (hit.normal as Vector3).y < 0.8:
				continue
			# step towards the arena until the roof ends: stand on its edge
			var edge: Vector3 = hit.position
			var tow: Vector3 = end_pos - xz
			tow.y = 0.0
			tow = tow.normalized()
			for st in 12:
				var nxt: Vector3 = edge + tow * 0.6
				var q2 := PhysicsRayQueryParameters3D.create(Vector3(nxt.x, edge.y + 3.0, nxt.z), Vector3(nxt.x, edge.y - 0.5, nxt.z), 1)
				var h2 := space.intersect_ray(q2)
				if h2.is_empty():
					break
				edge = Vector3(nxt.x, h2.position.y, nxt.z)
			var score: float = y - absf(float(i) / 12.0 - 0.5) * 4.0 - r * 0.1
			if score > best_score:
				best_score = score
				best = edge - tow * 0.15
	return best


## Fallback perch: a dark roof edge (a stack of brick) under a high figure.
func _perch_block(top: Vector3) -> Node3D:
	var root := Node3D.new()
	main.add_child(root)
	root.global_position = top
	var bm := BoxMesh.new()
	bm.size = Vector3(3.2, 1.2, 2.4)
	var mi := MeshInstance3D.new()
	mi.mesh = bm
	mi.material_override = U.mat(Color(0.05, 0.045, 0.045), 0.95)
	mi.position = Vector3(0, -0.6, 0)
	root.add_child(mi)
	return root


# --- Cassius Vane: the draw
func _stage_draw() -> void:
	var f := _fwd()
	var s := _side()
	var h := _h()
	_set_boss(end_pos, end_facing)
	_play("idle", 0.0)
	if boss.has_method("sheathe_blade"):
		boss.call("sheathe_blade")
	# 0.0-2.8: up from his boots to the crowned helm
	cs.shot(0.0, 2.8, [end_pos + f * 4.4 + s * 1.2 + Vector3(0, 0.5, 0), end_pos + Vector3(0, 0.7, 0), 40.0],
		[end_pos + f * 6.2 + s * 1.4 + Vector3(0, h * 0.45, 0), end_pos + Vector3(0, h * 0.68, 0), 40.0], Tween.TRANS_SINE, Tween.EASE_IN_OUT)
	cs.line(0.9, line_id)
	# 2.8-5.2: three-quarter, closer: he draws
	cs.shot(2.8, 5.2, [end_pos + f * 4.6 + s * 2.6 + Vector3(0, h * 0.55, 0), end_pos + Vector3(0, h * 0.62, 0), 42.0],
		[end_pos + f * 4.1 + s * 2.3 + Vector3(0, h * 0.58, 0), end_pos + Vector3(0, h * 0.66, 0), 40.0])
	cs.at(3.1, func(): _play("boss/stance", 0.15, 0.55))
	cs.at(3.55, func():
		if boss.has_method("draw_blade"):
			boss.call("draw_blade")
		_sfx("metal_ring", end_pos + Vector3(0, h * 0.5, 0), 2.0)
		_flare())
	_card_at(4.0)
	# 5.2-6.8: the low hero shot, blade out
	cs.shot(5.2, 6.8, [end_pos + f * 6.4 + Vector3(0, 0.6, 0), end_pos + Vector3(0, h * 0.6, 0), 46.0],
		[end_pos + f * 5.8 + Vector3(0, 0.65, 0), end_pos + Vector3(0, h * 0.62, 0), 44.0])
	_over_shoulder(6.8, 8.4)


# --- the Final Night: Seraphine, then the Abomination through the Curfew wall
func _stage_burst() -> void:
	var f := _fwd()
	var s := _side()
	var h := _h()
	var center: Vector3 = boss.get("arena_center")
	var radius: float = float(boss.get("arena_radius"))
	if radius <= 0.0:
		radius = 15.0
		center = end_pos + f * 5.0
	# where the wall breaks: straight behind the boss, on the Curfew
	var out := (end_pos - center)
	out.y = 0.0
	out = out.normalized() if out.length() > 0.5 else -f
	var wall := center + out * (radius + 1.5)
	wall.y = end_pos.y
	var outside := center + out * (radius + 9.0)
	outside.y = end_pos.y
	# Seraphine on a roof edge across the arena, behind Sol's left shoulder
	var perch := _find_perch((f + s * 0.6).normalized(), radius + 3.0, radius + 22.0, 4.0, 22.0)
	if perch == Vector3.INF:
		perch = center + (f + s * 0.6).normalized() * (radius + 8.0) + Vector3(0, 9.0, 0)
		_extras.append(_perch_block(perch))
	seraphine = _build_seraphine(perch, atan2(center.x - perch.x, center.z - perch.z))
	_extras.append(seraphine)
	_moon_behind = true
	# the Abomination waits beyond the wall, out of sight
	boss.visible = false
	_set_boss(outside, atan2(-out.x, -out.z))
	# 0.0-3.6: up at her, against the moon; she speaks
	# from low at Sol's side (never through him), up at her
	var to_her := perch - _ppos()
	to_her.y = 0.0
	to_her = to_her.normalized() if to_her.length() > 0.1 else f
	var her_side := Vector3(to_her.z, 0, -to_her.x)
	var cam0 := _clear_view([_ppos() + her_side * 2.2 + to_her * 1.0 + Vector3(0, 0.6, 0),
		_ppos() - her_side * 2.2 + to_her * 1.0 + Vector3(0, 0.6, 0),
		_ppos() + her_side * 0.9 - to_her * 0.8 + Vector3(0, 1.9, 0),
		_ppos() - her_side * 0.9 - to_her * 0.8 + Vector3(0, 1.9, 0),
		_ppos() + to_her * 3.0 + Vector3(0, 1.2, 0),
		_ppos() + Vector3(0, 3.0, 0)], perch + Vector3(0, 1.3, 0))
	if _moon_behind:
		_extras.append(_build_moon(cam0, perch + Vector3(0, 1.4, 0)))
	var her_d := cam0.distance_to(perch)
	# a long lens on her (Group L: at 2 * atan(7 / d) she was a speck): the picture is ~5.5 m tall
	# at her distance, so her 1.9 m figure fills close to half of it, pushing in from ~3/8
	var fov0 := clampf(rad_to_deg(2.0 * atan(2.7 / her_d)), 4.0, 30.0)
	cs.shot(0.0, 3.6, [cam0, perch + Vector3(0, 1.15, 0), fov0 * 1.3], [cam0 + Vector3(0, 0.1, 0), perch + Vector3(0, 1.2, 0), fov0])
	cs.line(0.4, line_id)
	# 3.6-5.2: the wall behind the arena boils; something hits it from outside
	var camw := end_pos + f * 7.0 + s * 2.0 + Vector3(0, 1.5, 0)
	cs.shot(3.6, 5.2, [camw, wall + Vector3(0, 3.0, 0), 50.0], [camw + f * 0.4, wall + Vector3(0, 2.6, 0), 48.0])
	cs.at(3.9, func():
		_sfx("wolf_roar", wall, 4.0)
		_ring_flash())
	var burst_t := 4.5
	var stop_t := 6.0
	cs.at(burst_t, func():
		boss.visible = true
		_play("sprint", 0.05, 1.3)
		_ring_flash()
		HFx.puff(main, wall + Vector3(0, 1.8, 0), Color(0.45, 0.02, 0.05), 22, 0.35, 4.5)
		HFx.explosion(main, wall, 6.0, Color(0.6, 0.05, 0.08), "dust", 1.3) # VFX: through the wall
		_sfx("boss_slam_impact", wall, 5.0)
		main.player.shake = maxf(main.player.shake, 0.4)
		main.rumble(0.6, 1.0, 0.5))
	var yaw_in := atan2(-out.x, -out.z)
	cs.action(burst_t, stop_t, func(k, _dt):
		var kk: float = 1.0 - (1.0 - k) * (1.0 - k) # it slows as it arrives
		var pos := outside.lerp(end_pos, kk)
		_set_boss(pos, yaw_in))
	# 5.2-6.4: the charge, from low at the side
	cs.shot(5.2, stop_t + 0.4, [end_pos + s * 7.5 + f * 2.0 + Vector3(0, 0.8, 0), func(): return boss.global_position + Vector3(0, h * 0.55, 0), 52.0],
		[end_pos + s * 7.0 + f * 2.5 + Vector3(0, 0.9, 0), func(): return boss.global_position + Vector3(0, h * 0.6, 0), 50.0])
	cs.at(stop_t, func():
		_set_boss(end_pos, end_facing)
		HFx.explosion(main, end_pos, 8.0, Color(0.55, 0.5, 0.45), "dust", 1.2) # VFX: the charge stops
		HFx.puff(main, end_pos + Vector3(0, 0.3, 0), Color(0.3, 0.27, 0.25), 14, 0.3, 4.0)
		_sfx("boss_slam_impact", end_pos, 3.0)
		_play("boss/roar", 0.2, 0.9)
		_flare()
		if seraphine != null and is_instance_valid(seraphine):
			seraphine.visible = false) # gone from the roof when you look again
	cs.at(6.5, func(): _sfx("wolf_roar", end_pos, 5.0))
	# 6.4-9.4: low and close on the thing, head in frame
	cs.shot(stop_t + 0.4, 9.4, [end_pos + f * 5.2 + s * 1.8 + Vector3(0, 1.1, 0), end_pos + Vector3(0, h * 0.66, 0), 48.0],
		[end_pos + f * 4.6 + s * 1.5 + Vector3(0, 1.2, 0), end_pos + Vector3(0, h * 0.7, 0), 46.0])
	_card_at(7.0)
	_over_shoulder(9.4, 11.0)


## The aura's arrival beat: one short flare as the boss lands its entrance, never a bubble
## hanging round it through the shots (it read as a pickup in close-up).
func _flare() -> void:
	if boss.get("aura_t") != null:
		boss.set("aura_t", 1.1)


## The first camera spot with nothing solid between it and `target` (the plaza's statues and
## plinths stood in the way of Seraphine); the first spot if none is clear.
func _clear_view(spots: Array, target: Vector3) -> Vector3:
	var w = main.get_world_3d()
	var space: PhysicsDirectSpaceState3D = w.direct_space_state if w != null else null
	if space == null:
		return spots[0]
	for c in spots:
		var q := PhysicsRayQueryParameters3D.create(c, target - (target - c).normalized() * 1.2, 1)
		if space.intersect_ray(q).is_empty():
			# and nothing right in front of the lens either (a wall at our back is fine)
			return c
	return spots[0]


## A pale full moon low behind Seraphine on the camera's line, so her black shape reads against it.
## One unshaded billboard: no light, no cost to speak of (owner: lag).
func _build_moon(cam: Vector3, her: Vector3) -> Node3D:
	var dir := (her - cam).normalized()
	var q := MeshInstance3D.new()
	var qm := QuadMesh.new()
	qm.size = Vector2(1, 1)
	q.mesh = qm
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	m.billboard_keep_scale = true # without this the billboard drops the node scale (a 1 m dot)
	m.albedo_texture = _moon_tex()
	m.disable_fog = true
	q.material_override = m
	q.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var d := cam.distance_to(her)
	main.add_child(q)
	var size := (d + 40.0) * 2.0 * tan(deg_to_rad(clampf(rad_to_deg(2.0 * atan(2.7 / maxf(d, 1.0))), 4.0, 30.0)) * 0.5) * 0.5 # half the frame at the shot's closing FOV (the long lens above)
	q.global_position = her + dir * 40.0 + Vector3(0, size * 0.12, 0)
	q.scale = Vector3.ONE * size
	return q


static var _moon_t: ImageTexture


static func _moon_tex() -> ImageTexture:
	if _moon_t != null:
		return _moon_t
	var n := 128
	var img := Image.create(n, n, false, Image.FORMAT_RGBA8)
	for y in n:
		for x in n:
			var u := (x + 0.5) / n * 2.0 - 1.0
			var v := (y + 0.5) / n * 2.0 - 1.0
			var r := sqrt(u * u + v * v)
			var disc := clampf((0.62 - r) * 40.0, 0.0, 1.0)
			var halo := clampf(1.0 - r, 0.0, 1.0)
			var mottle := 0.9 + 0.1 * sin(u * 9.0 + v * 5.0) * sin(v * 11.0 - u * 3.0)
			var a := maxf(disc, halo * halo * 0.35)
			var c := Color(0.86, 0.88, 0.95) * (mottle if disc > 0.0 else 1.0)
			img.set_pixel(x, y, Color(c.r, c.g, c.b, a))
	_moon_t = ImageTexture.create_from_image(img)
	return _moon_t


func _ring_flash() -> void:
	var d = boss.get("director")
	if d != null and d.get("ring") != null:
		d.ring.flash = 1.0


## Seraphine: a slim figure in a long gown and a high collar, black against the sky with a cold
## moonlit rim and two red points for eyes. Never fought; seen once, then gone.
func _build_seraphine(at: Vector3, yaw: float) -> Node3D:
	var root := Node3D.new()
	root.name = "Seraphine"
	main.add_child(root)
	root.global_position = at
	root.rotation.y = yaw
	var sil := ShaderMaterial.new()
	var sh := Shader.new()
	sh.code = """
shader_type spatial;
render_mode unshaded, cull_back, shadows_disabled;
uniform vec4 rim_color : source_color = vec4(0.62, 0.7, 0.95, 1.0);
void fragment() {
	float f = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 2.6);
	ALBEDO = vec3(0.008, 0.006, 0.01) + rim_color.rgb * f * 1.3;
}
"""
	sil.shader = sh
	var ps: PackedScene = load("res://assets/characters/vampire/vampire_anim.scn") if ResourceLoader.exists("res://assets/characters/vampire/vampire_anim.scn") else null
	var body: Node3D = ps.instantiate() as Node3D if ps != null else null
	if body != null:
		body.scale = Vector3(0.92, 1.0, 0.9)
		root.add_child(body)
		for mi in body.find_children("*", "MeshInstance3D", true, false):
			(mi as MeshInstance3D).material_override = sil
		var ap := body.get_node_or_null("AnimationPlayer") as AnimationPlayer
		if ap != null and ap.has_animation("idle"):
			ap.play("idle")
			ap.speed_scale = 0.6
	else:
		U.part(root, U.capsule(0.22, 1.8), sil, Vector3(0, 0.9, 0))
	# the gown: a long bell of black falling from the waist to the roof
	var gown := MeshInstance3D.new()
	var cm := CylinderMesh.new()
	cm.top_radius = 0.17
	cm.bottom_radius = 0.55
	cm.height = 1.08
	cm.radial_segments = 14
	gown.mesh = cm
	gown.material_override = sil
	gown.position = Vector3(0, 0.54, 0)
	root.add_child(gown)
	# a train of cloth stirring behind her, and a high collar
	var VF = load("res://scripts/hunt/bosses/velvet_fang.gd")
	var cape := MeshInstance3D.new()
	cape.mesh = VF.cape_mesh(0.2, 0.62, 1.5, 10, 6)
	cape.material_override = sil
	cape.position = Vector3(0, 1.48, -0.1)
	root.add_child(cape)
	var collar := MeshInstance3D.new()
	collar.mesh = VF.cape_mesh(0.16, 0.24, 0.3, 6, 2)
	collar.material_override = sil
	collar.position = Vector3(0, 1.66, -0.06)
	collar.rotation = Vector3(PI + 0.3, 0, 0)
	root.add_child(collar)
	var em := U.glow(Color(1.0, 0.08, 0.1), 9.0)
	for x in [-0.032, 0.032]:
		var e := U.part(root, U.sphere(0.012), em, Vector3(x, 1.63, 0.1))
		e.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	# no real light (owner: lag): the moonlit edge is the silhouette shader's rim
	var tw := root.create_tween().set_loops()
	tw.tween_property(cape, "rotation:x", 0.22, 2.2).set_trans(Tween.TRANS_SINE)
	tw.tween_property(cape, "rotation:x", 0.08, 2.4).set_trans(Tween.TRANS_SINE)
	return root


# --- Silas Crowe
func _stage_rival() -> void:
	var f := _fwd()
	var s := _side()
	var h := _h()
	var start_yaw: float = boss.get("facing")
	cs.action(0.2, 1.3, func(k, _dt):
		var y := lerp_angle(start_yaw, end_facing, k)
		boss.set("facing", y))
	cs.at(0.4, func():
		var a = boss.get("anim")
		if a != null:
			a.play_move({"clip": "stance", "from": 0.0, "to": 1.4, "hit": 0.0, "speed": 0.8}, 1.0))
	cs.shot(0.0, 3.4, [end_pos + f * 3.2 + s * 1.4 + Vector3(0, h * 0.75, 0), end_pos + Vector3(0, h * 0.8, 0), 40.0],
		[end_pos + f * 2.4 + s * 1.0 + Vector3(0, h * 0.82, 0), end_pos + Vector3(0, h * 0.88, 0), 36.0])
	cs.line(0.7, line_id)
	_card_at(2.2)
	cs.shot(3.4, 5.0, [end_pos + f * 1.6 - s * 1.8 + Vector3(0, h * 0.5, 0), end_pos + Vector3(0, h * 0.8, 0), 44.0],
		[end_pos + f * 1.9 - s * 1.6 + Vector3(0, h * 0.55, 0), end_pos + Vector3(0, h * 0.82, 0), 42.0])
	_over_shoulder(5.0, 6.4)


# --- a Landmark guardian (shorter)
func _stage_field() -> void:
	var f := _fwd()
	var s := _side()
	var h := _h()
	_set_boss(end_pos, end_facing)
	var wolf: bool = int(boss.get("kind")) == 1
	cs.at(0.15, func():
		_play("boss/roar" if wolf else "boss/stance", 0.15, 0.8)
		_sfx("wolf_roar" if wolf else "vamp_hiss", end_pos, 3.0))
	cs.shot(0.0, 3.4, [end_pos + f * 3.4 + s * 1.3 + Vector3(0, 0.7, 0), end_pos + Vector3(0, h * 0.72, 0), 44.0],
		[end_pos + f * 2.9 + s * 1.1 + Vector3(0, 0.8, 0), end_pos + Vector3(0, h * 0.8, 0), 42.0])
	cs.line(0.5, line_id)
	cs.at(0.2, _flare)
	_card_at(1.0)
	_over_shoulder(3.4, 4.8)


# ---------------------------------------------------------------- Sol, the HUD, the end
func _freeze_player(on: bool) -> void:
	var p = main.player
	if p == null:
		return
	if on:
		_player_was_proc = p.is_physics_processing()
		_was_peaceful = p.peaceful
		p.peaceful = true # the Art ring and the like stand down for the shot
		p.set_physics_process(false)
		p.velocity = Vector3.ZERO
		var to: Vector3 = end_pos - p.global_position
		to.y = 0.0
		if to.length() > 0.01:
			p.facing = atan2(to.x, to.z)
			if p.visual != null:
				p.visual.rotation.y = p.facing
		if p.mod_anim != null:
			p.mod_anim.stop_moves()
	else:
		p.peaceful = _was_peaceful
		p.set_physics_process(true)
		p.invuln_t = maxf(p.invuln_t, 0.6) # a beat to get your hands on the pad
		var to: Vector3 = boss.global_position - p.global_position
		to.y = 0.0
		if to.length() > 0.01:
			p.cam_yaw = atan2(-to.x, -to.z) # the follow camera picks up behind Sol, on the boss


func _hold_player(dt: float) -> void:
	var p = main.player
	if p == null:
		return
	p.invuln_t = maxf(p.invuln_t, 1.0)
	p.velocity = Vector3.ZERO
	if p.mod_anim != null and dt > 0.0:
		p.mod_anim.update(dt, {"speed": 0.0, "on_floor": true})


func _hud(on: bool) -> void:
	# every gameplay layer under the world (the HUD, the Hunt HUD, the Art ring, the night card):
	# the letterbox (40), the name card (45) and subtitles (60) stay
	var nodes: Array = []
	if main.get("hud") != null:
		nodes.append(main.hud)
	for n in main.find_children("*", "CanvasLayer", true, false):
		if (n as CanvasLayer).layer < 40 and not nodes.has(n):
			nodes.append(n)
	if not on:
		_hud_state.clear()
		for n in nodes:
			_hud_state.append([n, n.visible])
			n.visible = false
	else:
		for pair in _hud_state:
			if is_instance_valid(pair[0]):
				pair[0].visible = pair[1]
		_hud_state.clear()


func skip() -> void:
	if cs != null:
		cs.skip()


func _finish(was_skipped: bool) -> void:
	if done:
		return
	done = true
	skipped = was_skipped
	if not is_instance_valid(boss):
		_cleanup()
		return
	# the end state, whether it played out or was skipped
	boss.visible = true
	boss.set("in_air", false)
	_set_boss(end_pos, end_facing)
	if boss.has_method("draw_blade"):
		boss.call("draw_blade")
	if was_skipped:
		_play("idle", 0.1)
	_show_card() # once: skipped before it, it shows now
	_cleanup()
	mark_seen(entrance_id)
	if boss.has_method("end_entrance"):
		boss.call("end_entrance")
	music_started = true


func _cleanup() -> void:
	for n in _extras:
		if is_instance_valid(n):
			n.queue_free()
	_extras.clear()
	cs.release()
	_freeze_player(false)
	_hud(true)
	var tw := create_tween()
	tw.tween_interval(0.1)
	tw.tween_callback(func():
		if last == self:
			last = null
		queue_free())


func playing() -> bool:
	return cs != null and cs.playing
