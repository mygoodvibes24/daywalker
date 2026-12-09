extends RefCounted
## PERF (lag round): the real-light budget for the interiors (the Undercroft, Belle Rive, Sanguine and
## its den, the Vesper Line).
##
## On GL Compatibility (the web build) every omni / spot light that touches an object draws that
## object once more (an additive pass per light, up to rendering/limits/opengl/max_lights_per_object),
## and the "draw calls" monitor doesn't count those passes. The interiors had 7-12 real lights each
## over a few big merged meshes: 260-530 object x light passes on screen, and the frame time with the
## lights on was 1.4-2.3x the frame with them off (tests/light_probe.gd). The rooms' look is carried
## by their baked vertex light (candles, lamps, moon pools) and emissive cards; the real lights only
## add the moving, flickering highlights, so a few of them are enough.
##
## Each space keeps a list of its lights and calls pick() a few times a second: the `cap()` lights
## that matter most from where the camera is (bright, wide, near; the ones already on get a bonus
## so they don't flip-flop) stay on, the rest are switched off.
##
## "Off" is light_cull_mask = 0, not visible = false: a light that lights no layer gets no passes on
## GL Compatibility (measured: 8 lights over 21 objects 57 ms -> 17 ms in software GL, the same as
## hiding them; energy 0 saves nothing), and the owners' own visibility logic (day / night, tiers,
## the strobe) stays theirs.

const WEB_CAP := [1, 2, 3, 5] # per Settings.tier: Very Low, Low, Medium (the web desktop default), High
const NATIVE_CAP := [2, 3, 6, 12]
const SettingsScript = preload("res://scripts/settings.gd")

static var override := -1 # tests: force a cap


static func is_web() -> bool:
	return OS.has_feature("web") or preload("res://scripts/atmosphere.gd").detect_tier() == "web"


## The most real lights an interior may have on at once at the current tier.
static func cap() -> int:
	if override >= 0:
		return override
	var t := clampi(int(SettingsScript.tier), 0, 3)
	if int(SettingsScript.tier) > 3: # Custom: follow the light quality setting
		t = clampi(int(SettingsScript.light_quality) + 1, 0, 3)
	return (WEB_CAP if is_web() else NATIVE_CAP)[t]


## entries: Array of [Light3D, base_energy(float), weight(float, optional)]. Lights whose parent is
## hidden don't count. `allowed` (optional Callable(Light3D) -> bool) can rule some out first.
static func pick(entries: Array, cam_pos: Vector3, n := -1, allowed := Callable()) -> int:
	if n < 0:
		n = cap()
	var scored: Array = []
	for e in entries:
		var l: Light3D = e[0]
		if not is_instance_valid(l):
			continue
		if not l.is_visible_in_tree():
			continue
		if allowed.is_valid() and not allowed.call(l):
			set_on(l, false)
			continue
		var r: float = l.omni_range if l is OmniLight3D else (l as SpotLight3D).spot_range
		var d2 := cam_pos.distance_squared_to(l.global_position)
		var w: float = float(e[2]) if e.size() > 2 else 1.0
		var s := w * maxf(float(e[1]), 0.3) * r * r / (r * r * 0.25 + d2)
		if l.light_cull_mask != 0:
			s *= 1.35 # hysteresis
		scored.append([s, l])
	scored.sort_custom(func(a, b): return a[0] > b[0])
	var on := 0
	for i in scored.size():
		var want: bool = i < n
		var l: Light3D = scored[i][1]
		set_on(l, want)
		if want:
			on += 1
	return on


## Switch a light's passes on / off without touching its visibility (its own cull mask comes back).
static func set_on(l: Light3D, on: bool) -> void:
	if not l.has_meta("lb_mask"):
		l.set_meta("lb_mask", l.light_cull_mask if l.light_cull_mask != 0 else 0xFFFFFFFF)
	var m: int = int(l.get_meta("lb_mask")) if on else 0
	if l.light_cull_mask != m:
		l.light_cull_mask = m


static func is_on(l: Light3D) -> bool:
	return is_instance_valid(l) and l.is_visible_in_tree() and l.light_cull_mask != 0


## How many of these lights are on and showing (for the tests).
static func count_on(entries: Array) -> int:
	var c := 0
	for e in entries:
		var l = e[0] if e is Array else e
		if is_on(l):
			c += 1
	return c
