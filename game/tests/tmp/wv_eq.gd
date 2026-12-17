extends SceneTree
func _sig(n: Node) -> String:
	var s := ""
	for c in [n] + n.find_children("*", "", true, false):
		s += "%s:%s:%s:%s:%s;" % [c.name, c.get_class(), str(c.transform) if c is Node3D else "", str((c as MeshInstance3D).mesh) if c is MeshInstance3D else "", str((c as MeshInstance3D).material_override) if c is MeshInstance3D else ""]
		if c.get_script() != null: s += str(c.get_script().resource_path)
	return s
func _initialize() -> void:
	var IDB = load("res://scripts/items/item_db.gd")
	var WV = load("res://scripts/items/weapon_visual.gd")
	var bad := 0
	for id in IDB.ITEMS:
		if IDB.get_def(id).kind != "blade": continue
		for r in [0, 3]:
			var inst = IDB.make(id); inst.r = r
			var a = WV._build_fresh(inst, 0.014, true)
			var b = WV.build(inst, 0.014, true)
			var c = WV.build(inst, 0.014, true)
			# meshes of a fresh build differ for procedural ones; compare structure without mesh ids there
			var sa = _sig(a); var sb = _sig(b); var sc = _sig(c)
			if sb != sc or a.get_child_count() != b.get_child_count() or str(a.transform) != str(b.transform) or str(a.get_meta("grip_fit", {})) != str(b.get_meta("grip_fit", {})):
				bad += 1
				print("DIFF ", id, " ", r, "\n ", sa.left(400), "\n ", sb.left(400))
			a.free(); b.free(); c.free()
	print("WVEQ bad=", bad)
	quit(0)
