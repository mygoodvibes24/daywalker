extends SceneTree
## Vehicles round: turns the generated car GLBs (Tripo text-to-3D, docs/assets_r4/LEDGER.md) into the
## parked-car props in res://assets/props/vehicles/: one mesh resource per model, re-oriented to the
## city's frame and scaled to real size, plus its textures cut down and imported Lossy (WebP; never
## VRAM-compressed, the web build rule). The GLB sources stay out of the repo.
##
##   godot --headless -s res://tools/build_vehicle_assets.gd -- --src=DIR   (mesh + textures + .import)
##   godot --headless --import
##
## Frame: origin on the ground at the car's centre, +Y up, the FRONT toward +Z (city.gd parks a car
## with a yaw that points +Z along the kerb). `rot` (deg about Y) turns the GLB's front onto +Z,
## `length` is the bumper-to-bumper length (m), `wide` / `tall` squash the width / height after the
## uniform scale (Tripo's cars come out a little tall and wide for their length).
##
## Textures: albedo at 1024 px; the ORM map at 512 px with its unused R (AO) channel replaced by a
## PAINT MASK (1 = body paint that city.gd's car shader may recolour per instance, 0 = chrome, glass,
## tyres, rust, lights); the normal map at 512 px.

const OUT := "res://assets/props/vehicles/"

const MODELS := {
	"sedan70": {"file": "sedan70.glb", "rot": -90.0, "length": 5.4, "wide": 0.9, "tall": 0.85},
	"pickup70": {"file": "pickup70.glb", "rot": -90.0, "length": 5.2, "wide": 0.92, "tall": 0.92},
}

var src := ""


func _initialize() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--src="):
			src = a.substr(6)
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUT))
	for name in MODELS:
		var path: String = src.path_join(MODELS[name].file)
		if not FileAccess.file_exists(path):
			print("skip ", name, " (no ", path, ")")
			continue
		_build(name, MODELS[name], path)
	quit()


func _build(name: String, cfg: Dictionary, path: String) -> void:
	var doc := GLTFDocument.new()
	var st := GLTFState.new()
	if doc.append_from_file(path, st) != OK:
		print("FAIL ", name)
		return
	var root := doc.generate_scene(st)
	var mis := root.find_children("*", "MeshInstance3D", true, false)
	if mis.size() != 1:
		print("FAIL ", name, ": expected one mesh, got ", mis.size())
		return
	var mi := mis[0] as MeshInstance3D
	var arr: Array = mi.mesh.surface_get_arrays(0)
	var mat := mi.mesh.surface_get_material(0) as StandardMaterial3D
	var v: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
	var n: PackedVector3Array = arr[Mesh.ARRAY_NORMAL]
	var t: PackedFloat32Array = arr[Mesh.ARRAY_TANGENT] if arr[Mesh.ARRAY_TANGENT] != null else PackedFloat32Array()
	# orient: turn the front onto +Z, then measure
	var rot := Basis(Vector3.UP, deg_to_rad(cfg.rot)) * _world_basis(mi)
	var box := AABB(rot * v[0], Vector3.ZERO)
	for p in v:
		box = box.expand(rot * p)
	var s: float = cfg.length / box.size.z
	var scale := Basis.from_scale(Vector3(s * cfg.wide, s * cfg.tall, s))
	var b := scale * rot
	var c := box.get_center()
	var off := -(scale * Vector3(c.x, box.position.y, c.z))
	var nb := b.inverse().transposed() # normals under the non-uniform scale
	for i in v.size():
		v[i] = b * v[i] + off
		n[i] = (nb * n[i]).normalized()
	for i in range(0, t.size(), 4):
		var d := (b * Vector3(t[i], t[i + 1], t[i + 2])).normalized()
		t[i] = d.x
		t[i + 1] = d.y
		t[i + 2] = d.z
	arr[Mesh.ARRAY_VERTEX] = v
	arr[Mesh.ARRAY_NORMAL] = n
	if not t.is_empty():
		arr[Mesh.ARRAY_TANGENT] = t
	var im := ImporterMesh.new()
	im.add_surface(Mesh.PRIMITIVE_TRIANGLES, arr)
	if t.is_empty():
		var stl := SurfaceTool.new()
		stl.create_from_arrays(arr)
		stl.generate_tangents()
		im.clear()
		im.add_surface(Mesh.PRIMITIVE_TRIANGLES, stl.commit_to_arrays())
	im.generate_lods(25.0, 60.0, [])
	var mesh := im.get_mesh()
	mesh.resource_name = name
	var out_mesh := OUT + name + ".res"
	ResourceSaver.save(mesh, out_mesh, ResourceSaver.FLAG_COMPRESS)
	var size := mesh.get_aabb().size
	print("%s: %d tris, %d verts, %.2f x %.2f x %.2f m (w x h x l) -> %s" % [name,
		(arr[Mesh.ARRAY_INDEX] as PackedInt32Array).size() / 3, v.size(), size.x, size.y, size.z, out_mesh])
	_textures(name, mat)


