extends SceneTree
## PERF (fight smoothness 3): the repeatable street-fight benchmark. A scripted night fight in the
## city: six enemies round Sol (vampires and the Pack), Sol swinging every 0.35 s and kicking now and
## then, a stagger + kill every 2.5 s, a bite every other kill, reinforcements walking in as the
## crowd thins (the mid-fight spawns), a field boss that wakes, stages its entrance and fights, and a
## boss telegraph + explosion every 5 s from then on. Deterministic: fixed seed, fixed 60 fps clock,
## every event on a frame number.
##
##   godot --headless --fixed-fps 60 -s res://tests/fight_bench.gd -- [--mobile] [--seconds=45]
##         [--worst=12] [--matscan] [--out=/path.json]
##
## Per frame it records the wall time (script + physics + navigation; headless draws nothing) and the
## script time per system (scripts/bench.gd's markers), then prints mean / p50 / p95 / p99 / worst,
## spikes per minute and the worst frames with what happened on them (events) and which system
## took the time. --mobile runs it the way the iPhone does: Mobile mode on, the phone path (nothing
## loaded up front) and its gentle warm-up (prewarm.gd PhoneWarm) before the fight.
## --matscan also lists every shader (prewarm.gd shader_key, skinned / MultiMesh / overlay) a fight
## draws that wasn't in the scene when it began (a first-use compile on a phone).
## tests/fight_checks.gd runs a short version of it inside the smoke test. The fight itself is in
## tests/fight_bench_core.gd.

func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	var mobile := "--mobile" in args
	var seconds := 45.0
	var n_worst := 12
	var out_path := ""
	for a in args:
		if a.begins_with("--seconds="):
			seconds = float(a.substr(10))
		elif a.begins_with("--worst="):
			n_worst = int(a.substr(8))
		elif a.begins_with("--out="):
			out_path = a.substr(6)
	var r: Dictionary = await load("res://tests/fight_bench_core.gd").new().run(self, mobile, seconds, "--matscan" in args, null, "--split" in args, "--census" in args)
	load("res://tests/fight_bench_core.gd").print_report(r, n_worst)
	if out_path != "":
		var fa := FileAccess.open(out_path, FileAccess.WRITE)
		fa.store_string(JSON.stringify(r, "  "))
	quit(0)


