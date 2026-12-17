extends SceneTree
## SHRINE: close-ups of the Moon Shrine micro point of interest (micro_poi.gd "shrine"), at night.
##   xvfb-run godot [--rendering-method gl_compatibility] --resolution 1280x720 -s res://tests/shots_shrine.gd -- --out=DIR [--tag=NAME] [--mobile]
## --mobile switches Mobile mode's viewport values on (mip bias, mesh LOD threshold).

const MobileMode = preload("res://scripts/mobile_mode.gd")

var out := "user://shots_shrine"
var tag := "shrine"
var mobile := false
var cam: Camera3D


func _shot(name: String) -> void:
	for i in 4:
		await process_frame
	await RenderingServer.frame_post_draw
	var img := root.get_texture().get_image()
	img.save_png(out + "/" + tag + "_" + name + ".png")
	print("shot ", name)


func _initialize() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--out="):
			out = a.substr(6)
		elif a.begins_with("--tag="):
			tag = a.substr(6)
		elif a == "--mobile":
			mobile = true
	DirAccess.make_dir_recursive_absolute(out)
	if mobile:
		root.texture_mipmap_bias = MobileMode.MIP_BIAS
		root.mesh_lod_threshold = MobileMode.MESH_LOD_THRESHOLD
		root.scaling_3d_scale = 0.5
	await process_frame
	var stage := Node3D.new()
	root.add_child(stage)
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.03, 0.035, 0.05)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.3, 0.33, 0.45)
	env.ambient_light_energy = 0.5
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	if not mobile:
		env.glow_enabled = true
	var we := WorldEnvironment.new()
	we.environment = env
	stage.add_child(we)
	var moon := DirectionalLight3D.new()
	moon.rotation_degrees = Vector3(-40, 35, 0)
	moon.light_energy = 0.6
	moon.light_color = Color(0.7, 0.78, 1.0)
	moon.shadow_enabled = not mobile
	stage.add_child(moon)
	var ground := MeshInstance3D.new()
	var pm := PlaneMesh.new()
	pm.size = Vector2(30, 30)
	ground.mesh = pm
	var gm := StandardMaterial3D.new()
	gm.albedo_color = Color(0.12, 0.12, 0.13)
	gm.roughness = 0.6
	ground.material_override = gm
	stage.add_child(ground)
	var poi = load("res://scripts/hunt/micro_poi.gd").new() # loaded late: it names the Audio autoload
	poi.type = "shrine"
	poi.def = load("res://scripts/hunt/hunt_config.gd").MICRO_POIS["shrine"]
	stage.add_child(poi)
	cam = Camera3D.new()
	cam.fov = 60.0
	stage.add_child(cam)
	var views := {
		"front": [Vector3(0, 1.7, 2.6), Vector3(0, 0.9, 0)],
		"close": [Vector3(0.35, 1.35, 1.25), Vector3(0, 0.95, 0)],
		"side": [Vector3(2.2, 1.6, 1.2), Vector3(0, 0.8, 0)],
		"far": [Vector3(1.5, 2.0, 6.0), Vector3(0, 1.0, 0)],
		"low": [Vector3(-0.6, 0.6, 1.6), Vector3(0, 0.5, 0)],
	}
	for v in views:
		cam.position = views[v][0]
		cam.look_at(views[v][1])
		await _shot(v)
	poi.marker.visible = false
	cam.position = views["close"][0]
	cam.look_at(views["close"][1])
	await _shot("close_nolabel")
	poi._light_candle() # what [E] does: the fresh candle takes a flame
	await create_timer(0.8).timeout
	await _shot("close_lit")
	quit()
