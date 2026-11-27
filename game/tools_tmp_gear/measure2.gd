extends SceneTree
## Fit data: cross-sections of Sol's meshes in bone-local frames.

var sk: Skeleton3D
var m: Node3D


func verts(name: String) -> PackedVector3Array:
	var mi := m.find_child(name, true, false) as MeshInstance3D
	return mi.mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]


func uvs(name: String) -> PackedVector2Array:
	var mi := m.find_child(name, true, false) as MeshInstance3D
	return mi.mesh.surface_get_arrays(0)[Mesh.ARRAY_TEX_UV]


func _init() -> void:
	m = (load("res://assets/characters/sol/sol_modular.scn") as PackedScene).instantiate()
	root.add_child(m)
	sk = m.get_node("Skeleton3D")
	var reg := (load("res://assets/characters/sol/sol_body_regions.png") as Texture2D).get_image()
	if reg.is_compressed():
		reg.decompress()
	var bv := verts("Body")
	var bu := uvs("Body")
	# ---- boots: region 3 on the left leg, in the LeftLeg bone frame
	var leg := sk.get_bone_global_rest(sk.find_bone("LeftLeg"))
	var inv := leg.affine_inverse()
	var foot_l := inv * sk.get_bone_global_rest(sk.find_bone("LeftFoot")).origin
	print("foot in leg frame ", foot_l)
	var boot_top := -99.0
	var secs := {}
	for i in bv.size():
		var p := bv[i]
		if p.x < 0.02:
			continue
		var uv := bu[i]
		var c := reg.get_pixel(clampi(int(uv.x * reg.get_width()), 0, reg.get_width() - 1), clampi(int(uv.y * reg.get_height()), 0, reg.get_height() - 1))
		var r := int(c.r * 3.0 + 0.5)
		if r != 3:
			continue
		var l := inv * p
		boot_top = maxf(boot_top, p.y)
		var k := int(floor(l.y / 0.02))
		if not secs.has(k):
			secs[k] = [Vector3(99, 99, 99), Vector3(-99, -99, -99), 0]
		secs[k][0] = secs[k][0].min(l)
		secs[k][1] = secs[k][1].max(l)
		secs[k][2] += 1
	print("boot top world y ", boot_top)
	var ks := secs.keys()
	ks.sort()
	for k in ks:
		var lo: Vector3 = secs[k][0]
		var hi: Vector3 = secs[k][1]
		print("BOOT ly=%.2f n=%d centre x=%.3f z=%.3f half x=%.3f z=%.3f" % [k * 0.02, secs[k][2], (lo.x + hi.x) * 0.5, (lo.z + hi.z) * 0.5, (hi.x - lo.x) * 0.5, (hi.z - lo.z) * 0.5])
	# ---- trouser leg just above the boot (region 2), same frame
	# ---- neck: per angle, in the neck bone frame: skin (HeadMesh, Body) and the coat
	var nk := sk.get_bone_global_rest(sk.find_bone("neck"))
	var ninv := nk.affine_inverse()
	for src in ["HeadMesh", "Body", "Coat"]:
		var vv := verts(src)
		var tab := {}
		for p in vv:
			var l := ninv * p
			if l.y < -0.1 or l.y > 0.12:
				continue
			var yk := int(floor(l.y / 0.02))
			var a := atan2(l.x, l.z)
			var ak := int(floor((a + PI) / TAU * 12.0)) % 12
			var key := yk * 100 + ak
			var rr := Vector2(l.x, l.z).length()
			if not tab.has(key):
				tab[key] = Vector2(99, 0)
			tab[key] = Vector2(minf(tab[key].x, rr), maxf(tab[key].y, rr))
		for yk in range(-5, 6):
			var line := "NECK %s ly=%.2f " % [src, yk * 0.02]
			for ak in 12:
				var key := yk * 100 + ak
				if tab.has(key):
					line += "%3d:%.3f-%.3f " % [int(ak * 30 - 180 + 15), tab[key].x, tab[key].y]
				else:
					line += "%3d:----------- " % int(ak * 30 - 180 + 15)
			print(line)
	# ---- head: in the Head bone frame, HeadMesh sections (12 angles, max radius about the section centre)
	var hd := sk.get_bone_global_rest(sk.find_bone("Head"))
	var hinv := hd.affine_inverse()
	print("Head basis ", hd.basis)
	var hv := verts("HeadMesh")
	var htab := {}
	for p in hv:
		var l := hinv * p
		var yk := int(floor(l.y / 0.02))
		if not htab.has(yk):
			htab[yk] = [Vector3(99, 99, 99), Vector3(-99, -99, -99)]
		htab[yk][0] = htab[yk][0].min(l)
		htab[yk][1] = htab[yk][1].max(l)
	var hk := htab.keys()
	hk.sort()
	for k in hk:
		var lo: Vector3 = htab[k][0]
		var hi: Vector3 = htab[k][1]
		print("HEAD ly=%.2f x[%.3f,%.3f] z[%.3f,%.3f]" % [k * 0.02, lo.x, hi.x, lo.z, hi.z])
	# per-angle radius about (cx, cz) at head-local heights 0.10..0.26
	for yk in range(4, 14):
		var lo: Vector3 = htab.get(yk, [Vector3.ZERO, Vector3.ZERO])[0]
		var hi: Vector3 = htab.get(yk, [Vector3.ZERO, Vector3.ZERO])[1]
		var cx := (lo.x + hi.x) * 0.5
		var mx := PackedFloat32Array()
		mx.resize(16)
		for p in hv:
			var l := hinv * p
			if int(floor(l.y / 0.02)) != yk:
				continue
			var a := atan2(l.x - 0.0, l.z - 0.0)
			var ak := int(floor((a + PI) / TAU * 16.0)) % 16
			mx[ak] = maxf(mx[ak], Vector2(l.x, l.z).length())
		var line := "HEADR ly=%.2f " % (yk * 0.02)
		for ak in 16:
			line += "%d:%.3f " % [int(ak * 22.5 - 180 + 11.25), mx[ak]]
		print(line)
	# hands: rest positions of the hand meshes relative to the hand bone
	quit()
