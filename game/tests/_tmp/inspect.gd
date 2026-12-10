extends SceneTree
func _initialize() -> void:
	for p in ["res://assets/characters/sol/sol_modular.scn","res://assets/characters/nia/nia.scn","res://assets/characters/civilian/civilian_anim.scn","res://assets/characters/vampire/vampire_anim.scn","res://assets/characters/marcus/marcus_anim.scn","res://assets/characters/werewolf/werewolf_anim.scn"]:
		var s = load(p).instantiate()
		print("=== ", p)
		for mi in s.find_children("*", "MeshInstance3D", true, false):
			var m: Mesh = mi.mesh
			var bs := []
			if m is ArrayMesh:
				for i in m.get_blend_shape_count(): bs.append(m.get_blend_shape_name(i))
			print(" MI ", s.get_path_to(mi), " surf=", m.get_surface_count(), " blend=", bs, " skel=", mi.skeleton, " aabb=", m.get_aabb())
			for i in m.get_surface_count():
				var mat = mi.get_active_material(i)
				print("   mat", i, " ", mat, " ", (mat.resource_path if mat else ""), " ", (mat.get_class() if mat else ""))
		for sk in s.find_children("*", "Skeleton3D", true, false):
			var names := []
			for i in sk.get_bone_count():
				var n: String = sk.get_bone_name(i)
				var l := n.to_lower()
				if "head" in l or "jaw" in l or "eye" in l or "lid" in l or "neck" in l or "mouth" in l or "chin" in l or "lip" in l or "brow" in l: names.append("%d:%s" % [i, n])
			print(" SK ", s.get_path_to(sk), " bones=", sk.get_bone_count(), " face=", names)
		s.free()
	quit()
