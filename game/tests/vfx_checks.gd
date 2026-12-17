extends RefCounted
## Smoke checks for the VFX round (scripts/vfx_kit.gd) and the Blood Tablets / Capsules (inventory.gd).
## Run from tests/smoke_test.gd on the free-roam world.

const ItemDB = preload("res://scripts/items/item_db.gd")
const Vfx = preload("res://scripts/vfx_kit.gd")
const Inv = preload("res://scripts/inventory.gd")

var tree: SceneTree
var main
var check: Callable


func _ok(name: String, cond: bool) -> bool:
	return check.call(name, cond)


func _frames(n: int) -> void:
	for i in n:
		await tree.physics_frame


func _clear() -> void:
	for e in main.enemies_root.get_children():
		main.enemies_root.remove_child(e)
		e.free()


func run(t: SceneTree, m, chk: Callable) -> bool:
	tree = t
	main = m
	check = chk
	var ok := true
	var p = main.player
	main.clear_slowmo()
	_clear()
	p.dead = false
	p.hp = p.max_hp
	p.invuln_t = 0.0
	p.frenzy_t = 0.0
	# ---- the pool: a burst of hits allocates nothing once warm
	var e = load("res://scripts/enemy.gd").new()
	e.main = main
	e.kind = 0
	e.position = p.global_position + Vector3(0, 0, 2.5)
	main.enemies_root.add_child(e)
	await _frames(3)
	var kit = Vfx.kit(main)
	ok = _ok("VFX kit exists under the world", kit != null and kit.get_parent() == main) and ok
	for i in 6: # warm every path once
		Vfx.enemy_hit(main, e.global_position + Vector3(0, 1.2, 0), Vector3.FORWARD, 30.0)
		Vfx.clash(main, e.global_position + Vector3(0, 1.2, 0), Vector3.FORWARD)
		Vfx.kick_hit(main, e.global_position + Vector3(0, 1.0, 0), Vector3.FORWARD, true)
	await _frames(2)
	var a0: int = Vfx.allocs
	var n0: int = kit.get_child_count()
	var o0: int = int(Performance.get_monitor(Performance.OBJECT_COUNT))
	var h0: int = int(Vfx.fired.get("enemy_hit", 0))
	for i in 60:
		e.hp = 1000.0
		e.take_hit(4.0, Vector3.FORWARD)
		Vfx.clash(main, e.global_position + Vector3(0, 1.2, 0), Vector3.FORWARD)
		Vfx.kick_hit(main, e.global_position, Vector3.FORWARD, i % 2 == 0)
		if i % 10 == 0:
			await tree.physics_frame
	var o1: int = int(Performance.get_monitor(Performance.OBJECT_COUNT))
	ok = _ok("VFX pool: 60 hits + clashes + kicks allocate nothing (kit allocs %d -> %d, kit nodes %d -> %d, objects %+d)" % [a0, Vfx.allocs, n0, kit.get_child_count(), o1 - o0],
		Vfx.allocs == a0 and kit.get_child_count() == n0 and int(Vfx.fired.get("enemy_hit", 0)) - h0 >= 60 and o1 - o0 < 40) and ok
	ok = _ok("VFX draw budget: live pooled draws stay bounded (%d)" % kit.live_draws(), kit.live_draws() <= 60) and ok
	# ---- the enemy hit rim is a fresnel band, capped (no flat body)
	var sh: String = e.FX_SHADER
	ok = _ok("hit rim is a capped fresnel band (pow 3, <= 0.6, %d ms)" % roundi(e.RIM_TIME * 1000.0), sh.contains("3.0)") and sh.contains("0.6)") and e.RIM_TIME <= 0.07) and ok
	_clear()
	await _frames(40) # let the hits fade
	# ---- Silver Nova: a ring wave, not a white screen
	var cam: Camera3D = p.camera
	Vfx.art_nova(main, p.global_position + Vector3(0, 1.0, 0), 5.0)
	var peak := 0.0
	for i in 30:
		await tree.process_frame
		peak = maxf(peak, kit.screen_energy(cam))
	ok = _ok("Silver Nova stays under the brightness cap (estimated screen-average add %.3f < 0.12)" % peak, peak < 0.12 and int(Vfx.fired.get("nova", 0)) > 0) and ok
	# every Art's effect runs (and the nova never brings back the old discs)
	for fx in ["wave", "launch", "rush", "whirl", "slam", "lash", "rupture", "flurry"]:
		match fx:
			"wave": Vfx.art_wave(main, Transform3D(Basis(), p.global_position + Vector3(0, 1, 0)), 0.6, Vector3.FORWARD * 24.0)
			"launch": Vfx.art_launch(main, p.global_position, Vector3.FORWARD)
			"rush": Vfx.art_rush(main, p.global_position, Vector3.FORWARD, 7.0)
			"whirl": Vfx.art_whirl(main, p, 1.0)
			"slam": Vfx.art_slam(main, p.global_position, 5.0)
			"lash": Vfx.art_lash(main, p.global_position, p.global_position + Vector3(0, 0, 6))
			"rupture": Vfx.art_rupture(main, p.global_position + Vector3(0, 0, 3))
			"flurry": Vfx.art_flurry_cut(main, p.global_position + Vector3(0, 1, 1), Vector3.FORWARD)
	var all_fx := true
	for fx in ["wave", "launch", "rush", "whirl", "slam", "lash", "rupture", "flurry", "nova"]:
		all_fx = all_fx and int(Vfx.fired.get(fx, 0)) > 0
	ok = _ok("each of the nine Arts has its own effect", all_fx) and ok
	ok = await _ground_fx(p, kit) and ok
	# ---- Sol hit: an edge vignette pulse, softened by reduced flashing
	p.invuln_t = 0.0
	p.dash_t = 0.0
	p.parry_t = 0.0
	p.hp = p.max_hp
	kit.hurt = 0.0
	p.take_damage(20.0, null)
	ok = _ok("Sol's hit pulses the edge vignette (%.2f) and shakes the camera (%.2f)" % [kit.hurt, p.shake], kit.hurt > 0.4 and p.shake > 0.2) and ok
	p.hp = p.max_hp
	p.invuln_t = 0.0
	# ---- Blood Tablet: instant
	var inv = main.inventory
	inv.dose = {}
	inv.quick = [ItemDB.make("blood_tablet", 0, 3), ItemDB.make("blood_capsule", 0, 2)]
	p.hp = 40.0
	var used: bool = inv.use_quick(0)
	ok = _ok("Blood Tablet heals at once (+%d)" % roundi(p.hp - 40.0), used and is_equal_approx(p.hp, 40.0 + ItemDB.heal_amount(ItemDB.make("blood_tablet"))) and inv.quick[0].n == 2) and ok
	# ---- Blood Capsule: a gesture, then a heal over time
	p.hp = 20.0
	inv.use_quick(1)
	ok = _ok("Blood Capsule starts the hand-to-mouth beat (nothing healed or spent yet)", not inv.dose.is_empty() and inv.dose.phase == "use" and p.hp == 20.0 and inv.quick[1].n == 2) and ok
	await _frames(int(ceil((float(inv.dose.use) + 0.1) * 60.0)))
	var mid: float = p.hp
	ok = _ok("capsule swallowed: spent and healing (%.1f)" % mid, inv.quick[1].n == 1 and inv.dose.get("phase", "") == "heal") and ok
	await _frames(60)
	var later: float = p.hp
	ok = _ok("capsule heals over time, not at once (%.1f -> %.1f of +%d)" % [mid, later, roundi(ItemDB.heal_amount(ItemDB.make("blood_capsule")))],
		later > mid + 10.0 and later < 20.0 + ItemDB.heal_amount(ItemDB.make("blood_capsule")) - 5.0) and ok
	p.invuln_t = 0.0
	p.take_damage(5.0, null)
	await _frames(3)
	var after_hit: float = p.hp
	await _frames(30)
	ok = _ok("a hit cuts the capsule's heal short (%.1f -> %.1f)" % [after_hit, p.hp], inv.dose.is_empty() and absf(p.hp - after_hit) < 0.5 and inv.doses_broken >= 1) and ok
	# a hit during the gesture keeps the capsule
	p.invuln_t = 0.0
	p.hp = 30.0
	var n_before: int = inv.quick[1].n
	inv.use_quick(1)
	await _frames(5)
	p.take_damage(3.0, null)
	await _frames(40)
	ok = _ok("a hit during the gesture drops the use and keeps the capsule", inv.dose.is_empty() and inv.quick[1].n == n_before) and ok
	# ---- stacks and saves
	var inv2 = Inv.new()
	inv2.quick = [{}, {}]
	inv2.add(ItemDB.make("blood_tablet", 0, 5))
	inv2.add(ItemDB.make("blood_tablet", 0, 4))
	inv2.add(ItemDB.make("blood_capsule", 0, 1))
	inv2.add(ItemDB.make("blood_capsule", 0, 1))
	var stacked: bool = inv2.bag.size() == 2 and inv2.bag[0].n == 9 and inv2.bag[1].n == 2
	inv2.equip_from_bag(0)
	var d: Dictionary = JSON.parse_string(JSON.stringify(inv2.to_dict()))
	var inv3 = Inv.new()
	inv3.from_dict(d)
	ok = _ok("tablets and capsules stack and save (quick %s, bag %s)" % [str(inv3.quick[0]), str(inv3.bag)],
		stacked and inv3.quick[0].get("id", "") == "blood_tablet" and int(inv3.quick[0].n) == 9 and inv3.bag.size() == 1 and int(inv3.bag[0].n) == 2) and ok
	inv2.free()
	inv3.free()
	# the workbench pharmacy packs them for the next Hunt
	var Meta = load("res://scripts/hunt/hunt_meta.gd")
	var path0: String = Meta.path
	Meta.path = "user://smoke_meta_vfx.json" # never the player's own meta save
	Meta.ensure()
	var marks0 := int(Meta.data.sunmarks)
	Meta.data.sunmarks = 100
	var bought: bool = Meta.buy_supply("blood_capsule") and Meta.buy_supply("blood_tablet")
	var packs: Array = Meta.take_supplies()
	ok = _ok("the workbench sells tablets and capsules for the next Hunt (%s)" % str(packs), bought and packs.size() == 2 and int(Meta.data.sunmarks) == 50 and Meta.data.supplies.is_empty()) and ok
	Meta.data.sunmarks = marks0
	Meta.path = path0
	# the drop pool favours tablets over capsules
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	var tab := 0
	var cap := 0
	for i in 600:
		var it: Dictionary = ItemDB.random_item(rng, true, false)
		if it.id == "blood_tablet":
			tab += 1
		elif it.id == "blood_capsule":
			cap += 1
	ok = _ok("tablets drop more often than capsules (%d vs %d of 600 rolls)" % [tab, cap], tab > cap and cap > 0) and ok
	inv.quick = [ItemDB.make("blood_vial", 0, 2), {}]
	inv.dose = {}
	p.hp = p.max_hp
	p.invuln_t = 0.0
	main.clear_slowmo()
	return ok


