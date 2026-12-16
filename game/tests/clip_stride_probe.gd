extends SceneTree
## Probe: how far each clip's planted foot travels backward in the model's own space (the ground
## speed the clip was made for, or the step a sword move takes). Prints, per clip, the stride speed
## (m/s at 1x) and the cumulative planted-foot travel over time (the step profile).
##   godot --headless -s res://tests/clip_stride_probe.gd -- [--model=sol|vampire|werewolf|civilian] [--clips=a,b]

const PATHS := {
	"sol": "res://assets/characters/sol/sol_modular.scn",
	"vampire": "res://assets/characters/vampire/vampire_anim.scn",
	"werewolf": "res://assets/characters/werewolf/werewolf_anim.scn",
	"civilian": "res://assets/characters/civilian/civilian_anim.scn",
}


func _initialize() -> void:
	var which := "sol"
	var only: Array = []
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--model="):
			which = a.substr(8)
		elif a.begins_with("--clips="):
			only = a.substr(8).split(",")
	var m := (load(PATHS[which]) as PackedScene).instantiate() as Node3D
	root.add_child(m)
	var ap := m.get_node("AnimationPlayer") as AnimationPlayer
	var sk := (m.get_node_or_null("Skeleton3D") if m.get_node_or_null("Skeleton3D") != null else m.get_node("Skeleton")) as Skeleton3D
	ap.callback_mode_process = AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_MANUAL
	var feet := [sk.find_bone("LeftFoot"), sk.find_bone("RightFoot")]
	for clip in ap.get_animation_list():
		if not only.is_empty() and not (clip in only):
			continue
		var a := ap.get_animation(clip)
		ap.play(clip, 0.0)
		var n := int(a.length * 60.0)
		var pts := []
		for i in n + 1:
			ap.seek(minf(i / 60.0, a.length), true)
			ap.advance(0.0)
			sk.force_update_all_bone_transforms()
			var row := []
			for f in feet:
				row.append(sk.global_transform * sk.get_bone_global_pose(f).origin)
			pts.append(row)
		var lo := [INF, INF]
		for row in pts:
			for k in 2:
				lo[k] = minf(lo[k], row[k].y)
		# planted-foot travel (model-space): forward = +Z
		var travel := 0.0 # along -Z (backward) summed: the ground covered
		var side := 0.0
		var prof := []
		var planted := 0
		for i in range(1, pts.size()):
			var best := -1
			for k in 2:
				var p0: Vector3 = pts[i - 1][k]
				var p1: Vector3 = pts[i][k]
				if p0.y < lo[k] + 0.045 and p1.y < lo[k] + 0.045:
					if best < 0 or p1.y < pts[i][best].y:
						best = k
			if best >= 0:
				var d: Vector3 = pts[i][best] - pts[i - 1][best]
				travel += -d.z
				side += absf(d.x)
				planted += 1
			if i % 6 == 0:
				prof.append("%.2f:%.2f" % [i / 60.0, travel])
		var hips := sk.find_bone("Hips")
		print("CLIP %-16s len %.2f  planted %3d/%3d  fwd travel %.2f m  (%.2f m/s)  side %.2f   prof %s" % [clip, a.length, planted, n, travel, travel / maxf(planted / 60.0, 0.01), side, " ".join(prof)])
	quit()
