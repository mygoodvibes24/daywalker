extends SceneTree
func _initialize() -> void:
	var ps = load("res://assets/characters/sol/sol_modular.scn")
	var m = ps.instantiate()
	var ap: AnimationPlayer = m.get_node("AnimationPlayer")
	var a: Animation = ap.get_animation_library("").get_animation("hit")
	var out := []
	for i in a.get_track_count():
		out.append("%s:%d" % [a.track_get_path(i), a.track_get_type(i)])
	print("HITTRACKS ", a.length, " ", out)
	m.free()
	quit(0)
