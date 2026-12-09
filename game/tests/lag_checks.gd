extends RefCounted
## Smoke checks for the lag round (fights and interiors, docs/qa: the owner's "lagging when I go into
## the buildings"). Run from tests/smoke_test.gd before any other check has entered the interiors,
## so the entries measured here are the first ones of the run:
##  - entering the Undercroft, Belle Rive and Sanguine: the worst frame of the first 90 (natively,
##    headless: the script / physics / navigation cost of the entry) stays under ENTRY_MS
##  - the real lights on in each interior at the web desktop tier's cap (map/light_budget.gd)
##  - the club's visible skinned dancers at the web tiers
##  - a chaser on the street asks the navmesh for no path while Sol is down in the club (each such
##    query searched the whole city mesh: 110-160 ms)

const LightBudget = preload("res://scripts/map/light_budget.gd")
const Governor = preload("res://scripts/light_governor.gd")
const ENTRY_MS := 100.0 # before the lag round: Belle Rive 107-119 ms, Sanguine 73-290 ms
const WEB_MEDIUM_CAP := 3

var tree: SceneTree
var main
var check: Callable


func _ok(name: String, cond: bool) -> bool:
	return check.call(name, cond)


func _place(p, pos: Vector3, yaw: float) -> void:
	p.global_position = pos
	p.velocity = Vector3.ZERO
	p.cam_yaw = yaw
	p.has_safe = false


## The worst process frame (ms) over n frames.
func _worst(n: int) -> float:
	var w := 0.0
	var t := Time.get_ticks_usec()
	for i in n:
		await tree.process_frame
		var now := Time.get_ticks_usec()
		w = maxf(w, (now - t) / 1000.0)
		t = now
	return w


func run(tree_: SceneTree, main_, check_: Callable) -> bool:
	tree = tree_
	main = main_
	check = check_
	var ok := true
	var p = main.player
	for e in main.enemies_root.get_children():
		e.queue_free()
	var spawn_t: float = main.spawn_timer
	main.spawn_timer = 99999.0
	p.dead = false
	p.max_hp = 1e9
	p.hp = 1e9
	var start: Vector3 = p.global_position
	var manor = main.find_child("BelleRive", true, false)
	LightBudget.override = WEB_MEDIUM_CAP
	var spaces := []
	if main.get("depths") != null:
		spaces.append(["the Undercroft", main.depths.START + Vector3(0, 0.15, 0), PI, main.depths.lights.map(func(l): return [l])])
	if manor != null:
		spaces.append(["Belle Rive", manor.to_global(manor.FRONT) + manor.global_basis * Vector3(0, 0, -5.0), 0.0, manor.lights])
	if main.get("club") != null:
		spaces.append(["Sanguine's dance floor", Vector3(181.0, main.club.FLOOR + 0.15, -31.0), -PI * 0.5, main.club.lights + main.club.spots])
	if main.get("subway") != null:
		spaces.append(["the Vesper Line platform", main.subway.PLATFORM_SPOT + Vector3(0, 0.15, 0), 0.0, main.subway.lights])
	for s in spaces:
		var w := 0.0
		if s[0] == "the Undercroft":
			# the crypt's ground first (its _process sets this from the next frame on), or the street's
			# kill plane takes a body teleported 9 m under the plaza back up
			var T = load("res://scripts/map/terrain.gd")
			T.under_rect = main.depths.ZONE
			T.under_y = main.depths.Y
			main.depths.drop_sol_at_bottom()
		else:
			_place(p, s[1], s[2])
		w = maxf(w, await _worst(90))
		var on := LightBudget.count_on(s[3])
		var strobe: bool = s[0].begins_with("Sanguine") and main.club.strobe.is_visible_in_tree() and main.club.strobe.light_cull_mask != 0
		if s[0] in ["the Undercroft", "Belle Rive", "Sanguine's dance floor"]:
			var entered: bool = (main.depths.inside if s[0] == "the Undercroft" else (main.club.inside if s[0].begins_with("Sanguine") else manor.inside))
			ok = _ok("entering %s (in: %s): worst frame %.1f ms natively (< %.0f)" % [s[0], entered, w, ENTRY_MS], (entered or s[0] == "the Undercroft") and w < ENTRY_MS) and ok
		ok = _ok("%s: %d real lights on at the web desktop cap (<= %d, + the strobe while it fires)" % [s[0], on, WEB_MEDIUM_CAP], on - (1 if strobe else 0) <= WEB_MEDIUM_CAP) and ok
		if s[0] == "Sanguine's dance floor":
			ok = await _club_checks(p) and ok
		# back up on the street between spaces, so each one's exit restores what it hid
		_place(p, start, 0.0)
		await _worst(40)
	LightBudget.override = -1
	ok = _ok("the city's light governor runs (%d lights registered, cap %d)" % [main.get_node("LightGovernor").lights.size() if main.has_node("LightGovernor") else -1, Governor.cap()],
		main.has_node("LightGovernor") and main.get_node("LightGovernor").lights.size() > 0) and ok
	_place(p, start, 0.0)
	await _worst(10)
	main.spawn_timer = spawn_t
	p.max_hp = 100.0
	p.hp = 100.0
	return ok


func _club_checks(p) -> bool:
	var ok := true
	var C = main.club
	var crowd = C.crowd
	if crowd != null:
		var want: int = C.web_dancers()
		crowd.set_limit(C.WEB_DANCERS_TIER[0])
		var vl: int = crowd.visible_count()
		crowd.set_limit(want)
		await _worst(3)
		var skinned: int = int(load("res://scripts/bench.gd").scene_counts(tree.root).skinned)
		ok = _ok("the club's skinned dancers: %d at Very Low, %d at this tier (cap %d), %d skinned meshes in view" % [vl, crowd.visible_count(), want, skinned],
			vl <= C.WEB_DANCERS_TIER[0] + 3 and crowd.visible_count() <= maxi(want, 24) + 3 and skinned <= 60) and ok
		crowd.set_limit(9999) # as it was (the club's own checks set their limit)
	# a chaser on the street while Sol is down in the club: no navmesh query
	var e = load("res://scripts/enemy.gd").new()
	e.main = main
	e.kind = 0
	e.position = Vector3(158.7, 0.3, -2.4)
	main.enemies_root.add_child(e)
	await tree.physics_frame
	var to: Vector3 = p.global_position - e.global_position
	var t0 := Time.get_ticks_usec()
	for i in 3:
		e.repath_t = 0.0
		e._chase(p.global_position, Vector3(to.x, 0, to.z), Vector2(to.x, to.z).length(), 1.0 / 60.0)
	var ms := (Time.get_ticks_usec() - t0) / 1000.0
	ok = _ok("a street chaser asks for no path while Sol is in the club (3 repaths %.2f ms)" % ms, ms < 15.0) and ok
	e.queue_free()
	return ok
