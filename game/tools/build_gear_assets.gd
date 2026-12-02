extends SceneTree
## Gear round: turns the generated GLBs (Tripo text-to-3D, docs/assets_r4/LEDGER.md) into game assets in
## res://assets/gear/: one scene per piece, the mesh re-oriented and scaled to the game's frame, its
## textures cut to 512 px and imported Lossy (WebP; never VRAM-compressed, the web build rule).
##
##   godot --headless -s res://tools/build_gear_assets.gd -- --src=DIR --phase=tex   (textures + .import)
##   godot --headless --import
##   godot --headless -s res://tools/build_gear_assets.gd -- --src=DIR --phase=scene
##
## Frames:
##   hat     origin at the centre of the crown's opening (where it sits on the head), +Y up, the front
##           (the brim's peak, if any) toward +Z; `size` = the brim's width (m).
##   weapon  the weapon_forge.gd frame: origin at the grip socket (the fist's tunnel centre), the
##           striking end along +Z, the edge +Y, the flat +-X; `size` = the overall length (m), `grip`
##           = where the hand closes, as a fraction of the length from the butt end. A "GripL" marker
##           holds the second hand on the two-handers (`grip_l`).
##   prop    origin on the floor at the centre, front toward +Z; `size` = the width (m).
## `rot` (deg, applied first) turns the GLB so its long axis / front matches the frame.

const OUT := "res://assets/gear/"
const TEX := 512

## name: {file, kind, size, rot, grip, grip_l}
const PIECES := {
	"hat_wide": {"file": "hat_wide.glb", "kind": "hat", "size": 0.5, "rot": Vector3(0, 0, 0)},
	"hat_bowler": {"file": "hat_bowler.glb", "kind": "hat", "size": 0.33, "rot": Vector3(0, 0, 0)},
	"hat_cap": {"file": "hat_cap.glb", "kind": "hat", "size": 0.31, "rot": Vector3(0, 0, 0)},
	"weapon_katana": {"file": "katana.glb", "kind": "weapon", "size": 1.0, "rot": Vector3.ZERO, "grip": 0.22, "tip": "wide"}, # "wide": the curve sweeps the point off the axis,
	"weapon_greatsword": {"file": "greatsword.glb", "kind": "weapon", "size": 1.85, "rot": Vector3(0, 0, 0), "grip": 0.14, "grip_l": 0.05, "tip": "thin"},
	"weapon_scythe": {"file": "scythe.glb", "kind": "weapon", "size": 1.95, "rot": Vector3(0, 0, 0), "grip": 0.47, "grip_l": 0.08, "tip": "wide"},
	"weapon_hammer": {"file": "hammer.glb", "kind": "weapon", "size": 1.1, "rot": Vector3(0, 0, 0), "grip": 0.35, "grip_l": 0.08, "tip": "wide"},
	"weapon_daggers": {"file": "stake.glb", "kind": "weapon", "size": 0.48, "rot": Vector3(0, 0, 0), "grip": 0.2},
	"prop_chest": {"file": "chest.glb", "kind": "prop", "size": 1.0, "rot": Vector3(0, -90, 0), "lid": 0.6},
}

var src := ""
var phase := "tex"
var only: Array = []


func _initialize() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--src="):
			src = a.substr(6)
		elif a.begins_with("--phase="):
			phase = a.substr(8)
		elif a.begins_with("--only="):
			only = Array(a.substr(7).split(","))
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUT))
	for name in PIECES:
		if not only.is_empty() and not name in only:
			continue
		var cfg: Dictionary = PIECES[name]
		var path: String = src.path_join(cfg.file)
		if not FileAccess.file_exists(path):
			print("skip ", name, " (no ", path, ")")
			continue
		if phase == "tex":
			_textures(name, path)
		else:
			_scene(name, cfg, path)
	quit()


func _load(path: String) -> MeshInstance3D:
	var doc := GLTFDocument.new()
	var st := GLTFState.new()
	if doc.append_from_file(path, st) != OK:
		return null
	var root := doc.generate_scene(st)
	var mi := root.find_children("*", "MeshInstance3D", true, false)
	return mi[0] if not mi.is_empty() else null


