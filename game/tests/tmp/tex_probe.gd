extends SceneTree
func _initialize() -> void:
	var paths := ["res://assets/characters/sol/sol_sword_silver.scn","res://assets/characters/sol/sol_sword_sabre.scn","res://assets/characters/sol/sol_sword_cleaver.scn","res://assets/characters/sol/sol_sword_rapier.scn"]
	paths.append_array(load("res://scripts/items/weapon_forge.gd").MODELS.values())
	for p in paths:
		var t := Time.get_ticks_usec()
		var ps: PackedScene = load(p)
		var lt := (Time.get_ticks_usec() - t) / 1000.0
		var n = ps.instantiate()
		var texs := {}
		var tris := 0
		for mi in n.find_children("*", "MeshInstance3D", true, false):
			var m: Mesh = mi.mesh
			for s in m.get_surface_count():
				tris += m.surface_get_array_index_len(s) / 3
				var mat = m.surface_get_material(s)
				if mat is BaseMaterial3D:
					for tp in ["albedo_texture", "normal_texture", "orm_texture", "roughness_texture", "metallic_texture"]:
						var tx = mat.get(tp)
						if tx != null: texs[tx.resource_path] = "%dx%d" % [tx.get_width(), tx.get_height()]
		print("TEX %s load %.1f ms tris %d %s" % [p.get_file(), lt, tris, str(texs)])
		n.free()
	quit(0)
