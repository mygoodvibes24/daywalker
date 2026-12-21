extends "res://tests/slide_checks.gd"
## the slide scenes with the navigation agent left on, traced
func _fresh(kind: int, pos: Vector3, hold := Callable()):
	var e = await _spawn(kind, pos, false)
	if kind == 1 and not main.is_day():
		var sp := 0.0
		for i in 120:
			if e.speed > 0.0:
				sp = e.speed
			e.speed = 0.0
			if hold.is_valid():
				hold.call(i)
			await tree.physics_frame
		e.speed = sp
		e.global_position = pos
	e.special_cd = 99.0
	e.claw_cd = 99.0
	e.flip_cd = 99.0
	print("  fresh kind %d pos asked %s got %s avoid %s" % [kind, pos, e.global_position, e.agent.avoidance_enabled])
	var st := {"n": 0, "z": 0, "last": Vector3.ZERO}
	e.agent.velocity_computed.connect(func(v):
		st.n += 1
		st.last = v
		if v.length() < 0.05 and e.move_v.length() > 1.0: st.z += 1)
	_trace(e, st)
	return e
func _trace(e, st) -> void:
	for i in 40:
		if not is_instance_valid(e): return
		print("    t%d pos %s mv %s safe %s avoid_frames %d cb %d zero %d %s nxt %s path0 %s floor %s" % [i, e.global_position.snapped(Vector3.ONE*0.01), e.move_v.snapped(Vector3.ONE*0.01), st.last.snapped(Vector3.ONE*0.01), e.avoid_frames, st.n, st.z, e.anim_state, e.agent.get_next_path_position().snapped(Vector3.ONE*0.01), Array(e.agent.get_current_navigation_path()).slice(0,2), e.is_on_floor()])
		for k in 10: await tree.physics_frame
