extends RefCounted
## Group M (desktop look and Steam): the desktop export presets, the renderer per platform, what
## each graphics preset turns on, the sparkle fixes (surface material footprint fade, mip bias,
## roughness limiter), the lower rooftop Descent and Sol's night light.

const SettingsScript = preload("res://scripts/settings.gd")

var tree: SceneTree
var check: Callable


func _ok(name: String, cond: bool) -> bool:
	return check.call(name, cond)


func run(tree_: SceneTree, main, check_: Callable) -> bool:
	tree = tree_
	check = check_
	var ok := _presets()
	ok = _renderer() and ok
	ok = _tiers() and ok
	ok = _materials(main) and ok
	ok = await _descent(main) and ok
	ok = _sol_light(main) and ok
	return ok


func _preset(cf: ConfigFile, platform: String) -> String:
	for s in cf.get_sections():
		if not s.ends_with(".options") and str(cf.get_value(s, "platform", "")) == platform:
			return s
	return ""


func _presets() -> bool:
	var cf := ConfigFile.new()
	var ok := _ok("export_presets.cfg loads", cf.load("res://export_presets.cfg") == OK)
	var web := _preset(cf, "Web")
	ok = _ok("the Web preset is still there, with its page shell", web != "" and str(cf.get_value(web + ".options", "html/custom_html_shell", "")) == "res://web/shell.html") and ok
	for plat in ["Windows Desktop", "Linux"]:
		var s := _preset(cf, plat)
		var ex := str(cf.get_value(s, "exclude_filter", "")) if s != "" else ""
		ok = _ok("a %s preset exists (x86_64)" % plat, s != "" and str(cf.get_value(s + ".options", "binary_format/architecture", "")) == "x86_64") and ok
		ok = _ok("the %s preset leaves tests, tools and assets_staging out (%s)" % [plat, ex], ex.contains("tests/*") and ex.contains("tools/*") and ex.contains("assets_staging/*")) and ok
		ok = _ok("the %s preset ships desktop (S3TC/BPTC) textures" % plat, s != "" and bool(cf.get_value(s + ".options", "texture_format/s3tc_bptc", false))) and ok
	return ok


func _renderer() -> bool:
	var ok := _ok("native builds render with Forward+", str(ProjectSettings.get_setting("rendering/renderer/rendering_method")) == "forward_plus")
	ok = _ok("the web build keeps GL Compatibility", str(ProjectSettings.get_setting("rendering/renderer/rendering_method.web", "")) == "gl_compatibility") and ok
	ok = _ok("Forward+ limits specular aliasing (roughness limiter on, amount >= 0.5)",
		bool(ProjectSettings.get_setting("rendering/anti_aliasing/screen_space_roughness_limiter/enabled", true))
		and float(ProjectSettings.get_setting("rendering/anti_aliasing/screen_space_roughness_limiter/amount", 0.25)) >= 0.5) and ok
	return ok


## Each preset turns on what it promises in the Environment (_apply_env) and the AA / mip bias.
func _tiers() -> bool:
	var st = tree.root.get_node_or_null("Settings")
	if st == null:
		return _ok("the Settings autoload runs", false)
	var keep: Dictionary = SettingsScript.snapshot()
	var keep_tier: int = SettingsScript.tier
	var ok := true
	# [ssao, ssr, ssil, volumetric fog, glow] per preset (Very Low .. High)
	var want := [[false, false, false, false, false], [false, false, false, false, false],
		[false, false, false, false, true], [true, true, true, true, true]]
	for t in 4:
		SettingsScript.set_tier_values(t)
		var env := Environment.new()
		env.ssao_enabled = true
		env.ssr_enabled = true
		env.ssil_enabled = true
		env.volumetric_fog_enabled = true
		env.glow_enabled = true
		var we := WorldEnvironment.new()
		we.environment = env
		st._apply_env(we)
		var got := [env.ssao_enabled, env.ssr_enabled, env.ssil_enabled, env.volumetric_fog_enabled, env.glow_enabled]
		ok = _ok("%s preset: SSAO/SSR/SSIL/volumetric fog/glow = %s" % [SettingsScript.PRESETS[t], got], got == want[t]) and ok
		we.free()
	SettingsScript.set_tier_values(0)
	var b0: float = SettingsScript.mip_bias()
	SettingsScript.set_tier_values(2)
	var b2: float = SettingsScript.mip_bias()
	ok = _ok("no-AA presets blur distant texels a little more (mip bias %.2f > FXAA %.2f > 0)" % [b0, b2], b0 > b2 and b2 > 0.0) and ok
	SettingsScript.set_tier_values(3)
	ok = _ok("High is the full look: shadows high, fog full, TAA/MSAA, all lights", SettingsScript.shadow_quality == 2 and SettingsScript.fog_quality == 2
		and SettingsScript.aa >= 2 and SettingsScript.light_quality == 2 and SettingsScript.resolution_scale >= 1.0) and ok
	SettingsScript.restore(keep)
	SettingsScript.tier = keep_tier
	st.apply_graphics()
	return ok


