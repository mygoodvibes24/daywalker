extends Node
## PERF (lag round): the real-light budget for the open city (the street lamps, the plaza lanterns,
## the camps' fires, the landmarks' lamps). The interiors run their own (map/light_budget.gd).
##
## On GL Compatibility each omni / spot light draws every object it touches once more. From a camp
## on the Mile 13 real lights reached into the view, 444 object x light passes, and the software-GL
## frame took 2.3x as long with them on as off (tests/light_probe.gd). Every 0.25 s this keeps the
## LightBudget-style best few on (bright, wide, near the lens) and turns the rest off by their cull
## mask (no passes; their owners' visibility, energy and day / night logic are untouched). The lamp
## heads, halos and the baked light pools still glow, so the street reads the same from afar.

const LightBudget = preload("res://scripts/map/light_budget.gd")
const SettingsScript = preload("res://scripts/settings.gd")
const WEB_CAP := [2, 3, 4, 6] # per Settings.tier (Very Low .. High)
const NATIVE_CAP := [4, 6, 10, 16]

var main
var lights: Array[Light3D] = []
var _t := 0.0
var _excluded: Array[Node] = []
static var last_on := 0 # tests / bench


static func cap() -> int:
	if LightBudget.override >= 0:
		return LightBudget.override + 1
	var t := clampi(int(SettingsScript.tier), 0, 3)
	if int(SettingsScript.tier) > 3:
		t = clampi(int(SettingsScript.light_quality) + 1, 0, 3)
	return (WEB_CAP if LightBudget.is_web() else NATIVE_CAP)[t]


func _ready() -> void:
	name = "LightGovernor"
	for k in ["depths", "club", "subway"]:
		var n = main.get(k)
		if n is Node:
			_excluded.append(n)
	var manor = main.find_child("BelleRive", true, false)
	if manor != null:
		_excluded.append(manor)
	for l in main.find_children("*", "Light3D", true, false):
		_consider(l)
	get_tree().node_added.connect(_on_added)


func _on_added(n: Node) -> void:
	if n is Light3D:
		_consider.call_deferred(n)


func _consider(l) -> void:
	if not is_instance_valid(l) or l is DirectionalLight3D or not l.is_inside_tree() or l in lights:
		return
	if l.light_cull_mask != 0xFFFFFFFF and not l.has_meta("lb_mask"):
		return # a light for one layer (Sol's rim and fill): not the world's
	if not main.is_ancestor_of(l):
		return
	var p: Node = l.get_parent()
	while p != null and p != main:
		if p in _excluded or p is CharacterBody3D or p.name == "VfxKit" or p.name == "Fx" or p.name == "PrewarmHolder":
			return # interiors (their own budget), bodies (the boss's aura), the hit flashes
		p = p.get_parent()
	lights.append(l)


func _process(delta: float) -> void:
	_t -= delta
	if _t > 0.0:
		return
	_t = 0.25
	var cam := get_viewport().get_camera_3d()
	if cam == null:
		return
	var entries: Array = []
	for i in range(lights.size() - 1, -1, -1):
		var l := lights[i]
		if not is_instance_valid(l) or not l.is_inside_tree():
			lights.remove_at(i)
			continue
		entries.append([l, l.light_energy if l.light_energy > 0.0 else 1.0, 1.0])
	last_on = LightBudget.pick(entries, cam.global_position, cap())
