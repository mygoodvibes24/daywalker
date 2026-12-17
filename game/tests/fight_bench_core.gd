extends RefCounted
## PERF (fight smoothness 3): the street-fight benchmark's fight (tests/fight_bench.gd runs it,
## tests/fight_checks.gd a short one inside the smoke test).

const Bench = preload("res://scripts/bench.gd")
var PWd = load("res://scripts/prewarm.gd") # (untyped: the bench also runs on older commits)

var main
var p
var events := {} # frame -> [labels]
var f := 0
var ev_ms := {} # event -> its slowest call (ms)
var boss = null
var light_names := {} # --census: light -> samples it was on near Sol
var wall_out := Vector3.ZERO # --wall: from the ring's centre toward the wall
var light_passes := {} # --census: light -> object passes it added, summed over the samples


## Build a free-roam night city, run the fight, return the numbers. Also used by fight_checks.gd
## with a world that is already up (main_ given).
## --split: the scripts bench.gd files under "other" (and the enemies) are run by a profiler node
## instead, each timed: the slowest per frame are listed by script.
class Split extends Node:
	var nodes: Array = []
	var phys: Array = []
	var frame := {} # script -> usec this frame
	var worst := {} # script -> worst usec in one frame
	var total := {}
	var big: Array = []
	func _ready() -> void:
		process_priority = -1
		process_physics_priority = -1
	func adopt(n: Node) -> void:
		if n.is_processing() and n.has_method("_process"):
			n.set_process(false)
			nodes.append(n)
		if n.is_physics_processing() and n.has_method("_physics_process"):
			n.set_physics_process(false)
			phys.append(n)
	func _run(list: Array, physics: bool, d: float) -> void:
		for i in range(list.size() - 1, -1, -1):
			var n = list[i]
			if not is_instance_valid(n) or not n.is_inside_tree():
				list.remove_at(i)
				continue
			if n.process_mode == Node.PROCESS_MODE_DISABLED or not n.can_process():
				continue
			var t := Time.get_ticks_usec()
			if physics:
				n._physics_process(d)
			else:
				n._process(d)
			var k: String = ("F " if physics else "P ") + String(n.get_script().resource_path.get_file())
			frame[k] = int(frame.get(k, 0)) + Time.get_ticks_usec() - t
	func _physics_process(d: float) -> void:
		_run(phys, true, d)
	func _process(d: float) -> void:
		_run(nodes, false, d)
		for k in frame:
			worst[k] = maxi(int(worst.get(k, 0)), frame[k])
			total[k] = int(total.get(k, 0)) + frame[k]
			if frame[k] > 2500:
				big.append("%s %.1fms at %d" % [k, frame[k] / 1000.0, Engine.get_process_frames()])
		frame = {}


