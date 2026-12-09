extends RefCounted
## Smoke checks for the Velvet Mile underground (backlog #3): the Vesper Line subway
## (map/vesper_subway.gd) and Sanguine, the club with the blood den (map/velvet_club.gd). Sol walks
## down the station stair to the platform, through the derelict car and back up; into the club, onto
## the dance floor (the crowd dances, then panics and flees when he swings; the disguised vampires
## show themselves), down to the VIP den and back out to the street. The POIs register, the nests
## clear, the caches pay and the frame budget holds in each space. Run from tests/smoke_test.gd.

const FB = preload("res://tests/frame_budget.gd")
const Terrain = preload("res://scripts/map/terrain.gd")
const EST_DRAWS := 280 # the smoke test's calibration: <= 350 real
const EST_TRIS := 900000 # <= 600k real

var tree: SceneTree
var main
var check: Callable


func _ok(name: String, cond: bool) -> bool:
	return check.call(name, cond)


func _frames(n: int) -> void:
	for i in n:
		await tree.physics_frame


func _walk_to(p, w: Vector3, max_frames := 360) -> void:
	for n in max_frames:
		var to: Vector3 = w - p.global_position
		to.y = 0.0
		if to.length() < 0.45:
			break
		p.cam_yaw = atan2(-to.x, -to.z)
		Input.action_press("move_forward", 1.0)
		await tree.physics_frame
	Input.action_release("move_forward")


func _walk(p, pts: Array) -> void:
	for w in pts:
		await _walk_to(p, w)


## Worst estimated web-tier view from Sol's spot, four ways round.
func _budget(p) -> Dictionary:
	var worst := {"draws": 0, "tris": 0}
	var pos: Vector3 = p.global_position
	for k in 4:
		var yaw := k * PI * 0.5
		var b := Basis(Vector3.UP, yaw)
		var xf := Transform3D(b * Basis(Vector3.RIGHT, -0.15), pos + Vector3(0, 1.7, 0) + b * Vector3(0, 0.3, 3.0))
		var r: Dictionary = FB.estimate(main, xf, 70.0, p.camera.far, main.sun.directional_shadow_max_distance)
		worst.draws = maxi(worst.draws, r.draws)
		worst.tris = maxi(worst.tris, r.tris)
	return worst


func _kill(sp, group := "*") -> int:
	var n := 0
	for i in 400:
		var any := false
		for m in sp.members:
			var e = m.e
			if group != "*" and String(m.spec.get("group", "")) != group:
				continue
			if is_instance_valid(e) and not e.dead:
				any = true
				e.take_hit(60.0, Vector3.FORWARD)
		if not any:
			break
		await tree.physics_frame
		n += 1
	await _frames(10)
	main.clear_slowmo()
	return n


func run(tree_: SceneTree, main_, check_: Callable) -> bool:
	tree = tree_
	main = main_
	check = check_
	var ok := true
	var p = main.player
	for e in main.enemies_root.get_children():
		e.queue_free()
	var tod: float = main.time_of_day
	main.time_of_day = 0.5 # broad day: the nests below are out of the sun all the same
	var spawn_t: float = main.spawn_timer
	main.spawn_timer = 99999.0
	p.dead = false
	p.max_hp = 1e9
	p.hp = 1e9
	ok = await _subway(p) and ok
	ok = await _club(p) and ok
	ok = _poi_checks() and ok
	main.time_of_day = tod
	main.spawn_timer = spawn_t
	p.max_hp = 100.0
	p.hp = 100.0
	return ok


