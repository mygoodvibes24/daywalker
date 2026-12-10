extends Node
## STORY: the lair reacts to the campaign (docs/CAMPAIGN_TREATMENT.md §5-6). Added by lair_hub.gd.
##   * the HOMECOMING: the first time Sol walks in after winning an act, a short staged scene at the
##     bench with Nia (Act I: the ampoule, "Lot seven... Signed out by a Dr. Lacombe"), skippable
##     (Esc / Enter / Space / pad A / B / Start), then the hub as usual.
##   * the EVIDENCE: from Act II on, the Lot 7 ampoule lies on the bench under the work lamp.
## Plays only in a real game (hunt_story.story_on()); tests force it.

const Cutscene = preload("res://scripts/cutscene/cutscene.gd")
const Campaign = preload("res://scripts/story/campaign.gd")
const LairSet = preload("res://scripts/menu/lair_set.gd")

var hub
var cs: Cutscene
var played := false # tests
var done := false
var ampoule: Node3D


func setup(hub_) -> void:
	hub = hub_
	var a := Campaign.act()
	if a >= 2 or Campaign.flag("act_1_won"):
		_place_ampoule()


## Call once the hub is up: plays the waiting homecoming, if any. Returns true if it started.
func maybe_play() -> bool:
	var story_on: bool = load("res://scripts/hunt/hunt_story.gd").story_on()
	if not story_on or Campaign.pending_homecoming() != 1:
		return false
	Campaign.pending_homecoming(true)
	_play_act1()
	return true


func _place_ampoule() -> void:
	ampoule = Node3D.new()
	ampoule.name = "StoryAmpoule"
	hub.add_child(ampoule)
	var glass := MeshInstance3D.new()
	var cm := CylinderMesh.new()
	cm.top_radius = 0.011
	cm.bottom_radius = 0.011
	cm.height = 0.075
	glass.mesh = cm
	var m := StandardMaterial3D.new()
	m.albedo_color = Color(0.35, 0.0, 0.03)
	m.emission_enabled = true
	m.emission = Color(0.6, 0.03, 0.05)
	m.emission_energy_multiplier = 0.8
	m.roughness = 0.1
	glass.material_override = m
	ampoule.add_child(glass)
	ampoule.position = LairSet.BENCH_POS + Vector3(0.75, LairSet.BENCH_TOP - 0.12 + 0.012, 0.12)
	ampoule.rotation = Vector3(0, 0.4, PI * 0.5)


func _play_act1() -> void:
	played = true
	var p = hub.player
	p.set_physics_process(false)
	p.velocity = Vector3.ZERO
	hub.hud.set_walking(false)
	if ampoule == null:
		_place_ampoule()
	cs = Cutscene.new()
	cs.name = "HomecomingCutscene"
	add_child(cs)
	cs.dof = hub.set_ != null and bool(hub.set_.get("cinematic"))
	var nia := LairSet.NIA_POS + Vector3(0, 1.58, 0)
	var amp := ampoule.global_position
	var sol := func(): return p.global_position + Vector3(0, 1.62, 0)
	# 1  the ampoule under the lamp, Nia's hand-height, a slow push
	cs.shot(0.0, 3.6, [amp + Vector3(-0.55, 0.28, 0.5), amp, 30.0], [amp + Vector3(-0.42, 0.22, 0.38), amp, 26.0])
	cs.at(0.4, func(): _say("story_home_nia_1"))
	# 2  Nia, over the bench, looking at it, then at him
	cs.shot(3.6, 7.2, [nia + Vector3(-1.2, -0.05, 1.0), nia, 32.0], [nia + Vector3(-1.05, -0.04, 0.9), nia, 29.0])
	cs.at(4.4, func(): _say("story_home_sol_1"))
	cs.at(5.8, func(): _say("story_home_nia_2"))
	# 3  Sol; she doesn't look at him
	cs.shot(7.2, 10.6, [p.global_position + Vector3(0.9, 1.55, -0.9), sol, 34.0], [p.global_position + Vector3(0.8, 1.58, -0.8), sol, 31.0])
	cs.at(8.0, func(): _say("story_home_nia_3"))
	cs.length = 10.6
	cs.finished.connect(func(_skipped: bool):
		var d = get_node_or_null("/root/Dialogue")
		if d != null and _skipped:
			d.stop_all()
		cs.release()
		p.set_physics_process(true)
		hub.hud.set_walking(true)
		done = true)
	cs.play()


func _say(id: String) -> void:
	var d = get_node_or_null("/root/Dialogue")
	if d != null and d.has_line(id):
		d.stop_all()
		d.play(id)
