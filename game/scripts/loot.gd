class_name Loot
extends Node3D
## Loot in the world: Tithe motes, dropped items with rarity light beams,
## cold coffins / smuggler crates (caches) and the Tithe lost at death.
## Beams and motes are unshaded additive meshes with shared materials, no lights.

const ItemDB = preload("res://scripts/items/item_db.gd")
const U = preload("res://scripts/util.gd")
const Wardrobe = preload("res://scripts/items/wardrobe_data.gd")
const Meta = preload("res://scripts/hunt/hunt_meta.gd")
## WARDROBE: chance a source turns up a piece of clothing Sol doesn't own yet (only in a Hunt).
const CLOTH_CHANCE := {"cache": 0.05, "coffin": 0.08, "site": 0.18, "boss": 0.5}

const PICK_RANGE := 2.0
## How high a found item lies (its centre, above the floor or the container it sits in).
const ITEM_LIE := 0.07
const CACHE_RANGE := 2.3
const LAIR_RANGE := 3.5
const MAGNET := 6.0
const MOTE_LIFE := 120.0
const CACHE_COUNT := 20
const CACHE_SEED := 6131
const CHEST := "res://assets/gear/prop_chest.scn"
## Chance a kill drops an item, by enemy (night and luck raise it).
const DROP_CHANCE := {"vampire": 0.12, "civilian": 0.1, "werewolf": 0.25, "moon_wolf": 0.4}

var main
var rng := RandomNumberGenerator.new()
var motes: Array = [] # [{node, value, vel, t, home}]
var ground_items: Array = [] # [{node, inst, spin, base_y}]
## Cache boxes and coffins are drawn only this close (frame budget).
const CACHE_DRAW_RANGE := 55.0
var caches: Array = [] # [{node, lid, glow, pos, opened, type}]
var death_marker: Node3D
var prompt_text := ""
var was_near_lair := true
var clock := 0.0

static var _mote_mesh: Mesh
static var _mote_mat: ShaderMaterial
static var _glint_shader: Shader
static var _glint_mats := {}
static var _glint_quad: QuadMesh
## LOOT, RE-style (real effects pass 2): loot is the item itself, lying where it was found, with a
## faint star glint now and then: no beams, no discs on the street, no glowing balls. One billboard
## quad per item; the glint's timing comes from where it lies (no script per frame).
##   rate: glints per second; steady: the faint light left between glints.
const GLINT_SHADER := """
shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled;
uniform vec4 color : source_color = vec4(1.0, 0.85, 0.6, 1.0);
uniform float rate = 0.45;
uniform float steady = 0.12;
void vertex() {
	float s = length(MODEL_MATRIX[0].xyz);
	MODELVIEW_MATRIX = VIEW_MATRIX * mat4(INV_VIEW_MATRIX[0] * s, INV_VIEW_MATRIX[1] * s, INV_VIEW_MATRIX[2] * s, MODEL_MATRIX[3]);
}
void fragment() {
	vec2 q = UV * 2.0 - 1.0;
	vec3 wp = NODE_POSITION_WORLD;
	float ph = fract(wp.x * 0.37 + wp.y * 0.11 + wp.z * 0.71);
	float t = fract(TIME * rate + ph);
	float pulse = smoothstep(0.0, 0.06, t) * (1.0 - smoothstep(0.06, 0.3, t));
	float ang = t * 0.9;
	float c = cos(ang); float sn = sin(ang);
	vec2 r = vec2(q.x * c - q.y * sn, q.x * sn + q.y * c);
	float ax = abs(r.x); float ay = abs(r.y);
	float rays = exp(-ax * 40.0) * max(1.0 - ay, 0.0) + exp(-ay * 40.0) * max(1.0 - ax, 0.0);
	vec2 d = vec2(r.x + r.y, r.x - r.y) * 0.7071;
	rays += 0.4 * (exp(-abs(d.x) * 55.0) * max(1.0 - abs(d.y) * 1.6, 0.0) + exp(-abs(d.y) * 55.0) * max(1.0 - abs(d.x) * 1.6, 0.0));
	float l2 = dot(q, q);
	float core = exp(-l2 * 50.0);
	float a = core * (steady + pulse) * 1.2 + rays * pulse + exp(-l2 * 9.0) * steady * 0.4;
	ALBEDO = color.rgb * clamp(a, 0.0, 1.5) * color.a;
}
"""
static var _beam_mesh: Mesh
static var _core_mesh: Mesh
static var _beam_mats := {}
static var _disc_mesh: Mesh
static var _wood: StandardMaterial3D
static var _wood_dark: StandardMaterial3D
static var _silver: StandardMaterial3D


