extends RefCounted
## PHONE FPS 4 checks (run from tests/smoke_test.gd): the ?perf=1 readout stays hidden by default,
## Mobile mode's 30 Hz physics (no slow motion until 7.5 fps), its far plane and fog, the merged
## static meshes, the HUD's layered 2D drawing and the hidden alpha-0 full-screen rects.
## The rendered draw-call budget is tests/phone_draw_budget.gd (needs a GL context).

const SettingsScript = preload("res://scripts/settings.gd")
const MobileMode = preload("res://scripts/mobile_mode.gd")
const Glyphs = preload("res://scripts/ui/glyphs.gd")

var check: Callable


func _ok(name: String, cond: bool) -> bool:
	return check.call(name, cond)


func run(tree: SceneTree, main, chk: Callable) -> bool:
	check = chk
	var ok := true
	var st = tree.root.get_node_or_null("Settings")
	# --- the perf readout: only with ?perf=1 (--perf=1 off the web), never in Steam builds
	var PR = load("res://scripts/perf_readout.gd")
	ok = _ok("perf readout: hidden by default (no ?perf=1), shown for perf=1, Steam builds never",
		not PR.wanted("") and not PR.wanted("0") and PR.wanted("1") and st.get_node_or_null("PerfReadout") == null
		and tree.root.find_children("PerfReadout", "", true, false).is_empty() and PR.source_code.contains("not OS.has_feature(\"steam\")")) and ok
	var line: String = PR.summary_line(24.0, 41.6, 90.0, 98.0, 30, 1.2, 120.0, 95000.0, 6.1, 2.4, 3, 0.5)
	ok = _ok("perf readout: the 5 s console summary line (%s)" % line, line.begins_with("PERF: fps 24.0 ms 41.6") and line.contains("speed 98%") and line.contains("phys 30Hz") and line.contains("draws 120")) and ok
	# --- Mobile mode: physics at 30 Hz, a catch-up cap of 4 steps (slow motion only under 7.5 fps)
	var keep: Dictionary = SettingsScript.snapshot()
	var keep_tier: int = SettingsScript.tier
	var hz0 := Engine.physics_ticks_per_second
	st.set_value("mobile_mode", true)
	var on_hz := Engine.physics_ticks_per_second
	var on_steps := Engine.max_physics_steps_per_frame
	ok = _ok("mobile mode on: physics %d Hz, catch-up %d steps (real time down to %.1f fps)" % [on_hz, on_steps, float(on_hz) / on_steps],
		on_hz == 30 and on_steps >= 4 and float(on_hz) / on_steps <= 7.5 + 0.01) and ok
	ok = _ok("mobile mode on: far plane %.0f m, depth fog %.3f" % [MobileMode.far(300.0), MobileMode.fog_density(0.0)],
		MobileMode.far(300.0) <= 150.0 and MobileMode.fog_density(0.0) >= 0.015) and ok
	# the merge: three static meshes on two materials become one mesh with two surfaces
	var holder := Node3D.new()
	tree.root.add_child(holder)
	var m1 := StandardMaterial3D.new()
	var m2 := StandardMaterial3D.new()
	for i in 3:
		var mi := MeshInstance3D.new()
		mi.mesh = BoxMesh.new()
		mi.material_override = m1 if i < 2 else m2
		mi.position = Vector3(i, 0, 0)
		holder.add_child(mi)
	var merged: MeshInstance3D = MobileMode.merge_meshes(holder)
	var kids := 0
	for c in holder.get_children():
		if not c.is_queued_for_deletion():
			kids += 1
	ok = _ok("mobile mode on: static meshes merged per material (%d node, %d surfaces)" % [kids, merged.mesh.get_surface_count() if merged else -1],
		merged != null and kids == 1 and merged.mesh.get_surface_count() == 2 and merged.get_aabb().size.x > 2.5) and ok
	holder.queue_free()
	var b := Glyphs.Batch.new()
	var sb := StyleBoxFlat.new()
	sb.set_corner_radius_all(3)
	sb.set_border_width_all(1)
	b.draw_style_box(sb, Rect2(0, 0, 20, 10))
	ok = _ok("mobile mode on: HUD keycaps square (rects batch, rounded boxes are a draw call each)",
		b.square and b.fills.size() == 5 and b.fills[0][0] == "draw_rect") and ok
	st.set_value("mobile_mode", false)
	ok = _ok("mobile mode off: physics back to %d Hz, far plane and fog untouched" % Engine.physics_ticks_per_second,
		Engine.physics_ticks_per_second == hz0 and MobileMode.far(300.0) == 300.0 and MobileMode.fog_density(0.004) == 0.004
		and MobileMode.merge_meshes(Node3D.new()) == null) and ok
	SettingsScript.restore(keep)
	SettingsScript.tier = keep_tier
	st.apply_all()
	st.apply_graphics()
	SettingsScript.save_settings()
	# --- the HUD's 2D: glyph lines, the status bars and the quick slots recorded and drawn in layers
	var b2 := Glyphs.Batch.new()
	Glyphs.draw_text(b2, ThemeDB.fallback_font, Vector2(0, 20), "[E] open  [Q] lock-on  [Space] jump", 13, Color.WHITE, 4, "kb")
	ok = _ok("HUD: a glyph line records into layers (%d fills, %d strokes, %d outlines, %d text sizes), drawn layer by layer" % [b2.fills.size(), b2.strokes.size(), b2.outlines.size(), b2.texts.size()],
		b2.fills.size() >= 3 and b2.outlines.size() >= 3 and b2.texts.size() >= 2) and ok
	var gl_src := FileAccess.get_file_as_string("res://scripts/ui/glyph_label.gd")
	var hud_src := FileAccess.get_file_as_string("res://scripts/hud.gd")
	var qh_src := FileAccess.get_file_as_string("res://scripts/ui/quick_hud.gd")
	ok = _ok("HUD: the glyph labels, status bars and quick slots draw through Glyphs.Batch",
		gl_src.contains("Glyphs.Batch.new()") and hud_src.contains("Glyphs.Batch.new()") and qh_src.contains("Glyphs.Batch.new()")) and ok
	if main != null and main.get("hud") != null:
		var hud = main.hud
		await tree.process_frame
		ok = _ok("HUD: the damage vignette and Frenzy tint are hidden at alpha 0 (a full-screen blend each)",
			(hud.vignette.visible == (hud.vignette.color.a > 0.002)) and (hud.frenzy_tint.visible == (hud.frenzy_tint.color.a > 0.002))) and ok
	# --- enemies: at 60 Hz the model sits on the body (no offset); the 30 Hz offset is in enemy.gd
	var en_src := FileAccess.get_file_as_string("res://scripts/enemy.gd")
	ok = _ok("enemies: drawn between physics ticks when physics runs under 60 Hz",
		en_src.contains("func _interp_visual()") and en_src.contains("Engine.physics_ticks_per_second < 60")) and ok
	# --- iPHONE CRASH FIX (Dec 17): the build the iPhone aborted on while loading ("corrupted its heap
	# memory area (address 0)") had added two browser-dependent paths; both are off on the web again.
	# 1. the shell no longer overrides window.devicePixelRatio by default (only ?lowdpr=1, for tests)
	var shell := FileAccess.get_file_as_string("res://web/shell.html")
	var gate := shell.find("lowdpr=1")
	var dpr_at := shell.find("Object.defineProperty(window, 'devicePixelRatio'")
	ok = _ok("web shell: no devicePixelRatio override unless ?lowdpr=1 (iPhone load crash)",
		not shell.contains("window.devicePixelRatio = 2") and not shell.contains("matchMedia('(pointer: coarse)').matches;\n\t\tconst keep") \
			and (dpr_at < 0 or (gate >= 0 and gate < dpr_at))) and ok
	# 2. no imported WAV on the web (Godot 4.3 plays a WAV there as a Web Audio sample): Ogg there, and
	#    the .wav twins are left out of the Web export
	var au_src := FileAccess.get_file_as_string("res://scripts/audio/audio.gd")
	var presets := FileAccess.get_file_as_string("res://export_presets.cfg")
	var web_excl := presets.get_slice("[preset.0.options]", 0)
	ok = _ok("web: fight SFX stay Ogg on the web, no .wav in the Web export (iPhone load crash)",
		au_src.contains("const WAV_ON_WEB := false") and au_src.contains("use_wav() and ResourceLoader.exists(wav)") \
			and web_excl.contains("name=\"Web\"") and web_excl.contains("assets/audio/sfx/*.wav")) and ok
	return ok
