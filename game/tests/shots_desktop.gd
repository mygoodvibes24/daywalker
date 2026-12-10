extends SceneTree
## Group M (desktop look): the reference frames for the Forward+ look, the sparkle and the Descent.
## Night street, the cathedral plaza, Sol close on a dark street, and the rooftop Descent's first
## frames. Each still view is shot twice, the second with the camera turned by about half a pixel:
## tools-side, the difference between the pair measures shimmer (specular aliasing) on the wet
## stone at a distance.
##   Forward+ (native):  xvfb-run godot --rendering-driver vulkan --fixed-fps 30 --resolution 1280x720 -s res://tests/shots_desktop.gd -- --out=DIR [--tier=high] [--only=a,b]
##   Web look:           xvfb-run godot --rendering-method gl_compatibility --fixed-fps 30 ... (same)

var out := "user://shots_desktop"
var only: Array = []
var main
var p
var settle := 40


func _initialize() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--out="):
			out = a.substr(6)
		elif a.begins_with("--only="):
			only = a.substr(7).split(",")
		elif a.begins_with("--settle="):
			settle = int(a.substr(9))
	DirAccess.make_dir_recursive_absolute(out)
	load("res://scripts/progression.gd").save_path = "user://shots_desktop_save.json"
	load("res://scripts/hunt/hunt_director.gd").force_freeroam = true
	main = load("res://scenes/main.tscn").instantiate()
	root.add_child(main)
	await process_frame
	main.start_game()
	main.time_of_day = 0.9
	main.spawn_timer = 99999.0
	p = main.player
	p.auto_sheathe = false
	p.max_hp = 1e9
	p.hp = 1e9
	print("renderer: ", RenderingServer.get_video_adapter_name(), " / ", ProjectSettings.get_setting_with_override("rendering/renderer/rendering_method"), " tier ", root.get_node("Settings").tier)
	for i in 10: await physics_frame
	main.hud.visible = false
	for s in ["descent", "street", "plaza", "sol"]:
		if only.is_empty() or s in only:
			await call(s)
	quit()


func _wait(n: int) -> void:
	for i in n:
		main.clear_slowmo()
		await process_frame


func _shot(name: String) -> void:
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png("%s/%s.png" % [out, name])
	print("shot ", name)


func _clear() -> void:
	for e in main.enemies_root.get_children():
		main.enemies_root.remove_child(e)
		e.free()


func _place(pos: Vector3, yaw: float, pitch := -0.08) -> void:
	p.global_position = pos
	p.velocity = Vector3.ZERO
	p.facing = yaw
	p.visual.rotation.y = yaw
	p.cam_yaw = yaw + PI
	p.cam_pitch = pitch


## A still view and its half-pixel twin (the shimmer pair).
func _pair(name: String) -> void:
	await _wait(settle)
	await _shot(name)
	p.cam_yaw += 0.0005
	await _wait(14)
	await _shot(name + "_shift")


## The Descent from the rooftop deployment point: the first image of every Hunt (V9).
func descent() -> void:
	var Cfg = load("res://scripts/hunt/hunt_config.gd")
	var Terrain = load("res://scripts/map/terrain.gd")
	var pt = null
	for d in Cfg.DEPLOY_POINTS:
		if d.type == "rooftop":
			pt = Terrain.grounded(d)
			break
	if pt == null:
		print("no rooftop point")
		return
	var dep = load("res://scripts/hunt/deploy.gd").new()
	dep.main = main
	main.add_child(dep)
	dep.play(pt, {})
	await _shot("descent_0")
	await _wait(6)
	await _shot("descent_1")
	await _wait(24)
	await _shot("descent_2")
	await _wait(60)
	dep.finish()
	await _wait(4)


func street() -> void:
	_clear()
	# down a long east-west street of the quarter, wet stone and cars into the distance
	_place(Vector3(-30.0, 0.3, 20.0), -PI * 0.5, -0.05)
	await _pair("street")


func plaza() -> void:
	_clear()
	_place(Vector3(0.0, 0.3, 13.0), PI, -0.06)
	await _pair("plaza")


## Sol close, square to the camera, on a dark stretch: does he read without looking torch-lit?
func sol() -> void:
	_clear()
	_place(Vector3(-34.0, 0.3, 21.5), PI * 0.5, -0.1)
	await _wait(settle)
	p.cam_yaw = p.facing + PI * 0.7 # three-quarter front, the street behind him
	await _wait(20)
	await _shot("sol_night")