func run(tree: SceneTree, mobile: bool, seconds: float, matscan: bool, main_ = null, split := false, census := false, hunt := false, wall := false) -> Dictionary:
	seed(1234)
	var St = load("res://scripts/settings.gd")
	var st = tree.root.get_node_or_null("Settings")
	var own := main_ == null
	if own:
		load("res://scripts/progression.gd").save_path = "user://fight_bench_save.json"
		load("res://scripts/hunt/hunt_director.gd").force_freeroam = not hunt # --hunt: a Hunt night (the curfew wall round it)
		St.uncapped = true
		if mobile:
			if PWd.source_code.contains("static var force_phone "): # (older commits: no phone path)
				PWd.force_phone = true
			if PWd.source_code.contains("static var force_phone_warm"):
				PWd.force_phone_warm = true
		await tree.process_frame # the Settings autoload is in the tree from here
		if st != null:
			st.set_value("mobile_mode", mobile)
		main = load("res://scenes/main.tscn").instantiate()
		tree.root.add_child(main)
		await tree.process_frame
		main.start_game()
	else:
		main = main_
	main.time_of_day = 0.9
	main.night_count = 2 # not a full moon: vampires and the Pack in human form, as most street nights
	main.spawn_timer = 99999.0
	p = main.player
	p.max_hp = 1e9
	p.hp = 1e9
	for e in main.enemies_root.get_children():
		e.queue_free()
	if hunt and OS.get_environment("FB_KEEP_DEPLOY") == "": # the Descent's fly-in is skipped, as a player does: the fight is on the street
		var h = main.get("hunt")
		for i in 240: # the story flyover (hunt_story.gd), then the Descent (deploy.gd): both skipped as a player can
			await tree.process_frame
			if h == null:
				break
			var stv = h.get("story")
			if stv != null and is_instance_valid(stv) and stv.get("playing") == true and stv.has_method("finish_intro"):
				stv.finish_intro()
			if h.get("deploy") != null and is_instance_valid(h.deploy) and h.deploy.get("playing") == true:
				h.deploy.finish()
			if String(h.get("state")) not in ["idle", "deploy"] and i > 20:
				break
		for i in 80: await tree.physics_frame # (a calm second: on a phone, loot.gd loads the next drop's model)
	if own and mobile:
		for i in 900: # the phone's warm-up (prewarm.gd PhoneWarm) runs out before the fight
			await tree.process_frame
			if main.get_node_or_null("PhoneWarm") == null:
				break
	# the shader variants drawn so far, and (the phone path) all PhoneWarm compiled: what the fight
	# draws beyond these would compile mid-fight
	var seen_keys := {}
	var new_keys := {}
	if matscan:
		seen_keys = PWd.PhoneWarm.warmed.duplicate() if mobile else {}
		_scan(seen_keys, {}, false)
	if wall and main.get("hunt") != null and main.hunt.get("ring") != null:
		# --wall: the fight a few metres inside the curfew wall (its haze and floodlights in view)
		var ring = main.hunt.ring
		var out: Vector3 = p.global_position - ring.center
		out.y = 0.0
		out = out.normalized() if out.length() > 1.0 else Vector3.FORWARD
		p.global_position = main.safe_ground(ring.center + out * (ring.radius - 9.0)) + Vector3(0, 0.2, 0)
		p.velocity = Vector3.ZERO
		wall_out = out
		if OS.get_environment("FB_NOHAZE") != "": # (experiment: what the haze curtain costs)
			for k in ["base_ring", "tape"]:
				if ring.get(k) is Node3D:
					ring.get(k).visible = false
		if OS.get_environment("FB_NOWALL") != "":
			ring.wall.visible = false
		for i in 10: await tree.physics_frame
	if OS.get_environment("FB_NOSOLLIGHT") != "": # (experiment: what Sol's rim and fill lights cost)
		for n in ["SolRim", "SolFill"]:
			var l := p.find_child(n, true, false) as Light3D
			if l != null:
				l.visible = false
	var at: Vector3 = p.global_position
	# the night's field boss waits, dormant, down the street (as a landmark guardian does)
	var Cfg = load("res://scripts/hunt/hunt_config.gd")
	var d: Dictionary = Cfg.FIELD_BOSSES[0]
	boss = load("res://scripts/hunt/bosses/field_boss.gd").new()
	boss.main = main
	boss.variant = d.id
	boss.boss_name = d.name
	boss.base_hp = 1e6
	boss.dormant = true
	boss.home = main.safe_ground(at + Vector3(40, 0, 0))
	boss.position = boss.home
	main.enemies_root.add_child(boss)
	for i in 6:
		_spawn(i, 6, 7.0)
	for i in 20: await tree.physics_frame
	var b = Bench.new()
	b.main = main
	b.route = [["fight", 1e9]]
	b.set("keep_last", true)
	tree.root.add_child(b)
	var sp: Split = null
	if split:
		sp = Split.new()
		tree.root.add_child(sp)
		for n in tree.root.find_children("*", "", true, false):
			if Bench.category(n) in ["other", "world", "loot"]:
				sp.adopt(n)
		tree.node_added.connect(func(n): if Bench.category(n) in ["other", "world", "loot"]: sp.adopt.call_deferred(n))
	var frames := int(seconds * 60.0)
	var ft := PackedFloat32Array()
	var recs: Array = [] # [ms, frame, buckets, events, nodes]
	var objs0 := int(Performance.get_monitor(Performance.OBJECT_COUNT))
	var res0 := int(Performance.get_monitor(Performance.OBJECT_RESOURCE_COUNT))
	var nodes_max := 0
	var t_last := Time.get_ticks_usec()
	var kills := 0
	var bites := 0
	var spawns := 0
	var booms := 0
	var pending_kill = null
	var tele_at := Vector3.ZERO
	var cen_sum := {}
	var cen_max := {}
	var cen_n := 0
	# a rendered run (not --headless): the GPU's and the render thread's time, draw calls, primitives
	var vp := tree.root.get_viewport_rid()
	var rendered := DisplayServer.get_name() != "headless"
	var gpu := PackedFloat32Array()
	var rcpu := PackedFloat32Array()
	var draws := 0.0
	var prims := 0.0
	var objs := 0.0
	if rendered:
		RenderingServer.viewport_set_measure_render_time(vp, true)
	for fr in frames:
		f = fr
		await tree.process_frame
		var now := Time.get_ticks_usec()
		var ms := (now - t_last) / 1000.0
		t_last = now
		if fr > 0:
			ft.append(ms)
			if rendered:
				gpu.append(RenderingServer.viewport_get_measured_render_time_gpu(vp))
				rcpu.append(RenderingServer.viewport_get_measured_render_time_cpu(vp) + RenderingServer.get_frame_setup_time_cpu())
				draws += RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME)
				prims += RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME)
				objs += RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_OBJECTS_IN_FRAME)
			var ev: Array = events.get(fr - 1, []) + events.get(fr - 2, [])
			recs.append([ms, fr - 1, b.get("last_fb"), ev, int(Performance.get_monitor(Performance.OBJECT_NODE_COUNT))])
		nodes_max = maxi(nodes_max, int(Performance.get_monitor(Performance.OBJECT_NODE_COUNT)))
		if rendered and OS.get_environment("FB_SHOT") != "" and fr in [300, 900]: # (screenshots: FB_SHOT=/path/prefix)
			tree.root.get_texture().get_image().save_png("%s_%d.png" % [OS.get_environment("FB_SHOT"), fr])
		if matscan and fr % 15 == 0:
			_scan(seen_keys, new_keys, true)
		if census and fr % 20 == 0:
			var c := _census()
			for k in c:
				cen_sum[k] = float(cen_sum.get(k, 0.0)) + c[k]
				cen_max[k] = maxf(float(cen_max.get(k, 0.0)), c[k])
			cen_n += 1
		p.hp = 1e9
		# Sol: face the nearest, close in, swing (every 4th a kick)
		var tgt = _nearest()
		if tgt != null:
			var to: Vector3 = tgt.global_position - p.global_position
			p.cam_yaw = atan2(-to.x, -to.z)
			if Vector2(to.x, to.z).length() > 2.5:
				Input.action_press("move_forward")
			else:
				Input.action_release("move_forward")
		if fr % 21 == 0:
			var act := "kick" if (fr / 21) % 4 == 3 else "attack"
			if Input.is_action_pressed("attack") or Input.is_action_pressed("kick"):
				Input.action_release("attack")
				Input.action_release("kick")
			else:
				Input.action_press(act)
		# a stagger, then the kill half a second later (blade or bite, in turn)
		if fr % 150 == 60:
			var e = _nearest(true)
			if e != null:
				var t0 := Time.get_ticks_usec()
				e.take_hit(e.hp, (e.global_position - p.global_position).normalized())
				pending_kill = e
				_ev("stagger", t0)
		if fr % 150 == 90 and pending_kill != null and is_instance_valid(pending_kill) and not pending_kill.dead:
			var t0 := Time.get_ticks_usec()
			if pending_kill.staggered and (kills + bites) % 2 == 1:
				p.bite_t = 0.0
				p._bite(pending_kill)
				bites += 1
				_ev("bite", t0)
			else:
				pending_kill.take_hit(30.0, (pending_kill.global_position - p.global_position).normalized())
				kills += 1
				_ev("kill", t0)
			pending_kill = null
		# reinforcements: the crowd tops back up to six, two at a time, walking in from 12 m
		if fr % 120 == 100:
			var have := _living()
			var add := mini(6 - have, 2)
			var t0 := Time.get_ticks_usec()
			for i in add:
				_spawn(fr / 120 + i, 6, 12.0)
				spawns += 1
			if add > 0:
				_ev("spawn x%d" % add, t0)
		# the boss: wakes at 40 % of the run (its entrance), then a telegraph + blast every 5 s
		var fb := int(frames * 0.4)
		if fr == fb and is_instance_valid(boss):
			boss.global_position = main.safe_ground(p.global_position + Vector3(11, 0, 0))
			boss.home = boss.global_position
			_ev("boss wakes", Time.get_ticks_usec())
		if fr > fb + 120 and (fr - fb) % 300 == 0:
			tele_at = p.global_position + Vector3(2.5, 0, 0)
			var t0 := Time.get_ticks_usec()
			load("res://scripts/hunt/hunt_fx.gd").circle_telegraph(main, tele_at, 3.0, 1.0, Color(1.0, 0.1, 0.05))
			_ev("telegraph", t0)
		if fr > fb + 120 and (fr - fb) % 300 == 60:
			var t0 := Time.get_ticks_usec()
			load("res://scripts/hunt/hunt_fx.gd").explosion(main, tele_at, 3.5, Color(0.9, 0.2, 0.05), "fire", 1.0)
			booms += 1
			_ev("explosion", t0)
	Input.action_release("attack")
	Input.action_release("kick")
	Input.action_release("move_forward")
	var r := stats(ft)
	if rendered and gpu.size() > 0:
		var n := float(gpu.size())
		var g := stats(gpu)
		var c := stats(rcpu)
		r.render = {"gpu_mean": g.mean, "gpu_p95": g.p95, "gpu_max": g.max, "rcpu_mean": c.mean, "rcpu_p95": c.p95,
			"draws": snappedf(draws / n, 0.1), "prims": int(prims / n), "objects": snappedf(objs / n, 0.1)}
	r.mobile = mobile
	r.seconds = seconds
	r.kills = kills
	r.bites = bites
	r.spawns = spawns
	r.explosions = booms
	r.event_worst_ms = ev_ms
	r.nodes_max = nodes_max
	r.objects_delta = int(Performance.get_monitor(Performance.OBJECT_COUNT)) - objs0
	r.resources_delta = int(Performance.get_monitor(Performance.OBJECT_RESOURCE_COUNT)) - res0
	recs.sort_custom(func(a, c): return a[0] > c[0])
	var worst: Array = []
	for rec in recs.slice(0, 24):
		worst.append({"ms": snappedf(rec[0], 0.01), "frame": rec[1], "events": rec[3], "nodes": rec[4], "top": Bench._ms_dict(rec[2] if rec[2] is Dictionary else {}, 1, 0.3)})
	r.worst = worst
	b._close_segment()
	r.systems = b.results.get("fight", {}).get("ms", {})
	b.queue_free()
	if sp != null:
		var ks: Array = sp.worst.keys()
		ks.sort_custom(func(a, c): return sp.worst[a] > sp.worst[c])
		var o := []
		for k in ks.slice(0, 14):
			o.append("%s worst %.2f mean %.3f" % [k, sp.worst[k] / 1000.0, sp.total[k] / 1000.0 / frames])
		r.split = o + sp.big.slice(0, 30)
		sp.queue_free()
	if matscan:
		r.new_shaders = new_keys.values()
	if census and cen_n > 0:
		var cs := {}
		for k in cen_sum:
			cs[k] = "mean %.1f max %d" % [cen_sum[k] / cen_n, int(cen_max[k])]
		r.census = cs
		r.census_lights = light_names
		r.census_passes = light_passes
	# leave the world as it was
	for e in main.enemies_root.get_children():
		e.queue_free()
	if own and st != null and mobile:
		st.set_value("mobile_mode", false) # settings.cfg is saved: don't leave the next run on the phone values
	return r