func _ready() -> void:
	rng.randomize()
	_shared_resources()
	_build_caches()
	_refresh_death_marker()


# ---------------------------------------------------------------- shared look
static func _shared_resources() -> void:
	if _mote_mesh != null:
		return
	var s := QuadMesh.new() # a Tithe mote: a twinkling crimson fleck, not a glowing ball
	s.size = Vector2(0.22, 0.22)
	_mote_mesh = s
	_mote_mat = glint_mat(Color(1.0, 0.22, 0.14), 2.2, 0.22)
	var b := CylinderMesh.new()
	b.top_radius = 0.2
	b.bottom_radius = 0.2
	b.height = 7.0
	b.radial_segments = 10
	b.rings = 1
	b.cap_top = false
	b.cap_bottom = false
	_beam_mesh = b
	var c := CylinderMesh.new()
	c.top_radius = 0.035
	c.bottom_radius = 0.035
	c.height = 6.0
	c.radial_segments = 6
	c.rings = 1
	c.cap_top = false
	c.cap_bottom = false
	_core_mesh = c
	var d := CylinderMesh.new()
	d.top_radius = 0.6
	d.bottom_radius = 0.6
	d.height = 0.01
	d.radial_segments = 16
	d.rings = 1
	_disc_mesh = d
	_wood = U.mat(Color(0.16, 0.07, 0.05), 0.65)
	_wood_dark = U.mat(Color(0.05, 0.025, 0.02), 0.5)
	_silver = U.mat(Color(0.8, 0.8, 0.85), 0.25, 1.0)


## The glint material for a colour (shared per colour / rate).
static func glint_mat(c: Color, rate := 0.45, steady := 0.12) -> ShaderMaterial:
	var key := "%s_%.2f_%.2f" % [c.to_html(), rate, steady]
	if _glint_mats.has(key):
		return _glint_mats[key]
	if _glint_shader == null:
		_glint_shader = Shader.new()
		_glint_shader.code = GLINT_SHADER
	var m := ShaderMaterial.new()
	m.shader = _glint_shader
	m.set_shader_parameter("color", c)
	m.set_shader_parameter("rate", rate)
	m.set_shader_parameter("steady", steady)
	_glint_mats[key] = m
	return m


## A glint over a found item (a billboard quad `size` m across).
static func glint(parent: Node3D, at: Vector3, c: Color, size := 0.32) -> MeshInstance3D:
	if _glint_quad == null:
		_glint_quad = QuadMesh.new()
		_glint_quad.size = Vector2.ONE
	var mi := MeshInstance3D.new()
	mi.name = "Glint"
	mi.mesh = _glint_quad
	mi.material_override = glint_mat(c.lerp(Color(1.0, 0.92, 0.8), 0.55))
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.position = at
	mi.scale = Vector3.ONE * size
	mi.visibility_range_end = 40.0
	parent.add_child(mi)
	return mi


## Beam material for a colour: additive, fading toward the top (gradient on V).
static func beam_mat(c: Color, strength := 1.0) -> StandardMaterial3D:
	var key := "%s_%.2f" % [c.to_html(), strength]
	if _beam_mats.has(key):
		return _beam_mats[key]
	var g := Gradient.new()
	g.set_color(0, Color(1, 1, 1, 0.0))
	g.set_color(1, Color(1, 1, 1, 1.0))
	g.add_point(0.75, Color(1, 1, 1, 0.55))
	var tex := GradientTexture2D.new()
	tex.gradient = g
	tex.width = 4
	tex.height = 64
	tex.fill_from = Vector2(0, 0)
	tex.fill_to = Vector2(0, 1)
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	m.albedo_texture = tex
	m.texture_repeat = false # no wrap-around rim at the faded top
	m.albedo_color = Color(c.r * strength, c.g * strength, c.b * strength, 0.65)
	_beam_mats[key] = m
	return m


