extends SceneTree
## Close-ups of every face rig (face_anim.gd) in held states: open, half blink, shut, jaw open, a side
## view; then the idle clip posed with the lids shut and the jaw open (does the face ride the head?).
##   xvfb-run godot --rendering-method gl_compatibility --resolution 960x540 -s res://tests/shots_faces.gd -- --out=DIR [--rig=sol]

const Face = preload("res://scripts/face_anim.gd")
const NpcLook = preload("res://scripts/world/npc_look.gd")
var out := "user://shots_faces"
var only := ""
const RIGS := {"sol": "res://assets/characters/sol/sol_modular.scn", "nia": "res://assets/characters/nia/nia.scn",
	"civilian": "res://assets/characters/civilian/civilian_anim.scn", "vampire": "res://assets/characters/vampire/vampire_anim.scn",
	"marcus": "res://assets/characters/marcus/marcus_anim.scn"}


func _initialize() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--out="):
			out = a.substr(6)
		elif a.begins_with("--rig="):
			only = a.substr(6)
	DirAccess.make_dir_recursive_absolute(out)
	var env := WorldEnvironment.new()
	env.environment = Environment.new()
	env.environment.background_mode = Environment.BG_COLOR
	env.environment.background_color = Color(0.06, 0.06, 0.07)
	env.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.environment.ambient_light_color = Color(0.5, 0.5, 0.55)
	env.environment.ambient_light_energy = 0.6
	root.add_child(env)
	var sun := DirectionalLight3D.new()
	sun.rotation = Vector3(-0.5, 0.5, 0)
	sun.light_energy = 1.4
	root.add_child(sun)
	var cam := Camera3D.new()
	cam.fov = 24.0
	root.add_child(cam)
	cam.current = true
	for k in RIGS:
		if only != "" and k != only:
			continue
		var s: Node3D = load(RIGS[k]).instantiate()
		root.add_child(s)
		if k == "civilian":
			NpcLook.apply(s, NpcLook.look_for("lionel"))
		var f = Face.attach(s, k, "")
		var d: Dictionary = Face.RIGS[k]
		var eye: Vector3 = (d.eyes[0] + d.eyes[1]) * 0.5
		var mo: Vector3 = d.mouth
		var c := Vector3(eye.x, (eye.y + mo.y) * 0.5, mo.z)
		var ap := s.get_node_or_null("AnimationPlayer") as AnimationPlayer
		if ap != null:
			ap.active = false
		for sk in s.find_children("*", "Skeleton3D", true, false):
			sk.reset_bone_poses()
		var gl := s.find_child("Glasses", true, false) as Node3D
		if gl != null:
			gl.visible = false
		var states := [["open", 0.0, 0.0], ["half", 0.5, 0.0], ["shut", 1.0, 0.0], ["jaw", 0.0, Face.JAW_MAX], ["jaw_half", 0.0, Face.JAW_MAX * 0.5], ["jaw_shut", 0.0, 0.0]]
		for st in states:
			var at: Vector3 = s.global_transform * (eye if st[2] == 0.0 and not String(st[0]).begins_with("jaw") else mo)
			cam.global_transform = Transform3D(Basis(), at + Vector3(0.0, 0.0, 0.42)).looking_at(at, Vector3.UP)
			f.hold_blink = st[1]
			f.hold_jaw = st[2]
			for i in 4: await process_frame
			await RenderingServer.frame_post_draw
			root.get_texture().get_image().save_png("%s/face_%s_%s.png" % [out, k, st[0]])
		# a side view with the jaw open (does the chin drop, not slide?)
		cam.global_transform = Transform3D(Basis(), c + Vector3(0.42, 0.0, 0.3)).looking_at(c, Vector3.UP)
		f.hold_jaw = Face.JAW_MAX
		for i in 4: await process_frame
		await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_png("%s/face_%s_side.png" % [out, k])
		# a posed clip: the face must stay on the moving head
		var clip := ""
		if ap != null:
			for nm in ["idle", "death", "hit"]:
				if ap.has_animation(nm):
					clip = nm
					break
		if clip != "":
			ap.active = true
			ap.play(clip)
			ap.seek(0.6, true)
			ap.pause()
			var sk := s.find_children("*", "Skeleton3D", true, false)[0] as Skeleton3D
			var hb := sk.find_bone(String(d.bone))
			for i in 3: await process_frame
			var g := sk.global_transform * sk.get_bone_global_pose(hb) * sk.get_bone_global_rest(hb).affine_inverse()
			var cc := g * c
			cam.global_transform = Transform3D(Basis(), g * (c + Vector3(0.0, 0.0, 0.55))).looking_at(cc, Vector3.UP)
			f.hold_blink = 1.0
			f.hold_jaw = Face.JAW_MAX
			for i in 4: await process_frame
			await RenderingServer.frame_post_draw
			root.get_texture().get_image().save_png("%s/face_%s_posed.png" % [out, k])
		print("face ", k, " active=", f.active, " mat=", f.mat != null, " clip=", clip)
		s.free()
	quit()
