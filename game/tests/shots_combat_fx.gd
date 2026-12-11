extends SceneTree
## COMBAT FX: the boss ground telegraphs and the explosions, on a real street at night, through Sol's
## own camera (gameplay angle, "_g") and a low close-up camera ("_c"), for contact sheets.
##   xvfb-run godot --rendering-method gl_compatibility --resolution 1280x720 -s res://tests/shots_combat_fx.gd -- --out=DIR [--only=a,b]
## Telegraphs are shot at 25 / 50 / 90 % of their time; explosions at a spread of moments after the
## blast, out to the scorch fading. Works on the code before the rebuild too (it falls back to the
## calls the bosses made then), so the same script gives the before and after sheets.

const HFx = preload("res://scripts/hunt/hunt_fx.gd")
var vk # vfx_kit.gd, loaded once the autoloads it uses exist

var out := "user://shots_combat_fx"
var only: Array = []
var main
var cam: Camera3D
var spot := Vector3.ZERO
var fwd := Vector3.FORWARD
var has_new := false
var hfx_dyn # untyped: explosion() only exists after the rebuild

## [scene, seconds of the telegraph (0: an explosion), frame times (s after the start)]
const SCENES := [
	["circle_slam", 1.4, [0.35, 0.7, 1.26]],
	["circle_howl", 1.2, [0.3, 0.6, 1.08]],
	["circle_swipe", 0.9, [0.225, 0.45, 0.81]],
	["line_dash", 1.0, [0.25, 0.5, 0.9]],
	["boom_slam", 0.0, [0.03, 0.1, 0.25, 0.5, 1.0, 2.0, 5.0]],
	["boom_death", 0.0, [0.03, 0.12, 0.3, 0.7, 1.5, 4.0]],
	["boom_land", 0.0, [0.03, 0.15, 0.4, 1.0, 3.0]],
	["boom_flare", 0.0, [0.03, 0.12, 0.3, 0.8, 2.0]],
	["boom_rank", 0.0, [0.05, 0.2, 0.5, 1.0, 2.5]],
	["boom_rite", 0.0, [0.05, 0.2, 0.5, 1.0, 2.5]],
	["wave_howl", 0.0, [0.05, 0.2, 0.45]],
	["puff_blink", 0.0, [0.05, 0.25, 0.6]],
]


func _initialize() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--out="):
			out = a.substr(6)
		elif a.begins_with("--only="):
			only = a.substr(7).split(",")
	DirAccess.make_dir_recursive_absolute(out)
	load("res://scripts/progression.gd").save_path = "user://shots_combat_fx_save.json"
	load("res://scripts/hunt/hunt_director.gd").force_freeroam = true
	hfx_dyn = load("res://scripts/hunt/hunt_fx.gd")
	vk = load("res://scripts/vfx_kit.gd")
	has_new = HFx.new().has_method("explosion")
	main = load("res://scenes/main.tscn").instantiate()
	root.add_child(main)
	await process_frame
	main.start_game()
	main.time_of_day = 0.9
	var p = main.player
	for i in 60: await physics_frame
	main.hud.visible = false
	spot = p.global_position
	cam = Camera3D.new()
	cam.fov = 55.0
	main.add_child(cam)
	for s in SCENES:
		if not only.is_empty() and not s[0] in only:
			continue
		await _shoot(s[0], float(s[1]), s[2])
	quit()


func _reset() -> void:
	var p = main.player
	main.clear_slowmo()
	for e in main.enemies_root.get_children():
		main.enemies_root.remove_child(e)
		e.free()
	p.global_position = spot
	p.velocity = Vector3.ZERO
	p.facing = 0.0
	p.visual.rotation.y = 0.0
	p.cam_yaw = PI # behind Sol, looking where he faces
	p.cam_pitch = -0.25
	p.hp = p.max_hp
	p.invuln_t = 0.0
	p.shake = 0.0
	fwd = -p.camera.global_transform.basis.z
	fwd.y = 0.0
	fwd = fwd.normalized() if fwd.length() > 0.1 else Vector3.FORWARD


