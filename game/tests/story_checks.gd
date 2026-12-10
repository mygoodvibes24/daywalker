extends RefCounted
## Smoke checks for the story campaign (docs/CAMPAIGN_TREATMENT.md): the notes API returns notes
## and codes and the furniture carries them; the campaign advances an act on a won Hunt; the
## opening cold scene plays, is skippable and hands control back to the briefing and the Descent;
## Night 1's aftermath holds the Hunt and gives it back; the night card tells the act's story.

const NotesData = preload("res://scripts/story/notes_data.gd")
const Campaign = preload("res://scripts/story/campaign.gd")

var tree: SceneTree
var _check: Callable


func _ok(name: String, cond: bool) -> bool:
	return _check.call(name, cond)


func _frames(n: int) -> void:
	for i in n:
		await tree.process_frame


func _key(code: int) -> void:
	for pressed in [true, false]:
		var e := InputEventKey.new()
		e.keycode = code
		e.physical_keycode = code
		e.pressed = pressed
		Input.parse_input_event(e)
		await tree.process_frame


func _pad(button: int) -> void:
	for pressed in [true, false]:
		var e := InputEventJoypadButton.new()
		e.button_index = button
		e.pressed = pressed
		Input.parse_input_event(e)
		await tree.process_frame


func run(tree_: SceneTree, check_: Callable) -> bool:
	tree = tree_
	_check = check_
	var ok := true
	# ---- the notes API
	var all := NotesData.all_notes()
	ok = _ok("story: 20-30 campaign notes, each with a title, body, night and a known location (%d)" % all.size(),
		all.size() >= 20 and all.size() <= 30 and all.all(func(n): return String(n.title) != "" and String(n.body) != "" and int(n.night) >= 1 and int(n.night) <= 9 and n.location in NotesData.LOCATIONS)) and ok
	var n1: Array = NotesData.notes_for(1, "office")
	var later: Array = NotesData.notes_for(6, "office", false)
	ok = _ok("story: notes_for(night, location) returns that night's notes (%d), and the earlier ones on request (%d)" % [n1.size(), later.size()],
		n1.size() >= 1 and n1[0].id == "lionel_log" and later.size() > n1.size() and NotesData.notes_for(1, "nowhere").is_empty()) and ok
	var codes_ok := true
	for sid in NotesData.safe_ids():
		var c := NotesData.code_for(sid)
		codes_ok = codes_ok and c.is_valid_int() and c.length() >= 3 and NotesData.check_code(sid, c) and not NotesData.check_code(sid, "999999") and not NotesData.hint_for(sid).is_empty()
	ok = _ok("story: every safe has a code, opens to it, refuses a wrong one and has a hint note (%d safes)" % NotesData.safe_ids().size(),
		codes_ok and NotesData.code_for("office_key_cabinet") == "158" and NotesData.code_for("nope") == "") and ok
	ok = _ok("story: the furniture gets this act's notes per building and the act's safe codes (office %s, club code %s)" % [NotesData.for_building("office", 1), NotesData.code_for_building("club", 1, 4)],
		NotesData.for_building("office", 1).has("lionel_log") and NotesData.for_building("manor", 2).has("birth_record") and NotesData.for_building("manor", 1).is_empty()
		and NotesData.code_for_building("club", 1, 4) == "4071" and NotesData.code_for_building("office", 1, 3) == "158" and NotesData.code_for_building("club", 2, 4) == "") and ok
	# ---- the campaign state
	Campaign.memory_only = true
	Campaign._mem = {}
	var a0 := Campaign.act()
	Campaign.on_hunt_end(false)
	var a_lost := Campaign.act()
	Campaign.on_hunt_end(true)
	ok = _ok("story: a lost Hunt replays the act, a won one closes it and queues the homecoming (act %d -> %d -> %d, home %d)" % [a0, a_lost, Campaign.act(), Campaign.pending_homecoming()],
		a0 == 1 and a_lost == 1 and Campaign.act() == 2 and Campaign.pending_homecoming() == 1 and Campaign.campaign_night(2, 1) == 5) and ok
	Campaign._mem = {}
	# ---- the opening cold scene in a real Hunt
	var Story = load("res://scripts/hunt/hunt_story.gd")
	var HD = load("res://scripts/hunt/hunt_director.gd")
	Story.force_story = 1
	Story.force_intro = true
	Campaign.force_act = 1
	HD.requested = true
	HD.force_short = true
	HD.seed_override = 99
	load("res://scripts/main.gd").started_once = true
	var m = load("res://scenes/main.tscn").instantiate()
	tree.root.add_child(m)
	await _frames(4)
	var h = m.hunt
	var sc = h.story.scene if h != null and h.story != null else null
	var cam_ok: bool = sc != null and sc.cs.camera != null and sc.cs.camera.current
	ok = _ok("story: the first Hunt opens on the cold open at St. Roch (scene %s, cutscene camera %s, the Hunt held %s, Sol's physics off %s)" % [sc.kind if sc != null else "none", cam_ok, h.state if h != null else "", not m.player.is_physics_processing()],
		sc != null and sc.kind == "cold_open" and cam_ok and h.state == "intro" and not m.player.is_physics_processing()) and ok
	await tree.create_timer(0.8).timeout
	var body_ok: bool = sc != null and sc._body != null and is_instance_valid(sc._body)
	var beat_seen: int = sc.beat if sc != null else 0
	await _key(KEY_TAB) # nothing opens under a scene
	var coat: bool = m.inventory_ui.is_open()
	await _key(KEY_ESCAPE)
	await _frames(3)
	ok = _ok("story: the cold open stages the dead man and Amos, Esc skips it, Tab opens nothing, the briefing follows (beat %d, body %s, coat %s, scene %s, briefing %s, paused %s)" % [beat_seen, body_ok, coat, h.story.scene, h.story.playing, m.pause_menu.visible],
		body_ok and beat_seen >= 1 and not coat and h.story.scene == null and h.story.playing and not m.pause_menu.visible and h.story.scenes_played.has("cold_open")) and ok
	await _frames(2)
	ok = _ok("story: the scene cleaned up after itself (no scene node, no dead man left in the cemetery)", not is_instance_valid(sc) and m.find_child("StoryBody", true, false) == null) and ok
	await tree.create_timer(1.0).timeout # the briefing ignores presses in its first 0.6 s
	await _key(KEY_ESCAPE)
	await _frames(3)
	ok = _ok("story: ...then the briefing skips into the Descent (state %s)" % h.state, h.state == "deploy" and not h.story.playing) and ok
	if h.deploy != null and h.deploy.playing:
		h.deploy.finish()
	await _frames(5)
	ok = _ok("story: control is back with Sol (physics %s, his camera %s)" % [m.player.is_physics_processing(), m.player.camera.current],
		m.player.is_physics_processing() and m.player.camera.current and h.state == "explore") and ok
	# ---- the night card tells Act I's story
	ok = _ok("story: tonight's card carries Act I's reason for the boss", h.story.card_text().contains(Campaign.why(1, String(h.boss_def(0).id), "?"))) and ok
	# ---- the furniture carries the act's notes and reads them on note_ui
	var srch = m.get("search")
	if srch != null:
		var t: Dictionary = srch.note_text("@lionel_log", {"code": "000"})
		ok = _ok("story: campaign notes are in the drawers (%d) and read through the note reader (%s)" % [srch.story_notes_placed.size(), t.get("title", "")],
			srch.story_notes_placed.has("lionel_log") and t.title == "Night Watch Log, St. Roch" and srch.code_of("office") == "158") and ok
	# ---- Night 1's aftermath holds the Hunt, pad B skips it, the Hunt goes on
	var p = m.player
	h.state = "victory"
	h.phase_t = 1.0
	h.story.play_scene("aftermath", p.global_position + Vector3(0, 0, 3.0), func(_s): pass)
	await tree.create_timer(0.8).timeout # a cutscene can't be skipped in its first 0.5 s
	await tree.physics_frame
	var held: bool = h.story.holds_run() and absf(h.phase_t - 1.0) < 0.001
	var amp_ok: bool = m.find_child("StoryAmpoule", true, false) != null
	await _pad(JOY_BUTTON_B)
	await _frames(3)
	await tree.physics_frame
	await tree.physics_frame
	ok = _ok("story: Night 1's aftermath holds the Hunt (held %s, ampoule %s), pad B skips it and the dawn timer runs again (%.2f)" % [held, amp_ok, h.phase_t],
		held and amp_ok and not h.story.holds_run() and h.phase_t > 1.0 and m.player.is_physics_processing() and m.find_child("StoryAmpoule", true, false) == null) and ok
	Story.force_story = 0
	Story.force_intro = false
	Campaign.force_act = 0
	Campaign._mem = {}
	m.queue_free()
	await _frames(2)
	tree.paused = false
	return ok
