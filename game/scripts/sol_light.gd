extends RefCounted
## Sol's character fill (QA3 #10, QA4 #6): one place for how the camera-side fill sits.
##
## The fill used to ride the camera, so its light on Sol swung with the camera's distance (an
## omni light falls off with distance): black when the arm was long and backlit, bleached when a
## tight room pulled the camera in to a metre. Now it is put, every frame, a fixed FILL_DIST from
## Sol's chest along the line to the camera (lifted a little, off to one side), so he gets the
## same fill whatever the camera does. atmosphere.gd (the city and the crypt) and lair_hub.gd (the
## lair) both use it; the light's cull mask keeps it on Sol alone (atmosphere.gd SOL_LIGHT_LAYER).

const FILL_DIST := 2.4
const LIFT := 0.85 # Group M: higher and further round to the side, a soft key with some modelling,
const SIDE := 0.85 # not a flat light from the lens (the torch look)
const CHEST := 1.25


## Move `light` to the camera side of `player` (a Node3D at Sol's feet), seen from `cam`.
static func place(light: Node3D, player: Node3D, cam: Camera3D) -> void:
	if light == null or player == null or cam == null or not light.is_inside_tree() or not player.is_inside_tree():
		return
	var chest := player.global_position + Vector3(0, CHEST, 0)
	var to_cam := cam.global_position - chest
	to_cam.y = maxf(to_cam.y, 0.0)
	if to_cam.length_squared() < 0.0001:
		to_cam = Vector3(0, 0, 1)
	var dir := to_cam.normalized()
	var side := dir.cross(Vector3.UP)
	side = side.normalized() if side.length_squared() > 0.0001 else Vector3.RIGHT
	light.global_position = chest + dir * FILL_DIST + Vector3(0, LIFT, 0) + side * SIDE


## 0 when the light falls on Sol's camera side, 1 when the camera looks straight into the light
## (the sun or moon behind him): how much the fill must stand in for the missing key.
static func backlit(light_dir: Vector3, cam: Camera3D) -> float:
	if cam == null:
		return 0.0
	var f := -cam.global_transform.basis.z
	f.y = 0.0
	var l := light_dir
	l.y = 0.0
	if f.length_squared() < 0.0001 or l.length_squared() < 0.0001:
		return 0.0
	return clampf(-f.normalized().dot(l.normalized()), 0.0, 1.0)