## The combat-effects rebuild: the boss ground telegraphs (a spreading, cracking stain / a scorched
## streak, keeping their timing) and the explosions (flash, fireball, smoke, embers, grit, a scorch
## that cools), all pooled or freed, the decals capped.
func _ground_fx(p, kit) -> bool:
	var ok := true
	var HFx = load("res://scripts/hunt/hunt_fx.gd")
	var at: Vector3 = p.global_position + Vector3(0, 0, 4)
	# ---- the circle: counted as a floor decal, a stain that spreads over `seconds`, then gone
	var d0: int = HFx.decals
	var c: Node3D = HFx.circle_telegraph(main, at, 4.0, 1.0, Color(1.0, 0.1, 0.05))
	var quads := 0
	var emitters := 0
	var mat: ShaderMaterial = null
	for ch in c.get_children():
		if ch is MeshInstance3D and (ch as MeshInstance3D).material_override is ShaderMaterial:
			quads += 1
			mat = (ch as MeshInstance3D).material_override
		elif ch is CPUParticles3D:
			emitters += 1
	await _frames(30)
	var mid := float(mat.get_shader_parameter("progress")) if mat != null else -1.0
	var embers_on := false
	for ch in c.get_children():
		if ch is CPUParticles3D and (ch as CPUParticles3D).emitting:
			embers_on = true
	ok = _ok("circle telegraph: a soot + ember stain (%d quads, %d emitters), half spread at half time (%.2f), dust lifting at its edge, one floor decal counted" % [quads, emitters, mid],
		HFx.decals == d0 + 1 and quads == 2 and emitters == 2 and absf(mid - 0.5) < 0.12 and embers_on) and ok
	var wc: WeakRef = weakref(c)
	await _frames(36)
	ok = _ok("circle telegraph frees itself after its seconds (1.0 s)", wc.get_ref() == null) and ok
	# ---- the line: a streak whose hot leading edge reaches the lane's end at 60% of its time
	var l: Node3D = HFx.line_telegraph(main, at, Vector3.FORWARD, 10.0, 2.6, 1.0, Color(1.0, 0.05, 0.15))
	var lead: CPUParticles3D = null
	for ch in l.get_children():
		if ch is CPUParticles3D:
			lead = ch
	await _frames(40)
	var lz := lead.position.z if lead != null else -1.0
	ok = _ok("line telegraph: its burning leading edge has run the lane by 60%% of the time (%.1f of 10 m)" % lz, HFx.decals == d0 + 2 and lz > 9.5) and ok
	var wl: WeakRef = weakref(l)
	await _frames(26)
	ok = _ok("line telegraph frees itself after its seconds (1.0 s)", wl.get_ref() == null) and ok
	# ---- explosions: every part fires, nothing allocated once warm, the decals capped
	for kind in ["fire", "blood", "dust"]:
		Vfx.explosion(main, at, 5.0, Color(0.9, 0.0, 0.12), kind, 1.0)
	await _frames(2)
	var smoke_on := false
	for e2 in kit._emit["smoke"]:
		smoke_on = smoke_on or (e2 as CPUParticles3D).visible
	var fires := 0
	for s in kit._sprites[Vfx.FLASH]:
		if (s.mi as MeshInstance3D).visible and int(s.mode) == Vfx.M_FIRE:
			fires += 1
	var scorch := {}
	for dd in kit._decals:
		if (dd.mi as MeshInstance3D).visible and int(dd.get("mode", 0)) == 2:
			scorch = dd
	ok = _ok("explosion: fireballs (%d), smoke rolling up, a blast scorch on the ground" % fires, fires >= 2 and smoke_on and not scorch.is_empty()) and ok
	var a0: int = Vfx.allocs
	var n0: int = kit.get_child_count()
	var o0: int = int(Performance.get_monitor(Performance.OBJECT_COUNT))
	for i in 20:
		Vfx.explosion(main, at + Vector3(i * 0.5, 0, 0), 6.0, Color(1.0, 0.4, 0.1), ["fire", "blood", "dust"][i % 3], 1.2)
		HFx.puff(main, at, Color(0.3, 0.27, 0.25), 12, 0.2, 2.0)
		HFx.shockwave(main, at, 6.0, Color(1.0, 0.5, 0.1), 0.5)
	await _frames(2)
	var o1: int = int(Performance.get_monitor(Performance.OBJECT_COUNT))
	var live_decals := 0
	for dd in kit._decals:
		if (dd.mi as MeshInstance3D).visible:
			live_decals += 1
	ok = _ok("20 explosions + puffs + ground waves allocate nothing (kit allocs %d -> %d, nodes %d -> %d, objects %+d) and decals stay capped (%d <= %d)" % [a0, Vfx.allocs, n0, kit.get_child_count(), o1 - o0, live_decals, Vfx.DECALS],
		Vfx.allocs == a0 and kit.get_child_count() == n0 and o1 - o0 < 40 and live_decals <= Vfx.DECALS) and ok
	# the scorch cools (its embers die) and fades out by its life
	var probe := {}
	for dd in kit._decals:
		if (dd.mi as MeshInstance3D).visible and int(dd.get("mode", 0)) == 2:
			probe = dd
	await _frames(120)
	var heat := float((probe.mat as ShaderMaterial).get_shader_parameter("heat")) if not probe.is_empty() else 1.0
	ok = _ok("the blast scorch cools over seconds (heat %.2f at 2 s) and is still on the street" % heat, not probe.is_empty() and heat < 0.4 and (probe.mi as MeshInstance3D).visible) and ok
	await _frames(400)
	ok = _ok("and fades away by its life (8 s)", not (probe.mi as MeshInstance3D).visible) and ok
	ok = await _effects_pass_2(at) and ok
	return ok


