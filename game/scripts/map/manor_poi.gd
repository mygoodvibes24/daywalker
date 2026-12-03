extends "res://scripts/hunt/poi.gd"
## Belle Rive as a Hunt point of interest (registered by map/manor.gd through
## hunt_director.register_poi; free roam ticks it from manor.gd). It shows on the map and the
## compass as a house, counts toward "Sites cleared", and pays out through on_poi_cleared.
##
## The guard lives inside: by day the house's ghouls (the Pack's human form) with their matron;
## by night a small court of vampires with the Mistress of Belle Rive. The elite carries the
## brass key to the master bedroom (manor.gd drop_key). They wait in the rooms and only wake when
## Sol comes in (or hurts one): an ambush, not a lawn fight.

const MANOR_ELITE := {"names": ["Madame Celestine Rive", "The Widow of Belle Rive", "Mistress Honorine"],
	"hp": 3.2, "dmg": 1.6, "speed": 1.05, "scale": 1.25, "aura": Color(0.45, 1.0, 0.55)}
const DEF := {
	"label": "Belle Rive", "color": Color(0.75, 0.95, 0.8),
	"blurb": "The drowned plantation house. Its family never left. Chests upstairs and down, and a locked room.",
	"tithe": 80, "reward": 2, "day": [], "night": [],
}
## [house-local spot, kind by day, kind by night ("" = not in that light), elite]
const SPOTS := [
	[Vector3(5.0, 1.05, -7.05), 1, 0, true], # the head of the dining table
	[Vector3(0.9, 1.05, -0.4), 1, 0, false], # the hall
	[Vector3(2.3, 1.05, -5.6), 1, 0, false], # under the gallery
	[Vector3(-1.2, 6.2, 1.2), 1, 0, false], # the landing gallery
	[Vector3(-5.0, 1.05, 1.0), -1, 0, false], # the parlour (night)
	[Vector3(-2.4, 4.5, -7.4), -1, 1, false], # the half landing (night)
]
const WAKE_RANGE := 11.0

var manor


func init_manor(m, director_, main_) -> void:
	manor = m
	director = director_
	main = main_
	type = "manor"
	def = DEF
	display_name = DEF.label
	rng.seed = 18680
	name = "POI_manor"


func _ready() -> void:
	process_physics_priority = -10
	marker = Label3D.new()
	marker.text = display_name.to_upper()
	marker.font_size = 64
	marker.outline_size = 12
	marker.modulate = def.color.lightened(0.2)
	marker.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	marker.position = Vector3(0, 14.5, 4.0)
	marker.visibility_range_end = 140.0
	add_child(marker)
	_refill(main.is_day())


func is_combat() -> bool:
	return true


func distance_to(p: Vector3) -> float:
	return manor.rect_distance(p) if manor != null else super.distance_to(p)


func _refill(day: bool) -> void:
	pending.clear()
	if cleared:
		return
	var names: Array = MANOR_ELITE.names
	for s in SPOTS:
		var kind: int = s[1] if day else s[2]
		if kind < 0:
			continue
		var spec := {"kind": kind, "elite": "manor" if s[3] else "", "yaw": rng.randf() * TAU, "off": s[0]}
		if s[3]:
			spec["ename"] = names[rng.randi() % names.size()]
		pending.append(spec)
	night_added = not day


func on_light_changed(day: bool) -> void:
	if cleared or roused:
		return # mid-fight they stay as they are (vampires caught by the dawn burn)
	_sleep_all()
	_refill(day)


func _spawn(spec: Dictionary) -> void:
	var e: CharacterBody3D = EnemyScript.new()
	e.main = main
	e.kind = spec.kind
	e.position = global_position + spec.off + Vector3(0, 0.08, 0)
	main.enemies_root.add_child(e)
	e.visual.rotation.y = spec.yaw
	if spec.elite != "":
		Elite.apply(e, MANOR_ELITE, spec.ename)
	live.append({"e": e, "spec": spec})


func tick(delta: float, ppos: Vector3, budget: int) -> int:
	var spawned := 0
	if cleared:
		return 0
	var dist := distance_to(ppos)
	var activate: float = Cfg.ACTIVATE_RANGE if director != null else 22.0
	if dist < activate and not pending.is_empty() and budget > 0:
		while not pending.is_empty() and spawned < budget:
			_spawn(pending.pop_front())
			spawned += 1
	elif dist > Cfg.SLEEP_RANGE * (1.0 if director != null else 0.4) and not roused and not live.is_empty():
		_sleep_all()
	# the elite's key, wherever she fell
	for l in live:
		var e = l.e
		if l.spec.elite != "" and is_instance_valid(e) and e.dead and manor != null:
			manor.drop_key(e.global_position)
	# wake: Sol inside the house near one of them, or any of them hurt / dead
	if not roused:
		var in_house: bool = manor != null and manor.rect_distance(ppos) < 1.5
		for l in live:
			var e = l.e
			if not is_instance_valid(e) or e.dead or e.hp < e.max_hp - 0.01 or e.staggered:
				roused = true
				break
			var d: float = e.global_position.distance_to(ppos)
			if (in_house and d < WAKE_RANGE) or d < 5.0:
				roused = true
				break
		if roused and director != null:
			director.on_poi_roused(self)
	for l in live:
		var e = l.e
		if not is_instance_valid(e) or e.dead:
			continue
		if not roused:
			if e.speed > 0.0:
				l["speed"] = e.speed
				e.speed = 0.0
		elif l.has("speed"):
			if e.speed <= 0.0:
				e.speed = l.speed
			l.erase("speed")
	if not live.is_empty() and pending.is_empty():
		var done := true
		for l in live:
			if is_instance_valid(l.e) and not l.e.dead:
				done = false
				break
		if done:
			_clear()
			if manor != null:
				manor.key_fallback()
	return spawned


func interaction(_ppos: Vector3) -> Dictionary:
	return {} # the chests, the key and the door are handled by manor.gd (free roam and Hunt alike)
