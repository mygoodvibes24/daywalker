extends SceneTree
## Dev: graphics + static memory in the lair and in the Hunt (iPhone budget work).
func _initialize() -> void:
	_run()
func _mem(tag: String) -> void:
	print("MEM %s tex %.0f MB, buffers %.0f MB, video %.0f MB, static %.0f MB" % [tag,
		Performance.get_monitor(Performance.RENDER_TEXTURE_MEM_USED) / 1048576.0,
		Performance.get_monitor(Performance.RENDER_BUFFER_MEM_USED) / 1048576.0,
		Performance.get_monitor(Performance.RENDER_VIDEO_MEM_USED) / 1048576.0,
		Performance.get_monitor(Performance.MEMORY_STATIC) / 1048576.0])
func _run() -> void:
	load("res://scripts/settings.gd").set_tier_values(1) # phones' Low
	change_scene_to_file("res://scenes/lair.tscn")
	for i in 200: await process_frame
	_mem("lair")
	load("res://scripts/hunt/hunt_director.gd").requested = true
	load("res://scripts/main.gd").started_once = true
	change_scene_to_file("res://scenes/main.tscn")
	for i in 400: await process_frame
	_mem("hunt")
	for i in 600: await process_frame
	_mem("hunt+10s")
	quit()
