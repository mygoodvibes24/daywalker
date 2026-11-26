extends SceneTree
func _initialize() -> void:
	var inst = load("res://assets/props/map/plantation_facade.glb").instantiate()
	var found := []
	load("res://scripts/props.gd")._collect_meshes(inst, Transform3D.IDENTITY, found)
	var m: Mesh = found[0][0] as Mesh
	var bb: AABB = (found[0][1] as Transform3D) * m.get_aabb()
	var s := 15.0 / bb.size.y
	var c := bb.get_center()
	var norm := Transform3D(Basis().scaled(Vector3(s, s, s)), -Vector3(c.x, bb.position.y, c.z) * s)
	var xf := Transform3D(Basis(Vector3.UP, -PI * 0.5), Vector3(0, 0, 0)) * norm * (found[0][1] as Transform3D)
	var body := StaticBody3D.new()
	root.add_child(body)
	var cs := CollisionShape3D.new()
	var tm: ConcavePolygonShape3D = m.create_trimesh_shape()
	tm.backface_collision = true
	cs.shape = tm
	cs.transform = xf
	body.add_child(cs)
	await physics_frame
	await physics_frame
	var sp := root.get_world_3d().direct_space_state
	var T = load("res://scripts/map/terrain.gd")
	var out := ""
	for z in [3.5, 4.5, 5.5, 6.5, 7.2]:
		var line := "porch floor z%.1f:" % z
		for xi in range(-7, 8):
			var h = sp.intersect_ray(PhysicsRayQueryParameters3D.create(Vector3(xi, 4.5, z), Vector3(xi, -2, z)))
			line += (" %5.2f" % h.position.y) if h else "     -"
		out += line + "\n"
		line = "gallery deck z%.1f:" % z
		for xi in range(-7, 8):
			var h = sp.intersect_ray(PhysicsRayQueryParameters3D.create(Vector3(xi, 9.5, z), Vector3(xi, 4.6, z)))
			line += (" %5.2f" % h.position.y) if h else "     -"
		out += line + "\n"
		line = "porch ceiling z%.1f:" % z
		for xi in range(-7, 8):
			var h = sp.intersect_ray(PhysicsRayQueryParameters3D.create(Vector3(xi, 2.5, z), Vector3(xi, 9, z)))
			line += (" %5.2f" % h.position.y) if h else "     -"
		out += line + "\n"
	# columns: scan along x at y=3 for each z, report hits from +z side
	out += "columns: from x=-8 sweep, rays along -z from z=12 at y=3 / y=8 (step .1)\n"
	for y in [3.0, 8.0]:
		var x := -8.0
		var line := "y%.0f " % y
		var prev := false
		while x <= 8.0:
			var h = sp.intersect_ray(PhysicsRayQueryParameters3D.create(Vector3(x, y, 12), Vector3(x, y, 3.6)))
			var hit: bool = not h.is_empty() and h.position.z > 6.5
			if hit != prev:
				line += (" [%.1f" % x) if hit else (" %.1f]@z%.2f" % [x, 0.0])
				prev = hit
			x += 0.1
		out += line + "\n"
	out += "front wall depth map (x -2.5..2.5 step .25, y 0.6..6 step .3): z of hit\n"
	var y := 6.0
	while y > 0.5:
		var line := "y%4.1f:" % y
		var x := -2.5
		while x <= 2.5:
			var h = sp.intersect_ray(PhysicsRayQueryParameters3D.create(Vector3(x, y, 3.6), Vector3(x, y, -2)))
			line += (" %4.2f" % h.position.z) if h else "    -"
			x += 0.25
		out += line + "\n"
		y -= 0.3
	out += "upper front wall depth map (x -2.5..2.5, y 6..11)\n"
	y = 11.0
	while y > 6.0:
		var line := "y%4.1f:" % y
		var x := -2.5
		while x <= 2.5:
			var h = sp.intersect_ray(PhysicsRayQueryParameters3D.create(Vector3(x, y, 3.6), Vector3(x, y, -2)))
			line += (" %4.2f" % h.position.z) if h else "    -"
			x += 0.25
		out += line + "\n"
		y -= 0.3
	out += "east wall windows (x hit from +x), z -8.5..3 step .5, y 0.8..11 step .5\n"
	y = 11.0
	while y > 0.7:
		var line := "y%4.1f:" % y
		var z := -8.5
		while z <= 3.0:
			var h = sp.intersect_ray(PhysicsRayQueryParameters3D.create(Vector3(9, y, z), Vector3(5, y, z)))
			line += (" %4.2f" % h.position.x) if h else "    -"
			z += 0.5
		out += line + "\n"
		y -= 0.5
	out += "front wall windows full (z hit), x -7..7 step .5, y 0.8..11 step .5\n"
	y = 11.0
	while y > 0.7:
		var line := "y%4.1f:" % y
		var x := -7.0
		while x <= 7.0:
			var h = sp.intersect_ray(PhysicsRayQueryParameters3D.create(Vector3(x, y, 3.6), Vector3(x, y, 0)))
			line += (" %4.2f" % h.position.z) if h else "    -"
			x += 0.5
		out += line + "\n"
		y -= 0.5
	FileAccess.open(OS.get_cmdline_user_args()[0], FileAccess.WRITE).store_string(out)
	quit()
