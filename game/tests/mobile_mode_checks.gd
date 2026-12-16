extends RefCounted
## MOBILE MODE checks (scripts/mobile_mode.gd, testing only): the one Options setting that runs the
## web build on a phone, beyond the Very Low preset. Run from tests/smoke_test.gd.

const SettingsScript = preload("res://scripts/settings.gd")
const MobileMode = preload("res://scripts/mobile_mode.gd")

var tree: SceneTree
var main
var check: Callable


func _ok(name: String, cond: bool) -> bool:
	return check.call(name, cond)


func run(t: SceneTree, m, chk: Callable) -> bool:
	tree = t
	main = m
	check = chk
	var st = tree.root.get_node_or_null("Settings")
	if st == null:
		return _ok("mobile mode: the Settings autoload runs", false)
	var keep: Dictionary = SettingsScript.snapshot()
	var keep_tier: int = SettingsScript.tier
	var ok := _ok("mobile mode: one saved graphics setting, Off by default off a phone, available outside Steam",
		SettingsScript.SPEC.get("mobile_mode", [""])[0] == "graphics" and not MobileMode.default_on() and MobileMode.available()
		and not OS.has_feature("steam"))
	var op_src := FileAccess.get_file_as_string("res://scripts/menu/options_panel.gd")
	ok = _ok("mobile mode: an Options graphics row, hidden in Steam builds",
		op_src.contains("[\"mobile_mode\", \"Mobile mode") and op_src.contains("if key == \"mobile_mode\": # MOBILE MODE: never in Steam")) and ok
	var vfx_src := FileAccess.get_file_as_string("res://scripts/vfx_kit.gd")
	var hfx_src := FileAccess.get_file_as_string("res://scripts/hunt/hunt_fx.gd")
	ok = _ok("mobile mode: the VFX kit and hunt FX caps go through mobile_mode.gd",
		vfx_src.contains("mobile_mode.gd\").decals(") and hfx_src.contains("mobile_mode.gd\").blood_drops(")) and ok
	# --- On: beyond Very Low
	SettingsScript.set_tier_values(0)
	var vl := SettingsScript.snapshot()
	var vl_enemies: int = SettingsScript.max_enemies(12)
	st.set_value("mobile_mode", true)
	var vp: Viewport = st.get_viewport()
	ok = _ok("mobile mode on: lower render scale (%.2f) and view distance (%.0f m) than Very Low" % [SettingsScript.resolution_scale, SettingsScript.view_distance],
		MobileMode.on() and SettingsScript.resolution_scale < float(vl.resolution_scale) and SettingsScript.view_distance < float(vl.view_distance)
		and vp.scaling_3d_scale <= 0.5 + 0.001) and ok
	ok = _ok("mobile mode on: few lights, no shadows, static coat, simple post FX",
		SettingsScript.light_quality == 0 and SettingsScript.shadow_quality == 0 and SettingsScript.coat_quality == 0
		and not SettingsScript.post_fx and SettingsScript.fog_quality == 0 and not SettingsScript.rain
		and is_equal_approx(MobileMode.light_fade(22.0), MobileMode.LIGHT_FADE)) and ok
	ok = _ok("mobile mode on: lighter crowds (%d vs %d) and fewer particles" % [SettingsScript.max_enemies(12), vl_enemies],
		SettingsScript.max_enemies(12) < vl_enemies and SettingsScript.vfx_amount < float(vl.vfx_amount)
		and SettingsScript.foliage_density < float(vl.foliage_density)) and ok
	ok = _ok("mobile mode on: fewer decals (%d of 12) and blood drops (%d of 18)" % [MobileMode.decals(12), MobileMode.blood_drops(18)],
		MobileMode.decals(12) < 12 and MobileMode.blood_drops(18) < 18) and ok
	ok = _ok("mobile mode on: smaller texture use and coarser LODs (mip bias %.2f, LOD threshold %.1f)" % [vp.texture_mipmap_bias, vp.mesh_lod_threshold],
		vp.texture_mipmap_bias >= SettingsScript.mip_bias() + 0.99 and vp.mesh_lod_threshold > 1.0) and ok
	ok = _ok("mobile mode on: frame rate capped at 30 (max_fps %d)" % Engine.max_fps,
		SettingsScript.fps_cap == 0 and Engine.max_fps == (0 if SettingsScript.uncapped else 30)) and ok
	st.set_value("tier", 3)
	ok = _ok("mobile mode on: a preset change keeps the phone values",
		SettingsScript.tier == 0 and is_equal_approx(SettingsScript.resolution_scale, float(MobileMode.VALUES.resolution_scale))
		and SettingsScript.shadow_quality == 0) and ok
	var cf := ConfigFile.new()
	ok = _ok("mobile mode on: saved in settings.cfg", cf.load(SettingsScript.PATH) == OK and bool(cf.get_value("graphics", "mobile_mode", false))) and ok
	# apply to the live world: nothing breaks (lights, geometry, the post layer)
	st.apply_graphics()
	await tree.process_frame
	await tree.process_frame
	# --- Off: back to this device's preset
	st.set_value("mobile_mode", false)
	ok = _ok("mobile mode off: back to this device's preset (%s), uncapped LODs and mip bias" % SettingsScript.tier_name(),
		not MobileMode.on() and SettingsScript.tier == SettingsScript.detect_tier() and SettingsScript.matches_tier(SettingsScript.tier)
		and is_equal_approx(vp.mesh_lod_threshold, 1.0) and is_equal_approx(vp.texture_mipmap_bias, SettingsScript.mip_bias())
		and MobileMode.decals(12) == 12 and MobileMode.blood_drops(18) == 18) and ok
	await tree.process_frame
	SettingsScript.restore(keep)
	SettingsScript.tier = keep_tier
	st.apply_all()
	st.apply_graphics()
	SettingsScript.save_settings()
	return ok
