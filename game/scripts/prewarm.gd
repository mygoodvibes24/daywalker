extends Node
## PERF: kill first-use hitches before play starts (main.gd calls Prewarm.run at the end of _ready,
## inside the loading frame).
##  1. Resources: every enemy / boss body (130-470 ms each to load on first use: the first camp, the
##     first wolf at dusk and the boss entrance used to freeze for that long), the boss clip
##     libraries and scripts, the SFX streams and the voice lines. References are kept for the run.
##  2. GPU (not headless): WebGL / GLES compile a shader the first time something draws with it, which
##     is the classic stutter when a new material, an enemy or an effect first comes on screen. For
##     a few frames behind an opaque "Preparing" card, one of each body, each unique material in the
##     scene (plain, MultiMesh and skinned variants, with shadows) and each combat effect are drawn
##     right in front of the camera, then freed.

const EnemyScript = preload("res://scripts/enemy.gd")
const BossBase = preload("res://scripts/hunt/bosses/boss_base.gd")
const HFx = preload("res://scripts/hunt/hunt_fx.gd")
const FaceW = preload("res://scripts/face_anim.gd") # the faces' close-up mouth shaders
const NpcLookW = preload("res://scripts/world/npc_look.gd")
const MobileModeW = preload("res://scripts/mobile_mode.gd")
const FRAMES := 4

static var _keep: Array = [] # resources held for the run
static var last_report := {}

var main
var _frames := 0
var _holder: Node3D
var _card: CanvasLayer


## Phones' browsers (iPhone Safari above all) give a tab far less memory than a computer: loading
## every body, clip, sound and material up front (~650 MB of textures on the GPU) is what took the
## iPhone's tab down as the Hunt loaded (owner, Dec 10). There, things load as they're first needed.
static var force_phone := false # tests/bench_run.gd --phone-sim: the phone path, natively
static var force_phone_warm := false # tests: run the phone warm-up headless too


static func phone_web() -> bool:
	return force_phone or OS.has_feature("web_ios") or OS.has_feature("web_android") or OS.has_feature("mobile")


static func run(main_) -> Node:
	var t0 := Time.get_ticks_msec()
	var n := 0 if phone_web() else warm_resources(main_)
	last_report = {"resources": n, "resource_ms": Time.get_ticks_msec() - t0, "phone": phone_web()}
	# PERF (lag round): the open city's real-light budget (scripts/light_governor.gd)
	if main_ is Node and main_.get_node_or_null("LightGovernor") == null:
		var g = load("res://scripts/light_governor.gd").new()
		g.main = main_
		main_.add_child(g)
	# FIGHT LAG: the VFX kit (every hit's arc, mist, sparks, light pop and splat pool) was built on the
	# first hit of each world: 5.8 ms natively in one frame, several times that on a phone. Built here,
	# with the world, it is also in the shader warm-up's material scan below.
	load("res://scripts/vfx_kit.gd").kit(main_)
	if DisplayServer.get_name() == "headless" and not force_phone_warm:
		return null
	if phone_web():
		# SMOOTHER GAMEPLAY 2: no card and no up-front loads on a phone (memory), but a gentle warm-up
		# once play starts: one material per distinct shader (not all ~500) and the two street enemies'
		# bodies, a few a frame, drawn too small to see (scripts/prewarm.gd PhoneWarm)
		print("prewarm: phone browser: gentle warm-up after the start (no up-front loads)")
		var pw := PhoneWarm.new()
		pw.main = main_
		main_.add_child(pw)
		return pw
	if DisplayServer.get_name() == "headless":
		return null
	var w = load("res://scripts/prewarm.gd").new()
	w.main = main_
	main_.add_child(w)
	return w


