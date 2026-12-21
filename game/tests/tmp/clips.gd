extends SceneTree
func _initialize() -> void:
	var B = load("res://scripts/hunt/bosses/boss_base.gd")
	for n in B.ANIM_PATHS:
		var i = B._model_scene(n).instantiate()
		var ap = i.get_node("AnimationPlayer")
		var o := []
		for c in ap.get_animation_list(): o.append("%s %.2f%s" % [c, ap.get_animation(c).length, "L" if ap.get_animation(c).loop_mode else ""])
		var l = B._boss_lib(n)
		if l: 
			for c in l.get_animation_list(): o.append("boss/%s %.2f" % [c, l.get_animation(c).length])
		print("CL ", n, " ", o)
	quit()
