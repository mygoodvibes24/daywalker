extends RefCounted
## Round-4 fix checks (QA round 3) run on the free-roam main from tests/smoke_test.gd: the Coat
## fits a phone-sized viewport with its close buttons on screen, the touch controls stay off
## unless asked for, the key hints name the Weapon Art.

var tree: SceneTree
var main
var check: Callable


func _ok(name: String, cond: bool) -> bool:
	return check.call(name, cond)


func _inside(c: Control, vp: Rect2) -> bool:
	var r := c.get_global_rect()
	return c.is_visible_in_tree() and vp.encloses(r)


func run(t: SceneTree, m, chk: Callable) -> bool:
	tree = t
	main = m
	check = chk
	var ok := true
	var root := tree.root
	# QA3 #1: a phone-landscape canvas (1288x537 logical): the Coat runs inside a SubViewport that size
	var inv = main.inventory_ui
	var home: Node = inv.get_parent()
	var sv := SubViewport.new()
	sv.size = Vector2i(1288, 537)
	sv.disable_3d = true
	root.add_child(sv)
	inv.reparent(sv, false)
	await tree.process_frame
	inv.open()
	for i in 4:
		await tree.process_frame
	var vp: Rect2 = inv.btn_x.get_viewport_rect()
	var close_btn: Button = null
	for b in inv.find_children("*", "Button", true, false):
		if (b as Button).text == "Close":
			close_btn = b
	ok = _ok("QA3 #1: on a %dx%d canvas the Coat fits (scale %.2f) with X and Close on screen" % [vp.size.x, vp.size.y, inv.panel.scale.x],
		vp.size == Vector2(1288, 537) and inv.panel.scale.x < 1.0 and _inside(inv.btn_x, vp) and close_btn != null and _inside(close_btn, vp) and _inside(inv.panel, vp.grow(1.0))) and ok
	inv.btn_x.pressed.emit()
	await tree.process_frame
	ok = _ok("QA3 #1: the corner X closes the Coat and unpauses", not inv.is_open() and not tree.paused) and ok
	inv.open()
	await tree.process_frame
	var ev := InputEventMouseButton.new()
	ev.button_index = MOUSE_BUTTON_LEFT
	ev.pressed = true
	inv.root.get_child(0).gui_input.emit(ev) # the dim backdrop outside the panel
	await tree.process_frame
	await tree.process_frame
	ok = _ok("QA3 #1: a tap outside the panel closes the Coat", not inv.is_open() and not tree.paused) and ok
	inv.reparent(home, false)
	sv.queue_free()
	await tree.process_frame
	# owner: no on-screen touch controls unless asked for (?touch / --touch / hidden toggle)
	var touch = root.get_node_or_null("Touch")
	ok = _ok("touch controls are off by default (enabled %s)" % (touch.enabled if touch != null else "n/a"),
		touch != null and not touch.enabled and not touch.pad.visible) and ok
	# QA3 #13: the key-hint strip names the Weapon Art
	var hud = main.hud
	ok = _ok("QA3 #13: the key hints mention V for the Weapon Art", String(hud.KEYS_HELP).contains("[V]")) and ok
	return ok