static func warm_resources(main_) -> int:
	var n := 0
	for k in EnemyScript.ANIM_PATHS:
		if EnemyScript._model_scene(k) != null:
			n += 1
	for k in BossBase.ANIM_PATHS:
		var ps = BossBase._model_scene(k)
		if ps != null:
			n += 1
	for k in BossBase.BOSS_CLIPS:
		if BossBase._boss_lib(k) != null:
			n += 1
	var h = main_.get("hunt")
	if h != null:
		for d in h.get("night_bosses") if h.get("night_bosses") != null else []:
			if d is Dictionary and d.has("script") and ResourceLoader.exists(d.script):
				_keep.append(load(d.script))
				n += 1
	for p in ["res://scripts/hunt/bosses/field_boss.gd", "res://scripts/hunt/elite.gd"]:
		if ResourceLoader.exists(p):
			_keep.append(load(p))
	var tree: SceneTree = main_.get_tree()
	var audio = tree.root.get_node_or_null("Audio") if tree != null else null
	if audio != null and audio.has_method("crypt_stream"):
		audio.crypt_stream() # build the crypt's synthesised bed now, not as Sol walks in
	# PERF (lag round): Belle Rive's synthesised creaks, drips and wind were built the frame Sol came
	# within 40 m of the house: an 85-100 ms hitch natively (a few hundred on the web) on the way in
	var manor = main_.find_child("BelleRive", true, false) if main_ is Node else null
	if manor != null and manor.has_method("_init_audio"):
		manor._init_audio()
		n += 1
	if audio != null and audio.has_method("stream") and audio.get("SFX") is Dictionary:
		for name in audio.SFX:
			for path in audio.SFX[name]:
				if audio.stream(path) != null:
					n += 1
	# the borrowed weapons (picked up mid-fight): their grip fit to Sol's fist (sol_hand_grip.gd cuts
	# each model into cross-sections once, 20-60 ms) is cached now rather than on the pick-up
	var WV = load("res://scripts/items/weapon_visual.gd")
	var IDB = load("res://scripts/items/item_db.gd")
	# FIGHT SMOOTH 3: every weapon model a kill can drop (the four swords, the Arsenal's five), so the
	# first drop of each is an instance, not a 25 ms disk load on the kill's frame
	var wpaths: Array = []
	for sw in ["silver", "sabre", "cleaver", "rapier"]:
		wpaths.append(WV.SWORD_DIR + "sol_sword_%s.scn" % sw)
	wpaths.append_array(load("res://scripts/items/weapon_forge.gd").MODELS.values())
	for path in wpaths:
		if ResourceLoader.exists(path):
			_keep.append(load(path)) # the cache is keyed by the scene's own meshes: keep them loaded
	for id in ["foundry_cleaver", "railspike_hammer"]:
		var wv: Node3D = WV.build(IDB.make(id), 0.014, true)
		if wv != null:
			wv.free()
			n += 1
	var dlg = tree.root.get_node_or_null("Dialogue") if tree != null else null
	if dlg != null and dlg.get("lines") is Dictionary:
		for id in dlg.lines:
			var a = dlg.lines[id].get("audio", "")
			if a is String and a != "" and ResourceLoader.exists(a):
				_keep.append(load(a))
				n += 1
	return n


## SMOOTHER GAMEPLAY 2: what play builds at runtime with its own materials, which the scene scan
## can't see yet: a street enemy of each kind as the game makes it (eye glow on the head bone, the
## hit-rim / burn shader, the health bar; frozen, no collision), and a loot drop's glow and glint. (The bench's --bench-newmats run named these as first-use compiles in the first camp.)
static func play_items(main_) -> Array:
	var out: Array = []
	for kind in [0, 1]:
		var e = EnemyScript.new()
		e.main = main_
		e.kind = kind
		e.process_mode = Node.PROCESS_MODE_DISABLED
		e.set_meta("prewarm", true)
		out.append(e)
	var lt = main_.get("loot") if main_ is Node else null
	if lt != null:
		var drop := Node3D.new()
		var U = load("res://scripts/util.gd")
		var Loot = load("res://scripts/loot.gd")
		U.part(drop, U.box(Vector3(0.1, 0.1, 0.1)), U.glow(Color(0.7, 0.03, 0.06), 2.5), Vector3.ZERO)
		Loot.glint(drop, Vector3.ZERO, Color(0.9, 0.8, 0.6), 0.05) # LOOT: the item glint (and the motes' fleck, the same shader)
		out.append(drop)
	return out