## The principal axis of a point set (power iteration on the covariance).
static func _principal(pts: PackedVector3Array, seed_dir: Vector3) -> Vector3:
	var c := Vector3.ZERO
	for p in pts:
		c += p
	c /= maxf(pts.size(), 1)
	var m := Basis(Vector3.ZERO, Vector3.ZERO, Vector3.ZERO)
	var cx := Vector3.ZERO
	var cy := Vector3.ZERO
	var cz := Vector3.ZERO
	for p in pts:
		var d := p - c
		cx += d * d.x
		cy += d * d.y
		cz += d * d.z
	m = Basis(cx, cy, cz)
	var a := seed_dir if seed_dir != Vector3.ZERO else Vector3(0.3, 0.6, 0.74)
	for i in 80:
		a = m * a
		if a.length() < 1e-12:
			return Vector3.BACK
		a = a.normalized()
	return a


## The triangles of the largest connected piece (vertices welded by position), by its extent.
static func _largest_piece(v: PackedVector3Array, idx: PackedInt32Array) -> PackedInt32Array:
	var key := {}
	var weld := PackedInt32Array()
	weld.resize(v.size())
	for i in v.size():
		var k := Vector3i(roundi(v[i].x * 2000.0), roundi(v[i].y * 2000.0), roundi(v[i].z * 2000.0))
		if not key.has(k):
			key[k] = i
		weld[i] = key[k]
	var uf := PackedInt32Array(range(v.size()))
	for t in range(0, idx.size(), 3):
		var ra := _uf_find(uf, weld[idx[t]])
		uf[_uf_find(uf, weld[idx[t + 1]])] = ra
		ra = _uf_find(uf, ra)
		uf[_uf_find(uf, weld[idx[t + 2]])] = ra
	var boxes := {}
	for t in range(0, idx.size(), 3):
		var r := _uf_find(uf, weld[idx[t]])
		for j in 3:
			var p := v[idx[t + j]]
			boxes[r] = AABB(p, Vector3.ZERO) if not boxes.has(r) else (boxes[r] as AABB).expand(p)
	var best := -1
	var best_len := -1.0
	for r in boxes:
		var l := (boxes[r] as AABB).size.length()
		if l > best_len:
			best_len = l
			best = r
	var out := PackedInt32Array()
	for t in range(0, idx.size(), 3):
		if _uf_find(uf, weld[idx[t]]) == best:
			out.append(idx[t])
			out.append(idx[t + 1])
			out.append(idx[t + 2])
	print("  pieces ", boxes.size(), " kept tris ", out.size() / 3, " of ", idx.size() / 3)
	return out


static func _uf_find(uf: PackedInt32Array, x: int) -> int:
	while uf[x] != x:
		uf[x] = uf[uf[x]]
		x = uf[x]
	return x


func _textures(name: String, path: String) -> void:
	var mi := _load(path)
	if mi == null:
		print("FAIL ", name)
		return
	var m := mi.mesh.surface_get_material(0) as StandardMaterial3D
	var maps := {"albedo": m.albedo_texture, "orm": m.metallic_texture if m.metallic_texture != null else m.roughness_texture, "normal": m.normal_texture}
	for k in maps:
		var t: Texture2D = maps[k]
		if t == null:
			continue
		var img := t.get_image()
		if img.is_compressed():
			img.decompress()
		img.resize(TEX, TEX, Image.INTERPOLATE_LANCZOS)
		var file := OUT + "%s_%s.jpg" % [name, k]
		img.convert(Image.FORMAT_RGB8)
		img.save_jpg(file, 0.88)
		_import_file(file, k == "normal")
		print("tex ", file)


