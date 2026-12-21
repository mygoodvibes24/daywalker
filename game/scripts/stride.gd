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
##  - Between: the model drawn between physics ticks. Pace: the ground a body really covers.
##    Feet: which foot bears weight, and its pin to the street.
##    (BOSS STRIDE: these three were enemy.gd's own; bosses/boss_base.gd shares them.)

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


## MOBILE MODE / ENEMY STRIDE: a body drawn between physics ticks (30 Hz on a phone; at 60 Hz too:
## frames and ticks drift apart on a 60 / 120 Hz screen, and a frame with no tick, or two, stepped the
## body while the clip ran smoothly on). The model is offset back toward the last tick's spot by the
## share of the tick still to come; the physics body itself never moves for it.
class Between:
	static var _fixed_fps: bool = "--fixed-fps" in OS.get_cmdline_args()
	var on := false
	var _tick := -1
	var _seen := -1
	var _prev := Vector3.ZERO # where the body was when this tick began
	var _cur := Vector3.ZERO # where the tick left it
	var _yaw_prev := 0.0 # its facing too (a turn in 30 Hz steps swung the planted foot round in jumps)
	var _yaw_cur := 0.0
	var _t := 0.0 # game time since the tick (its own clock: the engine's fraction reads 0 under --fixed-fps)

	## The start of a physics tick, before the body moves.
	func tick(pos: Vector3, yaw: float) -> void:
		on = true
		_prev = pos
		_yaw_prev = yaw
		_tick = Engine.get_physics_frames()
		_t = 0.0

	## The body was put somewhere (a blink): draw it there, not on its way there.
	func cut(pos: Vector3, yaw: float) -> void:
		_prev = pos
		_yaw_prev = yaw

	## No drawing between ticks from here on: the model back on its body.
	func off(model: Node3D) -> void:
		if on:
			on = false
			if model != null:
				model.position = Vector3.ZERO
				model.rotation.y = 0.0

	## Each frame: `model` (a child of `visual`, itself on `body`) where the body was a share of the way
	## through the last tick. A jump longer than `snap` m is not drawn through; nor is anything not `live`.
	func draw(body: Node3D, visual: Node3D, model: Node3D, snap: float, live: bool) -> void:
		if model == null or visual == null:
			return
		if _seen != _tick:
			_seen = _tick
			_cur = body.global_position
			_yaw_cur = visual.rotation.y
		_t += body.get_process_delta_time()
		var d := _cur - _prev
		var offs := Vector3.ZERO
		if d.length() < snap and live:
			# the engine's own fraction of a tick (as Sol's, player.gd): the time since the tick was RUN ran
			# the body's drawn speed unevenly through each tick (it is ahead of the frame), which the planted
			# feet read as a shuffle; under --fixed-fps that fraction reads 0, so the clock there
			var f := clampf(_t / maxf(body.get_physics_process_delta_time(), 0.001), 0.0, 1.0) if _fixed_fps \
					else clampf(Engine.get_physics_interpolation_fraction(), 0.0, 1.0)
			offs = -d * (1.0 - f)
			var dy := wrapf(_yaw_cur - _yaw_prev, -PI, PI)
			model.rotation.y = -dy * (1.0 - f) if absf(dy) < 1.0 else 0.0
		else:
			model.rotation.y = 0.0
		model.position = visual.global_basis.inverse() * offs