## Once a play item is in the tree: an enemy keeps out of every collision and query.
static func settle_play_item(n: Node) -> void:
	if n is CollisionObject3D:
		(n as CollisionObject3D).collision_layer = 0
		(n as CollisionObject3D).collision_mask = 0


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_card = CanvasLayer.new()
	_card.layer = 126
	add_child(_card)
	var bg := ColorRect.new()
	bg.color = Color(0.02, 0.012, 0.015, 1.0)
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_card.add_child(bg)
	var l := Label.new()
	l.text = "Preparing the night..."
	l.set_anchors_preset(Control.PRESET_CENTER)
	l.add_theme_font_size_override("font_size", 22)
	l.add_theme_color_override("font_color", Color(0.86, 0.68, 0.36))
	bg.add_child(l)
	_build()


func _camera() -> Camera3D:
	return get_viewport().get_camera_3d()


func _build() -> void:
	var t0 := Time.get_ticks_msec()
	_holder = Node3D.new()
	_holder.name = "PrewarmHolder"
	main.add_child(_holder)
	var items: Array[Node3D] = []
	# bodies (skinned meshes, their materials, the per-enemy overlay and eye glow)
	var overlay := StandardMaterial3D.new()
	overlay.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	overlay.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	overlay.albedo_color = Color(1, 1, 1, 0.3)
	var shaded := overlay.duplicate() as StandardMaterial3D
	shaded.shading_mode = BaseMaterial3D.SHADING_MODE_PER_PIXEL
	var scenes: Array = []
	for k in EnemyScript.ANIM_PATHS:
		scenes.append(EnemyScript._model_scene(k))
	for k in BossBase.ANIM_PATHS:
		scenes.append(BossBase._model_scene(k))
	var i := 0
	for ps in scenes:
		if ps == null:
			continue
		for variant in 2: # plain, and with the hit-flash / ash overlay pass
			var inst := (ps as PackedScene).instantiate() as Node3D
			if inst == null:
				continue
			_holder.add_child(inst)
			if variant == 1:
				for mi in inst.find_children("*", "MeshInstance3D", true, false):
					(mi as MeshInstance3D).material_overlay = overlay if i % 2 == 0 else shaded
			items.append(inst)
			i += 1
	# faces (face_anim.gd): the close-up face shaders with the lips' opening cut (FACE_HOLE), the mouth
	# set and the face-aware hit / ash overlays, compiled here rather than the first time someone
	# snarls near Sol
	for fk in ["vampire", "civilian"]:
		var fps := EnemyScript._model_scene(fk)
		if fps == null:
			continue
		for ov in [null, EnemyScript.fx_shader(), EnemyScript.ash_shader()]:
			var fi := fps.instantiate() as Node3D
			if fi == null:
				continue
			_holder.add_child(fi)
			if fk == "civilian":
				NpcLookW.apply(fi, NpcLookW.random_look(i))
			var face = FaceW.attach(fi, fk)
			if face != null:
				face.force_hole = true
				face.hold_jaw = 0.2
				face.hold_lip = 0.004
			if ov != null:
				var om := ShaderMaterial.new()
				om.shader = ov
				for mi in fi.find_children("*", "MeshInstance3D", true, false):
					(mi as MeshInstance3D).material_overlay = om
			items.append(fi)
			i += 1
	# FIGHT SMOOTH 3: the wolf's hit rim (enemy.gd FX shader) and the bosses' own overlay (plain on a
	# beast, with the face code on a human-form boss): a shader compiles once per skinned variant,
	# so one body each covers every model
	for pair in [["werewolf", EnemyScript.fx_shader()], ["werewolf", BossBase.overlay_shader()],
			["vampire", FaceW.overlay_variant(BossBase.overlay_shader())]]:
		var bps := EnemyScript._model_scene(pair[0])
		var bi := bps.instantiate() as Node3D if bps != null else null
		if bi == null:
			continue
		_holder.add_child(bi)
		if pair[0] == "vampire":
			FaceW.attach(bi, "vampire")
		var bm := ShaderMaterial.new()
		bm.shader = pair[1]
		for mi in bi.find_children("*", "MeshInstance3D", true, false):
			(mi as MeshInstance3D).material_overlay = bm
		items.append(bi)
	# every unique material in the world, plain + MultiMesh, with shadows
	var mats := {}
	for g in main.find_children("*", "GeometryInstance3D", true, false):
		if g is MeshInstance3D:
			var mi := g as MeshInstance3D
			if mi.material_override != null:
				mats[mi.material_override] = g is MeshInstance3D
			if mi.mesh != null:
				for s in mi.mesh.get_surface_count():
					var m := mi.get_active_material(s)
					if m != null:
						mats[m] = true
		elif g is CPUParticles3D:
			# PERF (lag round): the VFX kit's and the rooms' particles (sparks, blood, haze, embers)
			var cp := g as CPUParticles3D
			if cp.material_override != null:
				mats[cp.material_override] = true
			elif cp.mesh != null:
				for s in cp.mesh.get_surface_count():
					var m := cp.mesh.surface_get_material(s)
					if m != null:
						mats[m] = true
		elif g is MultiMeshInstance3D:
			var mmi := g as MultiMeshInstance3D
			if mmi.multimesh != null and mmi.multimesh.mesh != null:
				for s in mmi.multimesh.mesh.get_surface_count():
					var m := mmi.multimesh.mesh.surface_get_material(s)
					if mmi.material_override != null:
						m = mmi.material_override
					if m != null and not mats.has(m):
						mats[m] = false # false: draw it through a MultiMesh too
	var quad := QuadMesh.new()
	quad.size = Vector2(0.05, 0.05)
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = true
	mm.mesh = quad
	mm.instance_count = 1
	mm.set_instance_transform(0, Transform3D())
	mm.set_instance_color(0, Color.WHITE)
	var mat_count := 0
	for m in mats:
		var a := MeshInstance3D.new()
		a.mesh = quad
		a.material_override = m
		_holder.add_child(a)
		items.append(a)
		var b := MultiMeshInstance3D.new()
		b.multimesh = mm
		b.material_override = m
		_holder.add_child(b)
		items.append(b)
		mat_count += 1
	# combat effects: telegraphs, shockwave, blood puff, the health bar
	var fx := Node3D.new()
	_holder.add_child(fx)
	HFx.line_telegraph(fx, Vector3.ZERO, Vector3.FORWARD, 1.0, 0.5, 1.0)
	HFx.circle_telegraph(fx, Vector3.ZERO, 0.5, 1.0)
	HFx.shockwave(fx, Vector3.ZERO, 0.5)
	HFx.puff(fx, Vector3.ZERO, Color(0.55, 0.0, 0.03), 2)
	HFx.aura(fx, Color(1, 0.1, 0.1), 0.5, 1.0)
	var e = EnemyScript.new()
	e.set("main", null)
	e._build_bar()
	if e.hp_bar != null:
		var bar: MeshInstance3D = e.hp_bar
		e.remove_child(bar)
		_holder.add_child(bar)
		items.append(bar)
	e.free()
	items.append(fx)
	for it in play_items(main):
		_holder.add_child(it)
		settle_play_item(it)
		items.append(it)
	# PERF (lag round): on GL Compatibility a material lit by an omni or a spot light draws with its
	# own additive-pass shader variants, compiled the first time; the interiors' lights (Sanguine's
	# moving heads, Belle Rive's moon) and the hit flashes would compile them on the way in, so one
	# of each lights the grid now
	# CRASH (owner, Dec 10): on the web this compiled ~500 materials' light-pass variants in one burst
	# right as the Hunt starts (after the Begin the Hunt cutscene), the moment the owner's test
	# crashed; real GPUs (phones above all) can lose the WebGL context on a burst like that. Native
	# only now; the web compiles those variants as the rooms come into view, as before the lag round.
	if not OS.has_feature("web"):
		_warm_light_passes()
	# lay them out on a small grid right in front of the camera (all inside the frustum); the
	# holder follows the camera every frame (_process)
	var n := items.size()
	var cols := ceili(sqrt(float(n)))
	for k in n:
		var it := items[k]
		var gx := (k % cols) / float(maxi(cols - 1, 1)) - 0.5
		var gy := (k / cols) / float(maxi(cols - 1, 1)) - 0.5
		var sc := 1.0 if it is GeometryInstance3D else 0.2 # bodies and effect roots are big
		it.transform = Transform3D(Basis().scaled(Vector3.ONE * sc), Vector3(gx * 1.6, gy * 0.9, -2.2))
	_follow()
	last_report["gpu_items"] = n
	last_report["materials"] = mat_count
	last_report["build_ms"] = Time.get_ticks_msec() - t0


