extends Node3D
## A space under the Velvet Mile (map/under_kit.gd: the Vesper Line subway, the Sanguine club) as
## a Hunt point of interest, registered by hunt_director.build_world (VELVET UNDER HOOK) before the
## micro-POIs are placed. It sits on the entrance, shows on the map and the compass, offers the
## space's caches for [E], and counts as cleared once the space's nest is dead (cleared_now, so the
## Hunt pays its Tithe). It spawns nothing on the director's budget: the space runs its own members.
## Speaks poi.gd's duck API.

signal cleared_now(poi)

var space # map/under_kit.gd
var type := "under"
var def := {"label": "Below the Mile", "color": Color(0.95, 0.2, 0.5), "blurb": "", "tithe": 80, "reward": 2, "day": [], "night": []}
var display_name := "Below the Mile"
var cleared := false
var roused := false


func is_combat() -> bool:
	return true


## Members standing on the street for this site: none (they live below).
func total_alive() -> int:
	return 0


## Flat distance to the entrance; zero while Sol is down in the space (so the director offers the
## caches down there for [E]).
func distance_to(p: Vector3) -> float:
	if space != null and space.contains(p):
		return 0.0
	return Vector2(global_position.x - p.x, global_position.z - p.z).length()


func tick(_delta: float, _ppos: Vector3, _budget: int) -> int:
	if space != null:
		roused = space.roused
	return 0


func on_light_changed(_day: bool) -> void:
	pass


func recall(_keep: Callable = Callable()) -> void:
	pass


## [E] on one of the space's caches.
func interaction(ppos: Vector3) -> Dictionary:
	if space == null:
		return {}
	var c = space.nearest_cache(ppos)
	if c == null:
		return {}
	return {"text": "PRY OPEN THE " + ("COFFIN" if c.coffin else "CRATE"), "act": "coffin", "coffin": c}


func open_coffin(c: Dictionary) -> void:
	if space != null:
		space.open_cache(c)
