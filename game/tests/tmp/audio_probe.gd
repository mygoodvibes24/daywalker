extends SceneTree
func _initialize() -> void:
	var A = root.get_node("Audio")
	await process_frame
	A.unlocked = true
	var s: AudioStream = A._pick("sword_hit"); print("AUDIOP ", s.resource_path)
	var n := 50
	var t := Time.get_ticks_usec()
	for i in n: var pb = s.instantiate_playback()
	print("AUDIOP instantiate_playback %.3f ms each" % ((Time.get_ticks_usec() - t) / 1000.0 / n))
	var p := AudioStreamPlayer3D.new()
	root.add_child(p)
	p.stream = s
	t = Time.get_ticks_usec()
	for i in n: p.play()
	print("AUDIOP play() %.3f ms each" % ((Time.get_ticks_usec() - t) / 1000.0 / n))
	t = Time.get_ticks_usec()
	for i in n:
		p.stream = A._pick("flesh_hit") if i % 2 == 0 else s
	print("AUDIOP set stream %.3f ms each" % ((Time.get_ticks_usec() - t) / 1000.0 / n))
	t = Time.get_ticks_usec()
	for i in n: p.global_position = Vector3(i, 0, 0)
	print("AUDIOP set pos %.3f ms each" % ((Time.get_ticks_usec() - t) / 1000.0 / n))
	var q := AudioStreamPlayer.new()
	root.add_child(q)
	q.stream = s
	t = Time.get_ticks_usec()
	for i in n: q.play()
	print("AUDIOP 2D play() %.3f ms each" % ((Time.get_ticks_usec() - t) / 1000.0 / n))
	print("AUDIOP class ", s.get_class())
	quit(0)