func _follow() -> void:
	var cam := _camera()
	if cam != null and _holder != null and is_instance_valid(_holder):
		_holder.global_transform = cam.global_transform


func _process(_d: float) -> void:
	_frames += 1
	_follow()
	if _frames >= FRAMES:
		if _holder != null:
			_holder.queue_free()
		_card.queue_free()
		print("prewarm: %s" % str(last_report))
		queue_free()


func _warm_light_passes() -> void:
	var omni := OmniLight3D.new()
	omni.omni_range = 6.0
	omni.light_energy = 0.4
	omni.position = Vector3(0, 0, -1.0)
	_holder.add_child(omni)
	var spot := SpotLight3D.new()
	spot.spot_range = 6.0
	spot.spot_angle = 60.0
	spot.light_energy = 0.4
	spot.position = Vector3(0, 0, -0.5)
	_holder.add_child(spot)


## The shader a material compiles to, as a key: BaseMaterial3D shares one shader among every
## material with the same modes, features and flags (textures and colours are uniforms), so warming
## one of each covers the rest. ShaderMaterials key on their Shader.
const _KEY_PROPS := ["transparency", "blend_mode", "cull_mode", "depth_draw_mode", "no_depth_test", "shading_mode",
	"diffuse_mode", "specular_mode", "disable_ambient_light", "disable_fog", "vertex_color_use_as_albedo",
	"vertex_color_is_srgb", "alpha_antialiasing_mode", "texture_filter", "texture_repeat", "billboard_mode",
	"billboard_keep_scale", "detail_blend_mode", "detail_uv_layer", "emission_operator", "emission_on_uv2",
	"roughness_texture_channel", "metallic_texture_channel", "ao_texture_channel", "ao_on_uv2",
	"refraction_texture_channel", "normal_enabled", "heightmap_deep_parallax", "uv1_triplanar", "uv2_triplanar",
	"uv1_world_triplanar", "uv2_world_triplanar", "use_point_size", "fixed_size", "proximity_fade_enabled",
	"distance_fade_mode", "grow", "use_particle_trails", "shadow_to_opacity", "disable_receive_shadows",
	"albedo_texture_force_srgb", "albedo_texture_msdf"]


