extends SceneTree
func _initialize() -> void:
	for f in ["res://scripts/vfx_kit.gd", "res://scripts/items/arsenal.gd", "res://scripts/player.gd", "res://scripts/enemy.gd", "res://scripts/hunt/bosses/boss_base.gd", "res://scripts/fx.gd", "res://scripts/loot.gd", "res://scripts/ui/rite_ui.gd", "res://scripts/inventory.gd", "res://scripts/items/item_db.gd"]:
		var s = load(f)
		print(f, " ", s != null and s.can_instantiate())
	quit()
