class_name MicroPoi
extends Node3D
## A micro-POI: a small one-use find on the road between the big sites (hunt_config.gd
## MICRO_POIS), so the walk from camp to camp has something on it. No enemies and no colliders
## (nothing for the navmesh to care about): one [E] interaction, one reward, then it goes dark.
##   cache   - a smuggler's crate: Tithe and usually a find
##   captive - someone kneeling bound at a post (captive.gd): cut them loose for two Blood Vials and a little Tithe
##   fridge  - a humming cooler of bagged blood: heal 50 and ease the hunger
##   shrine  - a street shrine: +8 max blood for the rest of the Hunt
## The props are a handful of primitives merged into one draw per material, faded out by
## visibility range, so fourteen of them cost almost nothing on the web build. The shrine is its
## own modelled set (shrine_kit.gd: five draws and one candle light).

const Cfg = preload("res://scripts/hunt/hunt_config.gd")
const Spawner = preload("res://scripts/hunt/poi_spawner.gd")
const Dressing = preload("res://scripts/hunt/poi_dressing.gd")
const ItemDB = preload("res://scripts/items/item_db.gd")
const HFx = preload("res://scripts/hunt/hunt_fx.gd")
const U = preload("res://scripts/util.gd")
const ShrineKit = preload("res://scripts/hunt/shrine_kit.gd")

const REACH := 2.6 # flat metres for the [E] prompt
const DRAW_RANGE := 90.0 # meshes fade out beyond this
const LABEL_RANGE := 26.0

var director: HuntDirector
var main: Main
var type := ""
var def: Dictionary
var used := false
var rng := RandomNumberGenerator.new()
var marker: Label3D
var beacon: MeshInstance3D
var lid: Node3D # cache lid / fridge door / the captive's body
var shrine: Node3D # the shrine's set (shrine_kit.gd)
var new_flame: MeshInstance3D # the shrine candle the player lights
var candle_light: OmniLight3D


## [{type, pos, yaw, seed}] for one Hunt: on the map's road points, away from the plaza, the
## arenas, the deployment points, the big POIs (`avoid`: positions) and each other.
static func generate(seed_: int, city, avoid: Array) -> Array:
	var rng_ := RandomNumberGenerator.new()
	rng_.seed = seed_ * 31 + 7
	var roads: Array = []
	if city != null and "road_points" in city:
		for r in city.road_points:
			roads.append(r)
	var rect: Rect2 = city.play_rect.grow(-6.0) if city != null and "play_rect" in city else Rect2(-200, -200, 400, 400)
	for k in range(roads.size() - 1, 0, -1):
		var s := rng_.randi_range(0, k)
		var t = roads[k]
		roads[k] = roads[s]
		roads[s] = t
	var wanted: Array = []
	var most := 0
	for t in Cfg.MICRO_POIS:
		most = maxi(most, int(Cfg.MICRO_POIS[t].n))
	for i in most:
		for t in Cfg.MICRO_POIS:
			if i < int(Cfg.MICRO_POIS[t].n):
				wanted.append(t)
	var out: Array = []
	var ri := 0
	for t in wanted:
		while ri < roads.size():
			var p: Vector3 = roads[ri]
			ri += 1
			if _ok(p, rect, avoid, out):
				out.append({"type": t, "pos": p, "yaw": rng_.randf() * TAU, "seed": rng_.randi()})
				break
	return out


static func _ok(p: Vector3, rect: Rect2, avoid: Array, out: Array) -> bool:
	var q := Vector2(p.x, p.z)
	if q.length() < 26.0 or not rect.has_point(q):
		return false
	for ar in Cfg.ARENAS + [Cfg.FINAL_ARENA]:
		if q.distance_to(Vector2(ar.pos.x, ar.pos.z)) < float(ar.radius) + 8.0:
			return false
	for d in Cfg.DEPLOY_POINTS:
		if q.distance_to(Vector2(d.pos.x, d.pos.z)) < 18.0:
			return false
	if Spawner.in_keep_out(q) != "":
		return false # a landmark's door or footprint (QA4 #1)
	for a in avoid:
		if q.distance_to(Vector2(a.x, a.z)) < Cfg.MICRO_CLEAR:
			return false
	for o in out:
		if q.distance_to(Vector2(o.pos.x, o.pos.z)) < Cfg.MICRO_SPACING:
			return false
	return true


