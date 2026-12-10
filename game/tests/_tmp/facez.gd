extends SceneTree
func _initialize() -> void:
	var rigs := {"sol": ["res://assets/characters/sol/sol_modular.scn", "HeadMesh", [Vector2(-0.0316, 1.7512), Vector2(0.0372, 1.7512), Vector2(0.0032, 1.6832), Vector2(0.0032, 1.630)]],
		"nia": ["res://assets/characters/nia/nia.scn", "Body", [Vector2(-0.029, 1.520), Vector2(0.0346, 1.522), Vector2(0.0026, 1.458), Vector2(0.0026, 1.432)]],
		"civilian": ["res://assets/characters/civilian/civilian_anim.scn", "Body", [Vector2(-0.0346, 1.6528), Vector2(0.0334, 1.6548), Vector2(0.0003, 1.586), Vector2(0.0003, 1.526)]],
		"vampire": ["res://assets/characters/vampire/vampire_anim.scn", "Body", [Vector2(-0.027, 1.702), Vector2(0.0295, 1.704), Vector2(0.0027, 1.63), Vector2(0.0027, 1.576)]],
		"marcus": ["res://assets/characters/marcus/marcus_anim.scn", "Body", [Vector2(-0.0312, 1.7445), Vector2(0.0336, 1.7454), Vector2(0.0032, 1.6817), Vector2(0.0032, 1.644)]]}
	for k in rigs:
		var s: Node3D = load(rigs[k][0]).instantiate()
		var mi := s.find_child(rigs[k][1], true, false) as MeshInstance3D
		var v: PackedVector3Array = mi.mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
		var res := []
		for q in rigs[k][2]:
			var best := Vector3(0, 0, -INF)
			var bd := INF
			for p in v:
				if p.z < 0.0: continue
				var d := Vector2(p.x - q.x, p.y - q.y).length() - p.z * 0.05
				if d < bd: bd = d; best = p
			res.append([best, snappedf(bd, 0.0001)])
		var sks := s.find_children("*", "Skeleton3D", true, false)
		var sk: Skeleton3D = sks[0] if sks.size() > 0 else null
		var hb := ""
		if sk:
			var b := sk.find_bone("Head")
			hb = str(sk.get_bone_global_rest(b).origin)
		print("Z ", k, " ", res, " head_rest=", hb, " gx=", mi.global_transform if mi.is_inside_tree() else mi.transform, " aabb=", mi.mesh.get_aabb())
		s.free()
	quit()
