extends SceneTree
## PHONE FPS 4: the Mobile mode draw-call budget, rendered (GL Compatibility, as the phones run it).
## A free-roam night street, six enemies round Sol, the HUD up, the world paused so every run draws
## the same frame; then the mean draw calls (3D + HUD) over 60 frames against the budget.
## Before this round that frame was ~260 draw calls (HUD ~137 of them); now ~135.
##   xvfb-run -a -s "-screen 0 1280x720x24" godot --rendering-driver opengl3
##     --rendering-method gl_compatibility --resolution 1266x585 -s res://tests/phone_draw_budget.gd
## Exit code 0 = within budget. Prints "BUDGET: ok"/"BUDGET: FAIL" lines.

const BUDGET_TOTAL := 175.0
const BUDGET_HUD := 70.0


func _initialize() -> void:
	if DisplayServer.get_name() == "headless":
		print("BUDGET: needs a rendered run (drop --headless)")
		quit(2)
		return
	load("res://scripts/progression.gd").save_path = "user://phone_budget_save.json"
	load("res://scripts/hunt/hunt_director.gd").force_freeroam = true
	load("res://scripts/settings.gd").uncapped = true
	load("res://scripts/prewarm.gd").force_phone = true
	await process_frame
	var st = root.get_node_or_null("Settings")
	st.set_value("mobile_mode", true)
	var main = load("res://scenes/main.tscn").instantiate()
	root.add_child(main)
	await process_frame
	main.start_game()
	main.time_of_day = 0.9
	main.night_count = 2
	main.spawn_timer = 99999.0
	var p = main.player
	p.max_hp = 1e9
	p.hp = 1e9
	for e in main.enemies_root.get_children():
		e.queue_free()
	for i in 200: await physics_frame
	for i in 6:
		var a := TAU * float(i) / 6.0 + 0.3
		var e = load("res://scripts/enemy.gd").new()
		e.main = main
		e.kind = i % 2
		e.position = main.safe_ground(p.global_position + Vector3(cos(a), 0, sin(a)) * 4.0) + Vector3(0, 0.3, 0)
		main.enemies_root.add_child(e)
	for i in 120: await physics_frame
	paused = true
	var total := await _draws(60)
	var layers := []
	for c in root.find_children("*", "CanvasLayer", true, false):
		if c.visible:
			layers.append(c)
			c.visible = false
	var no2d := await _draws(20)
	for c in layers:
		c.visible = true
	var hud := total - no2d
	var ok := total <= BUDGET_TOTAL and hud <= BUDGET_HUD
	print("BUDGET: %s  Mobile mode night street, 6 enemies: %.1f draw calls (budget %.0f), HUD %.1f (budget %.0f), 3D %.1f" % [
		"ok" if ok else "FAIL", total, BUDGET_TOTAL, hud, BUDGET_HUD, no2d])
	st.set_value("mobile_mode", false)
	quit(0 if ok else 1)


func _draws(n: int) -> float:
	for i in 3:
		await process_frame
	var d := 0.0
	for i in n:
		await process_frame
		d += RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME)
	return d / n