func _beam(parent: Node3D, c: Color, core: Color, legendary := false) -> void:
	var outer := U.part(parent, _beam_mesh, beam_mat(c, 1.0), Vector3(0, 3.5, 0))
	outer.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var inner := U.part(parent, _core_mesh, beam_mat(core, 0.9), Vector3(0, 3.0, 0))
	inner.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	if legendary: # Eclipse: purple sheath, gold core, taller
		outer.scale = Vector3(1.4, 1.5, 1.4)
		outer.position.y = 5.25
		inner.scale = Vector3(1.2, 1.6, 1.2)
		inner.position.y = 4.8
	var disc := U.part(parent, _disc_mesh, beam_mat(c, 0.6), Vector3(0, 0.06, 0))
	disc.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF


# ---------------------------------------------------------------- kills
func _enemy_key(e: Node) -> String:
	if e.kind == 0:
		return "vampire"
	if not e.transformed:
		return "civilian"
	return "moon_wolf" if e.max_hp >= 150.0 else "werewolf"


const TABLET_DROP := 0.12 # chance a kill that dropped nothing else drops a Blood Tablet (1 in 5 a Capsule)


func on_enemy_killed(e: Node, drained: bool) -> void:
	var prog = main.progression
	var pos: Vector3 = e.global_position
	spawn_motes(pos + Vector3(0, 1.0, 0), prog.kill_value(e, drained))
	var chance: float = DROP_CHANCE[_enemy_key(e)]
	if not main.is_day():
		chance *= 1.25
	chance *= 1.0 + prog.stat("loot_luck")
	if rng.randf() < chance:
		var inst := _take_next_drop()
		spawn_item(inst, pos + Vector3(rng.randf_range(-0.6, 0.6), 0, rng.randf_range(-0.6, 0.6)))
	elif rng.randf() < TABLET_DROP * (1.0 + prog.stat("loot_luck")): # blood on them: a Tablet, now and then a Capsule
		spawn_item(ItemDB.make("blood_capsule" if rng.randf() < 0.2 else "blood_tablet"), pos + Vector3(rng.randf_range(-0.6, 0.6), 0, rng.randf_range(-0.6, 0.6)))
	prog.on_kill(e)


# ---------------------------------------------------------------- motes
func spawn_motes(pos: Vector3, amount: int) -> void:
	if amount <= 0:
		return
	var n := clampi(amount / 4, 3, 10)
	var each := amount / n
	var extra := amount - each * n
	for i in n:
		var mi := MeshInstance3D.new()
		mi.mesh = _mote_mesh
		mi.material_override = _mote_mat
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(mi)
		mi.global_position = pos
		var a := rng.randf() * TAU
		var v := Vector3(cos(a) * rng.randf_range(1.5, 3.5), rng.randf_range(2.5, 4.5), sin(a) * rng.randf_range(1.5, 3.5))
		motes.append({"node": mi, "value": each + (extra if i == 0 else 0), "vel": v, "t": 0.0, "home": false, "phase": rng.randf() * TAU})


func _update_motes(delta: float, p) -> void:
	var magnet := MAGNET * (2.0 if main.progression.has_flag("magnet") else 1.0)
	var target: Vector3 = p.global_position + Vector3(0, 1.1, 0) if p != null else Vector3.ZERO
	var gained := 0
	for i in range(motes.size() - 1, -1, -1):
		var m: Dictionary = motes[i]
		m.t += delta
		var node: MeshInstance3D = m.node
		var pos := node.global_position
		if p != null and not p.dead and (m.home or (m.t > 0.45 and pos.distance_to(target) < magnet)):
			m.home = true
			var to := target - pos
			var spd: float = 6.0 + m.t * 6.0
			m.vel = m.vel.lerp(to.normalized() * spd, minf(8.0 * delta, 1.0))
			if to.length() < 0.55:
				gained += m.value
				node.queue_free()
				motes.remove_at(i)
				continue
		else:
			# scatter, then hover and bob a little above the street
			m.vel.y -= 9.0 * delta
			m.vel.x *= 1.0 - minf(3.0 * delta, 1.0)
			m.vel.z *= 1.0 - minf(3.0 * delta, 1.0)
			var floor_y := _ground(pos) + 0.7 + sin(clock * 3.0 + m.phase) * 0.12 # TERRAIN HOOK
			if pos.y < floor_y and m.vel.y < 0.0:
				m.vel.y = (floor_y - pos.y) * 4.0
		node.global_position = pos + m.vel * delta
		if m.t > MOTE_LIFE:
			node.queue_free()
			motes.remove_at(i)
	if gained > 0:
		main.progression.add_tithe(gained)
		Audio.play("tithe_collect", -8.0, 0.15) # AUDIO HOOK