## FIGHT SMOOTH 3: the shader variants a GeometryInstance3D draws with, as shader_key()s tagged by how
## it is drawn ("|skin" skinned, "|mm" MultiMesh or CPU particles): its surface or override materials,
## its overlay and every next pass. (PhoneWarm records what it drew; tests/fight_bench_core.gd lists
## what a fight draws beyond that.)
static func drawn_keys(g: Node) -> Array:
	var list: Array = []
	var tag := ""
	if g is MeshInstance3D:
		var mi := g as MeshInstance3D
		tag = "|skin" if mi.skin != null or mi.get_parent() is Skeleton3D else ""
		if mi.material_override != null:
			list.append(mi.material_override)
		elif mi.mesh != null:
			for k in mi.mesh.get_surface_count():
				list.append(mi.get_active_material(k))
		list.append(mi.material_overlay)
	elif g is MultiMeshInstance3D:
		var mmi := g as MultiMeshInstance3D
		tag = "|mm"
		if mmi.material_override != null:
			list.append(mmi.material_override)
		elif mmi.multimesh != null and mmi.multimesh.mesh != null:
			for k in mmi.multimesh.mesh.get_surface_count():
				list.append(mmi.multimesh.mesh.surface_get_material(k))
	elif g is CPUParticles3D:
		var cp := g as CPUParticles3D
		tag = "|mm"
		if cp.material_override != null:
			list.append(cp.material_override)
		elif cp.mesh != null:
			for k in cp.mesh.get_surface_count():
				list.append(cp.mesh.surface_get_material(k))
	elif g is GeometryInstance3D:
		list.append((g as GeometryInstance3D).material_override)
	var out: Array = []
	for m in list:
		while m is Material:
			out.append(shader_key(m) + tag)
			m = (m as Material).next_pass
	return out