func setup(director_, type_: String, seed_: int) -> void:
	director = director_
	main = director_.main
	type = type_
	def = Cfg.MICRO_POIS[type]
	rng.seed = seed_


func _ready() -> void:
	var m := Dressing.mats()
	var c: Color = def.color
	match type:
		"cache":
			Dressing.crate(self, Vector3(0.9, 0, -0.5), 0.7, 0.4, false)
			if ResourceLoader.exists(Loot.CHEST):
				# gear round: the generated chest; its hinged lid is the "lid" (kept out of the merge)
				var chest := (load(Loot.CHEST) as PackedScene).instantiate() as Node3D
				chest.name = "Chest"
				add_child(chest)
				lid = chest
			else:
				_p(U.box(Vector3(1.1, 0.6, 0.75)), m.wood_dark, Vector3(0, 0.3, 0))
				_p(U.box(Vector3(1.14, 0.06, 0.08)), m.iron, Vector3(0, 0.45, 0.36))
				lid = Node3D.new()
				lid.name = "Lid"
				lid.position = Vector3(0, 0.6, -0.375)
				add_child(lid)
				U.part(lid, U.box(Vector3(1.12, 0.1, 0.77)), m.wood, Vector3(0, 0.05, 0.375))
				U.part(lid, U.box(Vector3(0.12, 0.12, 0.08)), m.gold, Vector3(0, 0.0, 0.77))
		"captive":
			# gear round: the textured civilian kneeling at the post, bound and gagged (captive.gd)
			_p(U.cyl(0.075, 0.095, 2.0), m.wood_dark, Vector3(0, 1.0, -0.32))
			_p(U.box(Vector3(0.5, 0.08, 0.5)), m.wood, Vector3(0, 0.04, -0.32), Vector3(0, 0.4, 0)) # the post's foot
			var cap := Captive.new()
			cap.name = "Captive"
			add_child(cap)
			lid = cap
			if main != null and main.get("player") != null:
				cap.player_ref = main.player
			Dressing.candle_cluster(self, Vector3(0.7, 0, 0.5))
		"fridge":
			var white := U.mat(Color(0.75, 0.74, 0.7), 0.4, 0.3)
			_p(U.box(Vector3(0.85, 1.7, 0.7)), white, Vector3(0, 0.85, 0))
			_p(U.box(Vector3(0.75, 1.5, 0.02)), m.blood, Vector3(0, 0.9, 0.34)) # the red glow inside
			for i in 3:
				_p(U.box(Vector3(0.18, 0.26, 0.06)), U.mat(Color(0.5, 0.0, 0.03), 0.3), Vector3(-0.22 + i * 0.22, 1.2, 0.3))
			lid = Node3D.new()
			lid.name = "Lid"
			lid.position = Vector3(0.43, 0.0, 0.37)
			add_child(lid)
			U.part(lid, U.box(Vector3(0.84, 1.66, 0.06)), white, Vector3(-0.42, 0.86, 0))
			U.part(lid, U.box(Vector3(0.04, 0.5, 0.05)), m.iron, Vector3(-0.78, 1.0, 0.05))
			U.part(lid, U.box(Vector3(0.6, 0.22, 0.01)), U.mat(Color(0.75, 0.1, 0.1)), Vector3(-0.42, 1.45, 0.035)) # a red-cross sticker
			_p(U.box(Vector3(0.12, 0.05, 0.6)), U.mat(Color(0.1, 0.1, 0.1)), Vector3(0.0, 0.03, -0.55)) # the cord
		"shrine":
			# a real street shrine, not primitives: the old one was a capsule-and-ball statue with a
			# gold disc halo, red balls on the ground and a glowing shard floating over it
			shrine = Node3D.new()
			shrine.name = "ShrineSet"
			add_child(shrine)
			var built := ShrineKit.build(shrine, m.stone, rng.seed)
			new_flame = built.flame
			candle_light = built.light
	Dressing.merge_parts(self, ([lid] if lid != null else []) + ([shrine] if shrine != null else []))
	if type != "shrine": # the shrine's candles carry it at night; nothing hangs in the air over it
		# a small glowing shard over it so it reads at night and from down the street
		beacon = _p(U.sphere(0.12), U.glow(c, 4.0), Vector3(0, 2.3, 0))
		beacon.scale = Vector3(1.0, 1.8, 1.0)
	for mi in find_children("*", "MeshInstance3D", true, false):
		var g := mi as MeshInstance3D
		g.visibility_range_end = DRAW_RANGE
		g.visibility_range_end_margin = 8.0
	marker = Dressing.label(self, String(def.label).to_upper(), c.lightened(0.35), 2.85)
	marker.font_size = 30
	marker.no_depth_test = false
	marker.visibility_range_end = LABEL_RANGE