## TERRAIN HOOK: the ground height under p (the city plates are level at 0).
func _ground(p: Vector3) -> float:
	return main.city.height_at(p.x, p.z) if main != null and main.city != null and main.city.has_method("height_at") else 0.0


# ---------------------------------------------------------------- ground items
func spawn_item(inst: Dictionary, pos: Vector3) -> Dictionary:
	var root := Node3D.new()
	root.name = "Drop_" + str(inst.id)
	add_child(root)
	root.global_position = Vector3(pos.x, _ground(pos), pos.z) # TERRAIN HOOK
	var r := int(inst.get("r", 0))
	# RE-style: the item itself, lying where it fell or was found, with a faint glint (no beam,
	# no disc, no sparkles); the rarity only tints the glint
	var spin := Node3D.new()
	spin.position.y = ITEM_LIE
	spin.rotation = Vector3(0.0, rng.randf() * TAU, PI * 0.5) # on its side
	root.add_child(spin)
	glint(root, Vector3(0, ITEM_LIE + 0.12, 0), ItemDB.RARITY_COLORS[r], 0.34 + 0.05 * r)
	var glow := _silver # a real object: worked metal, lit by the street (the glint carries the rarity)
	var d := ItemDB.get_def(inst.id)
	match d.kind:
		"blade":
			# the Arsenal: the real weapon, standing point-up in the beam (a glow bar under it reads at range)
			var wv: Node3D = preload("res://scripts/items/weapon_visual.gd").build(inst, 0.014, true, false)
			if wv != null:
				var holder := Node3D.new()
				holder.rotation = Vector3(-PI / 2.0, 0, 0.35)
				holder.position.y = -0.35
				spin.add_child(holder)
				holder.add_child(wv)
				var tip: float = preload("res://scripts/items/weapon_visual.gd").tip_length(inst)
				holder.scale = Vector3.ONE * clampf(1.1 / maxf(tip, 0.4), 0.6, 1.4)
			else:
				U.part(spin, U.box(Vector3(0.03, 0.07, 0.8)), glow, Vector3(0, 0, 0.15), Vector3(0.6, 0, 0))
				U.part(spin, U.box(Vector3(0.18, 0.04, 0.04)), _wood_dark, Vector3(0, -0.1, -0.18), Vector3(0.6, 0, 0))
		"charm":
			var t := TorusMesh.new()
			t.inner_radius = 0.09
			t.outer_radius = 0.14
			U.part(spin, t, glow, Vector3.ZERO, Vector3(PI / 2.0, 0, 0))
			U.part(spin, U.sphere(0.06), glow, Vector3(0, -0.17, 0))
		"vial":
			match String(d.get("family", "vial")):
				"tablet": # a blister of three dark-red tablets
					for k in 3:
						U.part(spin, U.cyl(0.045, 0.045, 0.025), U.glow(Color(0.5, 0.02, 0.04), 0.35), Vector3(-0.1 + k * 0.1, 0, 0), Vector3(PI / 2.0, 0, 0))
				"capsule": # a two-tone capsule, tilted
					U.part(spin, U.capsule(0.045, 0.2), U.glow(Color(0.6, 0.03, 0.06), 0.4), Vector3.ZERO, Vector3(0, 0, 0.9))
					U.part(spin, U.sphere(0.03), U.mat(Color(0.85, 0.78, 0.72), 0.4), Vector3(0.06, 0.04, 0))
				_:
					U.part(spin, U.cyl(0.05, 0.06, 0.22), U.glow(Color(0.45, 0.01, 0.03), 0.35), Vector3.ZERO)
					U.part(spin, U.cyl(0.03, 0.03, 0.05), _wood, Vector3(0, 0.13, 0))
		"flare":
			U.part(spin, U.cyl(0.04, 0.04, 0.3), U.mat(Color(0.55, 0.12, 0.1), 0.6), Vector3.ZERO, Vector3(0, 0, 0.4))
	for mi in spin.get_children():
		if mi is GeometryInstance3D:
			(mi as GeometryInstance3D).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var entry := {"node": root, "inst": inst.duplicate(), "spin": spin, "phase": rng.randf() * TAU, "spin_y": spin.position.y}
	ground_items.append(entry)
	Audio.on_loot_dropped(r, root.global_position) # AUDIO HOOK
	return entry