## REAL EFFECTS PASS 2: shaders safe on phone GPUs, real blood (splatter along the blow, pools that
## spread, capped drips), no plain rings left (the pounce cue, the Curfew foot), RE-style loot.
func _effects_pass_2(at: Vector3) -> bool:
	var ok := true
	var HFx = load("res://scripts/hunt/hunt_fx.gd")
	var Loot = load("res://scripts/loot.gd")
	var Ring = load("res://scripts/hunt/curfew_ring.gd")
	var Search = load("res://scripts/world/searchable.gd")
	var MobileMode = load("res://scripts/mobile_mode.gd")
	var srcs := {"ground": HFx.GROUND_SHADER, "sprite": Vfx.SPRITE_SHADER, "decal": Vfx.DECAL_SHADER, "glint": Loot.GLINT_SHADER,
		"haze": Ring.HAZE_SHADER, "tape": Ring.TAPE_SHADER, "search glow": Search.GLOW_SHADER}
	var bad: Array = []
	var rx := RegEx.create_from_string("pow\\(\\s*\\(")
	for k in srcs:
		var code: String = srcs[k]
		if code.contains("fract(sin(") or rx.search(code) != null:
			bad.append(k)
	ok = _ok("effect shaders are phone-safe: no sin() hash, no pow() of a signed expression (NaN on iPhone GPUs) %s" % str(bad), bad.is_empty()) and ok
	var kit = Vfx.kit(main)
	# a heavy hit: the splatter lies along the blow
	var dir := Vector3(1, 0, 1).normalized()
	Vfx.enemy_hit(main, at + Vector3(0, 1.2, 0), dir, 40.0)
	var splat := {}
	for dd in kit._decals:
		if (dd.mi as MeshInstance3D).visible and int(dd.get("mode", -1)) == 0 and float(dd.t) < 0.05:
			splat = dd
	var ax := Vector3.ZERO
	if not splat.is_empty():
		ax = (splat.mi as MeshInstance3D).global_transform.basis.x.normalized()
	ok = _ok("a heavy hit throws its splatter along the blow (axis . dir = %.2f)" % ax.dot(dir), ax.dot(dir) > 0.95) and ok
	# a kill: a pool that spreads out from the body over seconds
	Vfx.blood_pool(main, at, 1.6)
	var pool := {}
	for dd in kit._decals:
		if (dd.mi as MeshInstance3D).visible and int(dd.get("mode", -1)) == 3:
			pool = dd
	await _frames(6)
	var g0 := float((pool.mat as ShaderMaterial).get_shader_parameter("grow")) if not pool.is_empty() else 1.0
	await _frames(150)
	var g1 := float((pool.mat as ShaderMaterial).get_shader_parameter("grow")) if not pool.is_empty() else 0.0
	ok = _ok("a kill's pool spreads from the body (grow %.2f -> %.2f over 2.5 s) and lingers" % [g0, g1], g0 < 0.25 and g1 > 0.6 and (pool.mi as MeshInstance3D).visible) and ok
	# drips: their own pool, capped (Mobile mode keeps fewer), never pushing a pool out
	var vis_before := 0
	for dd in kit._decals:
		vis_before += 1 if (dd.mi as MeshInstance3D).visible else 0
	var e = load("res://scripts/enemy.gd").new()
	e.main = main
	e.kind = 0
	e.position = at + Vector3(2, 0, 0)
	main.enemies_root.add_child(e)
	await _frames(2)
	e.process_mode = Node.PROCESS_MODE_DISABLED
	e.hp = e.max_hp * 0.3
	var f0 := int(Vfx.fired.get("blood_drip", 0))
	for i in 60:
		e.global_position += Vector3(0.1, 0, 0)
		e._drip_tick(1.0 / 60.0)
	var trail := int(Vfx.fired.get("blood_drip", 0)) - f0
	for i in 30:
		Vfx.blood_drip(main, at + Vector3(i * 0.2, 0, 0))
	var drips := 0
	for dd in kit._drips:
		drips += 1 if (dd.mi as MeshInstance3D).visible else 0
	var vis_after := 0
	for dd in kit._decals:
		vis_after += 1 if (dd.mi as MeshInstance3D).visible else 0
	ok = _ok("a wounded enemy leaves a drip trail (%d drops over 6 m); drips are capped (%d <= %d, Mobile mode %d) and leave the decal pool alone (%d -> %d)" % [trail, drips, MobileMode.drips(Vfx.DRIPS), MobileMode.DRIPS, vis_before, vis_after],
		trail >= 8 and trail <= 16 and drips <= MobileMode.drips(Vfx.DRIPS) and MobileMode.DRIPS < Vfx.DRIPS and vis_after == vis_before) and ok
	main.enemies_root.remove_child(e)
	e.free()
	# the pounce cue: a scuffed shadow, no torus rim, no disc
	var cue: Node3D = HFx.soft_ground_cue(main, at, 2.5, 0.5)
	var rings := 0
	var cue_mode := -1
	for mi in cue.find_children("*", "MeshInstance3D", true, false):
		if (mi as MeshInstance3D).mesh is TorusMesh or (mi as MeshInstance3D).mesh is CylinderMesh:
			rings += 1
		if (mi as MeshInstance3D).material_override is ShaderMaterial:
			cue_mode = int(((mi as MeshInstance3D).material_override as ShaderMaterial).get_shader_parameter("mode"))
	ok = _ok("the pounce cue is a ragged shadow (ground shader mode %d), no rings (%d)" % [cue_mode, rings], cue_mode == 2 and rings == 0) and ok
	# the Curfew's foot: a floodlit haze curtain and a police line, not a torus
	var ring = Ring.new()
	ring.main = main
	main.add_child(ring)
	ring.set_center(at)
	ring.set_radius(16.0)
	await _frames(1)
	var tor := 0
	for mi in ring.find_children("*", "MeshInstance3D", true, false):
		tor += 1 if (mi as MeshInstance3D).mesh is TorusMesh else 0
	var posts: int = ring.posts_mm.visible_instance_count if ring.posts_mm != null else 0
	ok = _ok("the Curfew wall's foot: haze curtain, police tape and %d posts, no torus line (%d)" % [posts, tor],
		tor == 0 and posts >= 8 and ring.get_node_or_null("Haze") != null and ring.get_node_or_null("PoliceLine") != null) and ok
	ring.queue_free()
	# loot, RE-style: the item and a glint, no beam / disc / ring / sparkles
	var ItemDB = load("res://scripts/items/item_db.gd")
	var entry: Dictionary = main.loot.spawn_item(ItemDB.make("blood_vial", 0, 1), at + Vector3(0, 0, 3))
	var cyl := 0
	var parts := 0
	var glints := 0
	for n in (entry.node as Node).find_children("*", "", true, false):
		if n is CPUParticles3D:
			parts += 1
		if n is MeshInstance3D and n.get_parent() == entry.node:
			if n.name == "Glint":
				glints += 1
			elif (n as MeshInstance3D).mesh is CylinderMesh or (n as MeshInstance3D).mesh is TorusMesh:
				cyl += 1
	ok = _ok("a dropped item lies with a glint (%d), no beam / disc (%d), no sparkles (%d)" % [glints, cyl, parts], glints == 1 and cyl == 0 and parts == 0) and ok
	main.loot._remove_item(entry)
	if not main.loot.caches.is_empty():
		var c: Dictionary = main.loot.caches[0]
		var keep_open: bool = c.opened
		c.opened = false
		var n0: int = main.loot.ground_items.size()
		main.loot.open_cache(c)
		var inside := true
		var got := 0
		for i in range(n0, main.loot.ground_items.size()):
			var gp: Vector3 = main.loot.ground_items[i].node.global_position
			got += 1
			inside = inside and Vector2(gp.x - c.pos.x, gp.z - c.pos.z).length() < 0.6 and gp.y > float(c.pos.y) + 0.1
		ok = _ok("an opened coffin / crate holds what it gives (%d item(s) inside it, not on the street)" % got, got >= 1 and inside) and ok
		for i in range(main.loot.ground_items.size() - 1, n0 - 1, -1):
			main.loot._remove_item(main.loot.ground_items[i])
		# shut it again as it was (its lid stands open otherwise, in a later check's way)
		for mo in main.loot.motes: # and its Tithe motes gone (they would home in on Sol during a later check)
			(mo.node as Node).queue_free()
		main.loot.motes.clear()
		await _frames(30) # the lid's swing done, then shut
		c.lid.rotation = Vector3.ZERO
		c.glow.visible = not keep_open
		c.opened = keep_open
	_clear() # nothing left to wander over to Sol during the checks after these
	return ok
