extends SceneTree
## Cross-sections of Sol's modular meshes at rest, for fitting outfit pieces.
## Prints, per probe, the ellipse (centre x/z, half-width, half-depth) of the vertices in a y band.

func _init() -> void:
	var scn := load("res://assets/characters/sol/sol_modular.scn") as PackedScene
	var m := scn.instantiate() as Node3D
	root.add_child(m)
	var sk := m.get_node("Skeleton3D") as Skeleton3D
	for b in ["Hips", "Spine", "Spine01", "Spine02", "neck", "Head", "HeadTop_End", "LeftLeg", "LeftFoot", "LeftToeBase", "RightHand", "RightForeArm", "LeftHand", "LeftShoulder", "RightShoulder"]:
		var i := sk.find_bone(b)
		if i >= 0:
			print("BONE ", b, " ", sk.get_bone_global_rest(i).origin, " axisY ", sk.get_bone_global_rest(i).basis.y.normalized())
	for mi in m.find_children("*", "MeshInstance3D", true, false):
		var x := mi as MeshInstance3D
		var aabb := x.get_aabb()
		print("MESH ", m.get_path_to(x), " aabb ", aabb, " surfaces ", x.mesh.get_surface_count() if x.mesh else 0, " skin ", x.skin != null)
	var bands := {
		"Body": [["head", 1.62, 1.86, 0.0, 99.0], ["neck", 1.5, 1.6, 0.0, 99.0], ["bootL", 0.05, 0.5, 0.0, 99.0]],
	}
	for mi in m.find_children("*", "MeshInstance3D", true, false):
		var x := mi as MeshInstance3D
		if x.mesh == null:
			continue
		var arrs := x.mesh.surface_get_arrays(0)
		var v: PackedVector3Array = arrs[Mesh.ARRAY_VERTEX]
		var nm := String(x.name)
		print("VERTS ", nm, " ", v.size())
		if nm in ["Body", "Head", "Hair", "Coat"] or nm.begins_with("Head") or nm.begins_with("Hair"):
			for y in range(0, 190, 2):
				var y0 := y / 100.0
				var y1 := y0 + 0.02
				var lo := Vector3(99, 0, 99)
				var hi := Vector3(-99, 0, -99)
				var lol := Vector3(99, 0, 99) # left leg only (x > 0.02)
				var hil := Vector3(-99, 0, -99)
				var n := 0
				for p in v:
					if p.y >= y0 and p.y < y1:
						n += 1
						lo = lo.min(p)
						hi = hi.max(p)
						if p.x > 0.02:
							lol = lol.min(p)
							hil = hil.max(p)
				if n > 0:
					print("SEC %s y=%.2f n=%d x[%.3f,%.3f] z[%.3f,%.3f]  L x[%.3f,%.3f] z[%.3f,%.3f]" % [nm, y0, n, lo.x, hi.x, lo.z, hi.z, lol.x, hil.x, lol.z, hil.z])
	quit()