func _remove_item(entry: Dictionary) -> void:
	ground_items.erase(entry)
	if is_instance_valid(entry.node):
		entry.node.queue_free()


## Drop an item from the coat in front of Sol.
func drop_from_player(inst: Dictionary) -> void:
	if inst.is_empty():
		return
	var p = main.player
	var a := rng.randf_range(-0.8, 0.8)
	var fwd: Vector3 = p._forward()
	spawn_item(inst, p.global_position + fwd.rotated(Vector3.UP, a) * 1.4)


func nearest_item(pos: Vector3, max_d: float = PICK_RANGE):
	var best = null
	var bd := max_d
	for g in ground_items:
		var d: float = Vector2(g.node.global_position.x - pos.x, g.node.global_position.z - pos.z).length()
		if d < bd:
			bd = d
			best = g
	return best


func pick_up(entry: Dictionary) -> bool:
	if not main.inventory.add(entry.inst):
		main.hud.popup("YOUR COAT IS FULL\n[Tab] to drop something")
		return false
	var inst: Dictionary = entry.inst
	var label := ItemDB.display_name(inst) + ("  x%d" % inst.n if inst.get("n", 1) > 1 else "")
	main.hud.popup("%s  ·  %s" % [label.to_upper(), ItemDB.RARITY_NAMES[inst.r].to_upper()])
	Audio.on_loot_picked(int(inst.r)) # AUDIO HOOK
	_collect(entry)
	return true


## Gear round: the pickup reads. The item flies into Sol's coat and shrinks, its glint goes with a
## small sparkle; the drop is gone from the list at once.
func _collect(entry: Dictionary) -> void:
	ground_items.erase(entry)
	var root: Node3D = entry.node
	if not is_instance_valid(root):
		return
	var spin: Node3D = entry.spin
	var c: Color = ItemDB.RARITY_COLORS[int(entry.inst.get("r", 0))]
	var p = main.player if main != null else null
	preload("res://scripts/vfx_kit.gd").pickup(main, root.global_position, c) # VFX: a sparkle on top of the beam collapse
	var tw := root.create_tween().set_parallel(true)
	for b in root.get_children():
		if b is MeshInstance3D: # the glint
			tw.tween_property(b, "scale", Vector3(0.05, b.scale.y * 0.1, 0.05), 0.3).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	if is_instance_valid(spin) and p != null:
		var to: Vector3 = root.to_local(p.global_position + Vector3(0, 1.1, 0))
		tw.tween_property(spin, "position", to, 0.28).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
		tw.tween_property(spin, "scale", Vector3.ONE * 0.15, 0.28)
	tw.chain().tween_callback(root.queue_free)


# ---------------------------------------------------------------- caches
## Cold coffins and smuggler crates on the sidewalks (never in a road), plus two in the plaza.
func cache_spots() -> Array:
	if main != null and main.city != null and "cache_spots" in main.city and not main.city.cache_spots.is_empty():
		return main.city.cache_spots # MAP HOOK: spots across every district of the large map
	var r := RandomNumberGenerator.new()
	r.seed = CACHE_SEED
	var blocks: Array = []
	for i in range(-4, 4):
		for j in range(-4, 4):
			var cx := i * 20.0 + 10.0
			var cz := j * 20.0 + 10.0
			if absf(cx) < 20.0 and absf(cz) < 20.0:
				continue
			if cz == -30.0 and absf(cx) == 10.0:
				continue # cathedral
			blocks.append(Vector2(cx, cz))
	# shuffle deterministically
	for k in range(blocks.size() - 1, 0, -1):
		var s := r.randi_range(0, k)
		var tmp = blocks[k]
		blocks[k] = blocks[s]
		blocks[s] = tmp
	var out: Array = [{"pos": Vector3(-14.0, 0.1, -3.0), "yaw": PI * 0.5}, {"pos": Vector3(3.5, 0.1, 14.2), "yaw": 0.0}]
	for b in blocks:
		if out.size() >= CACHE_COUNT:
			break
		var side := r.randi_range(0, 3)
		var n: Vector3 = [Vector3(0, 0, 1), Vector3(0, 0, -1), Vector3(1, 0, 0), Vector3(-1, 0, 0)][side]
		var t := Vector3.UP.cross(n)
		# sidewalk band: building line at 4 m from the block centre, kerb at 6.25 m
		var p: Vector3 = Vector3(b.x, 0.1, b.y) + n * 4.9 + t * r.randf_range(-3.5, 3.5)
		out.append({"pos": p, "yaw": atan2(t.x, t.z)})
	return out


