extends CanvasLayer
## PHONE PERF READOUT (testing only). A small corner readout of what a frame costs, so a phone test
## can report real numbers: open the web build with `?perf=1` in the URL (desktop runs: the user arg
## `--perf=1`). Never shown otherwise, and never in Steam builds (feature "steam").
## Line 1: FPS, mean / worst frame ms over the last second, game speed (100 % = real time; less is the
##         slow motion a frame rate under the physics catch-up cap gives), physics Hz.
## Line 2: draw calls, primitives (k), objects, 3D render size, canvas size, Mobile mode on/off.
## Line 3: script ms per frame (process / physics), the rest is drawing and waiting on the GPU.
## Every 5 s it also prints one summary line to the console (the browser's dev console on the web):
##   PERF: fps 24.1 ms 41.5 worst 88.0 speed 100% phys 30Hz x1.4/f draws 120 prims 95k ...

const SUMMARY_EVERY := 5.0

var _label: Label
var _t := 0.0 # time into the 1 s window
var _n := 0
var _sum_ms := 0.0
var _worst := 0.0
var _ticks0 := 0
var _usec0 := 0
var _last_usec := 0
# the 5 s console summary
var _s_t := 0.0
var _s_n := 0
var _s_sum := 0.0
var _s_worst := 0.0
var _s_over50 := 0
var _s_ticks0 := 0
var _s_usec0 := 0
var _s_draws := 0.0
var _s_prims := 0.0
var _s_proc := 0.0
var _s_phys := 0.0


## `?perf=1` (web) / `--perf=1` (a desktop run's user args), never in Steam builds.
static func wanted(url_value: String) -> bool:
	return not OS.has_feature("steam") and url_value in ["1", "on", "true"]


func _ready() -> void:
	layer = 121
	name = "PerfReadout"
	process_mode = Node.PROCESS_MODE_ALWAYS
	_label = Label.new()
	_label.position = Vector2(6, 2)
	_label.add_theme_font_size_override("font_size", 11)
	_label.add_theme_color_override("font_color", Color(0.75, 0.95, 0.75, 0.85))
	_label.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.8))
	_label.add_theme_constant_override("outline_size", 3)
	_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_label)
	_usec0 = Time.get_ticks_usec()
	_last_usec = _usec0
	_s_usec0 = _usec0
	_ticks0 = Engine.get_physics_frames()
	_s_ticks0 = _ticks0
	print("PERF: readout on (?perf=1). Summary every %d s." % int(SUMMARY_EVERY))


func _process(_d: float) -> void:
	var now := Time.get_ticks_usec()
	var ms := (now - _last_usec) / 1000.0
	_last_usec = now
	_n += 1
	_sum_ms += ms
	_worst = maxf(_worst, ms)
	_s_n += 1
	_s_sum += ms
	_s_worst = maxf(_s_worst, ms)
	if ms > 50.0:
		_s_over50 += 1
	_s_draws += RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME)
	_s_prims += RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME)
	_s_proc += Performance.get_monitor(Performance.TIME_PROCESS) * 1000.0
	_s_phys += Performance.get_monitor(Performance.TIME_PHYSICS_PROCESS) * 1000.0
	var real := (now - _usec0) / 1e6
	if real >= 1.0:
		var hz := float(Engine.physics_ticks_per_second)
		var ticks := Engine.get_physics_frames() - _ticks0
		var speed := ticks / (hz * real) * 100.0
		var vp := get_viewport()
		var win := vp.get_visible_rect().size
		var real_px := Vector2(DisplayServer.window_get_size()) if DisplayServer.get_name() != "headless" else win
		var s3 := real_px * vp.scaling_3d_scale
		var mob: bool = load("res://scripts/mobile_mode.gd").on()
		_label.text = "%d fps  %.1f ms (worst %.0f)  speed %d%%  phys %dHz\n%d draws  %dk prims  %d obj  3D %dx%d of %dx%d  %s\nscript %.1f + phys %.1f ms" % [
			roundi(_n / real), _sum_ms / maxf(_n, 1), _worst, roundi(minf(speed, 100.0)), int(hz),
			RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME),
			RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME) / 1000,
			RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_OBJECTS_IN_FRAME),
			int(s3.x), int(s3.y), int(real_px.x), int(real_px.y), "mobile" if mob else "full",
			Performance.get_monitor(Performance.TIME_PROCESS) * 1000.0, Performance.get_monitor(Performance.TIME_PHYSICS_PROCESS) * 1000.0]
		_n = 0
		_sum_ms = 0.0
		_worst = 0.0
		_usec0 = now
		_ticks0 = Engine.get_physics_frames()
	var sreal := (now - _s_usec0) / 1e6
	if sreal >= SUMMARY_EVERY and _s_n > 0:
		var hz2 := float(Engine.physics_ticks_per_second)
		var ticks2 := Engine.get_physics_frames() - _s_ticks0
		print(summary_line(_s_n / sreal, _s_sum / _s_n, _s_worst, ticks2 / (hz2 * sreal) * 100.0, int(hz2), float(ticks2) / _s_n,
			_s_draws / _s_n, _s_prims / _s_n, _s_proc / _s_n, _s_phys / _s_n, _s_over50, get_viewport().scaling_3d_scale))
		_s_n = 0
		_s_sum = 0.0
		_s_worst = 0.0
		_s_over50 = 0
		_s_draws = 0.0
		_s_prims = 0.0
		_s_proc = 0.0
		_s_phys = 0.0
		_s_usec0 = now
		_s_ticks0 = Engine.get_physics_frames()


static func summary_line(fps: float, ms: float, worst: float, speed: float, hz: int, steps: float, draws: float, prims: float, proc: float, phys: float, over50: int, scale3d: float) -> String:
	return "PERF: fps %.1f ms %.1f worst %.0f speed %d%% phys %dHz x%.1f/f draws %d prims %dk script %.1f phys %.1f >50ms %d scale %.2f" % [
		fps, ms, worst, roundi(minf(speed, 100.0)), hz, steps, roundi(draws), roundi(prims / 1000.0), proc, phys, over50, scale3d]
