extends RefCounted
## WORLD SCALE checks (scripts/world_scale.gd): the built world measured against Sol, at the
## proportions of the owner's Resident Evil Requiem references. Sol's height (his skinned model,
## node scale 1), every street door against him, the storey heights, a typical street, the parked
## cars, street props, stair risers and the over-the-shoulder framing. Run from tests/smoke_test.gd.

const WS = preload("res://scripts/world_scale.gd")

var tree: SceneTree
var main
var check: Callable


func _ok(name: String, cond: bool) -> bool:
	return check.call(name, cond)


static func model_aabb(n: Node) -> AABB:
	var out := AABB()
	var first := true
	for vi in n.find_children("*", "MeshInstance3D", true, false):
		if not (vi as MeshInstance3D).is_visible_in_tree():
			continue
		var a: AABB = (vi as MeshInstance3D).global_transform * (vi as MeshInstance3D).get_aabb()
		out = a if first else out.merge(a)
		first = false
	return out


func run(t: SceneTree, m, chk: Callable) -> bool:
	tree = t
	main = m
	check = chk
	var ok := true
	var p = main.player
	var city = main.city
	# --- Sol: the skinned hero at node scale 1, ~1.8-1.9 m to the top of his hair
	var sol_h := WS.SOL_HEIGHT
	if p.model_root != null:
		var a := model_aabb(p.model_root)
		sol_h = a.end.y - p.global_position.y
		ok = _ok("world scale: Sol stands %.2f m (node scale %s, %s)" % [sol_h, str(p.visual.scale), str(p.model_root.scale)],
			sol_h > 1.72 and sol_h < 1.98 and p.visual.scale.is_equal_approx(Vector3.ONE) and p.model_root.scale.is_equal_approx(Vector3.ONE)) and ok
	# --- doors: every street door is a real door next to him (RE: a 2.0-2.1 m door over a 1.8 m man)
	var doors: Array = city.door_spots
	var worst_r := 0.0
	var best_r := 9.0
	var wide_ok := true
	for d in doors:
		var r: float = float(d.h) / sol_h
		worst_r = maxf(worst_r, r)
		best_r = minf(best_r, r)
		wide_ok = wide_ok and float(d.w) >= 0.8 and float(d.w) <= 1.8
	ok = _ok("world scale: %d street doors, door/Sol height %.2f-%.2f (real 1.1-1.35), widths 0.8-1.8 m %s" % [doors.size(), best_r, worst_r, wide_ok],
		doors.size() > 20 and best_r >= 1.1 and worst_r <= 1.35 and wide_ok) and ok
	var tower_door: float = load("res://scripts/map/clock_tower.gd").DOOR_H
	ok = _ok("world scale: landmark doors %.2f m (clock tower) stay under 1.6x Sol" % tower_door, tower_door / sol_h < 1.6 and tower_door > 2.0) and ok
	# --- storeys: the street floor and the floors above at real heights (RE: ~3 m storeys)
	var storeys := [WS.STOREY, WS.STOREY_QUARTER, WS.STOREY_VELVET, WS.STOREY_DOCKS]
	var grounds := [WS.GROUND_STOREY, WS.GROUND_STOREY_QUARTER, WS.GROUND_STOREY_DOCKS]
	ok = _ok("world scale: upper storeys %s m (2.9-3.7), street floors %s m (3.6-4.6), shopfronts %.2f/%.2f m" % [str(storeys), str(grounds), WS.SHOP_TOP, WS.SHOP_TOP_QUARTER],
		storeys.all(func(s): return s >= 2.9 and s <= 3.7) and grounds.all(func(g): return g >= 3.6 and g <= 4.6)
		and WS.SHOP_TOP < 3.1 and WS.SHOP_TOP_QUARTER < 3.1 and WS.DOOR_H < WS.SHOP_TOP) and ok
	# --- a typical street: two lanes, sidewalks, facades (the Old Quarter's real ~12 m)
	var road: float = 2.0 * city.ROAD_HALF
	var walk: float = city.FACADE - city.ROAD_HALF
	ok = _ok("world scale: a typical street is %.1f m of road, %.2f m sidewalks, %.1f m facade to facade" % [road, walk, 2.0 * city.FACADE],
		road >= 6.0 and road <= 14.0 and walk >= 1.5 and walk <= 4.0 and 2.0 * city.FACADE >= 10.0 and 2.0 * city.FACADE <= 24.0) and ok
	# --- parked cars: 1.4-1.8 m tall, 4.5-5.6 m long (RE: ~1.45 m sedans)
	var car_ok := true
	var car_txt := ""
	for kind in ["sedan", "pickup"]:
		var cfg: Dictionary = city.CAR_MODELS[kind]
		var mesh := load(cfg.mesh) as Mesh
		if mesh == null:
			continue
		var sc: float = cfg.get("scale", 1.0)
		var sz: Vector3 = mesh.get_aabb().size * sc
		car_txt += "%s %.2f x %.2f m " % [kind, sz.y, sz.z]
		var hmax := 1.5 if kind == "sedan" else 1.85
		car_ok = car_ok and sz.y >= 1.35 and sz.y <= hmax and sz.z >= 4.5 and sz.z <= 5.6
		for xf: Transform3D in city.props.get(kind, []).slice(0, 4):
			car_ok = car_ok and absf(xf.basis.get_scale().y - sc) < 0.01
	ok = _ok("world scale: parked cars at real size (%s, sedan/Sol %.2f)" % [car_txt, 1.54 * WS.SEDAN_SCALE / sol_h], car_ok) and ok
	# --- street props: lamps, hydrants, news boxes, dumpsters at real heights (the generated GLBs
	# are normalised by props.gd SPECS; the lamp and the alley dumpster are procedural)
	var prop_h := {}
	for nm in ["hydrant", "news_box", "dumpster"]:
		var lp: Dictionary = load("res://scripts/props.gd")._load_prop(nm)
		if not lp.is_empty():
			prop_h[nm] = snappedf((lp.size as Vector3).y, 0.01)
	for mmi in city.find_children("*", "MultiMeshInstance3D", true, false):
		var mm: MultiMesh = mmi.multimesh
		if mm == null or mm.mesh == null or mm.instance_count == 0:
			continue
		var nm := String(mmi.name)
		for key in ["Props_lamp", "Props_alley_dumpster"]:
			if nm.begins_with(key) and not prop_h.has(key):
				var ab: AABB = mm.get_instance_transform(0) * mm.mesh.get_aabb()
				prop_h[key] = snappedf(ab.size.y, 0.01)
	var rng := {"Props_lamp": [3.5, 6.0], "hydrant": [0.5, 1.0], "dumpster": [0.9, 1.7], "news_box": [0.8, 1.4], "Props_alley_dumpster": [0.9, 1.7]}
	var props_ok := prop_h.size() >= 2
	for k in prop_h:
		props_ok = props_ok and prop_h[k] >= rng[k][0] and prop_h[k] <= rng[k][1]
	ok = _ok("world scale: street props at real heights %s" % str(prop_h), props_ok) and ok
	# --- furniture and stairs: tables, crates, risers (real: 0.75 m tables, 0.17-0.18 m risers)
	ok = _ok("world scale: table %.2f m, crate %.2f m, stair riser %.3f / tread %.2f m" % [WS.TABLE_H, WS.CRATE, WS.STAIR_RISE, WS.STAIR_TREAD],
		WS.TABLE_H > 0.7 and WS.TABLE_H < 0.8 and WS.STAIR_RISE >= 0.16 and WS.STAIR_RISE <= 0.19 and WS.STAIR_TREAD >= 0.25 and WS.CRATE < 1.0) and ok
	# --- the camera: the close over-the-shoulder arm the reference uses (Sol a big share of the frame)
	ok = _ok("world scale: the over-the-shoulder arm is close (%.2f m exploring, %.2f m fighting)" % [p.OTS_ARM, p.OTS_FIGHT],
		p.OTS_ARM >= 1.2 and p.OTS_ARM <= 1.8 and p.OTS_FIGHT < p.OTS_ARM) and ok
	return ok
