extends SceneTree
## ENEMY STRIDE 2: a real pack fight at the start plaza with nothing turned off: how many ticks a body
## that wants to move (move_v > 1 m/s) is held still by its avoidance (safe velocity ~0).
##   godot --headless --fixed-fps 60 -s res://tests/tmp/wolf_nav.gd -- --hz=60
var main
var hz := 60
func _initialize() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--hz="): hz = int(a.substr(5))
	load("res://scripts/settings.gd").test_physics_hz = hz
	Engine.physics_ticks_per_second = hz
	load("res://scripts/progression.gd").save_path = "user://wolfnav_%d.json" % hz
	load("res://scripts/hunt/hunt_director.gd").force_freeroam = true
	main = load("res://scenes/main.tscn").instantiate()
	root.add_child(main)
	await process_frame
	main.start_game()
	for i in 20: await physics_frame
	var home := Vector3(0, 0.0, 11.0)
	# [name, kinds, from m, Sol's movement: 0 stands, 1 runs back and forth, 2 stands with two enemies' turns taken elsewhere]
	for cfg in [["wolf, Sol running", [1], 14.0, 1], ["pack, Sol running", [1, 0, 0, 1], 12.0, 1], ["vampires, Sol running", [0, 0, 0, 0], 12.0, 1],
			["wolf wakes 4 m off, turns taken", [1], 4.0, 2], ["vampire wakes 4 m off, turns taken", [0], 4.0, 2], ["3 wolves wake 4 m off", [1, 1, 1, 1], 4.0, 0]]:
		for ang in [0.6, 5.4]:
			seed(7)
			await go(cfg[0], cfg[1], cfg[2], home, ang, cfg[3])
	quit(0)

func go(name: String, kinds: Array, far: float, home: Vector3, ang: float, mode := 0) -> void:
	for e in main.enemies_root.get_children():
		main.enemies_root.remove_child(e); e.free()
	main.attack_tokens.clear()
	var p = main.player
	p.global_position = home
	p.velocity = Vector3.ZERO
	var es := []
	for i in kinds.size():
		var e = load("res://scripts/enemy.gd").new()
		e.main = main; e.kind = kinds[i]
		e.max_hp = 1e6
		var a := ang + (i - (kinds.size() - 1) * 0.5) * 0.25
		e.position = home + Vector3(sin(a), 0, cos(a)) * far + Vector3(0, 0.3, 0)
		main.enemies_root.add_child(e)
		es.append(e)
	var takers := []
	if mode == 2:
		for k in 2:
			var t = load("res://scripts/enemy.gd").new()
			t.main = main; t.position = home + Vector3(30.0 - 60.0 * k, 0.3, 0)
			main.enemies_root.add_child(t)
			t.set_physics_process(false)
			takers.append(t)
	var want := 0
	var held := 0
	var longest := 0
	var asked := 0.0
	var got := 0.0
	var zero := 0
	var runl := {}
	var last := {}
	var near := []
	var reach := -1.0
	for i in 12 * hz:
		main.clear_slowmo()
		main.time_of_day = 0.9
		p.invuln_t = 99.0; p.hp = p.max_hp
		if mode == 1: # runs 4 m/s along x, turning every 1.5 s
			var ph := fmod(float(i) / hz, 3.0)
			p.global_position = home + Vector3((ph if ph < 1.5 else 3.0 - ph) * 5.0 - 3.75, 0.05, 0)
			p.velocity = Vector3.ZERO
		if mode == 2:
			main.attack_tokens.clear()
			for k in takers: main.attack_tokens[k] = true
		await physics_frame
		for e in es:
			if not is_instance_valid(e) or e.dead: continue
			var moved: float = e.global_position.distance_to(last.get(e, e.global_position)) * hz
			last[e] = e.global_position
			if e.move_v.length() > 1.0 and e.special == "":
				want += 1
				asked += e.move_v.length() / hz
				got += moved / hz
				if Vector2(e.velocity.x, e.velocity.z).length() < 0.05: zero += 1
				if moved < 0.15 * e.move_v.length() and not e.is_on_wall():
					held += 1
					runl[e] = int(runl.get(e, 0)) + 1
					longest = maxi(longest, runl[e])
				else: runl[e] = 0
			else: runl[e] = 0
		var d: float = es[0].global_position.distance_to(p.global_position)
		if reach < 0.0 and d < es[0].attack_range + 0.6: reach = float(i) / hz
		if i % (hz * 2) == 0: near.append(snappedf(d, 0.1))
	print("RES %d Hz %-28s ang %.1f  first body: dist each 2 s %s reached at %.2f s | wants to move %d ticks, held still %d (%.0f%%), longest %.2f s, steered to 0: %d, covered %.0f of %.0f m" % [hz, name, ang, near, reach, want, held, 100.0 * held / maxi(want, 1), float(longest) / hz, zero, got, asked])
