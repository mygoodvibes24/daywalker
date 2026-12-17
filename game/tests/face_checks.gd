extends RefCounted
## Smoke checks for round 5 Group L, faces (scripts/face_anim.gd): blinks run on every face, the jaw
## opens on a voiced line and closes after it, subtitle-only lines get a syllable rhythm, Sol's
## neck fix is in his head material, and the face materials stay off the vertex-compression path.
## (Close-up framing is checked on the real cutscene in tests/lair_checks.gd.) Run from smoke_test.gd.

const Face = preload("res://scripts/face_anim.gd")

var tree: SceneTree
var main
var check: Callable


func _ok(name: String, cond: bool) -> bool:
	return check.call(name, cond)


func _frames(n: int) -> void:
	for i in n:
		await tree.process_frame


func run(t: SceneTree, m, c: Callable) -> bool:
	tree = t
	main = m
	check = c
	var ok := true
	var p = main.player
	var f = p.model_root.get_node_or_null("FaceAnim") if p.model_root != null else null
	ok = _ok("faces: Sol has a FaceAnim on his head mesh, with the face material bound", f != null and f.mat != null and f.mi != null and f.mi.name == "HeadMesh") and ok
	if f == null or f.mat == null:
		return false
	var rigs := {}
	for x in Face.faces:
		if is_instance_valid(x):
			rigs[x.rig] = int(rigs.get(x.rig, 0)) + 1
	ok = _ok("faces: the city's people have faces too (%s)" % str(rigs), rigs.has("sol") and rigs.has("civilian")) and ok
	# --- blinks: the timer runs, a blink shuts the lids and opens them again
	f.hold_blink = -1.0
	f.hold_jaw = -1.0
	await _frames(12)
	f._bt = -1.0 # start from open lids: a blink already under way would reopen without counting
	f.blink = 0.0
	var was: int = f.blinks
	f._next = 0.05
	var shut := 0.0
	var reopened := false
	for i in 90:
		await tree.process_frame
		shut = maxf(shut, float(f.blink))
		if shut > 0.9 and float(f.blink) == 0.0:
			reopened = true
			break
	var gap: float = f._next
	ok = _ok("faces: Sol blinks (lids reached %.2f, opened again %s) and the next one waits %.1f s (2-6 s, or a quick double)" % [shut, reopened, gap],
		f.blinks > was and shut > 0.9 and reopened and ((gap >= Face.BLINK_GAP.x - 0.5 and gap <= Face.BLINK_GAP.y) or gap < 0.3)) and ok
	var timers := true
	for x in Face.faces:
		if is_instance_valid(x) and x.active:
			timers = timers and (x._next > 0.0 or x._bt >= 0.0)
	ok = _ok("faces: every active face has a blink timer running", timers) and ok
	var on := float(f.mat.get_shader_parameter("face_on"))
	ok = _ok("faces: the face shader is switched on near the camera (face_on %.0f)" % on, f.active and on > 0.5) and ok
	# --- the jaw on a voiced line
	var d = tree.root.get_node_or_null("Dialogue")
	var au = tree.root.get_node_or_null("Audio")
	var unl = au.unlocked if au != null else true
	if au != null:
		au.unlocked = true
	d.stop_all()
	await _frames(3)
	var voiced := ""
	for id in d.lines:
		var l: Dictionary = d.lines[id]
		if String(l.speaker) == "sol" and String(l.get("audio", "")) != "" and ResourceLoader.exists(String(l.audio)) and d._env.has(String(l.audio)):
			voiced = id
			break
	ok = _ok("faces: the voice envelopes are loaded (%d clips) and Sol has a voiced line (%s)" % [d._env.size(), voiced], d._env.size() >= 40 and voiced != "") and ok
	var peak := 0.0
	var mouth_peak := 0.0
	if voiced != "" and d.play(voiced):
		var secs := float(d.lines[voiced].get("duration", 2.0))
		var n := int(minf(secs, 1.6) * 60.0)
		for i in n:
			await tree.process_frame
			peak = maxf(peak, float(f.jaw))
			mouth_peak = maxf(mouth_peak, float(d.mouth("sol")))
	ok = _ok("faces: the jaw opens on a voiced line (peak %.3f rad of %.3f, envelope %.2f) and no more than its small max" % [peak, Face.JAW_MAX, mouth_peak],
		peak > Face.JAW_MAX * 0.3 and peak <= Face.JAW_MAX * 1.1 and mouth_peak > 0.4) and ok
	ok = _ok("faces: nobody else's line moves Sol's mouth (Nia's mouth reads 0 while he speaks)", d.mouth("nia") == 0.0) and ok
	d.stop_all()
	var t_end := Time.get_ticks_msec() + 700 # real time: the jaw's spring runs on delta, and headless frames are short
	while Time.get_ticks_msec() < t_end:
		await tree.process_frame
	ok = _ok("faces: the jaw closes after the line (%.4f rad)" % float(f.jaw), float(f.jaw) < 0.002) and ok
	# --- a subtitle-only line: a syllable rhythm from the text
	var sub := 0.0
	var zeros := 0
	for i in 60:
		var v: float = d.syllables("...That's me. You see who did this?", i * 0.04, 2.6)
		sub = maxf(sub, v)
		if v <= 0.01:
			zeros += 1
	ok = _ok("faces: subtitle-only lines get a syllable rhythm (peak %.2f, %d closed samples of 60: it opens and shuts)" % [sub, zeros], sub > 0.5 and zeros >= 4 and zeros < 40) and ok
	if au != null:
		au.unlocked = unl
	# --- Sol's neck: the repaint is in his head material
	var neck: Vector3 = f.mat.get_shader_parameter("face_neck")
	var code: String = f.mat.shader.code
	ok = _ok("faces: Sol's neck seam fix is on his head material (neck band %.3f-%.3f m, flat normal there)" % [neck.y, neck.x],
		neck.z > 0.5 and neck.x > neck.y and code.contains("face_neck") and code.contains("face_flat")) and ok
	# --- the meshes are untouched: same skinned arrays, never vertex-compressed
	var fmt: int = f.mi.mesh.surface_get_format(0)
	ok = _ok("faces: the head mesh is the original skinned mesh, not compressed", f.mi.skin != null and (fmt & Mesh.ARRAY_FLAG_COMPRESS_ATTRIBUTES) == 0) and ok
	ok = await _mouth_checks(f) and ok
	return ok


