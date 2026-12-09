extends SceneTree
## PERF probe (lag round), run under xvfb with --rendering-method gl_compatibility:
## per space, draw calls / primitives / frame time with the real omni + spot lights on and off,
## so the cost of the Compatibility renderer's per-light passes shows directly.
##   xvfb-run godot --rendering-method gl_compatibility --resolution 960x540 -s res://tests/light_probe.gd -- [--tier=low]

const Bench = preload("res://scripts/bench.gd")

var main


func _initialize() -> void:
	load("res://scripts/progression.gd").save_path = "user://bench_save.json"
	var HD = load("res://scripts/hunt/hunt_director.gd")
	HD.requested = true
	HD.seed_override = 4242
	load("res://scripts/hunt/hunt_story.gd").never_intro = true
	load("res://scripts/main.gd").started_once = true
	load("res://scripts/settings.gd").uncapped = true
	var st = root.get_node_or_null("Settings")
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--tier=") and st != null:
			st.apply_tier_name(a.substr(7), false)
	main = load("res://scenes/main.tscn").instantiate()
	root.add_child(main)
	while not main.started:
		await process_frame
	for i in 20:
		await process_frame
	if main.hunt != null and main.hunt.deploy != null and main.hunt.deploy.playing:
		main.hunt.deploy.finish()
	var m = main.find_child("BelleRive", true, false)
	var spots := [
		["street", Vector3(150, 0.15, -40), 0.0],
		["undercroft", main.depths.START + Vector3(0, 0.15, 0), PI],
		["manor", m.to_global(m.FRONT) + m.global_basis * Vector3(0, 0, -5.0), 0.0],
		["club_floor", Vector3(181.0, -4.05, -31.0), -PI * 0.5],
		["den", Vector3(188.0, -6.85, -9.0), PI],
		["subway", main.subway.PLATFORM_SPOT + Vector3(0, 0.15, 0), 0.0],
	]
	for s in spots:
		var p = main.player
		p.global_position = s[1]
		p.velocity = Vector3.ZERO
		p.cam_yaw = s[2]
		p.has_safe = false
		for i in 90:
			await process_frame
		var on := await _measure()
		var lights: Array = []
		for l in root.find_children("*", "Light3D", true, false):
			if not (l is DirectionalLight3D) and l.visible:
				lights.append(l)
				l.visible = false
		var off := await _measure()
		for l in lights:
			l.visible = true
		var c := Bench.scene_counts(root)
		print("LIGHTPROBE %-11s lights %2d passes %4d geo %3d skinned %2d | ON draws %5d prims %6dk %6.2f ms | OFF draws %5d prims %6dk %6.2f ms" % [s[0], c.lights, c.light_passes, c.geo, c.skinned, on[0], on[1] / 1000, on[2], off[0], off[1] / 1000, off[2]])
	quit(0)


func _measure() -> Array:
	for i in 10:
		await process_frame
	var d := 0.0
	var pr := 0.0
	var ts: Array = []
	var t := Time.get_ticks_usec()
	for i in 30:
		await process_frame
		var now := Time.get_ticks_usec()
		ts.append((now - t) / 1000.0)
		t = now
		d += Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME)
		pr += Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME)
	ts.sort()
	return [int(d / 30), int(pr / 30), ts[15]]
