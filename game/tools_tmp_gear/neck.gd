extends SceneTree
func _initialize():
	var m = (load("res://assets/characters/sol/sol_modular.scn") as PackedScene).instantiate()
	root.add_child(m)
	var sk: Skeleton3D = m.get_node("Skeleton3D")
	var nl = load("res://scripts/sol_neck_limit.gd").new()
	sk.add_child(nl)
	nl.record = true
	var ap: AnimationPlayer = m.get_node("AnimationPlayer")
	for clip in ["crouch_idle", "idle_look", "idle", "combo2"]:
		var L := ap.get_animation(clip).length
		for k in 8:
			ap.play(clip)
			ap.seek(L * k / 8.0, true)
			ap.pause()
			await physics_frame
			await process_frame
			var hb := sk.find_bone("Head")
			var nb := sk.find_bone("neck")
			print("%s %d raw %.0f clamped t %.0f s %.0f  neckrot %s headrot %s active %s" % [clip, k, nl.raw_max_twist, nl.last_max_twist, nl.last_max_swing,
				sk.get_bone_pose_rotation(nb).get_euler() * 57.3, sk.get_bone_pose_rotation(hb).get_euler() * 57.3, nl.active])
			nl.raw_max_twist = 0.0
	quit()