## An event on this frame, with what its call took (ms) when it was timed from t0.
func _ev(s: String, t0 := 0) -> void:
	if not events.has(f):
		events[f] = []
	var ms := (Time.get_ticks_usec() - t0) / 1000.0 if t0 > 0 else 0.0
	events[f].append("%s %.1fms" % [s, ms] if t0 > 0 else s)
	ev_ms[s.get_slice(" ", 0)] = maxf(float(ev_ms.get(s.get_slice(" ", 0), 0.0)), ms)


func _spawn(i: int, n: int, dist: float) -> void:
	var a := TAU * float(i) / float(n) + 0.3
	if wall_out != Vector3.ZERO: # in a fan toward the wall, so the camera faces it
		a = atan2(wall_out.z, wall_out.x) + (float(i) / maxf(float(n - 1), 1.0) - 0.5) * 1.6
		dist = minf(dist, 6.0)
	var e = load("res://scripts/enemy.gd").new()
	e.main = main
	e.kind = i % 2
	e.position = main.safe_ground(p.global_position + Vector3(cos(a), 0, sin(a)) * dist) + Vector3(0, 0.3, 0)
	main.enemies_root.add_child(e)


func _living() -> int:
	var n := 0
	for e in main.enemies_root.get_children():
		if e.get("dead") == false and not e.has_method("boss_phase") and e.global_position.distance_to(p.global_position) < 30.0:
			n += 1
	return n


