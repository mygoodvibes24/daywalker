extends SceneTree
## Re-saves the tool-built character / weapon scenes (assets/characters/**/*.scn) with Godot's
## vertex attribute compression (16-bit positions in the mesh AABB, octahedral normals and
## tangents, 16-bit UVs), which the GLB importer already applies to every imported prop.
## The build tools (build_sol_modular.gd etc.) saved them uncompressed: about half of each file
## was raw float vertex data (QA3 #4, the 50 MB .pck).
##
## Needs a real renderer to read the vertex data back (the headless dummy has none):
##   xvfb-run godot --rendering-method gl_compatibility -s res://tools/compress_char_meshes.gd -- <scn>...
## Re-run it after rebuilding any of these scenes.

func _initialize() -> void:
	var paths := OS.get_cmdline_user_args()
	for path in paths:
		_compress(path)
	quit()


func _compress(path: String) -> void:
	var ps := load(path) as PackedScene
	if ps == null:
		printerr("cannot load ", path)
		return
	var root := ps.instantiate()
	var done := {} # old mesh -> new mesh (shared meshes stay shared)
	var n_new := 0
	for mi in root.find_children("*", "MeshInstance3D", true, false):
		var m := (mi as MeshInstance3D).mesh as ArrayMesh
		if m == null:
			continue
		if done.has(m):
			mi.mesh = done[m]
			continue
		var need := false
		for s in m.get_surface_count():
			if (m.surface_get_format(s) & Mesh.ARRAY_FLAG_COMPRESS_ATTRIBUTES) == 0:
				need = true
		# NEVER skinned meshes: Godot 4.3 renders compressed skinned meshes shredded (owner bug:
		# Sol and every enemy looked "distorted, like the weights or rig are messed up").
		var skinned := (mi as MeshInstance3D).skin != null or not (mi as MeshInstance3D).skeleton.is_empty()
		for s in m.get_surface_count():
			skinned = skinned or m.surface_get_arrays(s).size() > Mesh.ARRAY_BONES and m.surface_get_arrays(s)[Mesh.ARRAY_BONES] != null
		if not need or skinned or m.get_blend_shape_count() > 0:
			done[m] = m
			continue
		var out := ArrayMesh.new()
		out.resource_name = m.resource_name
		out.custom_aabb = m.custom_aabb
		for s in m.get_surface_count():
			var fmt := m.surface_get_format(s)
			var keep := fmt & (Mesh.ARRAY_FLAG_USE_8_BONE_WEIGHTS | Mesh.ARRAY_FLAG_USE_DYNAMIC_UPDATE)
			var arrays := m.surface_get_arrays(s)
			if arrays.is_empty() or (arrays[Mesh.ARRAY_VERTEX] as PackedVector3Array).is_empty():
				printerr("no vertex data (run with a renderer, not --headless): ", path)
				root.free()
				return
			out.add_surface_from_arrays(m.surface_get_primitive_type(s), arrays, [], {}, keep | Mesh.ARRAY_FLAG_COMPRESS_ATTRIBUTES)
			out.surface_set_material(s, m.surface_get_material(s))
			out.surface_set_name(s, m.surface_get_name(s))
		done[m] = out
		mi.mesh = out
		n_new += 1
	if n_new == 0:
		print(path, ": already compressed")
		root.free()
		return
	var packed := PackedScene.new()
	var err := packed.pack(root)
	if err == OK:
		err = ResourceSaver.save(packed, path, ResourceSaver.FLAG_COMPRESS)
	print(path, ": ", n_new, " meshes compressed, save ", error_string(err))
	root.free()