# ---------------------------------------------------------------- the Vesper Line
func _subway(p) -> bool:
	var ok := true
	var S = main.subway
	var V = load("res://scripts/map/vesper_subway.gd")
	ok = _ok("the Vesper Line is built (%d tris in %d meshes, %d lights none shadowed, %d caches, a nest of %d)" % [S.budget_tris, S.budget_meshes, S.lights.size(), S.caches.size(), S.specs.size()],
		S.budget_tris > 3000 and S.budget_tris < 200000 and S.budget_meshes <= 40 and S.lights.size() <= 8 and S.caches.size() >= 2 and S.specs.size() >= 4
		and S.lights.all(func(l): return not l[0].shadow_enabled)) and ok
	var falls0: int = p.falls
	S.drop_sol_at_entrance()
	await _frames(8)
	var arm0: float = p.cam_arm
	await _walk(p, [Vector3(150, 0, -48.5), Vector3(150, 0, -52.0), Vector3(150, 0, -56.0), Vector3(150, 0, -58.5), Vector3(149.0, 0, -61.5), Vector3(147.0, 0, -61.0)])
	await _frames(5)
	ok = _ok("Sol walks down the station stair into the ticket hall (at %s, inside %s, street hidden %s, arm %.1f)" % [p.global_position, S.inside, not main.city.visible, p.cam_arm],
		absf(p.global_position.y - V.FLOOR) < 0.3 and S.inside and not main.city.visible and absf(p.cam_arm - S.cam_arm) < 0.01 and absf(main.ground_y(140.0, -50.0) - V.FLOOR) < 0.01) and ok
	ok = _ok("...the camera arm's spring sees the camera-only layer (512)", (p.spring.collision_mask & 512) != 0 and S.cam_body != null and S.cam_body.collision_layer == 512) and ok
	var bh := _budget(p)
	await _walk(p, [Vector3(146.5, 0, -60.0), Vector3(143.5, 0, -60.0), Vector3(139.0, 0, -58.0)])
	await _frames(5)
	ok = _ok("...through the broken-open turnstile onto the platform (at %s)" % p.global_position, p.global_position.x < 140.0 and absf(p.global_position.y - V.FLOOR) < 0.3) and ok
	var spawned := 0
	var elite := false
	for m in S.members:
		if is_instance_valid(m.e):
			spawned += 1
			if m.e.get_node_or_null("Elite") != null:
				elite = true
	ok = _ok("the platform nest wakes for Sol (%d of the Court, a Courtier %s, out of the sun at noon)" % [spawned, elite],
		spawned == S.specs.size() and elite and S.members.all(func(m): return m.e.sheltered and not m.e.burning)) and ok
	await _kill(S)
	ok = _ok("...and once the nest is dead the Vesper Line is cleared", S.cleared) and ok
	await _walk(p, [Vector3(136.0, 0, -50.0), Vector3(136.0, 0, -46.0)])
	var bp := _budget(p)
	ok = _ok("frame budget on the Vesper Line: hall %d draws / %dk tris, platform %d / %dk (<= %d / %dk)" % [bh.draws, bh.tris / 1000, bp.draws, bp.tris / 1000, EST_DRAWS, EST_TRIS / 1000],
		maxi(bh.draws, bp.draws) <= EST_DRAWS and maxi(bh.tris, bp.tris) <= EST_TRIS) and ok
	# through the derelict car: in at one door, out at the other
	var min_x := 999.0
	await _walk(p, [Vector3(131.2, 0, -46.0), Vector3(128.4, 0, -46.0)])
	min_x = minf(min_x, p.global_position.x)
	await _walk(p, [Vector3(128.4, 0, -42.0), Vector3(128.4, 0, -38.0)])
	min_x = minf(min_x, p.global_position.x)
	var in_car_y: float = p.global_position.y
	await _walk(p, [Vector3(131.5, 0, -38.0), Vector3(134.0, 0, -36.0)])
	ok = _ok("...Sol walks through the derelict car (deepest x %.1f, floor %.2f, out at %s)" % [min_x, in_car_y, p.global_position], min_x < 129.0 and absf(in_car_y - V.FLOOR) < 0.3 and p.global_position.x > 130.5 and p.global_position.z > -40.0) and ok
	# a cache pays out
	var c = S.caches[0]
	var items0: int = main.loot.ground_items.size()
	S.open_cache(c)
	await _frames(3)
	ok = _ok("a Vesper Line cache opens and pays (%d items)" % (main.loot.ground_items.size() - items0), c.opened and main.loot.ground_items.size() > items0) and ok
	for g in main.loot.ground_items.duplicate():
		main.loot._remove_item(g)
	# and back up to the Mile
	await _walk(p, [Vector3(137.0, 0, -50.0), Vector3(139.5, 0, -58.5), Vector3(143.5, 0, -60.0), Vector3(146.5, 0, -60.0), Vector3(150.0, 0, -60.0), Vector3(150.0, 0, -57.5), Vector3(150.0, 0, -53.0), Vector3(150.0, 0, -49.0), Vector3(150.0, 0, -45.0)])
	await _frames(10)
	ok = _ok("Sol walks back up to the Mile (at %s, inside %s, street shown %s, arm %.1f, falls %d)" % [p.global_position, S.inside, main.city.visible, p.cam_arm, p.falls - falls0],
		absf(p.global_position.y - 0.1) < 0.35 and p.global_position.z > -47.0 and not S.inside and main.city.visible and absf(p.cam_arm - arm0) < 0.01 and p.falls == falls0 and not Terrain.unders.has("vesper")) and ok
	return ok


