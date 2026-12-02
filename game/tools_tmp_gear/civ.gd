extends SceneTree
func _init():
	var m = (load("res://assets/characters/civilian/civilian_anim.scn") as PackedScene).instantiate()
	var ap: AnimationPlayer = m.find_child("AnimationPlayer", true, false)
	var s := ""
	for n in ap.get_animation_list():
		s += "%s %.2f; " % [n, ap.get_animation(n).length]
	print("CLIPS ", s)
	var sk: Skeleton3D = m.find_children("*", "Skeleton3D", true, false)[0]
	print("SKEL ", m.get_path_to(sk), " bones ", sk.get_bone_count())
	var b := ""
	for i in sk.get_bone_count():
		b += sk.get_bone_name(i) + " "
	print("BONES ", b)
	for mi in m.find_children("*", "MeshInstance3D", true, false):
		print("MESH ", m.get_path_to(mi), " ", mi.get_aabb())
	print("HIPS ", sk.get_bone_global_rest(sk.find_bone("Hips")).origin, " HEAD ", sk.get_bone_global_rest(sk.find_bone("Head")).origin)
	quit()
