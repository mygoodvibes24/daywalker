extends SceneTree
## Frame sequence of the Begin the Hunt cutscene (cutscene/hunt_cutscene.gd), in the lair.
##   xvfb-run godot --rendering-method gl_compatibility --resolution 1280x720 -s res://tests/shots_cutscene.gd -- --out=DIR [--times=1,3,...]

var out := "user://shots_cutscene"
var times := [1.5, 3.8, 6.0, 7.2, 8.9, 10.9, 11.6, 12.1, 13.5, 15.8, 17.0, 18.8, 20.5, 21.8, 23.5, 25.0, 26.4, 27.6]


func _initialize() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--out="):
			out = a.substr(6)
		elif a.begins_with("--times="):
			times = []
			for x in a.substr(8).split(","):
				times.append(float(x))
	DirAccess.make_dir_recursive_absolute(out)
	var Meta = load("res://scripts/hunt/hunt_meta.gd")
	Meta.path = "user://shots_cutscene_meta.json"
	Meta.reset_meta()
	load("res://scripts/cutscene/hunt_cutscene.gd").force = 1
	var lair = load("res://scenes/lair.tscn").instantiate()
	root.add_child(lair)
	for i in 90: await process_frame
	lair.begin_hunt()
	var cs = lair.cutscene.cs
	for tt in times:
		while cs.playing and cs.t < tt:
			await process_frame
		await RenderingServer.frame_post_draw
		var name := "cs_%05.1f_b%d" % [cs.t, lair.cutscene.beat]
		root.get_texture().get_image().save_png(out + "/" + name + ".png")
		print("shot ", name)
	quit()