func _build_caches() -> void:
	var spots := cache_spots()
	for i in spots.size():
		var s: Dictionary = spots[i]
		var root := Node3D.new()
		root.name = "Cache_%d" % i
		add_child(root)
		root.position = s.pos
		root.rotation.y = s.yaw
		var coffin: bool = s.get("coffin", absf(s.pos.x) < 40.0 or i % 2 == 0) # MAP HOOK: coffins in the Quarter and the Mile, crates in the docks and the wilds
		var lid: Node3D = Node3D.new()
		root.add_child(lid)
		if coffin:
			U.part(root, U.box(Vector3(0.62, 0.42, 1.85)), _wood, Vector3(0, 0.21, 0))
			lid.position = Vector3(0.31, 0.44, 0)
			U.part(lid, U.box(Vector3(0.7, 0.08, 1.95)), _wood_dark, Vector3(-0.31, 0, 0))
			U.part(lid, U.box(Vector3(0.08, 0.02, 0.9)), _silver, Vector3(-0.31, 0.05, 0.25))
			U.part(lid, U.box(Vector3(0.42, 0.02, 0.08)), _silver, Vector3(-0.31, 0.05, 0.45))
		elif ResourceLoader.exists(CHEST):
			# gear round: the generated smuggler's chest (assets/gear/prop_chest.scn), its lid hinged at the back
			var chest := (load(CHEST) as PackedScene).instantiate() as Node3D
			root.add_child(chest)
			lid.free()
			lid = chest.get_node("LidPivot")
		else:
			U.part(root, U.box(Vector3(0.9, 0.7, 0.9)), _wood, Vector3(0, 0.35, 0))
			for y in [0.12, 0.58]:
				U.part(root, U.box(Vector3(0.94, 0.07, 0.94)), _wood_dark, Vector3(0, y, 0))
			lid.position = Vector3(0.45, 0.72, 0)
			U.part(lid, U.box(Vector3(0.94, 0.06, 0.94)), _wood_dark, Vector3(-0.45, 0, 0))
		var glow := glint(root, Vector3(0, 0.7, 0), Color(1.0, 0.55, 0.35), 0.45) # a glint on the lid, not a floating ball
		glow.material_override = glint_mat(Color(1.0, 0.6, 0.4), 0.3, 0.1)
		glow.visibility_range_end = 150.0
		for mi in root.find_children("*", "MeshInstance3D", true, false):
			if mi != glow:
				(mi as MeshInstance3D).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
				# frame budget: ~30 caches x 5 parts were all drawn from anywhere on the map;
				# the mote above each (and the compass) still finds them from afar
				(mi as MeshInstance3D).visibility_range_end = CACHE_DRAW_RANGE
				(mi as MeshInstance3D).visibility_range_end_margin = 5.0
		caches.append({"node": root, "lid": lid, "glow": glow, "pos": s.pos, "opened": false, "coffin": coffin, "high": s.get("fixed", false)})


func nearest_cache(pos: Vector3, max_d: float = CACHE_RANGE):
	var best = null
	var bd := max_d
	for c in caches:
		if c.opened:
			continue
		if c.get("high", false) and absf(c.pos.y - pos.y) > 1.6:
			continue # LANDMARKS HOOK: the clock tower's chest is only for whoever stands beside it
		var d: float = Vector2(c.pos.x - pos.x, c.pos.z - pos.z).length()
		if d < bd:
			bd = d
			best = c
	return best


func open_cache(c: Dictionary) -> void:
	if c.opened:
		return
	c.opened = true
	c.glow.visible = false
	var tw := create_tween()
	tw.tween_property(c.lid, _lid_axis(c), -1.9 if _lid_axis(c) == "rotation:z" else -1.7, 0.45).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	var prog = main.progression
	var luck: float = prog.stat("loot_luck") + 0.25
	var night: bool = not main.is_day()
	spawn_motes(c.pos + Vector3(0, 0.8, 0), int(round(rng.randi_range(15, 35) * (1.0 + prog.stat("tithe_mult")) * (1.4 if night else 1.0))))
	var n := 1 + (1 if rng.randf() < 0.3 + prog.stat("loot_luck") * 0.5 else 0)
	# RE-style: what it holds lies in it (on the coffin's bed / in the chest), not out on the street
	var top := _cache_top(c)
	for k in n:
		var along: Vector3 = (c.node.global_transform.basis.z * 0.38 if c.coffin else c.node.global_transform.basis.x * 0.17) * (0.0 if n == 1 else (1.0 if k == 0 else -1.0))
		var entry := spawn_item(ItemDB.random_item(rng, night, main.is_full_moon(), luck), c.pos + along)
		if entry.has("node"):
			entry.node.global_position.y = top # LANDMARKS HOOK: also the tower's chest, off the street
	main.hud.popup("THE " + ("COFFIN" if c.coffin else "CRATE") + " GIVES UP ITS SECRETS")
	Audio.play("loot_pickup", 0.0, 0.0) # AUDIO HOOK
	roll_clothing("cache")