## Real time (the face's springs and sounds run on real time / delta, headless frames are short).
func _wait(secs: float, f = null, rec: Dictionary = {}) -> void:
	var t_end := Time.get_ticks_msec() + int(secs * 1000.0)
	var prev := -1.0
	var prev_ms := Time.get_ticks_msec()
	while Time.get_ticks_msec() < t_end:
		await tree.process_frame
		if f == null:
			continue
		var j := float(f.jaw)
		var l := float(f.lip)
		if is_nan(j) or is_nan(l) or is_inf(j) or is_inf(l):
			rec["nan"] = true
		rec["peak"] = maxf(float(rec.get("peak", 0.0)), j)
		rec["lip"] = maxf(float(rec.get("lip", 0.0)), l)
		var now := Time.get_ticks_msec()
		if prev >= 0.0 and now > prev_ms:
			rec["speed"] = maxf(float(rec.get("speed", 0.0)), absf(j - prev) / ((now - prev_ms) / 1000.0))
		if f.mouth_node != null and f.mouth_node.visible:
			rec["shown"] = true
		prev = j
		prev_ms = now


## The real mouth (face_anim.gd): expressions, the jaw riding a sound's loudness, the slack jaw of the
## dead, the close-up cut and the mouth set, an enemy's face wired to its hiss / hurt / death.
func _mouth_checks(f) -> bool:
	var ok := true
	var p = main.player
	ok = _ok("mouth: FaceAnim.of(Sol) finds his face", Face.of(p) == f) and ok
	var dlg = tree.root.get_node_or_null("Dialogue")
	if dlg != null:
		dlg.stop_all() # his own lines would move the jaw under these checks
	var code: String = Face.UNIFORMS + Face.VERTEX + Face.HOLE + Face.FRAGMENT + Face.MOUTH_SHADER
	ok = _ok("mouth: no pow() in the face and mouth shaders (NaN on Apple GPUs for a negative base)", not code.contains("pow(")) and ok
	# the mouth set: every rig's teeth / tongue / cavity are finite and sit in the mouth
	var geo := true
	for rk in Face.RIGS:
		var mo: Vector3 = Face.RIGS[rk].mouth
		for m in Face.mouth_set(rk):
			var v: PackedVector3Array = (m as ArrayMesh).surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
			for x in v:
				if not (is_finite(x.x) and is_finite(x.y) and is_finite(x.z)) or x.distance_to(mo) > 0.1:
					geo = false
					break
	ok = _ok("mouth: every rig's mouth set (teeth, gums, tongue, cavity) is finite and inside the mouth", geo) and ok
	# rest
	f.calm()
	f.hold_jaw = -1.0
	f.hold_lip = -1.0
	await _wait(0.8)
	ok = _ok("mouth: at rest the jaw and upper lip are closed (%.4f rad, %.5f m), the mouth set hidden" % [f.jaw, f.lip],
		f.jaw < 0.002 and f.lip < 0.0002 and (f.mouth_node == null or not f.mouth_node.visible)) and ok
	# a snarl, eased in and out
	var r := {}
	f.express("snarl")
	await _wait(0.5, f, r)
	var hole_ok: bool = not f.hole or (f.mat.shader.code.contains("FACE_HOLE") and r.get("shown", false))
	ok = _ok("mouth: a snarl opens the jaw (%.3f rad) and bares the teeth (lip %.4f m), eased (top speed %.1f rad/s), no NaN; close up the lips really part (hole %s)" % [r.get("peak", 0.0), r.get("lip", 0.0), r.get("speed", 0.0), f.hole],
		float(r.get("peak", 0.0)) > 0.18 and float(r.get("lip", 0.0)) > 0.003 and float(r.get("speed", 0.0)) < 8.0 and not r.get("nan", false) and hole_ok) and ok
	await _wait(1.2)
	ok = _ok("mouth: the snarl lets go and the mouth closes (%.4f rad)" % f.jaw, f.jaw < 0.003 and f.lip < 0.0003) and ok
	# the bite: wide before it lands, then the clamp
	f.express("bite")
	var rb := {}
	await _wait(0.3, f, rb)
	var wide: float = rb.get("peak", 0.0)
	await _wait(0.18)
	var clamp_j: float = f.jaw
	ok = _ok("mouth: Sol's bite opens wide first (%.3f rad) and clamps down after (%.3f)" % [wide, clamp_j], wide > 0.25 and clamp_j < wide - 0.08) and ok
	await _wait(0.9)
	# a vampire on the street: its face, the hiss it makes, a blow, its death
	var tod: float = main.time_of_day
	main.time_of_day = 0.9 # night: it must not burn
	var e = load("res://scripts/enemy.gd").new()
	e.main = main
	e.kind = 0
	# in front of the camera (an enemy the camera is inside is hidden), its AI held: the checks drive it
	var cam: Camera3D = p.get_viewport().get_camera_3d()
	var fwd := Vector3(0, 0, -1)
	if cam != null:
		fwd = -cam.global_transform.basis.z
		fwd.y = 0.0
		fwd = fwd.normalized() if fwd.length() > 0.01 else Vector3(0, 0, -1)
	e.position = p.global_position + fwd * 2.5
	main.enemies_root.add_child(e)
	await _frames(3)
	e.set_physics_process(false)
	var ef = Face.of(e)
	ok = _ok("mouth: a street vampire has a face (rig %s) on its body, its hit rim carries the face code" % [ef.rig if ef != null else "-"],
		ef != null and ef.rig == "vampire" and ef.mat != null and e.fx_mat.shader.code.contains("face_jaw")) and ok
	if ef != null:
		await _wait(0.4)
		# the hiss: silent for its first ~0.23 s (the clip's envelope), then the jaw opens with it
		var a3 := AudioStreamPlayer3D.new()
		a3.stream = load("res://assets/audio/sfx/vamp_hiss.ogg")
		e.add_child(a3)
		a3.play()
		ef.follow_sound(a3, "hiss")
		var r0 := {}
		await _wait(0.12, ef, r0)
		var early: float = r0.get("peak", 0.0)
		var r1 := {}
		await _wait(0.7, ef, r1)
		ok = _ok("mouth: the jaw rides the hiss's loudness (%.3f rad in its silent start, %.3f once it sounds; face on %s), no NaN" % [early, r1.get("peak", 0.0), ef.active],
			early < 0.02 and float(r1.get("peak", 0.0)) > 0.1 and not r1.get("nan", false)) and ok
		a3.stop()
		a3.queue_free()
		await _wait(0.9)
		ok = _ok("mouth: and closes when the hiss is over (%.4f rad)" % ef.jaw, ef.jaw < 0.003) and ok
		var rh := {}
		e.take_hit(1.0, Vector3.FORWARD)
		await _wait(0.25, ef, rh)
		ok = _ok("mouth: a blow makes the vampire grimace (jaw %.3f rad; face on %s, evading %s)" % [rh.get("peak", 0.0), ef.active, e.evading()], float(rh.get("peak", 0.0)) > 0.08) and ok
		await _wait(0.8)
		e._die(false)
		await _wait(0.9)
		ok = _ok("mouth: the dead vampire's jaw hangs slack and stays (%.3f rad)" % ef.jaw, ef.jaw > 0.1) and ok
	if is_instance_valid(e):
		main.enemies_root.remove_child(e)
		e.free()
	main.attack_tokens.clear()
	main.time_of_day = tod
	return ok
