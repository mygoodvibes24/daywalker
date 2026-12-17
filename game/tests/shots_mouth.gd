extends SceneTree
## Close-ups of the mouth (face_anim.gd) on Sol, an NPC (Lionel on the civilian rig) and a vampire:
## closed, speaking, a snarl, the bite, pain and the slack death jaw, front and three-quarter, the
## posed idle clip with a snarl, and a far shot (the painted gap, no mouth set).
##   xvfb-run godot [--rendering-method gl_compatibility] --resolution 960x540 -s res://tests/shots_mouth.gd -- --out=DIR [--rig=sol]

const Face = preload("res://scripts/face_anim.gd")
const NpcLook = preload("res://scripts/world/npc_look.gd")
var out := "user://shots_mouth"
var only := ""
const RIGS := {"sol": "res://assets/characters/sol/sol_modular.scn", "civilian": "res://assets/characters/civilian/civilian_anim.scn",
	"vampire": "res://assets/characters/vampire/vampire_anim.scn", "marcus": "res://assets/characters/marcus/marcus_anim.scn",
	"nia": "res://assets/characters/nia/nia.scn"}
## [name, jaw rad, upper lip m]
const STATES := [["closed", 0.0, 0.0], ["speak", 0.07, 0.0006], ["speak_loud", 0.085, 0.0008], ["snarl", 0.24, 0.0058],
	["bite", 0.36, 0.0048], ["pain", 0.13, 0.003], ["death", 0.18, 0.0]]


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
	await process_frame
	for k in RIGS:
		if only != "" and k != only:
			continue
		var s: Node3D = load(RIGS[k]).instantiate()
		root.add_child(s)
		if k == "civilian":
			NpcLook.apply(s, NpcLook.look_for("lionel"))
		var gl := s.find_child("Glasses", true, false) as Node3D
		if gl != null:
			gl.visible = false
		var f = Face.attach(s, k, "")
		f.force_hole = true
		f.hold_blink = 0.0
		var d: Dictionary = Face.RIGS[k]
		var mo: Vector3 = d.mouth
		var ap := s.get_node_or_null("AnimationPlayer") as AnimationPlayer
		if ap != null:
			ap.active = false
		for sk in s.find_children("*", "Skeleton3D", true, false):
			sk.reset_bone_poses()
		f._check = 0.0
		for i in 3: await process_frame
		for st in STATES:
			f.hold_jaw = st[1]
			f.hold_lip = st[2]
			var at: Vector3 = s.global_transform * (mo + Vector3(0, -0.012, 0))
			cam.global_transform = Transform3D(Basis(), at + Vector3(0.0, 0.01, 0.36)).looking_at(at, Vector3.UP)
			await _shot("mouth_%s_%s" % [k, st[0]])
			if st[0] in ["closed", "snarl", "bite", "death"]:
				cam.global_transform = Transform3D(Basis(), at + Vector3(0.26, -0.02, 0.26)).looking_at(at, Vector3.UP)
				await _shot("mouth_%s_%s_3q" % [k, st[0]])
			if st[0] in ["bite", "snarl"]: # the profile: does the chin swing into the neck?
				cam.global_transform = Transform3D(Basis(), at + Vector3(0.42, -0.03, 0.0)).looking_at(at, Vector3.UP)
				await _shot("mouth_%s_%s_side" % [k, st[0]])
		# live: the jaw on its own, riding a sound (Sol: a voiced line; the vampire: a hiss), frames 0.15 s apart
		if k == "sol" or k == "vampire":
			f.hold_jaw = -1.0
			f.hold_lip = -1.0
			f.calm()
			var at3: Vector3 = s.global_transform * (mo + Vector3(0, -0.012, 0))
			cam.global_transform = Transform3D(Basis(), at3 + Vector3(0.0, 0.01, 0.36)).looking_at(at3, Vector3.UP)
			var a3: AudioStreamPlayer3D = null
			if k == "sol":
				f.speaker = "sol"
				var dl = root.get_node_or_null("Dialogue")
				if dl != null:
					for id in dl.lines:
						var l: Dictionary = dl.lines[id]
						if String(l.speaker) == "sol" and dl._env.has(String(l.get("audio", ""))) and float(l.get("duration", 0.0)) > 1.5:
							dl.play(id)
							print("live line ", id)
							break
			else:
				a3 = AudioStreamPlayer3D.new()
				a3.stream = load("res://assets/audio/sfx/vamp_hiss.ogg")
				s.add_child(a3)
				a3.play()
				f.follow_sound(a3, "hiss")
			var t0 := Time.get_ticks_msec()
			for n in 8:
				while Time.get_ticks_msec() - t0 < 150 * (n + 1):
					await process_frame
				await RenderingServer.frame_post_draw
				root.get_texture().get_image().save_png("%s/mouth_%s_live_%d.png" % [out, k, n])
				print("live %s t=%.2f jaw=%.3f lip=%.4f" % [k, (Time.get_ticks_msec() - t0) / 1000.0, f.jaw, f.lip])
			if a3 != null:
				a3.queue_free()
			f.speaker = ""
			f.hold_blink = 0.0
		# a far shot: the painted gap, no mouth set
		f.force_hole = false
		f.hold_jaw = 0.24
		f.hold_lip = 0.0058
		var at2: Vector3 = s.global_transform * (mo + Vector3(0, 0.0, 0))
		cam.global_transform = Transform3D(Basis(), at2 + Vector3(0.0, 0.0, 11.0)).looking_at(at2, Vector3.UP)
		cam.fov = 3.0
		f._check = 0.0
		await _shot("mouth_%s_far_snarl" % k)
		cam.fov = 24.0
		f.force_hole = true
		f._check = 0.0
		# the posed idle clip, snarling: the mouth set must ride the head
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
			var cc := g * mo
			cam.global_transform = Transform3D(Basis(), g * (mo + Vector3(0.12, 0.0, 0.4))).looking_at(cc, Vector3.UP)
			f.hold_jaw = 0.24
			f.hold_lip = 0.0058
			await _shot("mouth_%s_posed_snarl" % k)
		print("mouth ", k, " active=", f.active, " hole=", f.hole, " mouth_set=", f.mouth_node != null, " clip=", clip)
		s.free()
		await process_frame
	quit()


func _shot(name: String) -> void:
	for i in 4: await process_frame
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png("%s/%s.png" % [out, name])
