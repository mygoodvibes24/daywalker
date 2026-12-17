extends SceneTree
## PROBE (phone fps 4): what each group of drawn things costs, rendered (GL Compatibility).
## Sets up the fight bench's night street (Mobile mode), then hides one group at a time and measures
## draw calls, primitives and GPU ms. Groups: the path under main, two levels deep, digits stripped.
##   xvfb-run ... godot --rendering-driver opengl3 --rendering-method gl_compatibility
##     --resolution 1266x585 --fixed-fps 60 -s res://tests/tmp/gpu_groups.gd -- [--hunt] [--shot=/p.png]

var main
var DEPTH := 3
var vp_rid: RID


func _measure(n := 8) -> Vector3:
	var d := 0.0
	var pr := 0.0
	var g := PackedFloat32Array()
	for i in 3:
		await process_frame
	var t := Time.get_ticks_usec()
	for i in n:
		await process_frame
		var now := Time.get_ticks_usec()
		g.append((now - t) / 1000.0)
		t = now
		d += RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME)
		pr += RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME)
	g.sort()
	return Vector3(d / n, pr / n, g[n / 2])


func _key(n: Node) -> String:
	var rel := String(main.get_path_to(n)) if main.is_ancestor_of(n) else "ROOT/" + String(root.get_path_to(n))
	var parts := rel.split("/")
	var k := ""
	for i in mini(parts.size() - (0 if parts.size() <= 1 else 1), DEPTH):
		var s := parts[i]
		var t := ""
		for ch in s:
			if not (ch in "0123456789@"):
				t += ch
		k += ("/" if k != "" else "") + t
	if parts.size() <= DEPTH:
		k += " [" + n.get_class() + "]"
	return k


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	var hunt := "--hunt" in args
	for a in args:
		if a.begins_with("--depth="):
			DEPTH = int(a.substr(8))
	load("res://scripts/progression.gd").save_path = "user://gpu_groups_save.json"
	load("res://scripts/hunt/hunt_director.gd").force_freeroam = not hunt
	var St = load("res://scripts/settings.gd")
	St.uncapped = true
	load("res://scripts/prewarm.gd").force_phone = true
	await process_frame
	var st = root.get_node_or_null("Settings")
	st.set_value("mobile_mode", "--full" not in args)
	main = load("res://scenes/main.tscn").instantiate()
	root.add_child(main)
	await process_frame
	main.start_game()
	main.time_of_day = 0.9
	main.night_count = 2
	main.spawn_timer = 99999.0
	var p = main.player
	p.max_hp = 1e9
	p.hp = 1e9
	for e in main.enemies_root.get_children():
		e.queue_free()
	for i in 200: await physics_frame
	for i in 6:
		var a := TAU * float(i) / 6.0 + 0.3
		var e = load("res://scripts/enemy.gd").new()
		e.main = main
		e.kind = i % 2
		e.position = main.safe_ground(p.global_position + Vector3(cos(a), 0, sin(a)) * 4.0) + Vector3(0, 0.3, 0)
		main.enemies_root.add_child(e)
	for i in 120: await physics_frame
	vp_rid = root.get_viewport_rid()
	RenderingServer.viewport_set_measure_render_time(vp_rid, true)
	paused = true
	for a in args:
		if a.begins_with("--scale="):
			st.dynamic_res = false
			root.scaling_3d_scale = float(a.substr(8))
		if a.begins_with("--far="):
			root.get_camera_3d().far = float(a.substr(6))
		if a.begins_with("--lod="):
			root.mesh_lod_threshold = float(a.substr(6))
	if "--only" in args:
		for a in args:
			if a.begins_with("--scale=") or a.begins_with("--lod="):
				pass
		var r := await _measure(30)
		print("GROUPS: only draws %.1f prims %d frame %.2f ms  3D scale %.2f lod %.1f" % [r.x, int(r.y), r.z, root.scaling_3d_scale, root.mesh_lod_threshold])
		quit(0)
		return
	var base := await _measure(12)
	var cls := []
	if "--2dcum" in args:
		var hud = null
		for c in root.find_children("*", "CanvasLayer", true, false):
			if c.get_script() and c.get_script().resource_path.ends_with("hud.gd"):
				hud = c
		var all := []
		for k in hud.find_children("*", "CanvasItem", true, false):
			if k.is_visible_in_tree():
				all.append(k)
		all.reverse()
		hud.process_mode = Node.PROCESS_MODE_DISABLED
		for k in all:
			var m0 := await _measure(3)
			k.visible = false
			var m1 := await _measure(3)
			print("CUM2D: %-50s %-14s %s  -> %.0f (%.0f)" % [str(hud.get_path_to(k)).right(50), k.get_class(), k.get_script().resource_path.get_file() if k.get_script() else "", m1.x, m0.x - m1.x])
		quit(0)
		return
	if "--2dlist" in args:
		for c in root.find_children("*", "CanvasLayer", true, false):
			if not c.visible:
				continue
			for k in c.find_children("*", "CanvasItem", true, false):
				if not k.is_visible_in_tree():
					continue
				var info := ""
				if k is Label:
					info = "label fs %d ol %d '%s'" % [k.get_theme_font_size("font_size"), k.get_theme_constant("outline_size"), k.text.left(30).replace("\n", " ")]
				elif k is ColorRect:
					info = "rect a %.2f size %s" % [k.color.a, str(k.size)]
				print("ITEM2D: %-60s %-16s mod %.2f %s %s" % [str(c.get_path_to(k)).right(60), k.get_class(), k.modulate.a, (k.get_script().resource_path.get_file() if k.get_script() else ""), info])
	if "--2d" in args:
		for c in root.find_children("*", "CanvasLayer", true, false):
			if c.visible:
				cls.append(c)
		for c in cls:
			c.visible = false
			var m1 := await _measure(4)
			c.visible = true
			print("GROUPS2D: layer %s (%s) draws %.1f" % [c.get_path(), c.get_script().resource_path.get_file() if c.get_script() else "", base.x - m1.x])
	cls = []
	for c in root.find_children("*", "CanvasLayer", true, false):
		if c.visible:
			cls.append(c)
			c.visible = false
	var no2d := await _measure(6)
	for c in cls:
		c.visible = true
	for c in cls:
		var kids := []
		for k in c.get_children():
			if k is CanvasItem and k.visible:
				kids.append(k)
		if "--2deep" in args:
			for k0 in kids.duplicate():
				for k1 in k0.find_children("*", "CanvasItem", true, false):
					if k1.visible and k1.get_parent() == k0 or (k1.get_parent().get_parent() == k0 and k1.visible):
						kids.append(k1)
		for k in kids:
			k.visible = false
			var m2 := await _measure(4)
			k.visible = true
			if base.x - m2.x > 0.5:
				print("GROUPS2D: %s/%s [%s]  draws %.1f  nodes %d" % [c.name, str(c.get_path_to(k)).right(70), k.get_class(), base.x - m2.x, k.find_children("*", "CanvasItem", true, false).size()])
	print("GROUPS: 2D layers %d: draws %.1f prims %d" % [cls.size(), base.x - no2d.x, int(base.y - no2d.y)])
	var w3d := root.world_3d
	print("GROUPS: base draws %.1f prims %d frame %.2f ms  3D scale %.2f" % [base.x, int(base.y), base.z, root.scaling_3d_scale])
	for a in args:
		if a.begins_with("--shot="):
			root.get_texture().get_image().save_png(a.substr(7))
	if "--sol" in args:
		for e in [main.player] + main.enemies_root.get_children().slice(0, 2):
			for mi in e.find_children("*", "MeshInstance3D", true, false):
				if mi.is_visible_in_tree():
					var m: Mesh = mi.mesh
					print("SOLMESH: %-40s %-30s tris %6d surf %d lods %d skin %s mat %s" % [String(e.name).left(20) + "/" + String(mi.name), String(mi.get_parent().name), tri_count(mi), m.get_surface_count() if m else 0,
						(m as ArrayMesh).surface_get_format(0) if m is ArrayMesh else -1, mi.skin != null, str(mi.get_active_material(0).get_class() if m and m.get_surface_count() > 0 and mi.get_active_material(0) else "")])
		quit(0)
		return
	var cam := root.get_camera_3d()
	if "--list" in args:
		var rows2 := []
		for n in root.find_children("*", "GeometryInstance3D", true, false):
			var g := n as GeometryInstance3D
			if not g.is_visible_in_tree():
				continue
			var ab: AABB = g.global_transform * g.get_aabb()
			var d := ab.get_center().distance_to(cam.global_position)
			var rad := ab.size.length() * 0.5
			if g.visibility_range_end > 0.0 and d > g.visibility_range_end + g.visibility_range_end_margin:
				continue
			# frustum: any of the corners or centre inside
			var vis := cam.is_position_in_frustum(ab.get_center()) or d < rad
			for k in 8:
				vis = vis or cam.is_position_in_frustum(ab.get_endpoint(k))
			if not vis:
				continue
			var surf := 0
			var tris := 0
			if g is MeshInstance3D and g.mesh:
				surf = g.mesh.get_surface_count()
				tris = tri_count(g)
			elif g is MultiMeshInstance3D and g.multimesh and g.multimesh.mesh:
				surf = g.multimesh.mesh.get_surface_count()
				var vic: int = g.multimesh.visible_instance_count
				tris = (vic if vic >= 0 else g.multimesh.instance_count)
			rows2.append([d, "%-70s %-22s d %5.1f size %5.1f surf %d tris/inst %6d vr %.0f-%.0f" % [String(root.get_path_to(g)).right(70), g.get_class(), d, rad * 2.0, surf, tris, g.visibility_range_begin, g.visibility_range_end]])
		rows2.sort_custom(func(a, b): return a[0] < b[0])
		for r in rows2:
			print("LIST: ", r[1])
		quit(0)
		return
	var groups := {}
	for n in root.find_children("*", "GeometryInstance3D", true, false):
		var g := n as GeometryInstance3D
		if not g.is_visible_in_tree():
			continue
		var k := _key(g)
		if not groups.has(k):
			groups[k] = []
		groups[k].append(g)
	var rows := []
	for k in groups:
		var list: Array = groups[k]
		var tris := 0
		var near := 0
		for g in list:
			var ab: AABB = g.global_transform * g.get_aabb()
			if cam != null and cam.is_position_in_frustum(ab.get_center()) or ab.has_point(cam.global_position):
				near += 1
		for g in list:
			g.visible = false
		var m := await _measure(6)
		for g in list:
			g.visible = true
		rows.append([base.z - m.z, k, list.size(), near, base.x - m.x, int(base.y - m.y)])
	rows.sort_custom(func(a, b): return a[4] > b[4] if absf(a[4] - b[4]) > 0.5 else a[0] > b[0])
	for r in rows.slice(0, 45):
		print("GROUPS: %-60s n %4d inview %4d  draws %6.1f  prims %7d  frame %6.2f" % [r[1].left(60), r[2], r[3], r[4], r[5], r[0]])
	quit(0)


static func tri_count(mi: MeshInstance3D) -> int:
	var m := mi.mesh
	if m == null:
		return 0
	var t := 0
	for s in m.get_surface_count():
		var arr := m.surface_get_arrays(s)
		var idx = arr[Mesh.ARRAY_INDEX]
		t += (idx.size() if idx != null else (arr[Mesh.ARRAY_VERTEX] as PackedVector3Array).size()) / 3
	return t