## Where a cache's contents lie: just under the top of its body (the lid left out), world y.
func _cache_top(c: Dictionary) -> float:
	var root: Node3D = c.node
	var top := -INF
	for mi in root.find_children("*", "MeshInstance3D", true, false):
		var g := mi as MeshInstance3D
		if g == c.glow or g.mesh == null or c.lid.is_ancestor_of(g) or g.name == "Glint":
			continue
		var bb: AABB = g.global_transform * g.mesh.get_aabb()
		top = maxf(top, bb.end.y)
	if top == -INF:
		return float(c.pos.y) + 0.1
	return top - 0.02 # on the bed / the rim, the lid thrown back


## The chest's lid hinges on X at its back edge; the coffin's and the old crate's on Z.
static func _lid_axis(c: Dictionary) -> String:
	return "rotation:x" if String(c.lid.name) == "LidPivot" else "rotation:z"


## WARDROBE: maybe find a rare piece of clothing (wardrobe_data.gd "drop" items not owned yet).
## It goes straight to the lair's wardrobe (hunt_meta.gd, saved at once). Returns the id or "".
func roll_clothing(source: String, force := false) -> String:
	if main == null or main.get("hunt") == null:
		return ""
	var chance: float = float(CLOTH_CHANCE.get(source, 0.0)) * (1.0 + main.progression.stat("loot_luck"))
	if not force and rng.randf() >= chance:
		return ""
	var pool: Array = []
	for id in Wardrobe.drop_items():
		if not Meta.owns_cloth(id):
			for w in 4 - int(Wardrobe.get_def(id).r): # rarer pieces turn up less
				pool.append(id)
	if pool.is_empty():
		return ""
	var id: String = pool[rng.randi() % pool.size()]
	if not Meta.add_cloth(id):
		return ""
	var d := Wardrobe.get_def(id)
	main.hud.popup("FOUND: %s  ·  %s\nit waits in your wardrobe" % [String(d.name).to_upper(), Wardrobe.RARITY_NAMES[int(d.r)].to_upper()])
	Audio.play("loot_pickup", 0.0, 0.0) # AUDIO HOOK
	return id


## Sunrise: every cache is sealed and stocked again.
func respawn_caches() -> void:
	for c in caches:
		c.opened = false
		c.lid.rotation = Vector3.ZERO
		c.glow.visible = true


# ---------------------------------------------------------------- death drop
func _refresh_death_marker() -> void:
	if death_marker != null:
		death_marker.queue_free()
		death_marker = null
	var dd: Dictionary = main.progression.death_drop
	if dd.is_empty():
		return
	death_marker = Node3D.new()
	death_marker.name = "LostTithe"
	add_child(death_marker)
	var pp: Array = dd.pos
	death_marker.global_position = Vector3(pp[0], 0.1, pp[2])
	_beam(death_marker, Color(1.0, 0.08, 0.1), Color(1.0, 0.75, 0.3), true)
	var l := Label3D.new()
	l.text = "LOST TITHE  %d" % int(dd.amount)
	l.font_size = 48
	l.outline_size = 10
	l.modulate = Color(1.0, 0.35, 0.3)
	l.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	l.no_depth_test = true
	l.position = Vector3(0, 2.4, 0)
	death_marker.add_child(l)
	var orb := U.part(death_marker, U.sphere(0.22), U.glow(Color(1, 0.1, 0.1), 4.0), Vector3(0, 1.0, 0))
	orb.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF


func _check_death_drop(p) -> void:
	if death_marker == null:
		return
	var d := Vector2(death_marker.global_position.x - p.global_position.x, death_marker.global_position.z - p.global_position.z).length()
	if d < 1.8:
		var n: int = main.progression.recover_death_drop()
		main.hud.popup("TITHE RECOVERED  +%d" % n)
		_refresh_death_marker()