func _nearest(street_only := false):
	var best = null
	var bd := INF
	for e in main.enemies_root.get_children():
		if e.get("dead") != false or e.get("dormant") == true:
			continue
		if street_only and (e.has_method("boss_phase") or e.get("staggered") == true or e.get("downed") == true):
			continue
		var dd: float = e.global_position.distance_squared_to(p.global_position)
		if dd < bd:
			bd = dd
			best = e
	return best


## Every shader variant the scene draws now (prewarm.gd drawn_keys) that `seen` doesn't hold yet.
func _scan(seen: Dictionary, news: Dictionary, report: bool) -> void:
	for g in main.find_children("*", "GeometryInstance3D", true, false):
		if not (g as Node3D).is_visible_in_tree():
			continue
		for key in PWd.drawn_keys(g):
			if not seen.has(key):
				seen[key] = true
				if report:
					news[key] = "%s on %s at frame %d%s" % [key.get_slice(",", 0).left(48), String(g.get_path()).trim_prefix("/root/").left(90), f, _shader_note(g, key)]


## --census: what the GPU is asked to draw near Sol (the phone's cost the headless frame times can't
## show): visible geometry within 40 m by kind, the transparent ones, real lights, particles, decals.
func _census() -> Dictionary:
	var c := {"geom": 0.0, "skinned": 0.0, "transparent": 0.0, "lights": 0.0, "shadow_lights": 0.0, "particles": 0.0, "particle_count": 0.0, "decals": 0.0, "overlays": 0.0, "enemy_geom": 0.0, "sol_geom": 0.0}
	var at: Vector3 = p.global_position
	var lit: Array = []
	var geo: Array = []
	for n in main.find_children("*", "VisualInstance3D", true, false):
		var v := n as VisualInstance3D
		if not v.is_visible_in_tree() or v.global_position.distance_to(at) > 40.0:
			continue
		if v is Light3D:
			if (v as Light3D).light_energy > 0.0 and (v as Light3D).light_cull_mask != 0 and not (v is DirectionalLight3D):
				c.lights += 1
				lit.append(v)
				var key := String(v.name) if not String(v.name).begins_with("@") else String(v.get_parent().name) + "/" + v.get_class()
				light_names[key] = int(light_names.get(key, 0)) + 1
				if (v as Light3D).shadow_enabled:
					c.shadow_lights += 1
		elif v is Decal:
			c.decals += 1
		elif v is CPUParticles3D or v is GPUParticles3D:
			if v.get("emitting"):
				c.particles += 1
				c.particle_count += float(v.get("amount"))
		elif v is GeometryInstance3D:
			c.geom += 1
			geo.append(v)
			if main.enemies_root.is_ancestor_of(v):
				c.enemy_geom += 1
			elif p.is_ancestor_of(v):
				c.sol_geom += 1
			if v is MeshInstance3D and ((v as MeshInstance3D).skin != null or v.get_parent() is Skeleton3D):
				c.skinned += 1
			if (v as GeometryInstance3D).material_overlay != null:
				c.overlays += 1
			var m = (v as GeometryInstance3D).material_override
			if m == null and v is MeshInstance3D and (v as MeshInstance3D).mesh != null and (v as MeshInstance3D).mesh.get_surface_count() > 0:
				m = (v as MeshInstance3D).get_active_material(0)
			if (m is BaseMaterial3D and (m as BaseMaterial3D).transparency != BaseMaterial3D.TRANSPARENCY_DISABLED) or (m is ShaderMaterial and (m as ShaderMaterial).shader != null and (m as ShaderMaterial).shader.code.contains("ALPHA")):
				c.transparent += 1
	# each real light draws every object it reaches once more (GL Compatibility: a pass per light)
	c["light_passes"] = 0.0
	for l in lit:
		var r: float = (l as Light3D).get("omni_range") if l is OmniLight3D else (l as Light3D).get("spot_range")
		var lp: Vector3 = (l as Node3D).global_position
		for g in geo:
			if ((g as VisualInstance3D).layers & (l as Light3D).light_cull_mask) == 0:
				continue
			var ab: AABB = (g as VisualInstance3D).get_aabb()
			var gx: Transform3D = (g as Node3D).global_transform
			var ctr: Vector3 = gx * ab.get_center()
			var rad: float = (ab.size * gx.basis.get_scale()).length() * 0.5
			if ctr.distance_to(lp) < r + rad:
				c.light_passes += 1
				var key: String = String(l.name) if not String(l.name).begins_with("@") else String(l.get_parent().name).left(12) + "/" + l.get_class()
				light_passes[key] = int(light_passes.get(key, 0)) + 1
	return c


