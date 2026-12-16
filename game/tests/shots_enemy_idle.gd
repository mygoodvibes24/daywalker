extends SceneTree
## ENEMY IDLES (smoother gameplay round): every street enemy type standing idle in front of Sol, at
## night, through Sol's own camera ("_g") and two close-ups (front "_c", three-quarter "_q"), at a few
## moments of the idle so the breathing, weight shifts and glances show.
##   xvfb-run godot --rendering-method gl_compatibility --resolution 1280x720 -s res://tests/shots_enemy_idle.gd -- --out=DIR [--only=vampire,civilian,wolf,courtier,pack_leader]

var out := "user://shots_enemy_idle"
var only: Array = []
var main
var cam: Camera3D
var spot := Vector3.ZERO

## [name, enemy kind (0 vampire, 1 Hollow), changed into the wolf, elite id ("" none)]
const TYPES := [
	["vampire", 0, false, ""],
	["civilian", 1, false, ""],
	["wolf", 1, true, ""],
	["courtier", 0, false, "courtier"],
	["pack_leader", 1, true, "pack_leader"],
	["fence", 1, false, "fence"],
]
const MOMENTS := [0.4, 2.2, 4.6]


func _initialize() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--out="):
			out = a.substr(6)
		elif a.begins_with("--only="):
			only = a.substr(7).split(",")
	DirAccess.make_dir_recursive_absolute(out)
	load("res://scripts/progression.gd").save_path = "user://shots_enemy_idle_save.json"
	load("res://scripts/hunt/hunt_director.gd").force_freeroam = true
	main = load("res://scenes/main.tscn").instantiate()
	root.add_child(main)
	await process_frame
	main.start_game()
	main.time_of_day = 0.9
	for i in 60: await physics_frame
	main.hud.visible = false
	spot = main.player.global_position
	cam = Camera3D.new()
	cam.fov = 40.0
	main.add_child(cam)
	for t in TYPES:
		if not only.is_empty() and not t[0] in only:
			continue
		await _shoot(t)
	quit()


func _shoot(t: Array) -> void:
	var p = main.player
	main.clear_slowmo()
	for e in main.enemies_root.get_children():
		main.enemies_root.remove_child(e)
		e.free()
	var day: bool = t[1] == 1 and not t[2]
	main.time_of_day = 0.5 if day else 0.9
	p.global_position = spot
	p.velocity = Vector3.ZERO
	p.facing = 0.0
	p.visual.rotation.y = 0.0
	p.cam_yaw = PI
	p.cam_pitch = -0.2
	p.invuln_t = 999.0
	var e = load("res://scripts/enemy.gd").new()
	e.main = main
	e.kind = t[1]
	e.position = spot + Vector3(0, 0.4, 3.6)
	main.enemies_root.add_child(e)
	if t[3] != "":
		var Cfg = load("res://scripts/hunt/hunt_config.gd")
		load("res://scripts/hunt/elite.gd").apply(e, Cfg.ELITES[t[3]], t[3])
	for i in 4: await physics_frame
	e.speed = 0.0
	e.attack_cd = 999.0
	e.special_cd = 999.0
	e.claw_cd = 999.0
	e.flip_cd = 999.0
	# a changed wolf: let the change finish
	var settle := 2.4 if t[2] else 0.6
	var waited := 0.0
	for k in MOMENTS.size():
		while waited < settle + MOMENTS[k]:
			main.clear_slowmo()
			main.time_of_day = 0.5 if day else 0.9
			p.invuln_t = 999.0
			p.hp = p.max_hp
			e.attack_cd = 999.0
			e.speed = 0.0 # (the change back to full stats)
			e.special_cd = 999.0
			main.attack_tokens.clear()
			await physics_frame
			waited += 1.0 / 60.0
			if absf(waited - settle) < 0.5 / 60.0 and e.global_position.distance_to(spot) < 3.0:
				e.global_position = spot + Vector3(0, 0.05, 3.6) # it pounced during the change: back to its mark
		await _snap(e, "%s_%d" % [t[0], k])


func _snap(e, name: String) -> void:
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png("%s/%s_g.png" % [out, name])
	var pc: Camera3D = main.player.camera
	var s: float = e.visual.scale.y if e.visual != null else 1.0
	var h: float = (2.2 if e.model_name == "werewolf" else 1.7) * s
	var f := Vector3(sin(e.visual.rotation.y), 0, cos(e.visual.rotation.y))
	var c: Vector3 = e.global_position + Vector3(0, h * 0.6, 0)
	cam.global_position = c + f * (3.0 * s) + Vector3(0, 0.15, 0)
	cam.look_at(c, Vector3.UP)
	cam.make_current()
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png("%s/%s_c.png" % [out, name])
	var side := f.rotated(Vector3.UP, 0.9)
	cam.global_position = c + side * (2.4 * s) + Vector3(0, 0.1, 0)
	cam.look_at(c, Vector3.UP)
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png("%s/%s_q.png" % [out, name])
	pc.make_current()
