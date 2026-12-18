extends RefCounted
## WORLD SCALE checks (scripts/world_scale.gd): the built world measured against Sol. Grand
## Southern streets round a 1.88 m man (the Dec 17 scale pass: "the buildings look small"): tall
## doors with transoms, 5 m shop floors, ~4 m storeys, 3-4 storey Quarter fronts, heavy cornices,
## 6 m lamps. Sol's height (his skinned model, node scale 1), every street door against him, the
## storey heights, the built facades, a typical street, the parked cars, street props, stair risers,
## the lens and the over-the-shoulder framing. Run from tests/smoke_test.gd.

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
	# --- doors: every street door a tall Southern door next to him (2.6-3.0 m leaves, ~1.4-1.6x Sol)
	var doors: Array = city.door_spots
	var worst_r := 0.0
	var best_r := 9.0
	var wide_ok := true
	for d in doors:
		var r: float = float(d.h) / sol_h
		worst_r = maxf(worst_r, r)
		best_r = minf(best_r, r)
		wide_ok = wide_ok and float(d.w) >= 0.8 and float(d.w) <= 1.8
	ok = _ok("world scale: %d street doors, door/Sol height %.2f-%.2f (real 1.35-1.65), widths 0.8-1.8 m %s, transom to %.2f m" % [doors.size(), best_r, worst_r, wide_ok, WS.DOOR_H + WS.TRANSOM],
		doors.size() > 20 and best_r >= 1.35 and worst_r <= 1.65 and wide_ok and WS.DOOR_H >= 2.6 and WS.DOOR_H <= 2.9
		and WS.TRANSOM >= 0.4 and WS.DOOR_H + WS.TRANSOM < WS.SHOP_TOP_QUARTER) and ok
	var tower_door: float = load("res://scripts/map/clock_tower.gd").DOOR_H
	ok = _ok("world scale: landmark doors %.2f m (clock tower) over the street doors, under 2x Sol" % tower_door,
		tower_door / sol_h < 2.0 and tower_door > WS.DOOR_H + 0.3) and ok
	# --- storeys: grand street floors and the floors above (French Quarter: 4.5-5.5 m / 3.6-4.2 m)
	var storeys := [WS.STOREY, WS.STOREY_QUARTER, WS.STOREY_VELVET, WS.STOREY_DOCKS]
	var grounds := [WS.GROUND_STOREY, WS.GROUND_STOREY_QUARTER, WS.GROUND_STOREY_DOCKS]
	ok = _ok("world scale: upper storeys %s m (3.6-4.3), street floors %s m (4.5-5.5), shopfronts %.2f/%.2f m (3.3-3.9), cornice %.2f m" % [str(storeys), str(grounds), WS.SHOP_TOP, WS.SHOP_TOP_QUARTER, WS.CORNICE],
		storeys.all(func(s): return s >= 3.6 and s <= 4.3) and grounds.all(func(g): return g >= 4.5 and g <= 5.5)
		and WS.SHOP_TOP >= 3.3 and WS.SHOP_TOP_QUARTER <= 3.9 and WS.DOOR_H < WS.SHOP_TOP and WS.CORNICE >= 0.8
		and WS.SHOP_TOP < WS.GROUND_STOREY - 1.0) and ok
	# --- the built facades: the Old Quarter's fronts 3-4 storeys in the main (11-19 m to the roof
	# line), the ordinary streets taller, and the colliders the generator returned match
	var q_h: Array = []
	var m_h: Array = []
	for b in city.blocks:
		for h in b.heights:
			(q_h if b.district == "quarter" else m_h).append(float(h))
	q_h.sort()
	m_h.sort()
	var q_med: float = q_h[q_h.size() / 2] if not q_h.is_empty() else 0.0
	var m_med: float = m_h[m_h.size() / 2] if not m_h.is_empty() else 0.0
	ok = _ok("world scale: %d Old Quarter fronts, median %.1f m to the parapet (%.1f-%.1f); %d others, median %.1f m" % [q_h.size(), q_med, q_h[0] if not q_h.is_empty() else 0.0, q_h[-1] if not q_h.is_empty() else 0.0, m_h.size(), m_med],
		q_h.size() > 20 and q_med >= 12.0 and q_med <= 20.0 and q_h[0] >= 9.0 and m_med > q_med) and ok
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
	var rng := {"Props_lamp": [5.3, 6.5], "hydrant": [0.5, 1.0], "dumpster": [0.9, 1.7], "news_box": [0.8, 1.4], "Props_alley_dumpster": [0.9, 1.7]}
	var props_ok := prop_h.size() >= 2
	for k in prop_h:
		props_ok = props_ok and prop_h[k] >= rng[k][0] and prop_h[k] <= rng[k][1]
	ok = _ok("world scale: street props at real heights %s" % str(prop_h), props_ok) and ok
	# --- furniture and stairs: tables, crates, risers (real: 0.75 m tables, 0.17-0.18 m risers)
	ok = _ok("world scale: table %.2f m, crate %.2f m, stair riser %.3f / tread %.2f m" % [WS.TABLE_H, WS.CRATE, WS.STAIR_RISE, WS.STAIR_TREAD],
		WS.TABLE_H > 0.7 and WS.TABLE_H < 0.8 and WS.STAIR_RISE >= 0.16 and WS.STAIR_RISE <= 0.19 and WS.STAIR_TREAD >= 0.25 and WS.CRATE < 1.0) and ok
	# --- the camera: the close over-the-shoulder arm the reference uses (Sol a big share of the frame),
	# at head height, through a lens no wider than 60 degrees (vertical) by default: a wide lens and a
	# high pivot make the buildings read small
	var def_fov: float = load("res://scripts/settings.gd").FOV_DEFAULT
	ok = _ok("world scale: the over-the-shoulder arm is close (%.2f m exploring, %.2f m fighting), pivot %.2f m, default lens %.0f deg" % [p.OTS_ARM, p.OTS_FIGHT, p.OTS_PIVOT, def_fov],
		p.OTS_ARM >= 1.2 and p.OTS_ARM <= 1.8 and p.OTS_FIGHT < p.OTS_ARM and p.OTS_PIVOT <= 1.7 and def_fov <= 62.0 and def_fov >= 50.0) and ok
	return ok