## Which material of `g` a ShaderMaterial key is, and the first lines of its shader (what to warm).
static func _shader_note(g: Node, key: String) -> String:
	if not key.begins_with("sh:") or not (g is GeometryInstance3D):
		return ""
	var ms: Array = [g.get("material_override"), g.get("material_overlay")]
	if g is MeshInstance3D and (g as MeshInstance3D).mesh != null:
		for k in (g as MeshInstance3D).mesh.get_surface_count():
			ms.append((g as MeshInstance3D).get_active_material(k))
	for m in ms:
		if m is ShaderMaterial and (m as ShaderMaterial).shader != null and key.begins_with(load("res://scripts/prewarm.gd").shader_key(m)):
			var code: String = (m as ShaderMaterial).shader.code
			return " [%s, %d chars, face %s hole %s]" % ["overlay" if m == g.get("material_overlay") else "surface", code.length(), code.contains("face_on"), code.contains("FACE_HOLE")]
	return ""


static func stats(ft: PackedFloat32Array) -> Dictionary:
	var n := ft.size()
	if n == 0:
		return {}
	var s := ft.duplicate()
	s.sort()
	var tot := 0.0
	for v in s:
		tot += v
	var med: float = s[n / 2]
	var spikes := 0
	var over16 := 0
	var over33 := 0
	for v in ft:
		if v > maxf(med * 2.0, med + 8.0):
			spikes += 1
		if v > 16.7:
			over16 += 1
		if v > 33.4:
			over33 += 1
	var minutes := n / 60.0 / 60.0
	return {"frames": n, "mean": snappedf(tot / n, 0.01), "p50": snappedf(med, 0.01),
		"p95": snappedf(s[mini(int(n * 0.95), n - 1)], 0.01), "p99": snappedf(s[mini(int(n * 0.99), n - 1)], 0.01),
		"max": snappedf(s[n - 1], 0.01), "spikes": spikes, "spikes_per_min": snappedf(spikes / minutes, 0.1),
		"over16_per_min": snappedf(over16 / minutes, 0.1), "over33": over33}


