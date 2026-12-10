extends SceneTree
func _initialize() -> void:
	var rigs := {"sol": "res://assets/characters/sol/sol_modular.scn", "nia": "res://assets/characters/nia/nia.scn",
		"civilian": "res://assets/characters/civilian/civilian_anim.scn", "vampire": "res://assets/characters/vampire/vampire_anim.scn",
		"marcus": "res://assets/characters/marcus/marcus_anim.scn"}
	for k in rigs:
		var s: Node3D = load(rigs[k]).instantiate()
		for nm in ["HeadMesh", "Body"]:
			var mi := s.find_child(nm, true, false) as MeshInstance3D
			if mi == null: continue
			var m = mi.mesh.surface_get_material(0)
			print("== ", k, " ", nm, " verts=", mi.mesh.surface_get_array_len(0), " fmt=", mi.mesh.surface_get_format(0), " xf=", mi.transform.origin, " parent=", mi.get_parent().name)
			for p in m.get_property_list():
				if p.usage & PROPERTY_USAGE_STORAGE == 0: continue
				var v = m.get(p.name)
				var d = ClassDB.class_get_property_default_value("StandardMaterial3D", p.name)
				if v != d: print("   ", p.name, " = ", v)
		s.free()
	quit()
