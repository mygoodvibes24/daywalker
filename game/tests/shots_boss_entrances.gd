extends SceneTree
## Frame sequences of the staged boss entrances (hunt/bosses/boss_entrance.gd), in a real Hunt.
##   xvfb-run godot --rendering-method gl_compatibility --resolution 1280x720 --fixed-fps 30 \
##     -s res://tests/shots_boss_entrances.gd -- --out=DIR --boss=marcus|alpha|knight|abomination|field_knight|field_gristle|rival [--every=0.7]

var out := "user://shots_boss_entrances"
var boss_id := "marcus"
var every := 0.7
var fight_s := 2.5 # keep shooting this long into the fight


func _initialize() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--out="):
			out = a.substr(6)
		elif a.begins_with("--boss="):
			boss_id = a.substr(7)
		elif a.begins_with("--every="):
			every = float(a.substr(8))
	DirAccess.make_dir_recursive_absolute(out)
	var BE = load("res://scripts/hunt/bosses/boss_entrance.gd")
	BE.force_mode = 0
	BE.seen_path = "user://shots_boss_seen.cfg"
	var Meta = load("res://scripts/hunt/hunt_meta.gd")
	Meta.path = "user://shots_boss_meta.json"
	Meta.reset_meta()
	var HD = load("res://scripts/hunt/hunt_director.gd")
	var Cfg = load("res://scripts/hunt/hunt_config.gd")
	HD.requested = true
	HD.force_short = true
	HD.seed_override = 4242
	load("res://scripts/hunt/hunt_story.gd").never_intro = true
	load("res://scripts/main.gd").started_once = true
	var m = load("res://scenes/main.tscn").instantiate()
	root.add_child(m)
	for i in 30: await process_frame
	var au = root.get_node_or_null("Audio")
	if au != null:
		au.unlock()
	var h = m.hunt
	if h.deploy != null and h.deploy.playing:
		h.deploy.finish()
	for i in 20: await process_frame
	var p = m.player
	p.max_hp = 1e9
	p.hp = 1e9
	var target: Node3D = null
	if boss_id in ["marcus", "alpha", "knight", "abomination"]:
		if boss_id == "abomination":
			h.day = 2
			h._set_arena(2)
		else:
			for d in Cfg.NIGHT_BOSS_POOL:
				if d.id == boss_id:
					h.night_bosses[0] = d
		h.debug_skip_to("boss")
		target = h.boss
	elif boss_id.begins_with("field"):
		h.state = "idle" # a quiet street at night: no clock, no Curfew
		m.time_of_day = 0.92
		var b = load("res://scripts/hunt/bosses/field_boss.gd").new()
		b.main = m
		b.director = h
		b.variant = "old_gristle" if boss_id == "field_gristle" else "blood_knight"
		b.boss_name = "OLD GRISTLE OF THE PINES" if boss_id == "field_gristle" else "DAME CORVINA, BLOOD KNIGHT"
		b.dormant = true
		var fwd: Vector3 = Vector3(sin(p.facing), 0, cos(p.facing))
		b.home = p.global_position + fwd * 7.0
		b.position = b.home
		m.enemies_root.add_child(b)
		for i in 5: await process_frame
		b.wake()
		target = b
	elif boss_id == "rival":
		h.state = "idle"
		m.time_of_day = 0.92
		var r = load("res://scripts/map/undercroft_rival.gd").new()
		r.main = m
		var fwd: Vector3 = Vector3(sin(p.facing), 0, cos(p.facing))
		r.position = p.global_position + fwd * 7.0
		r.facing = atan2(fwd.x, fwd.z) # his back to Sol: he turns
		m.enemies_root.add_child(r)
		target = r
	# wait for the entrance to start
	var e = null
	for i in 240:
		await process_frame
		e = BE.last
		if e != null:
			break
	if e == null:
		print("no entrance played for ", boss_id)
		quit(1)
		return
	var cs = e.cs
	var next := 0.05
	var n := 0
	while is_instance_valid(e) and not e.done:
		await process_frame
		if cs.t >= next:
			next += every
			await RenderingServer.frame_post_draw
			var name := "%s_%02d_t%04.1f_s%d" % [boss_id, n, cs.t, cs.shot_index]
			root.get_texture().get_image().save_png(out + "/" + name + ".png")
			n += 1
	# into the fight: the gameplay camera, the music, no aura
	var t := 0.0
	var k := 0
	while t < fight_s:
		await process_frame
		t += 1.0 / 30.0
		if t >= 0.4 + k * 1.0:
			await RenderingServer.frame_post_draw
			var name := "%s_%02d_fight%.1f" % [boss_id, n, t]
			root.get_texture().get_image().save_png(out + "/" + name + ".png")
			n += 1
			k += 1
	var music: String = au.context if au != null else "?"
	print("entrance %s: %d frames, fighting %s, music %s, aura %s" % [boss_id, n, str(target.get("fighting")), music, str(target.get("aura").visible if target.get("aura") != null else null)])
	quit()
