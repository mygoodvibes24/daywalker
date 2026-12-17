extends Control
## The two quick-use slots on the field HUD (VFX round): bottom left, each with its item's icon, the
## stack count and the key (1 / 2, or LB / RB on a pad). While a Blood Capsule is being swallowed or is
## healing, its slot shows the progress as a crimson ring. Redrawn only when something changes.

const ItemDB = preload("res://scripts/items/item_db.gd")
const Glyphs = preload("res://scripts/ui/glyphs.gd")
const SLOT := 46.0

var main
var _sig := ""


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_preset(Control.PRESET_FULL_RECT)


func _process(_delta: float) -> void:
	var inv = main.inventory if main != null else null
	var show: bool = inv != null and main.hud != null and main.hud.started and not main.player.dead and not bool(main.player.get("peaceful"))
	visible = show
	if not show:
		return
	var sig := ""
	for q in inv.quick:
		sig += "%s:%d;" % [q.get("id", ""), int(q.get("n", 0))]
	var dose: Dictionary = inv.dose
	if not dose.is_empty():
		sig += "%s%.2f" % [dose.phase, float(dose.t)]
	sig += str(Glyphs.revision) + str(main.hud.help_label.visible)
	if sig != _sig:
		_sig = sig
		queue_redraw()


func _draw() -> void:
	var b := Glyphs.Batch.new() # PHONE FPS 4: drawn in layers (ui/glyphs.gd Batch)
	var inv = main.inventory
	var font := ThemeDB.fallback_font
	var pad: bool = main.hud.using_pad
	var keys := ["LB", "RB"] if pad else ["1", "2"]
	var vp := get_viewport_rect().size # (the root Control under the HUD layer reports no size of its own)
	var base := Vector2(24.0, vp.y - SLOT - (84.0 if main.hud.help_label.visible else 30.0)) # above the hint strip when it shows
	for i in inv.quick.size():
		var q: Dictionary = inv.quick[i]
		var r := Rect2(base + Vector2(i * (SLOT + 10.0), 0.0), Vector2(SLOT, SLOT))
		b.draw_rect(r, Color(0.03, 0.02, 0.025, 0.72))
		b.draw_rect(r, Color(0.55, 0.45, 0.35, 0.6), false, 1.5)
		if not q.is_empty():
			b.draw_texture_rect(ItemDB.icon(q), r.grow(-5.0), false)
			b.draw_string(font, r.position + Vector2(0, SLOT - 4.0), "x%d" % int(q.n), HORIZONTAL_ALIGNMENT_RIGHT, SLOT - 4.0, 14, Color(1, 0.95, 0.9))
			var dose: Dictionary = inv.dose
			if not dose.is_empty() and dose.inst == q:
				var f: float = clampf(float(dose.t) / maxf(float(dose.use if dose.phase == "use" else dose.over), 0.01), 0.0, 1.0)
				b.draw_arc(r.get_center(), SLOT * 0.62, -PI / 2.0, -PI / 2.0 + TAU * f, 32, Color(0.95, 0.1, 0.15, 0.9), 3.0, true)
		Glyphs.draw_glyph(b, font, r.position + Vector2(SLOT * 0.5, -11.0), keys[i], 17.0, "", 0.9)
	var d2: Dictionary = inv.dose
	if not d2.is_empty() and d2.phase == "heal" and not inv.quick.has(d2.inst):
		var c := base + Vector2(2.0 * (SLOT + 10.0) + SLOT * 0.5, SLOT * 0.5)
		var f2: float = clampf(float(d2.t) / maxf(float(d2.over), 0.01), 0.0, 1.0)
		b.draw_arc(c, 14.0, -PI / 2.0, -PI / 2.0 + TAU * f2, 24, Color(0.95, 0.1, 0.15, 0.9), 3.0, true)
	b.flush(self)