## The mesh's basis up to the GLB root (the scene isn't in the tree, so no global_transform).
static func _world_basis(n: Node) -> Basis:
	var b := Basis.IDENTITY
	while n is Node3D:
		b = (n as Node3D).transform.basis * b
		n = n.get_parent()
	return b


func _img(t: Texture2D, px: int) -> Image:
	var img := t.get_image()
	if img.is_compressed():
		img.decompress()
	img.convert(Image.FORMAT_RGB8)
	img.resize(px, px, Image.INTERPOLATE_LANCZOS)
	return img


func _textures(name: String, m: StandardMaterial3D) -> void:
	var albedo := _img(m.albedo_texture, 1024)
	var orm_t: Texture2D = m.metallic_texture if m.metallic_texture != null else m.roughness_texture
	var orm := _img(orm_t, 512)
	var small := albedo.duplicate() as Image
	small.resize(512, 512, Image.INTERPOLATE_LANCZOS)
	# the paint mask: mid-to-light, unsaturated texels that aren't strongly metallic. Chrome is
	# metallic, glass/tyres/interior are dark, rust and light lenses are saturated.
	for y in 512:
		for x in 512:
			var a := small.get_pixel(x, y)
			var o := orm.get_pixel(x, y)
			var mx := maxf(a.r, maxf(a.g, a.b))
			var mn := minf(a.r, minf(a.g, a.b))
			var lum := a.r * 0.3 + a.g * 0.59 + a.b * 0.11
			var sat := (mx - mn) / maxf(mx, 0.001)
			var k := smoothstep(0.14, 0.3, lum) * (1.0 - smoothstep(0.16, 0.32, sat)) * (1.0 - smoothstep(0.6, 0.85, o.b))
			orm.set_pixel(x, y, Color(k, o.g, o.b))
	var norm := _img(m.normal_texture, 512)
	_save(albedo, OUT + name + "_albedo.jpg", false, 1024)
	_save(orm, OUT + name + "_orm.png", false, 512)
	_save(norm, OUT + name + "_normal.jpg", true, 512)


func _save(img: Image, file: String, normal: bool, limit: int) -> void:
	if file.ends_with(".png"):
		img.save_png(file) # the mask channel must not pick up JPEG ringing
	else:
		img.save_jpg(file, 0.86)
	var f := FileAccess.open(file + ".import", FileAccess.WRITE)
	f.store_string("""[remap]

importer="texture"
type="CompressedTexture2D"

[deps]

source_file="%s"

[params]

compress/mode=1
compress/high_quality=false
compress/lossy_quality=0.8
compress/hdr_compression=1
compress/normal_map=%d
compress/channel_pack=0
mipmaps/generate=true
mipmaps/limit=-1
roughness/mode=0
roughness/src_normal=""
process/fix_alpha_border=true
process/premult_alpha=false
process/normal_map_invert_y=false
process/hdr_as_srgb=false
process/hdr_clamp_exposure=false
process/size_limit=%d
detect_3d/compress_to=0
""" % [file, 1 if normal else 2, limit])
	print("tex ", file)