## The walls and pavements fade their normal maps and raise roughness with distance (V2).
func _materials(main) -> bool:
	var ok := true
	var city = main.get("city") if main != null else null
	if city == null:
		return _ok("the city exists for the material checks", false)
	for k in ["stone", "brick", "sidewalk", "cobble_fan", "stucco"]:
		var m = city.M.get(k)
		var code: String = (m.shader.code if m is ShaderMaterial and m.shader != null else "")
		ok = _ok("city '%s' material fades its normal map with the screen footprint" % k, code.contains("fwidth") and code.contains("NORMAL_MAP_DEPTH") and code.contains("far_floor")) and ok
	var stone = city.M.get("stone")
	if stone is ShaderMaterial:
		ok = _ok("the stone keeps its photographic albedo and normal map", stone.get_shader_parameter("albedo_tex") != null and stone.get_shader_parameter("normal_tex") != null) and ok
	return ok


## V9: the rooftop Descent starts at street-lamp height, not 24 m over the HLOD boxes.
func _descent(main) -> bool:
	var Cfg = load("res://scripts/hunt/hunt_config.gd")
	var Terrain = load("res://scripts/map/terrain.gd")
	var pt = null
	for d in Cfg.DEPLOY_POINTS:
		if d.type == "rooftop":
			pt = Terrain.grounded(d)
			break
	if pt == null:
		return true # no rooftop point on this map
	var pl = main.player
	var keep_pos: Vector3 = pl.global_position
	var keep_cam = tree.root.get_viewport().get_camera_3d()
	var dep = load("res://scripts/hunt/deploy.gd").new()
	dep.main = main
	main.add_child(dep)
	dep.play(pt, {})
	var rise: float = dep.cam_from.y - float(pt.pos.y)
	var cam_from: Vector3 = dep.cam_from
	var far_ok: bool = dep.cam != null and pl.camera != null and is_equal_approx(dep.cam.far, pl.camera.far)
	dep.finish()
	dep.queue_free()
	await tree.process_frame
	pl.global_position = keep_pos
	if keep_cam != null and is_instance_valid(keep_cam):
		keep_cam.current = true
	var inward: bool = (Vector3(pt.pos) - cam_from).dot(Vector3(pt.face)) > 0.0
	var ok := _ok("the rooftop Descent opens low (camera %.1f m up, <= 10), looking in over the city, not out at the backdrop" % rise, rise <= 10.0 and inward)
	ok = _ok("the Descent camera keeps the follow camera's far plane (nothing past the fog)", far_ok) and ok
	return ok


## V4: Sol's own lights (layer-masked, never the world's) carry him at night.
func _sol_light(main) -> bool:
	var atmo = main.get_node_or_null("Atmosphere")
	if atmo == null or atmo.get("fill") == null:
		return _ok("Sol's fill light exists", false)
	var fill: OmniLight3D = atmo.fill
	var rim: OmniLight3D = atmo.rim
	var mask: int = atmo.SOL_LIGHT_LAYER
	var ok := _ok("Sol's fill and rim light only his layer", fill.light_cull_mask == mask and rim.light_cull_mask == mask)
	ok = _ok("Sol's fill casts no shadow and no fog (no torch beam)", not fill.shadow_enabled and fill.light_volumetric_fog_energy == 0.0) and ok
	return ok