func _snap(name: String) -> void:
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png("%s/%s_g.png" % [out, name])
	var pc: Camera3D = main.player.camera
	cam.make_current()
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png("%s/%s_c.png" % [out, name])
	pc.make_current()


func _fire(scene: String, at: Vector3, secs: float) -> void:
	var p = main.player
	var aura := Color(0.9, 0.0, 0.12)
	match scene:
		"circle_slam":
			HFx.circle_telegraph(main, at, 4.5, secs, Color(1.0, 0.1, 0.05))
		"circle_howl":
			HFx.circle_telegraph(main, at, 6.0, secs, Color(1.0, 0.6, 0.1))
		"circle_swipe":
			HFx.circle_telegraph(main, at, 3.0, secs, Color(1.0, 0.2, 0.05))
		"line_dash":
			HFx.line_telegraph(main, at + fwd * 5.0, -fwd, 11.0, 2.6, secs, Color(1.0, 0.05, 0.15))
		"boom_slam":
			if has_new:
				hfx_dyn.explosion(main, at, 5.2, aura, "fire", 1.0)
			else:
				HFx.shockwave(main, at, 5.2, aura, 0.4)
				HFx.puff(main, at + Vector3(0, 0.3, 0), Color(0.35, 0.3, 0.28), 12, 0.25, 4.5)
		"boom_death":
			HFx.puff(main, at + Vector3(0, 1.5, 0), aura, 22, 0.3, 4.5)
			if has_new:
				hfx_dyn.explosion(main, at, 10.0, aura, "blood", 1.4)
			else:
				HFx.shockwave(main, at, 10.0, aura, 0.8)
		"boom_land":
			HFx.puff(main, at + Vector3(0, 0.3, 0), Color(0.3, 0.27, 0.25), 14, 0.3, 3.5)
			if has_new:
				hfx_dyn.explosion(main, at, 7.0, Color(0.55, 0.5, 0.45), "dust", 1.2)
			else:
				HFx.shockwave(main, at, 7.0, Color(0.55, 0.5, 0.45), 0.5)
		"boom_flare":
			main.fx.dawn_flare(at + Vector3(0, 0.0 if has_new else 0.0, 0), 4.5, 0.0)
		"boom_rank":
			vk.pillar_burst(main, at)
		"boom_rite":
			vk.rite_burst(main, at)
		"wave_howl":
			HFx.shockwave(main, at, 10.0, Color(1.0, 0.5, 0.08), 0.6)
		"puff_blink":
			HFx.puff(main, at + Vector3(0, 1.2, 0), aura, 14, 0.22, 2.5)


func _shoot(scene: String, secs: float, times: Array) -> void:
	var p = main.player
	_reset()
	for i in 20: await physics_frame
	fwd = -p.camera.global_transform.basis.z
	fwd.y = 0.0
	fwd = fwd.normalized() if fwd.length() > 0.1 else Vector3.FORWARD
	var at: Vector3 = spot + fwd * 6.0
	# the close-up: low, to the side, a few metres off the effect
	var side := fwd.cross(Vector3.UP).normalized()
	var big := scene in ["circle_howl", "boom_death", "wave_howl", "line_dash"]
	var d := 7.5 if big else 5.0
	cam.global_position = at - fwd * d * 0.85 + side * d * 0.35 + Vector3(0, 1.3 if not big else 3.2, 0)
	cam.look_at(at + Vector3(0, 0.6, 0), Vector3.UP)
	_fire(scene, at, secs if secs > 0.0 else 1.0)
	var t := 0.0
	for i in times.size():
		var target: float = times[i]
		while t < target - 0.001:
			main.clear_slowmo()
			p.shake = 0.0
			await physics_frame
			t += 1.0 / Engine.physics_ticks_per_second
		await _snap("%s_%d" % [scene, i])
		t += 1.0 / Engine.physics_ticks_per_second # the close-up took a frame
	# let it all clear before the next scene
	for i in 60 * 3: await physics_frame
