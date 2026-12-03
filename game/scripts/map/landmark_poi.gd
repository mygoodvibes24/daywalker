extends Node3D
## An enterable landmark as a Hunt point of interest (hunt_director.register_poi): it shows on the
## map and the compass, spawns nothing, is never a combat site, and can offer one [E] interaction
## near a target node (the watchman's "talk"). Speaks poi.gd's duck API, like undercroft_poi.gd.

var type := ""
var def := {"label": "", "color": Color.WHITE, "blurb": "", "tithe": 0, "reward": -1, "day": [], "night": []}
var display_name := ""
var cleared := false
var roused := false
var talk_target: Node3D # [E] is offered within `reach` of this (3D distance)
var talk_text := ""
var reach := 2.6
var on_use: Callable # what [E] does
var is_cleared: Callable # polled every tick (-> bool)


func is_combat() -> bool:
	return false


func total_alive() -> int:
	return 0


func distance_to(p: Vector3) -> float:
	var at: Vector3 = talk_target.global_position if talk_target != null and is_instance_valid(talk_target) else global_position
	return Vector2(at.x - p.x, at.z - p.z).length()


func tick(_delta: float, _ppos: Vector3, _budget: int) -> int:
	if is_cleared.is_valid():
		cleared = bool(is_cleared.call())
	return 0


func on_light_changed(_day: bool) -> void:
	pass


func recall(_keep: Callable = Callable()) -> void:
	pass


func interaction(ppos: Vector3) -> Dictionary:
	if talk_target == null or not is_instance_valid(talk_target) or not on_use.is_valid():
		return {}
	if talk_target.global_position.distance_to(ppos) > reach:
		return {}
	return {"text": talk_text, "act": "micro"}


func use() -> bool:
	if on_use.is_valid():
		on_use.call()
		return true
	return false
