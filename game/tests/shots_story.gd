extends SceneTree
## Frame sequences of the campaign's staged scenes (story/story_scenes.gd) in a real Hunt.
##   xvfb-run godot --rendering-method gl_compatibility --resolution 1280x720 -s res://tests/shots_story.gd -- --out=DIR [--scene=cold_open|aftermath|dusk] [--times=1,3,...]

var out := "user://shots_story"
var which := "cold_open"
var times := []
const DEFAULT_TIMES := {
	"cold_open": [2.0, 5.0, 8.0, 10.5, 12.2, 14.4, 16.4, 17.9, 19.0, 20.4, 22.7, 25.0, 27.0],
	"aftermath": [0.8, 2.0, 3.0, 4.2, 5.2, 6.0, 7.2, 8.6, 10.2, 11.4],
	"dusk": [1.2, 3.2, 6.0, 8.0, 10.0, 12.0, 14.0, 16.0],
}


func _initialize() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--out="):
			out = a.substr(6)
		elif a.begins_with("--scene="):
			which = a.substr(8)
		elif a.begins_with("--times="):
			for x in a.substr(8).split(","):
				times.append(float(x))
	if times.is_empty():
		times = DEFAULT_TIMES.get(which, [1.0])
	DirAccess.make_dir_recursive_absolute(out)
	var Meta = load("res://scripts/hunt/hunt_meta.gd")
	Meta.path = "user://shots_story_meta.json"
	Meta.reset_meta()
	var Story = load("res://scripts/hunt/hunt_story.gd")
	var Campaign = load("res://scripts/story/campaign.gd")
	Campaign.memory_only = true
	Campaign.force_act = 1
	Story.force_story = 1
	load("res://scripts/cutscene/cutscene.gd").max_step = 1.0 / 30.0
	Story.force_intro = which == "cold_open"
	Story.never_intro = which != "cold_open"
	load("res://scripts/main.gd").started_once = true
	var HD = load("res://scripts/hunt/hunt_director.gd")
	HD.force_freeroam = false
	var m = load("res://scenes/main.tscn").instantiate()
	root.add_child(m)
	for i in 30: await process_frame
	var h = m.hunt
	if which != "cold_open":
		if h.deploy != null and h.deploy.playing:
			h.deploy.finish()
		for i in 20: await process_frame
		m.time_of_day = 0.92
		var p = m.player
		if which == "aftermath":
			h.state = "victory"
			h.story.play_scene("aftermath", p.global_position + Vector3(0, 0, 3.0), func(_s): pass)
		else:
			h.story.play_scene("dusk", Vector3.ZERO, func(_s): pass)
		for i in 3: await process_frame
	var sc = h.story.scene
	if sc == null:
		print("no scene")
		quit(1)
		return
	var cs = sc.cs
	load("res://scripts/settings.gd").subtitles = true # the captures show the subtitles
	var dlg = root.get_node("Dialogue")
	for id in dlg.lines: # the software renderer runs far slower than real time: keep each line up
		if String(id).begins_with("story_"):
			dlg.lines[id]["duration"] = float(dlg.lines[id].duration) * 8.0
	for tt in times:
		while cs.playing and cs.t < tt:
			await process_frame
		await RenderingServer.frame_post_draw
		var name := "%s_%05.1f_b%d" % [which, cs.t, sc.beat]
		root.get_texture().get_image().save_png(out + "/" + name + ".png")
		var dl = root.get_node("Dialogue")
		print("shot ", name, "  sub: ", dl.subtitle_text(), " | cur ", dl.current.get("id", ""), " on ", dl.subtitles_on(), " unl ", root.get_node("Audio").unlocked, " floor ", m.player.is_on_floor(), " air ", m.player.mod_anim.air if m.player.mod_anim != null else -1.0)
	quit()