func _import_file(file: String, normal: bool) -> void:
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
process/size_limit=512
detect_3d/compress_to=0
""" % [file, 1 if normal else 0])


func _scene(name: String, cfg: Dictionary, path: String) -> void:
	var mi := _load(path)
	if mi == null:
		print("FAIL ", name)
		return
	var r: Vector3 = cfg.rot
	var rb := Basis.from_euler(r * PI / 180.0)
	var src_mesh := mi.mesh
	var arr := src_mesh.surface_get_arrays(0)
	var v: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
	var n: PackedVector3Array = arr[Mesh.ARRAY_NORMAL]
	var aabb := AABB()
	for i in v.size():
		v[i] = rb * v[i]
		n[i] = rb * n[i]
		aabb = AABB(v[i], Vector3.ZERO) if i == 0 else aabb.expand(v[i])
	var s := 1.0
	var off := Vector3.ZERO
	var marks := {}
	# weapons: keep the largest piece (a generation can hold two crossed weapons), lay the principal axis
	# on Z with the striking end (`tip`: "thin" = a blade's point, "wide" = a polearm or hammer head)
	# toward +Z, and roll the widest cross direction (the edge) onto Y
	if String(cfg.kind) == "weapon":
		var idx: PackedInt32Array = arr[Mesh.ARRAY_INDEX] if arr[Mesh.ARRAY_INDEX] != null else PackedInt32Array(range(v.size()))
		if cfg.get("largest", false):
			idx = _largest_piece(v, idx)
			arr[Mesh.ARRAY_INDEX] = idx
		var used := {}
		for k in idx:
			used[k] = true
		var pts := PackedVector3Array()
		for k in used:
			pts.append(v[k])
		var ax := _principal(pts, Vector3.ZERO)
		var q := Basis(Quaternion(ax, Vector3.BACK)) if ax.dot(Vector3.BACK) > -0.999 else Basis(Vector3.UP, PI)
		for i in pts.size():
			pts[i] = q * pts[i]
		var zmin := INF
		var zmax := -INF
		var cen := Vector3.ZERO
		for p in pts:
			zmin = minf(zmin, p.z)
			zmax = maxf(zmax, p.z)
			cen += p
		cen /= pts.size()
		var lo_spread := 0.0
		var hi_spread := 0.0
		for p in pts:
			var rr := Vector2(p.x - cen.x, p.y - cen.y).length()
			var u := (p.z - zmin) / maxf(zmax - zmin, 0.0001)
			if u < 0.25:
				lo_spread = maxf(lo_spread, rr)
			elif u > 0.75:
				hi_spread = maxf(hi_spread, rr)
		var want_thin := String(cfg.get("tip", "thin")) == "thin"
		if (want_thin and hi_spread > lo_spread) or (not want_thin and hi_spread < lo_spread):
			q = Basis(Vector3.UP, PI) * q
			for i in pts.size():
				pts[i] = Basis(Vector3.UP, PI) * pts[i]
		var flat := PackedVector3Array()
		for p in pts:
			flat.append(Vector3(p.x - cen.x, p.y - cen.y, 0.0))
		var ax2 := _principal(flat, Vector3(0.6, 0.8, 0))
		q = Basis(Vector3.BACK, atan2(ax2.x, ax2.y)) * q
		if cfg.has("flip_edge"):
			q = Basis(Vector3.BACK, PI) * q
		for i in v.size():
			v[i] = q * v[i]
			n[i] = q * n[i]
		var first := true
		for k in used:
			aabb = AABB(v[k], Vector3.ZERO) if first else aabb.expand(v[k])
			first = false
	match String(cfg.kind):
		"hat":
			s = float(cfg.size) / maxf(aabb.size.x, aabb.size.z)
			off = -Vector3(aabb.get_center().x, aabb.position.y, aabb.get_center().z)
		"weapon":
			s = float(cfg.size) / aabb.size.z
			var c := aabb.get_center()
			off = -Vector3(c.x, c.y, aabb.position.z + aabb.size.z * float(cfg.grip))
			if cfg.has("grip_l"):
				marks["GripL"] = Vector3(0, 0, (float(cfg.grip_l) - float(cfg.grip)) * float(cfg.size))
		"prop":
			s = float(cfg.size) / aabb.size.x
			off = -Vector3(aabb.get_center().x, aabb.position.y, aabb.get_center().z)
	for i in v.size():
		v[i] = (v[i] + off) * s
	arr[Mesh.ARRAY_VERTEX] = v
	arr[Mesh.ARRAY_NORMAL] = n
	arr[Mesh.ARRAY_TANGENT] = null
	var am := ArrayMesh.new()
	am.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	var st := SurfaceTool.new()
	st.create_from(am, 0)
	st.generate_tangents()
	am = st.commit()
	var mat := StandardMaterial3D.new()
	mat.resource_name = name
	var alb := OUT + "%s_albedo.jpg" % name
	var orm := OUT + "%s_orm.jpg" % name
	var nrm := OUT + "%s_normal.jpg" % name
	if ResourceLoader.exists(alb):
		mat.albedo_texture = load(alb)
	if ResourceLoader.exists(orm):
		mat.metallic = 1.0
		mat.metallic_texture = load(orm)
		mat.metallic_texture_channel = BaseMaterial3D.TEXTURE_CHANNEL_BLUE
		mat.roughness = 1.0
		mat.roughness_texture = load(orm)
		mat.roughness_texture_channel = BaseMaterial3D.TEXTURE_CHANNEL_GREEN
	if ResourceLoader.exists(nrm):
		mat.normal_enabled = true
		mat.normal_texture = load(nrm)
	if String(cfg.kind) == "hat":
		mat.cull_mode = BaseMaterial3D.CULL_DISABLED # a brim is thin: both sides read
	am.surface_set_material(0, mat)
	var root := Node3D.new()
	root.name = name
	var out_mi := MeshInstance3D.new()
	out_mi.name = "Mesh"
	out_mi.mesh = am
	out_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF if String(cfg.kind) != "prop" else GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	root.add_child(out_mi)
	out_mi.owner = root
	# a prop with a lid: the triangles above `lid` (fraction of the height) move to a "LidPivot" hinged
	# along the back top edge (-Z), so the game can swing it open
	if cfg.has("lid"):
		var idx: PackedInt32Array = arr[Mesh.ARRAY_INDEX] if arr[Mesh.ARRAY_INDEX] != null else PackedInt32Array(range(v.size()))
		var bb0 := am.get_aabb()
		var seam := bb0.position.y + bb0.size.y * float(cfg.lid)
		var body_i := PackedInt32Array()
		var lid_i := PackedInt32Array()
		for t in range(0, idx.size(), 3):
			var cy := (v[idx[t]].y + v[idx[t + 1]].y + v[idx[t + 2]].y) / 3.0
			var dst := lid_i if cy > seam else body_i
			dst.append(idx[t])
			dst.append(idx[t + 1])
			dst.append(idx[t + 2])
		var hinge := Vector3(0, seam, bb0.position.z)
		var lv := v.duplicate()
		for i in lv.size():
			lv[i] -= hinge
		var parts := [[body_i, v], [lid_i, lv]]
		var meshes := []
		for pr in parts:
			var a2 := arr.duplicate()
			a2[Mesh.ARRAY_INDEX] = pr[0]
			a2[Mesh.ARRAY_VERTEX] = pr[1]
			var m2 := ArrayMesh.new()
			m2.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, a2)
			var st2 := SurfaceTool.new()
			st2.create_from(m2, 0)
			st2.generate_tangents()
			m2 = st2.commit()
			m2.surface_set_material(0, mat)
			meshes.append(m2)
		out_mi.mesh = meshes[0]
		var piv := Node3D.new()
		piv.name = "LidPivot"
		piv.position = hinge
		root.add_child(piv)
		piv.owner = root
		var lid_mi := MeshInstance3D.new()
		lid_mi.name = "Lid"
		lid_mi.mesh = meshes[1]
		piv.add_child(lid_mi)
		lid_mi.owner = root
		print("  lid tris ", lid_i.size() / 3, " body tris ", body_i.size() / 3)
	for k in marks:
		var mk := Marker3D.new()
		mk.name = k
		mk.position = marks[k]
		root.add_child(mk)
		mk.owner = root
	var ps := PackedScene.new()
	ps.pack(root)
	ResourceSaver.save(ps, OUT + name + ".scn", ResourceSaver.FLAG_COMPRESS)
	var bb := am.get_aabb()
	print("scene %s tris %d aabb %s" % [name, v.size() / 3 if arr[Mesh.ARRAY_INDEX] == null else (arr[Mesh.ARRAY_INDEX] as PackedInt32Array).size() / 3, bb])
