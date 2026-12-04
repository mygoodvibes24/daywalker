extends SceneTree


func _initialize() -> void:
	var m := (load("res://assets/characters/civilian/civilian_anim.scn") as PackedScene).instantiate() as Node3D
	root.add_child(m)
	var sk := m.get_node("Skeleton") as Skeleton3D
	print("skel xf ", sk.transform)
	for i in sk.get_bone_count():
		var n := sk.get_bone_name(i)
		if n.to_lower().contains("head") or n.to_lower().contains("neck") or n.to_lower().contains("spine") or n.to_lower().contains("hips"):
			print(i, " ", n, " ", sk.get_bone_global_rest(i).origin, " basis ", sk.get_bone_global_rest(i).basis.get_euler())
	var body := sk.get_node("Body") as MeshInstance3D
	print("aabb ", body.get_aabb(), " surfaces ", body.mesh.get_surface_count(), " mat ", body.mesh.surface_get_material(0), " override ", body.get_surface_override_material(0))
	var mat = body.mesh.surface_get_material(0)
	if mat is StandardMaterial3D:
		print("albedo ", mat.albedo_texture, " normal ", mat.normal_texture, " orm ", mat.orm_texture if mat is ORMMaterial3D else mat.roughness_texture, " rch ", mat.roughness_texture_channel, " mtex ", mat.metallic_texture)
	for c in m.find_children("*", "MeshInstance3D", true, false):
		print("mesh ", c.get_path())
	quit()