# ---------------------------------------------------------------- per frame
## FIGHT SMOOTH 3: the next kill's item is rolled ahead, so a phone can load its weapon model while
## nothing is fighting Sol: the first drop of each Arsenal blade loaded its model (scene + maps) on the
## kill's frame, 15-30 ms natively and several times that on a phone. (Desktop loads them all with the
## world: prewarm.gd warm_resources.) Re-rolled if the night, the moon or Sol's luck changed since.
var _next_drop := {}
var _next_check := 0.0


func _roll_next_drop() -> Dictionary:
	var night: bool = not main.is_day()
	var moon: bool = main.is_full_moon()
	var luck: float = main.progression.stat("loot_luck")
	if _next_drop.is_empty() or _next_drop.night != night or _next_drop.moon != moon or not is_equal_approx(_next_drop.luck, luck):
		_next_drop = {"inst": ItemDB.random_item(rng, night, moon, luck), "night": night, "moon": moon, "luck": luck, "warm": false}
	return _next_drop


func _take_next_drop() -> Dictionary:
	var inst: Dictionary = _roll_next_drop().inst
	_next_drop = {}
	return inst


## Once a second on a phone: with no enemy near Sol, build the next drop's weapon (weapon_visual.gd
## keeps the build, so the kill only instances it).
func _warm_next_drop(delta: float, p: Node3D) -> void:
	_next_check -= delta
	if _next_check > 0.0:
		return
	_next_check = 1.0
	if not preload("res://scripts/prewarm.gd").phone_web() or main.progression == null:
		return
	var nd := _roll_next_drop()
	if nd.warm:
		return
	if ItemDB.get_def(nd.inst.id).get("kind", "") != "blade":
		nd.warm = true
		return
	if main.enemies_root != null:
		for e in main.enemies_root.get_children():
			if e is Node3D and e.get("dead") == false and (e as Node3D).global_position.distance_squared_to(p.global_position) < 400.0:
				return # a fight on: not now
	var vis: Node3D = preload("res://scripts/items/weapon_visual.gd").build(nd.inst, 0.014, true, false)
	var cam := get_viewport().get_camera_3d()
	if vis != null and cam != null:
		# drawn a moment ~1 px across, right in front of the lens: its material compiles now too
		cam.add_child(vis)
		vis.position = Vector3(0, 0, -0.4)
		vis.scale = Vector3.ONE * 0.0005
		get_tree().create_timer(0.12, true, false, true).timeout.connect(vis.queue_free)
	elif vis != null:
		vis.free()
	nd.warm = true


func _physics_process(delta: float) -> void:
	clock += delta
	var p = main.player
	_update_motes(delta, p)
	prompt_text = ""
	if p == null or p.dead or not main.started:
		return
	_warm_next_drop(delta, p)
	_check_death_drop(p)
	var near_lair: bool = p.global_position.distance_to(main.lair_pos) < LAIR_RANGE
	if near_lair and not was_near_lair:
		main.progression.save() # returning to the lair keeps your progress safe
	was_near_lair = near_lair
	if p.bite_ready:
		return # the bite owns the button while a staggered enemy is in reach
	var pad: bool = main.hud.using_pad
	var key := "[Y]" if pad else "[E]"
	var pressed := Input.is_action_just_pressed("interact")
	var item = nearest_item(p.global_position)
	if item != null:
		var inst: Dictionary = item.inst
		prompt_text = "%s  TAKE  %s  (%s)" % [key, ItemDB.display_name(inst).to_upper(), ItemDB.RARITY_NAMES[inst.r]]
		if pressed:
			pick_up(item)
		return
	var cache = nearest_cache(p.global_position)
	if cache != null:
		prompt_text = "%s  OPEN THE %s" % [key, "COFFIN" if cache.coffin else "CRATE"]
		if pressed:
			open_cache(cache)
		return
	if near_lair:
		var prog = main.progression
		if prog.level >= prog.MAX_LEVEL:
			prompt_text = "%s  KEEP VIGIL  (highest rank)" % key
		else:
			prompt_text = "%s  KEEP VIGIL  ·  Rank %d → %d  ·  %d Tithe" % [key, prog.level, prog.level + 1, prog.next_cost()]
		if pressed:
			main.open_levelup()
