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
	return ok