static func print_report(r: Dictionary, n_worst := 12) -> void:
	print("FIGHTBENCH: mobile %s  frames %d  mean %.2f  p50 %.2f  p95 %.2f  p99 %.2f  max %.2f ms  spikes %d (%.1f/min)  >16.7ms %.1f/min  >33ms %d" % [
		r.mobile, r.frames, r.mean, r.p50, r.p95, r.p99, r.max, r.spikes, r.spikes_per_min, r.over16_per_min, r.over33])
	print("FIGHTBENCH:   kills %d bites %d spawns %d explosions %d  nodes max %d  objects +%d  resources +%d" % [r.kills, r.bites, r.spawns, r.explosions, r.nodes_max, r.objects_delta, r.resources_delta])
	print("FIGHTBENCH:   slowest event calls (ms): %s" % str(r.event_worst_ms))
	print("FIGHTBENCH:   systems (ms/frame): %s" % str(r.systems))
	for w in r.worst.slice(0, n_worst):
		print("FIGHTBENCH:   worst %6.2f ms  frame %4d  %s  %s" % [w.ms, w.frame, str(w.events), str(w.top)])
	for l in r.get("split", []):
		print("FIGHTBENCH:   split ", l)
	if r.has("render"):
		print("FIGHTBENCH:   rendered: %s" % str(r.render))
	if r.has("census"):
		print("FIGHTBENCH:   census (within 40 m): %s" % str(r.census))
		print("FIGHTBENCH:   lights on near Sol (samples): %s" % str(r.get("census_lights", {})))
		print("FIGHTBENCH:   their object passes (summed): %s" % str(r.get("census_passes", {})))
	if r.has("new_shaders"):
		print("FIGHTBENCH:   shaders first drawn mid-fight: %d" % r.new_shaders.size())
		for s in r.new_shaders:
			print("FIGHTBENCH:     ", s)
