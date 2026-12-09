extends Control
## The edge meter (RE-style sharpness, player.gd edge): a thin bar beside the quick-use slots, bottom
## left. It shows only once the blade has lost a little of its edge (steel to rust as it dulls), or,
## with a borrowed enemy weapon in hand, the swings it has left as pips. No text. Redrawn on change.

const SLOT := 46.0 # quick_hud.gd's slot size (the bar sits right of the two slots)

var main
var _sig := ""


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_preset(Control.PRESET_FULL_RECT)


func _process(_delta: float) -> void:
	var p = main.player if main != null else null
	var show: bool = p != null and main.hud != null and main.hud.started and not p.dead and not bool(p.get("peaceful")) \
		and (float(p.edge) < 0.98 or not p.borrowed.is_empty())
	visible = show
	if not show:
		return
	var sig := "%.2f|%d|%s|%s" % [float(p.edge), int(p.borrowed_swings), str(p.borrowed.is_empty()), str(main.hud.help_label.visible)]
	if sig != _sig:
		_sig = sig
		queue_redraw()


func _draw() -> void:
	var p = main.player
	var vp := get_viewport_rect().size
	var base := Vector2(24.0 + 2.0 * (SLOT + 10.0) - 2.0, vp.y - SLOT - (84.0 if main.hud.help_label.visible else 30.0)) # beside quick_hud.gd's slots
	var r := Rect2(base, Vector2(6.0, SLOT))
	draw_rect(r, Color(0.03, 0.02, 0.025, 0.72))
	if not p.borrowed.is_empty():
		var n: int = maxi(int(p.borrowed.get("swings", 6)), 1)
		var h := (SLOT - 2.0) / float(n)
		for i in n:
			var on: bool = i < int(p.borrowed_swings)
			var pr := Rect2(base + Vector2(1.0, SLOT - 1.0 - (i + 1) * h + 1.0), Vector2(4.0, h - 2.0))
			draw_rect(pr, Color(0.85, 0.7, 0.45, 0.9) if on else Color(0.25, 0.2, 0.18, 0.6))
		return
	var e: float = clampf(float(p.edge), 0.0, 1.0)
	var col := Color(0.55, 0.3, 0.18).lerp(Color(0.86, 0.9, 0.95), e) # rust .. steel
	var fh := (SLOT - 2.0) * e
	draw_rect(Rect2(base + Vector2(1.0, SLOT - 1.0 - fh), Vector2(4.0, fh)), Color(col, 0.92))
	draw_rect(r, Color(0.55, 0.45, 0.35, 0.6), false, 1.0)