static func shader_key(m: Material) -> String:
	if m is ShaderMaterial:
		var sh := (m as ShaderMaterial).shader
		return "sh:%d" % (sh.get_instance_id() if sh != null else 0)
	if not (m is BaseMaterial3D):
		return "o:%d" % m.get_instance_id()
	var bm := m as BaseMaterial3D
	var parts := PackedStringArray([m.get_class()])
	for f in BaseMaterial3D.FEATURE_MAX:
		parts.append("1" if bm.get_feature(f) else "0")
	for f in BaseMaterial3D.FLAG_MAX:
		parts.append("1" if bm.get_flag(f) else "0")
	for k in _KEY_PROPS:
		var v = bm.get(k)
		parts.append(str(v) if v != null else "-")
	return ",".join(parts)


## SMOOTHER GAMEPLAY 2: the phones' warm-up (no card, nothing loaded beyond what play loads anyway
## except the two street enemies a camp brings within the first minute). Each frame a few items are
## drawn ~1 mm across, 0.4 m in front of the lens (about a pixel: nothing shows, but the draw compiles its
## shader), held for two frames, then freed; fewer a frame while frames run slow. Bosses, the light-pass
## variants and shadows are left to come in their own time (mobile mode has no shadows; the light passes
## in one burst are what lost the WebGL context, Dec 10).
class PhoneWarm extends Node:
	var main
	var queue: Array = [] # Callables that each return a Node3D to draw (or null)
	var live: Array = [] # [node, frames left]
	var batch := 3
	var built := false
	var done_n := 0
	var t_start := 0
	var _quad: QuadMesh
	var _mm: MultiMesh
	static var warmed := {} # drawn_keys() of everything it drew (tests/fight_bench_core.gd)

	func _ready() -> void:
		name = "PhoneWarm"
		process_mode = Node.PROCESS_MODE_ALWAYS

	func _cam() -> Camera3D:
		return get_viewport().get_camera_3d() if is_inside_tree() else null

	func _build() -> void:
		built = true
		t_start = Time.get_ticks_msec()
		_quad = QuadMesh.new()
		_quad.size = Vector2(0.05, 0.05)
		_mm = MultiMesh.new()
		_mm.transform_format = MultiMesh.TRANSFORM_3D
		_mm.use_colors = true
		_mm.mesh = _quad
		_mm.instance_count = 1
		_mm.set_instance_transform(0, Transform3D())
		_mm.set_instance_color(0, Color.WHITE)
		var seen := {}
		var mats: Array = [] # [material, through a MultiMesh]
		var PW = load("res://scripts/prewarm.gd")
		for g in main.find_children("*", "GeometryInstance3D", true, false):
			var list: Array = []
			var via_mm := false
			if g is MeshInstance3D:
				var mi := g as MeshInstance3D
				if mi.material_override != null:
					list.append(mi.material_override)
				elif mi.mesh != null:
					for k in mi.mesh.get_surface_count():
						list.append(mi.get_active_material(k))
			elif g is MultiMeshInstance3D:
				var mmi := g as MultiMeshInstance3D
				via_mm = true
				if mmi.material_override != null:
					list.append(mmi.material_override)
				elif mmi.multimesh != null and mmi.multimesh.mesh != null:
					for k in mmi.multimesh.mesh.get_surface_count():
						list.append(mmi.multimesh.mesh.surface_get_material(k))
			elif g is CPUParticles3D:
				# FIGHT SMOOTH 3: particles draw through a MultiMesh, and most carry their material on
				# the mesh (the VFX kit's sparks and blood compiled on the first hit)
				var cp := g as CPUParticles3D
				via_mm = true
				if cp.material_override != null:
					list.append(cp.material_override)
				elif cp.mesh != null:
					for k in cp.mesh.get_surface_count():
						list.append(cp.mesh.surface_get_material(k))
			if g is MeshInstance3D and (g as MeshInstance3D).material_overlay != null:
				list.append((g as MeshInstance3D).material_overlay)
			for m in list:
				while m != null:
					var key: String = PW.shader_key(m) + ("|mm" if via_mm else "")
					if not seen.has(key):
						seen[key] = true
						mats.append([m, via_mm])
					m = m.next_pass if m is Material else null
		for e in mats:
			queue.append(_mat_item.bind(e[0], e[1]))
		# the street enemies (vampire, the Pack's civilian, and the wolf the Pack turns into every
		# night, mid-fight): loaded now, a beat apart, rather than the moment the first camp wakes.
		# FIGHT SMOOTH 3: each also with the hit rim / tint overlay and the vampire's ash (face-aware
		# variants of enemy.gd's FX / ASH shaders), which compiled on the first hit and the first kill.
		for k in ["vampire", "civilian", "werewolf"]:
			queue.append(_body_item.bind(k, null))
			queue.append(_body_item.bind(k, EnemyScript.fx_shader()))
			if k == "vampire":
				queue.append(_body_item.bind(k, EnemyScript.ash_shader()))
				if not MobileModeW.on(): # (Mobile mode keeps the lips closed: face_anim.gd)
					queue.append(_body_item.bind(k, null, true))
		# a boss's overlay, plain (beasts) and with the face code (human-form bosses), on the same
		# bodies: the field boss compiled it the moment it came into view
		queue.append(_body_item.bind("werewolf", BossBase.overlay_shader()))
		queue.append(_body_item.bind("vampire", FaceW.overlay_variant(BossBase.overlay_shader())))
		queue.append(_fx_item)
		queue.append(_play_items)
		# FIGHT SMOOTH 3: the weapons a killed vampire lets fall (searchable.gd DROPS: three small models,
		# 512 px maps): the first drop of each loaded its model on the kill's frame (~30 ms natively,
		# several times that on a phone) and compiled its material mid-fight. Built now, one a frame;
		# weapon_visual.gd keeps the build, so every drop after is an instance.
		for w in load("res://scripts/world/searchable.gd").DROPS:
			queue.append(_drop_item.bind(String(w.id), 0))
		# and the Arsenal's code-built steel at each rarity (the glow is a shader variant): the
		# procedural families (halberd, whip: no maps to load) and the hammer's model (loaded above).
		# The other models' blades load with the drop (loot.gd builds and draws the next one in a calm).
		for id in ["riverboat_pike", "censer_chain", "railspike_hammer"]:
			for r in 4:
				queue.append(_drop_item.bind(id, r))
		_report().merge({"phone_shaders": mats.size()}, true)

	static func _report() -> Dictionary:
		return load("res://scripts/prewarm.gd").last_report

	func _mat_item(m: Material, via_mm: bool) -> Node3D:
		if via_mm:
			var b := MultiMeshInstance3D.new()
			b.multimesh = _mm
			b.material_override = m
			return b
		var a := MeshInstance3D.new()
		a.mesh = _quad
		a.material_override = m
		return a

	func _body_item(k: String, overlay: Shader, hole := false) -> Node3D:
		var ps: PackedScene = EnemyScript._model_scene(k)
		var inst := ps.instantiate() as Node3D if ps != null else null
		if inst == null or (overlay == null and not hole):
			return inst
		add_child(inst)
		if k != "werewolf":
			var face = FaceW.attach(inst, k) # the face's skin shader under the overlay (as on a street enemy)
			if face != null and hole:
				# the parted lips (FACE_HOLE variant + the mouth set): a snarl up close, out of Mobile mode
				face.force_hole = true
				face._bind_material()
				face.hole = true
				face._apply_hole()
		if overlay == null:
			return inst
		var om := ShaderMaterial.new()
		om.shader = overlay
		for mi in inst.find_children("*", "MeshInstance3D", true, false):
			(mi as MeshInstance3D).material_overlay = om
		return inst

	func _fx_item() -> Node3D:
		var HFx2 = load("res://scripts/hunt/hunt_fx.gd")
		var fx := Node3D.new()
		add_child(fx) # the helpers parent their parts under it
		HFx2.line_telegraph(fx, Vector3.ZERO, Vector3.FORWARD, 1.0, 0.5, 1.0)
		HFx2.circle_telegraph(fx, Vector3.ZERO, 0.5, 1.0)
		HFx2.shockwave(fx, Vector3.ZERO, 0.5)
		HFx2.puff(fx, Vector3.ZERO, Color(0.55, 0.0, 0.03), 2)
		# FIGHT SMOOTH 3: an enemy's health bar and the tell's eye glint (first drawn mid-fight)
		var e = EnemyScript.new()
		e.set("main", null)
		e._build_bar()
		if e.hp_bar != null:
			var bar: MeshInstance3D = e.hp_bar
			e.remove_child(bar)
			bar.visible = true
			fx.add_child(bar)
		e.free()
		HFx2.glint(fx, Vector3.ZERO)
		return fx

	func _drop_item(id: String, r: int) -> Node3D:
		var vis: Node3D = load("res://scripts/items/weapon_visual.gd").build(load("res://scripts/items/item_db.gd").make(id, r), 0.014, true, false)
		if vis != null:
			add_child(vis)
		return vis

	func _play_items() -> Node3D:
		var PW = load("res://scripts/prewarm.gd")
		var holder := Node3D.new()
		add_child(holder)
		for it in PW.play_items(main):
			holder.add_child(it)
			PW.settle_play_item(it)
		return holder

	func _process(delta: float) -> void:
		if main == null or not is_instance_valid(main):
			queue_free()
			return
		if not bool(main.get("started")):
			return
		var cam := _cam()
		if cam == null:
			return
		if not built:
			_build()
			return
		# adapt to the device: a slow frame (a compile that cost a lot) halves the next batch
		var real := delta / maxf(Engine.time_scale, 0.01)
		batch = maxi(1, batch / 2) if real > 0.045 else mini(batch + 1, 6)
		for i in range(live.size() - 1, -1, -1):
			live[i][1] -= 1
			if live[i][1] <= 0:
				if is_instance_valid(live[i][0]):
					live[i][0].queue_free()
				live.remove_at(i)
		var n := 0
		while n < batch and not queue.is_empty():
			var c: Callable = queue.pop_front()
			var it = c.call()
			done_n += 1
			if it is Node3D:
				if it.get_parent() == null:
					add_child(it)
				live.append([it, 2])
				for g in [it] + it.find_children("*", "GeometryInstance3D", true, false):
					for k in load("res://scripts/prewarm.gd").drawn_keys(g):
						warmed[k] = true
				n += 1 if it is GeometryInstance3D else 3 # a body or an effect set counts for more
		# keep them sub-pixel, right in front of the lens
		var xf := cam.global_transform
		for k in live.size():
			var it: Node3D = live[k][0]
			if is_instance_valid(it):
				var sc := 0.01 if it is GeometryInstance3D else 0.0005 # ~1 px
				it.global_transform = Transform3D(xf.basis.scaled(Vector3.ONE * sc), xf.origin - xf.basis.z * 0.4 + xf.basis.x * 0.001 * k)
		if queue.is_empty() and live.is_empty():
			var r := _report()
			r["phone_items"] = done_n
			r["phone_ms"] = Time.get_ticks_msec() - t_start
			print("prewarm: phone warm-up done %s" % str(r))
			queue_free()
