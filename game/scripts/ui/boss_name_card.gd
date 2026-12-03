extends CanvasLayer
## The boss name card (round 5, Group K): ONE small, elegant card per boss entrance, lower left,
## above the letterbox bar. The name in the house serif, a thin gold rule that draws out, the
## epithet and title beneath in small caps. It fades in, holds, fades out and frees itself.
## Replaces the old three-at-once naming (critic R4 U5: the centre announcement, the phase line
## and the bar label all named the boss together). Kept in its own file so the HUD (Group O)
## never has to know about it; the boss bar keeps its own small label for the fight.
##
##   BossNameCard.show_card(main_or_any_node, "MARCUS CRANE, THE VELVET FANG", "Blood Dealer of the Velvet Mile")

const S = preload("res://scripts/ui/ui_style.gd")

const HOLD := 3.4 # seconds fully shown
const FADE := 0.6

## Tests: how many cards each name has shown, and the card on screen.
static var shown := {} # name -> count
static var current: Node = null

var boss_name := ""
var boss_title := ""
var t := 0.0
var _root: Control
var _rule: ColorRect
var _rule_w := 260.0


static func show_card(host: Node, name_: String, title := "") -> Node:
	if host == null or not host.is_inside_tree():
		return null
	if current != null and is_instance_valid(current):
		current.queue_free() # never two cards at once
	var c = load("res://scripts/ui/boss_name_card.gd").new()
	c.boss_name = name_
	c.boss_title = title
	host.get_tree().root.add_child(c)
	shown[name_] = int(shown.get(name_, 0)) + 1
	current = c
	return c


static func count(name_: String) -> int:
	return int(shown.get(name_, 0))


static func on_screen() -> bool:
	return current != null and is_instance_valid(current) and not current.is_queued_for_deletion()


## "MARCUS CRANE, THE VELVET FANG" -> ["Marcus Crane", "The Velvet Fang"]
static func split_name(n: String) -> Array:
	var parts := n.split(", ", false, 1)
	var head := _nice(parts[0])
	var tail := _nice(parts[1]) if parts.size() > 1 else ""
	return [head, tail]


static func _nice(s: String) -> String:
	var out: Array = []
	var small := ["of", "the", "and"]
	var words := s.to_lower().split(" ", false)
	for i in words.size():
		var w: String = words[i]
		out.append(w if (i > 0 and small.has(w)) else w.capitalize())
	return " ".join(out)


func _ready() -> void:
	layer = 45 # over the cutscene's letterbox (40), under menus
	process_mode = Node.PROCESS_MODE_ALWAYS
	var parts := split_name(boss_name)
	_root = Control.new()
	_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.anchor_top = 1.0
	_root.anchor_bottom = 1.0
	_root.anchor_left = 0.0
	_root.offset_left = 64
	_root.offset_top = -205
	_root.offset_bottom = -100
	_root.offset_right = 700
	add_child(_root)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 3)
	v.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.add_child(v)
	var n := S.title(parts[0], 38, Color(0.93, 0.88, 0.8))
	n.add_theme_constant_override("outline_size", 6)
	n.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.85))
	v.add_child(n)
	_rule = ColorRect.new()
	_rule.color = Color(S.GOLD.r, S.GOLD.g, S.GOLD.b, 0.85)
	_rule.custom_minimum_size = Vector2(0, 1)
	_rule.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	_rule.mouse_filter = Control.MOUSE_FILTER_IGNORE
	v.add_child(_rule)
	var sub: Array = []
	if parts[1] != "":
		sub.append(parts[1])
	if boss_title != "":
		sub.append(boss_title)
	if not sub.is_empty():
		var l := Label.new()
		l.text = "  ·  ".join(sub).to_upper()
		l.add_theme_font_override("font", S.serif())
		l.add_theme_font_size_override("font_size", 15)
		l.add_theme_color_override("font_color", S.GOLD)
		l.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.9))
		l.add_theme_constant_override("outline_size", 4)
		v.add_child(l)
	_rule_w = clampf(float(parts[0].length()) * 17.0, 180.0, 520.0)
	_root.modulate.a = 0.0


func _process(delta: float) -> void:
	t += delta / maxf(Engine.time_scale, 0.01) # real seconds: slow-mo doesn't stretch the card
	var a := 1.0
	if t < FADE:
		a = t / FADE
	elif t > FADE + HOLD:
		a = 1.0 - (t - FADE - HOLD) / FADE
	_root.modulate.a = clampf(a, 0.0, 1.0)
	_root.offset_left = 64.0 - 14.0 * (1.0 - clampf(t / (FADE * 1.6), 0.0, 1.0)) # a slight drift in
	if _rule != null:
		_rule.custom_minimum_size.x = _rule_w * clampf((t - 0.15) / 0.9, 0.0, 1.0)
	if t > FADE * 2.0 + HOLD:
		if current == self:
			current = null
		queue_free()