## The ground a body really covers, for its clip's rate: a chaser pressed against a kerb, a car or
## another body does not run on the spot. (Measured from the position itself: get_real_velocity reads
## full speed while pinned on a kerb.)
class Pace:
	var moved := 0.0 # m/s over the last tick
	var nudged := Vector3.ZERO # moved by the foot locks since the last tick: not his pace (counted in, a
	# stride lock slowing him would slow the clip, which slowed him more)
	var _v := 0.0 # `moved`, smoothed
	var _last := Vector3.ZERO

	## After the body moved.
	func tick(pos: Vector3, delta: float) -> void:
		moved = Vector2(pos.x - _last.x - nudged.x, pos.z - _last.z - nudged.z).length() / maxf(delta, 0.001)
		_last = pos
		nudged = Vector3.ZERO
		_v = lerpf(_v, moved, 0.5)

	## The speed to run the clip at for a commanded `spd` (its upper bound; the smoothing's lag behind a
	## body winding up to speed is a tick's worth: the clip leads it by as much).
	func clip_speed(spd: float) -> float:
		return minf(spd, maxf(_v * 1.35, _v + 0.3)) if spd > 0.0 else 0.0


const STANCE_H := 0.07 # m over the learnt floor: a foot this low bears weight...
const STANCE_VY := 0.6 # m/s: ...unless it is coming down or lifting off faster than this
const STRIDE_FIX := 3.5 # m/s: the most the stride lock moves the body off its own speed


## The two feet of a rig: which one bears weight, and where it stands on the street. (Heights in the
## rig's own metres, whatever the model's scale.)
class Feet:
	var skel: Skeleton3D
	var bones: Array[int] = []
	var floor_y: Array[float] = [] # each foot's grounded ankle height, learnt from the clips
	var prev: Array[Vector3] = []
	var cur: Array[Vector3] = []
	var best := 0 # the stance foot: the lower one (over its learnt floor)...
	var h := 0.0 # ...its height over it...
	var vy := 0.0 # ...and how fast it is lifting or coming down
	var pin := Vector3.ZERO # where the planted foot stands on the street
	var pin_foot := -1

	func setup(sk: Skeleton3D) -> void:
		skel = sk
		bones.clear()
		prev.clear()
		floor_y.clear()
		pin_foot = -1
		for b in ["LeftFoot", "RightFoot"]:
			var i := sk.find_bone(b)
			if i >= 0:
				bones.append(i)
				prev.append(sk.get_bone_global_pose(i).origin)
				floor_y.append(INF)

	## Reads the pose just played, `dt` s after the last one. False: the rig has no two feet.
	func read(dt: float) -> bool:
		if bones.size() < 2:
			return false
		cur.clear()
		for i in 2:
			var p := skel.get_bone_global_pose(bones[i]).origin
			cur.append(p)
			floor_y[i] = minf(floor_y[i] + 0.03 * dt, p.y) # (creeps up to re-learn)
		best = 0 if cur[0].y - floor_y[0] <= cur[1].y - floor_y[1] else 1
		h = cur[best].y - floor_y[best]
		vy = absf(cur[best].y - prev[best].y) / maxf(dt, 0.0001)
		return true

	## Done with this pose.
	func done() -> void:
		for i in 2:
			prev[i] = cur[i]

	## A run's foot is down and bearing weight.
	func planted() -> bool:
		return h < STANCE_H and vy < STANCE_VY

	func release() -> void:
		pin_foot = -1

	## Pins the stance foot where it landed: the nudge (at most `most` m, through `clamp_by`) that puts
	## the body back over it. The caller moves the body by it.
	func hold(most: float, clamp_by := Callable()) -> Vector3:
		var w := skel.global_transform * cur[best]
		var c := Vector3.ZERO
		if best == pin_foot:
			c = pin - w
			c.y = 0.0
			c = c.limit_length(most)
			if clamp_by.is_valid():
				c = clamp_by.call(c)
			w += c
		pin_foot = best
		pin = w
		return c


## `w` (a nudge of a body at `from`) cut so it carries it no closer to `to` than `gap` m.
static func gap_clamp(w: Vector3, from: Vector3, to: Vector3, gap: float) -> Vector3:
	var ts := to - from
	ts.y = 0.0
	var d := ts.length()
	if d < 0.01:
		return w
	ts /= d
	var into := w.dot(ts)
	var room := maxf(d - gap, 0.0)
	if into > room:
		w -= ts * (into - room)
	return w
