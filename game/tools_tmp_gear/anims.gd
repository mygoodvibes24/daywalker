extends SceneTree
func _init():
	var m = (load("res://assets/characters/sol/sol_modular.scn") as PackedScene).instantiate()
	var ap: AnimationPlayer = m.get_node("AnimationPlayer")
	var s := ""
	for n in ap.get_animation_list():
		s += "%s %.2f; " % [n, ap.get_animation(n).length]
	print(s)
	var sk: Skeleton3D = m.get_node("Skeleton3D")
	for c in sk.get_children():
		print("SKCHILD ", c.name, " ", c.get_class(), " ", c.get("bone_name"))
		for d in c.get_children():
			print("   ", d.name, " ", d.get_class())
	for c in m.get_children():
		print("CHILD ", c.name, " ", c.get_class())
	quit()
