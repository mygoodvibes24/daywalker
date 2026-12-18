extends SceneTree
## stance-foot backward speed per locomotion clip at 1x (both samples low and slow-vertical), 120 Hz sampling
func _initialize() -> void:
	for which in ["vampire", "civilian", "werewolf", "marcus", "abomination"]:
		var m := (load("res://assets/characters/%s/%s_anim.scn" % [which, which]) as PackedScene).instantiate() as Node3D
		root.add_child(m)
		var ap := m.get_node("AnimationPlayer") as AnimationPlayer
		var sk := m.get_node("Skeleton") as Skeleton3D
		ap.callback_mode_process = AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_MANUAL
		if OS.get_environment("NOFIX") == "":
			load("res://scripts/stride.gd").fix_loop_seams(ap)
		var feet := [sk.find_bone("LeftFoot"), sk.find_bone("RightFoot")]
		for clip in ["run", "sprint"]:
			var a := ap.get_animation(clip)
			ap.play(clip, 0.0)
			var pts := []
			var n := int(a.length * 120.0)
			for i in n + 1:
				ap.seek(minf(i / 120.0, a.length), true)
				ap.advance(0.0)
				sk.force_update_all_bone_transforms()
				pts.append([sk.get_bone_global_pose(feet[0]).origin, sk.get_bone_global_pose(feet[1]).origin])
			for H in [0.06, 0.12]:
				var lo := [INF, INF]
				for r in pts:
					for k in 2: lo[k] = minf(lo[k], r[k].y)
				var dist := 0.0
				var tt := 0.0
				var side := 0.0
				for i in range(1, pts.size()):
					for k in 2:
						var p0: Vector3 = pts[i - 1][k]
						var p1: Vector3 = pts[i][k]
						if p1.y - lo[k] < H and p0.y - lo[k] < H and absf(p1.y - p0.y) * 120.0 < 0.6:
							dist += p0.z - p1.z
							side += p1.x - p0.x
							tt += 1.0 / 120.0
				print("PACE %-9s %-7s H %.2f stance %.3f s of %.3f  backward %.2f m/s  side %.2f m/s" % [which, clip, H, tt, a.length, dist / maxf(tt, 0.001), side / maxf(tt, 0.001)])
		m.queue_free()
	quit()
