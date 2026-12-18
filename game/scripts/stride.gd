extends RefCounted
## ENEMY STRIDE (the owner hates sliding in fights): what the street enemies and the bosses share to
## keep their feet on the street while they run.
##
##  - fix_loop_seams: the retargeted locomotion clips (tools/build_enemy_anims.gd, build_r3_anims.gd)
##    carry their first frame twice (keys at 0 and 1/30 s identical) and end on the frame before it,
##    so every loop froze the legs for a frame, then popped the last frame straight back to the
##    first: at a 7.6 m/s sprint the planted foot skated ~25 cm a cycle. The duplicate is dropped
##    and the keys moved up a frame, so the loop runs last frame -> first over one even frame.
##  - PACE: each rig's run / sprint stance speed at 1x (the planted foot's backward speed while it
##    bears weight, after the seam fix; tests/tmp/pace_probe.gd). A clip plays at the body's ground
##    speed over this, so the stride matches the street.

## [run, sprint] m/s at 1x, per rig (model scale 1).
const PACE := {
	"vampire": [4.63, 3.75], "civilian": [4.02, 3.35], "werewolf": [5.49, 6.46],
	"marcus": [4.58, 3.77], "abomination": [7.66, 6.15],
}
## [run, sprint]: where in each clip (0..1 of its length) the left foot is mid-stance
## (tests/tmp/phase_probe.gd). A switch between them starts the new clip in step with the old: the
## vampire's sprint starts on the other foot from his run, and the 0.2 s cross-fade of the two out of
## step dragged both feet through a half stride.
const PHASE := {
	"vampire": [0.046, 0.412], "civilian": [0.094, 0.423], "werewolf": [0.048, 0.352],
	"marcus": [0.048, 0.414], "abomination": [0.04, 0.404],
}
const RATE_MIN := 0.12 # a body barely moving: the run clip all but held (the idle takes over under 0.4 m/s)
const RATE_MAX := 2.3 # past this the cadence reads as frantic (a vampire's 7.6 m/s sprint needs 2.2)


## The playback rate for `clip` ("run" / "sprint") on rig `rig` moving at `spd` m/s, its model scaled by `scale`.
static func rate(rig: String, clip: String, spd: float, scale := 1.0) -> float:
	var p: Array = PACE.get(rig, PACE.vampire)
	var pace: float = float(p[1] if clip == "sprint" else p[0]) * maxf(scale, 0.05)
	return clampf(spd / pace, RATE_MIN, RATE_MAX)


## Where to start `to` ("run" / "sprint", `to_len` s long) so it is in step with `from` at `from_pos` of `from_len` s.
static func in_step(rig: String, from: String, from_pos: float, from_len: float, to: String, to_len: float) -> float:
	var ph: Array = PHASE.get(rig, PHASE.vampire)
	var k := from_pos / maxf(from_len, 0.001) - float(ph[1 if from == "sprint" else 0]) + float(ph[1 if to == "sprint" else 0])
	return fposmod(k, 1.0) * to_len


## Once per shared AnimationLibrary (the PackedScene's clips are shared by every instance).
static func fix_loop_seams(ap: AnimationPlayer) -> void:
	if ap == null:
		return
	for lib_name in ap.get_animation_library_list():
		var lib := ap.get_animation_library(lib_name)
		if lib == null or lib.has_meta("stride_seams"):
			continue
		lib.set_meta("stride_seams", true)
		for clip in lib.get_animation_list():
			var a := lib.get_animation(clip)
			if a.loop_mode == Animation.LOOP_NONE or a.get_track_count() == 0:
				continue
			_fix_seam(a)


static func _fix_seam(a: Animation) -> bool:
	var gap := -1.0
	for t in a.get_track_count():
		var n := a.track_get_key_count(t)
		if n < 3 or a.track_get_key_time(t, 0) > 0.0001:
			return false
		var g := a.track_get_key_time(t, 1)
		if gap < 0.0:
			gap = g
		if absf(g - gap) > 0.0001 or g > 0.05:
			return false
		var v0 = a.track_get_key_value(t, 0)
		var v1 = a.track_get_key_value(t, 1)
		var same := false
		match typeof(v0):
			TYPE_QUATERNION:
				same = (v0 as Quaternion).is_equal_approx(v1) or (v0 as Quaternion).is_equal_approx(-(v1 as Quaternion))
			TYPE_VECTOR3:
				same = (v0 as Vector3).is_equal_approx(v1)
			TYPE_FLOAT:
				same = is_equal_approx(v0, v1)
			_:
				same = v0 == v1
		if not same:
			return false
	if gap <= 0.0:
		return false
	for t in a.get_track_count():
		a.track_remove_key(t, 0)
		for k in a.track_get_key_count(t):
			a.track_set_key_time(t, k, maxf(a.track_get_key_time(t, k) - gap, 0.0))
	return true