func _p(mesh: Mesh, mat: Material, pos: Vector3, rot := Vector3.ZERO) -> MeshInstance3D:
	var mi := U.part(self, mesh, mat, pos, rot)
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return mi


func distance_to(p: Vector3) -> float:
	return Vector2(global_position.x - p.x, global_position.z - p.z).length()


## The [E] prompt here, or {} (used or out of reach). Same shape as poi.gd's.
func interaction(ppos: Vector3) -> Dictionary:
	if used or distance_to(ppos) > REACH or not visible:
		return {}
	return {"text": String(def.act), "act": "micro"}


## Take what's here. Returns true if it paid out.
func use() -> bool:
	if used:
		return false
	used = true
	var p = main.player
	var prog = main.progression
	var pos := global_position
	match type:
		"cache":
			main.loot.spawn_motes(pos + Vector3(0, 1.0, 0), int(round(rng.randi_range(25, 45) * (1.0 + prog.stat("tithe_mult")))))
			if rng.randf() < 0.65:
				main.loot.spawn_item(director.random_item(ItemDB.UNCOMMON), pos + Vector3(0.9, 0, 0.9))
			main.hud.popup("SMUGGLER'S CACHE")
			_swing(-1.7, "rotation:x")
			Audio.play_at("manhole_clank", pos, -6.0) # AUDIO HOOK
		"captive":
			main.loot.spawn_item(ItemDB.make("blood_vial", ItemDB.COMMON, 2), pos + Vector3(0.6, 0, 0.9))
			main.loot.spawn_motes(pos + Vector3(0, 1.0, 0), int(round(20 * (1.0 + prog.stat("tithe_mult")))))
			main.hud.popup("FREED  ·  \"Take these. Don't let them find me again.\"")
			if lid is Captive:
				(lid as Captive).free_captive(p)
		"fridge":
			p.heal(50.0)
			p.hunger = maxf(p.hunger - 40.0, 0.0)
			main.hud.popup("BAGGED BLOOD  +50  ·  the hunger eases")
			_swing(1.6, "rotation:y")
			Audio.play_at("bite", pos, -6.0) # AUDIO HOOK
		"shrine":
			prog.add_run_mod("max_hp", Cfg.SHRINE_HP)
			p.heal(Cfg.SHRINE_HP)
			main.hud.popup("THE SHRINE ANSWERS  ·  +%d MAX BLOOD" % int(Cfg.SHRINE_HP))
			_light_candle()
			Audio.play("level_up", -10.0) # AUDIO HOOK
	if type == "shrine": # a thread of match smoke off the new candle, no glow
		HFx.puff(main, to_global(ShrineKit.NEW_CANDLE + Vector3(0, 0.3, 0)), Color(0.45, 0.44, 0.42), 4, 0.06, 0.4)
	else:
		HFx.puff(main, pos + Vector3(0, 1.2, 0), def.color, 8, 0.12, 1.4)
	if beacon != null:
		beacon.visible = false
	marker.text = String(def.label).to_upper() + "\nTAKEN"
	marker.modulate = Color(0.55, 0.55, 0.55)
	return true


## The shrine: the fresh candle takes a flame and the candlelight warms.
func _light_candle() -> void:
	if new_flame != null:
		new_flame.visible = true
	if candle_light != null:
		var tw := create_tween()
		tw.tween_property(candle_light, "light_energy", candle_light.light_energy * 1.5, 0.6)


func _swing(to: float, prop: String) -> void:
	if lid == null:
		return
	var target: Node3D = lid
	if lid.has_node("LidPivot"): # the chest: its lid opens backwards about the hinge
		target = lid.get_node("LidPivot")
		prop = "rotation:x"
		to = -1.7
	var tw := create_tween()
	tw.tween_property(target, prop, to, 0.45).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
