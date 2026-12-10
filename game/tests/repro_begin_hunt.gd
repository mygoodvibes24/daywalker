extends SceneTree
## Repro: lair -> Begin the Hunt (with cutscene) -> real main.tscn load -> run a while.
func _initialize() -> void:
	_run()
func _run() -> void:
	change_scene_to_file("res://scenes/lair.tscn")
	for i in 120: await process_frame
	var hub = current_scene
	print("REPRO lair=", hub.name)
	hub.begin_hunt()
	var t := 0
	while is_instance_valid(hub) and current_scene == hub and t < 6000:
		await process_frame
		t += 1
	while not (current_scene and current_scene.name != "Lair") and t < 6000:
		await process_frame
		t += 1
	print("REPRO scene changed after ", t, " frames -> ", current_scene)
	for i in 900:
		await process_frame
		if i % 150 == 0: print("REPRO main frame ", i, " scene=", current_scene)
	print("REPRO DONE")
	quit()
