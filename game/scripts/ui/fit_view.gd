extends Node
## Keeps its parent Control inside the viewport: scales it down (never up) about its centre
## whenever the panel is bigger than the screen, e.g. the 1288x537 logical phone landscape
## or a 915x412 one (QA3 #1: the Coat's Close row was below a phone's screen).
## Add with `FitView.attach(panel)`. Works while the tree is paused.

const MARGIN := 0.96

var margin := MARGIN


static func attach(c: Control, m := MARGIN) -> Node:
	var f = load("res://scripts/ui/fit_view.gd").new()
	f.name = "FitView"
	f.margin = m
	c.add_child(f)
	return f


## The scale that fits a control of size `sz` in `vs` (<= 1).
static func fit_scale(sz: Vector2, vs: Vector2, m := MARGIN) -> float:
	return minf(1.0, minf(vs.x * m / maxf(sz.x, 1.0), vs.y * m / maxf(sz.y, 1.0)))


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	process_priority = 100 # after the panel's own layout this frame


func _process(_delta: float) -> void:
	var c := get_parent() as Control
	if c == null or not c.is_visible_in_tree():
		return
	apply(c, margin)


static func apply(c: Control, m := MARGIN) -> void:
	var sz := c.size
	var ms := c.get_combined_minimum_size()
	sz = Vector2(maxf(sz.x, ms.x), maxf(sz.y, ms.y))
	var cc := c.get_parent() as CenterContainer
	if cc != null and cc.grow_vertical != Control.GROW_DIRECTION_BOTH:
		# a full-rect CenterContainer smaller than its child grows right and down from the corner;
		# grow both ways so the (scaled) panel stays centred on the screen
		cc.grow_horizontal = Control.GROW_DIRECTION_BOTH
		cc.grow_vertical = Control.GROW_DIRECTION_BOTH
	var k := fit_scale(sz, c.get_viewport_rect().size, m)
	c.pivot_offset = sz * 0.5
	if not is_equal_approx(c.scale.x, k):
		c.scale = Vector2(k, k)
