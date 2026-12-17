extends RefCounted
## MOBILE MODE (testing only; the owner removes it for the Steam release).
## One On/Off setting (Settings.mobile_mode, Options > Graphics) that runs the web build on a phone:
## it goes beyond the Very Low preset. Everything it changes lives here; the hooks elsewhere are
## one-liners marked "MOBILE MODE" (settings.gd, options_panel.gd, vfx_kit.gd, hunt_fx.gd).
## To remove it: delete this file and every line that mentions MobileMode / mobile_mode.
##
## Default: On on phone browsers (prewarm.gd phone_web()), Off elsewhere. Hidden and always Off in
## Steam / desktop builds (feature "steam").

## The graphics values Mobile mode forces (Very Low is resolution 0.55, view 55 m, foliage 0.3,
## clutter 0.35, crowd 0.7, effects 0.35; these go below it).
const VALUES := {
	"tier": 0, "quality": 0, "resolution_scale": 0.5, "dynamic_res": true, "shadow_quality": 0,
	"shadow_distance": 20.0, "view_distance": 40.0, "foliage_density": 0.15, "prop_density": 0.2,
	"crowd_density": 0.5, "fog_quality": 0, "post_fx": false, "ssao": false, "rain": false, "aa": 0,
	"coat_quality": 0, "vfx_amount": 0.2, "light_quality": 0, "fps_cap": 0,
}
## Smaller texture use: sample a mip lower everywhere (half the texels read per surface).
const MIP_BIAS := 1.0
## Simpler LODs: switch to the coarser automatic mesh LODs sooner (Godot default 1.0).
const MESH_LOD_THRESHOLD := 4.0
## Lights fade out this close (the Few light setting fades at 22 m).
const LIGHT_FADE := 14.0
## Ground decals (blood splats, scorches) alive at once (vfx_kit.gd pools 12).
const DECALS := 4
## Droplets per blood spray (hunt_fx.gd; 18 normally).
const BLOOD_DROPS := 8
## Blood drips (a wounded enemy's trail) alive at once (vfx_kit.gd pools 10).
const DRIPS := 4


static func available() -> bool:
	return not OS.has_feature("steam")


static func default_on() -> bool:
	return available() and load("res://scripts/prewarm.gd").phone_web()


## True when Mobile mode is switched on (never in Steam builds).
static func on() -> bool:
	return available() and bool(load("res://scripts/settings.gd").mobile_mode)


## Force the graphics values onto Settings (its static vars). Called by settings.gd after every
## load / preset / value change, so the phone values always win while the mode is on.
static func force(settings_script: GDScript) -> void:
	if not on():
		return
	for k in VALUES:
		settings_script.set(k, VALUES[k])


## The viewport side: texture mip bias, mesh LOD threshold (settings.gd _apply_viewport_aa).
static func apply_viewport(vp: Viewport, base_mip_bias: float) -> void:
	vp.texture_mipmap_bias = base_mip_bias + (MIP_BIAS if on() else 0.0)
	vp.mesh_lod_threshold = MESH_LOD_THRESHOLD if on() else 1.0


## Physics ticks a second on a phone (60 elsewhere), and the catch-up cap (3 elsewhere on the web).
## At 60 Hz a phone under 20 fps ran the game in slow motion (3 steps a frame cap) and a 30 fps frame
## cap ran 2 physics steps every frame; at 30 Hz it is one step a frame and slow motion starts below
## 7.5 fps. Sol's body and camera are drawn between ticks (player.gd _interp_apply), enemies too
## (enemy.gd _interp_visual), so movement stays smooth at any frame rate.
const PHYSICS_HZ := 30
const MAX_STEPS := 4


static func engine_limits() -> void:
	if on():
		Engine.physics_ticks_per_second = PHYSICS_HZ
		Engine.max_physics_steps_per_frame = MAX_STEPS


## The camera's far plane on a phone (300 m otherwise at this view distance): the backdrop hills,
## tree cards and distant landmarks past it were ~15-30 draw calls a frame. A cheap depth fog
## (FOG_DENSITY, ~95 % at the far plane) fades the world into the night before the cut.
const FAR := 150.0
const FOG_DENSITY := 0.02


static func far(normal: float) -> float:
	return minf(normal, FAR) if on() else normal


static func fog_density(normal: float) -> float:
	return maxf(normal, FOG_DENSITY) if on() else normal


static func light_fade(normal: float) -> float:
	return minf(normal, LIGHT_FADE) if on() else normal


static func decals(pool: int) -> int:
	return mini(pool, DECALS) if on() else pool


static func drips(pool: int) -> int:
	return mini(pool, DRIPS) if on() else pool


static func blood_drops(n: int) -> int:
	return BLOOD_DROPS if on() else n


## Draw calls: the static meshes directly under `parent` (no skin, no children, no script) merged
## into one mesh with a surface per material (each surface is one draw). Sol's glasses (7 pieces)
## and scabbard (5) were 12 draws for a few hundred triangles. Returns the merged MeshInstance3D.
static func merge_meshes(parent: Node3D) -> MeshInstance3D:
	if not on() or parent == null:
		return null
	var by_mat := {} # material -> [SurfaceTool]
	var merged: Array = []
	for c in parent.get_children():
		var mi := c as MeshInstance3D
		if mi == null or mi.is_queued_for_deletion() or mi.get_child_count() > 0 or mi.get_script() != null or mi.skin != null \
				or mi.mesh == null or not mi.visible or mi.material_overlay != null:
			continue
		var ok := true
		for s in mi.mesh.get_surface_count():
			if mi.mesh is ArrayMesh and (mi.mesh as ArrayMesh).surface_get_primitive_type(s) != Mesh.PRIMITIVE_TRIANGLES:
				ok = false
		if not ok:
			continue
		for s in mi.mesh.get_surface_count():
			var mat: Material = mi.get_active_material(s)
			if not by_mat.has(mat):
				var st := SurfaceTool.new()
				st.begin(Mesh.PRIMITIVE_TRIANGLES)
				by_mat[mat] = st
			(by_mat[mat] as SurfaceTool).append_from(mi.mesh, s, mi.transform)
		merged.append(mi)
	if merged.size() < 2:
		return null
	var am := ArrayMesh.new()
	for mat in by_mat:
		var st: SurfaceTool = by_mat[mat]
		st.commit(am)
		am.surface_set_material(am.get_surface_count() - 1, mat)
	var out := MeshInstance3D.new()
	out.name = "MergedMeshes"
	out.mesh = am
	out.cast_shadow = (merged[0] as MeshInstance3D).cast_shadow
	out.layers = (merged[0] as MeshInstance3D).layers
	parent.add_child(out)
	for mi in merged:
		parent.remove_child(mi)
		mi.queue_free()
	return out
