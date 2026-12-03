extends SceneTree
## Screenshots of the Velvet Mile underground (the Vesper Line subway, the Sanguine club and its den),
## for comparing with concept art 03 and 09:
##   xvfb-run godot --rendering-method gl_compatibility --resolution 1280x720 -s res://tests/shots_velvet.gd -- --out=DIR

var out := "user://shots_velvet"

# name, Sol's spot, the way he faces (the camera sits behind him), camera pitch, night?
const SHOTS := [
	["01_station_street", Vector3(150.0, 0.1, -42.5), Vector3(0, 0, -1), -0.28],
	["02_station_stair", Vector3(150.0, -1.6, -53.0), Vector3(0, 0, -1), -0.3],
	["03_ticket_hall", Vector3(153.0, -4.2, -60.5), Vector3(-1, 0, -0.35), -0.12],
	["04_platform", Vector3(137.5, -4.2, -60.0), Vector3(-0.1, 0, 1), -0.1],
	["05_subway_car_outside", Vector3(133.5, -4.2, -47.0), Vector3(-1, 0, 0.45), -0.08],
	["06_subway_car_inside", Vector3(128.2, -4.2, -47.5), Vector3(0, 0, 1), -0.06],
	["07_club_entrance", Vector3(157.5, 0.1, -27.5), Vector3(1, 0, -0.3), -0.18],
	["08_club_lobby", Vector3(166.8, 0.1, -29.0), Vector3(1, 0, -0.5), -0.25],
	["09_dance_floor", Vector3(178.8, -4.2, -30.0), Vector3(1, 0, -0.1), -0.12],
	["10_dance_floor_bar", Vector3(184.0, -4.2, -24.0), Vector3(0.3, 0, -1), -0.1],
	["11_vip_stair", Vector3(190.0, -4.2, -24.5), Vector3(0.4, 0, 1), -0.25],
	["12_blood_den", Vector3(191.0, -7.0, -11.3), Vector3(-0.5, 0, 1), -0.1],
]


func _shot(name: String) -> void:
	await process_frame
	await process_frame
	await RenderingServer.frame_post_draw
	var img := root.get_texture().get_image()
	img.save_png(out + "/" + name + ".png")
	print("shot ", name)


func _initialize() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--out="):
			out = a.substr(6)
	DirAccess.make_dir_recursive_absolute(out)
	var HD = load("res://scripts/hunt/hunt_director.gd")
	HD.force_freeroam = true
	var main = load("res://scenes/main.tscn").instantiate()
	root.add_child(main)
	await process_frame
	await physics_frame
	main.start_game()
	main.time_of_day = 0.95
	main.spawn_timer = 99999.0
	for i in 30:
		await physics_frame
	var p = main.player
	p.max_hp = 1e9
	p.hp = 1e9
	main.hud.visible = false
	for s in SHOTS:
		var face: Vector3 = (s[2] as Vector3).normalized()
		p.global_position = s[1] + Vector3(0, 0.15, 0)
		p.velocity = Vector3.ZERO
		p.facing = atan2(face.x, face.z)
		p.visual.rotation.y = p.facing
		for i in 40:
			p.cam_yaw = atan2(-face.x, -face.z)
			p.cam_pitch = s[3]
			p.global_position = Vector3(s[1].x, p.global_position.y, s[1].z)
			for e in main.enemies_root.get_children():
				if e is CharacterBody3D and e.get("speed") != null:
					e.speed = 0.0
			await process_frame
		await _shot(s[0])
	quit()