# ---------------------------------------------------------------- Sanguine
func _club(p) -> bool:
	var ok := true
	var C = main.club
	var K = load("res://scripts/map/velvet_club.gd")
	var crowd = C.crowd
	ok = _ok("Sanguine is built (%d tris in %d meshes, %d lights none shadowed, %d dancers + the DJ, %d caches)" % [C.budget_tris, C.budget_meshes, C.lights.size(), crowd.dancing_count(), C.caches.size()],
		C.budget_tris > 5000 and C.budget_tris < 250000 and C.budget_meshes <= 45 and C.lights.size() <= 8 and crowd.dancing_count() >= 15 and crowd.dancing_count() <= 30
		and C.caches.size() >= 2 and C.lights.all(func(l): return not l[0].shadow_enabled)) and ok
	var falls0: int = p.falls
	C.drop_sol_at_entrance()
	await _frames(8)
	await _walk(p, [Vector3(165.0, 0, -30.0), Vector3(167.0, 0, -30.4), Vector3(167.2, 0, -32.0), Vector3(170.0, 0, -32.0), Vector3(174.0, 0, -32.0), Vector3(177.5, 0, -32.0)])
	await _frames(5)
	ok = _ok("Sol walks in under the marquee, through the lobby and down the grand stair to the dance floor (at %s, inside %s, street hidden %s)" % [p.global_position, C.inside, not main.city.visible],
		absf(p.global_position.y - K.FLOOR) < 0.3 and C.inside and not main.city.visible) and ok
	# the dancers dance: their clips advance in staggered groups and the arms move with the beat
	var d: Dictionary = {}
	for x in crowd.dancers:
		if not x.fixed and x.state == "dance" and x.skel != null and x.node.visible:
			d = x
			break
	var arm_b: int = d.bones.LeftArm if not d.is_empty() else -1
	var q0: Quaternion = d.skel.get_bone_pose_rotation(arm_b) if arm_b >= 0 else Quaternion()
	var u0: int = d.updates if not d.is_empty() else 0
	for i in 20:
		await tree.process_frame
	var q1: Quaternion = d.skel.get_bone_pose_rotation(arm_b) if arm_b >= 0 else Quaternion()
	var u1: int = d.updates if not d.is_empty() else 0
	var all_upd := 0
	for x in crowd.dancers:
		all_upd += x.updates
	ok = _ok("the crowd dances (%d dancers, one updated %d times in 20 drawn frames: staggered; arm moved %.2f rad; no physics bodies)" % [crowd.dancing_count(), u1 - u0, q0.angle_to(q1)],
		not d.is_empty() and u1 - u0 >= 5 and u1 - u0 <= 15 and q0.angle_to(q1) > 0.02 and crowd.find_children("*", "PhysicsBody3D", true, false).is_empty()) and ok
	# the web tier: fewer dancers, and the budget
	crowd.set_limit(K.WEB_DANCERS)
	await _frames(2)
	var bd := _budget(p)
	ok = _ok("frame budget on the dance floor (web tier, %d dancers): %d draws / %dk tris (<= %d / %dk)" % [crowd.visible_count(), bd.draws, bd.tris / 1000, EST_DRAWS, EST_TRIS / 1000], bd.draws <= EST_DRAWS and bd.tris <= EST_TRIS) and ok
	# the club's loop: synthesised over a few frames, four to the floor from the speakers (a world sound on
	# the SFX bus, not score: the owner's no-music-in-the-street rule)
	for i in 30:
		if C.music.stream != null:
			break
		await tree.process_frame
	if C.music.stream == null and C.has_method("finish_music"):
		C.finish_music() # PERF: it's made in the background in small slices (a headless run outpaces it)
	var w: AudioStreamWAV = C.music.stream
	var peak := 0
	if w != null:
		for i in range(0, mini(w.data.size(), 44100) - 1, 2):
			peak = maxi(peak, absi(w.data.decode_s16(i)))
	ok = _ok("the club plays its own loop (%.1f s, looping %s, bus %s, peak %d) as a world sound and the street ambience is out (Audio.club %s)" % [(w.data.size() / 2.0 / w.mix_rate) if w != null else 0.0, w != null and w.loop_mode == AudioStreamWAV.LOOP_FORWARD, C.music.bus, peak, tree.root.get_node("Audio").club],
		w != null and w.loop_mode == AudioStreamWAV.LOOP_FORWARD and C.music.bus == "SFX" and C.music is AudioStreamPlayer3D and peak > 8000 and tree.root.get_node("Audio").club) and ok
	# reduce_flashing: no strobe bursts, only a soft pulse
	var Settings_ = load("res://scripts/settings.gd")
	var rf: bool = Settings_.reduce_flashing
	Settings_.reduce_flashing = true
	for i in 3:
		await tree.process_frame # let the club apply the calm pulse before sampling (the last burst frame lingers one update)
	var peak_e := 0.0
	for i in 90:
		await tree.process_frame
		peak_e = maxf(peak_e, C.strobe.light_energy)
	Settings_.reduce_flashing = rf
	ok = _ok("the strobe respects reduce_flashing (peak %.2f)" % peak_e, peak_e <= 0.6) and ok
	# Sol swings: the disguised vampires show themselves and the crowd runs for the door
	p.swing_t = 0.3
	await _frames(3)
	var fleeing := 0
	for x in crowd.dancers:
		if x.state == "flee":
			fleeing += 1
	ok = _ok("a swing on the floor starts the fight: %d disguised vampires show themselves, %d dancers flee, the music cuts" % [C.reveal_count, fleeing],
		C.fight and C.reveal_count == 3 and fleeing >= 8 and C.specs.size() == 4 + C.reveal_count) and ok
	await _frames(240)
	var gone := 0
	for x in crowd.dancers:
		if x.state == "gone":
			gone += 1
	ok = _ok("...and the dancers run up the stair and out (%d gone after 4 s, music playing %s)" % [gone, C.music.playing], gone >= 8 and not C.music.playing) and ok
	await _kill(C, "floor") # the three on the floor (the den's four wait downstairs)
	# down the VIP stair to the den
	await _walk(p, [Vector3(186.0, 0, -27.0), Vector3(193.0, 0, -22.0), Vector3(193.0, 0, -18.0), Vector3(193.0, 0, -13.0), Vector3(190.0, 0, -9.0)])
	await _frames(5)
	var den_roused := true
	var den_n := 0
	for m in C.members:
		if String(m.spec.get("group", "")) == "den" and is_instance_valid(m.e) and not m.e.dead:
			den_n += 1
			den_roused = den_roused and m.get("roused", false)
	ok = _ok("Sol walks down the VIP stair into the blood den (at %s): the Court there rises (%d, roused %s)" % [p.global_position, den_n, den_roused],
		absf(p.global_position.y - K.DEN_Y) < 0.3 and C.in_den(p.global_position) and den_n == 4 and den_roused) and ok
	var bden := _budget(p)
	ok = _ok("frame budget in the den: %d draws / %dk tris (<= %d / %dk)" % [bden.draws, bden.tris / 1000, EST_DRAWS, EST_TRIS / 1000], bden.draws <= EST_DRAWS and bden.tris <= EST_TRIS) and ok
	await _kill(C)
	ok = _ok("...and with the den emptied Sanguine is cleared", C.cleared) and ok
	var c = C.caches[0]
	var items0: int = main.loot.ground_items.size()
	C.open_cache(c)
	await _frames(3)
	ok = _ok("the den's coffin pays out (%d items)" % (main.loot.ground_items.size() - items0), c.opened and main.loot.ground_items.size() > items0) and ok
	for g in main.loot.ground_items.duplicate():
		main.loot._remove_item(g)
	await _walk(p, [Vector3(193.0, 0, -13.0), Vector3(193.0, 0, -18.0), Vector3(193.0, 0, -22.0), Vector3(185.0, 0, -28.0), Vector3(177.5, 0, -32.0), Vector3(174.0, 0, -32.0), Vector3(170.0, 0, -32.0), Vector3(167.2, 0, -32.0), Vector3(167.0, 0, -30.2), Vector3(164.0, 0, -30.0), Vector3(161.0, 0, -30.0)])
	await _frames(10)
	ok = _ok("Sol walks back up and out onto the Mile (at %s, inside %s, street shown %s, falls %d)" % [p.global_position, C.inside, main.city.visible, p.falls - falls0],
		absf(p.global_position.y - main.ground_y(p.global_position.x, p.global_position.z)) < 0.4 and p.global_position.x < 163.0 and not C.inside and main.city.visible and p.falls == falls0) and ok
	return ok


# ---------------------------------------------------------------- the POIs
class FakeDirector:
	var pois: Array = []
	func register_poi(poi) -> void:
		pois.append(poi)


func _poi_checks() -> bool:
	var fd := FakeDirector.new()
	main.subway.poi = null
	main.club.poi = null
	main.subway.register_poi_with(fd)
	main.club.register_poi_with(fd)
	var types := []
	for q in fd.pois:
		types.append(q.type)
	var ok := _ok("the subway and the club register as Hunt POIs (%s)" % [types], types == ["vesper", "club"] and fd.pois.all(func(q): return q.is_combat() and q.has_signal("cleared_now"))) and ok_true()
	for q in fd.pois:
		q.free()
	main.subway.poi = null
	main.club.poi = null
	return ok


func ok_true() -> bool:
	return true
