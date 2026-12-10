extends "res://scripts/hunt/bosses/field_boss.gd"
## A night boss from the pool: CASSIUS VANE, LUCIEN'S BLOOD KNIGHT. The Count's own champion,
## sent to drag Sol in. A field Blood Knight promoted: heavier plate, a longer reach, a
## crossing dash, a ground-splitting slam, and below half a ring of blood bolts.
## Round 5 (Group K): his own greatsword, worn at the hip and drawn in his staged entrance; a
## GUARD STANCE (boss_base._start_guard): he plants, raises the blade with a cold steel rim on his
## plate, turns any cut aside and ripostes at once; a kick breaks the guard and leaves him reeling.
## And a DELAYED overhead: the blade hangs at the top of its arc before it falls.

var blade: Node3D
var _hand_mount: Node3D
var _hip_mount: Node3D
var drawn := true


func _build() -> void:
	is_field_boss = false
	kind = 0
	transformed = false
	aura_color = Color(0.95, 0.15, 0.55)
	base_overlay = Color(0.06, 0.05, 0.08, 0.38) # blackened plate, but the body still reads at night
	vein_color = Color(1.0, 0.1, 0.5)
	vein_amount = 0.6
	vein_scale = 7.0
	body_radius = 0.75
	body_height = 3.1
	speed = 6.0
	keep_dist = 2.8
	light_rest = 0.2 # his pink light was the magenta floor disc (critic R4 V3)
	voice = "cassius"
	var r := add_rig("vampire", 1.55, null, Color(1.0, 0.1, 0.45))
	add_plate_spikes(r)
	var plate := U.mat(Color(0.05, 0.05, 0.07), 0.35, 0.8)
	add_spikes(bone_mount(r, "Head"), 3, 0.22, Vector3(0, 1.0, -0.3), 1.2, plate, 0.035) # a crowned helm
	_build_blade(r)


## A blackened greatsword with a blood-red fuller. Model metres: the rig is scaled 1.55.
func _build_blade(r: Dictionary) -> void:
	_hand_mount = bone_mount(r, "RightHand")
	_hip_mount = bone_mount(r, "Hips")
	if _hand_mount == null:
		return
	blade = Node3D.new()
	blade.name = "KnightBlade"
	var steel := U.mat(Color(0.09, 0.09, 0.1), 0.28, 0.9)
	var fuller := StandardMaterial3D.new()
	fuller.albedo_color = Color(0.25, 0.01, 0.02)
	fuller.emission_enabled = true
	fuller.emission = Color(0.7, 0.02, 0.05)
	fuller.emission_energy_multiplier = 0.6
	var leather := U.mat(Color(0.06, 0.03, 0.025), 0.9)
	var gold := U.mat(Color(0.35, 0.26, 0.12), 0.35, 0.9)
	U.part(blade, U.box(Vector3(0.05, 0.012, 0.95)), steel, Vector3(0, 0, 0.62))
	U.part(blade, U.box(Vector3(0.012, 0.014, 0.8)), fuller, Vector3(0, 0, 0.58))
	U.part(blade, U.box(Vector3(0.24, 0.03, 0.03)), gold, Vector3(0, 0, 0.13)) # the cross-guard
	U.part(blade, U.box(Vector3(0.03, 0.03, 0.2)), leather, Vector3(0, 0, 0.02)) # the grip
	U.part(blade, U.sphere(0.03), gold, Vector3(0, 0, -0.09)) # the pommel
	_hand_mount.add_child(blade)
	_seat(true)


## In the fist (the blade along the forearm's line, pointing forward) or at the left hip.
func _seat(in_hand: bool) -> void:
	if blade == null:
		return
	var want: Node3D = _hand_mount if in_hand or _hip_mount == null else _hip_mount
	if blade.get_parent() != want:
		blade.get_parent().remove_child(blade)
		want.add_child(blade)
	if want == _hand_mount:
		blade.position = Vector3(0, 0.06, 0.02)
		blade.rotation = Vector3(-PI * 0.5, 0, 0) # down the fingers, edge out
	else:
		blade.position = Vector3(-0.2, -0.02, 0.05)
		blade.rotation = Vector3(PI * 0.62, 0.15, 0) # hanging back off the left hip
	drawn = want == _hand_mount


## boss_entrance.gd: the blade starts at his hip...
func sheathe_blade() -> void:
	_seat(false)


## ...and comes out in his fist, catching the light.
func draw_blade() -> void:
	if drawn:
		return
	_seat(true)
	if blade != null:
		HFx.glint(blade, Vector3(0, 0, 0.9), Color(1.0, 0.85, 0.75), 0.4, 0.3)


## He draws his blade (boss_entrance.gd).
func entrance_style() -> String:
	return "draw"


func entrance_height() -> float:
	return 3.0


func _choose_attack(dist: float) -> Dictionary:
	var r := randf()
	if enraged and r < 0.2:
		return {"type": "bolts", "windup": 0.7, "count": 10, "ring": true, "dmg": 12.0, "bolt_speed": 12.0, "recover": 0.6, "cd": 1.0}
	if dist < 5.5 and r > 0.78:
		# the GUARD: cut into it and he turns the blade and ripostes; kick it to break it
		return {"type": "guard", "dur": 1.9 if not enraged else 1.5, "cd": 0.6,
			"riposte": {"type": "swipe", "windup": 0.34, "range": 3.9, "arc": 0.0, "dmg": 24.0, "recover": 0.8, "cd": 1.0}}
	if dist < 4.5 and r > 0.62:
		# the DELAYED overhead: the greatsword hangs at the top of its arc, then falls
		return {"type": "swipe", "windup": 0.65, "delay": 0.65, "range": 3.8, "arc": 0.1, "dmg": 26.0, "recover": 0.8, "cd": 1.1}
	if dist > 7.0 or r < 0.3:
		return {"type": "dash", "windup": 0.65, "length": 14.0, "dmg": 20.0, "speed": 26.0, "recover": 0.7, "cd": 1.3,
			"chain": [{"type": "dash", "windup": 0.5, "length": 12.0, "dmg": 18.0, "speed": 26.0, "recover": 0.7}] if enraged else []}
	if r < 0.5:
		return {"type": "slam", "windup": 0.8, "self": true, "radius": 4.6, "dmg": 28.0, "recover": 0.9, "cd": 1.3}
	return {"type": "swipe", "windup": 0.55, "range": 3.6, "arc": 0.1, "dmg": 20.0, "recover": 0.55, "cd": 1.0,
		"chain": [{"type": "swipe", "windup": 0.4, "range": 3.6, "arc": 0.1, "dmg": 18.0, "recover": 0.6}]}


func _on_half() -> void:
	speed = 7.5
	windup_mult = 0.8
	base_overlay = Color(0.4, 0.0, 0.12, 0.5)
	aura.material_override = HFx.aura_mat(Color(1.0, 0.1, 0.5), 1.8)
	if director != null:
		director.boss_phase_text(self, "\"The Count wants you breathing. He never said whole.\"")
