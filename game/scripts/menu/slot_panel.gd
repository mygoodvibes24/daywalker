extends PanelContainer
## The Load Game screen (and New Game's "every slot is full" overwrite picker), opened from the main
## menu. One row per slot (save_slots.gd): its name, time played, Hunts completed, best rank, the
## last date played and a small outfit and blade summary. Under the list: Load, Delete and Back;
## Delete and Overwrite ask first in a confirm bar.
## Mouse: click a row to select it, double-click (or Load) to load. Keyboard / pad: up / down moves
## through the rows and the buttons, Enter / A on a row loads it (or picks it in New Game mode),
## X / Delete deletes the selected slot, Esc / B backs out of the confirm bar, then the screen.

signal back
signal load_slot(id: String)
signal new_slot(id: String)

const S = preload("res://scripts/ui/ui_style.gd")
const MS = preload("res://scripts/menu/menu_style.gd")
const SaveSlots = preload("res://scripts/save_slots.gd")

var mode := "load" # "load" or "new"
var first_focus: Control
var back_button: Button
var load_button: Button
var delete_button: Button
var title: Label
var rows := {} # slot id -> Button
var selected := ""
var confirm_bar: Control
var confirm_label: Label
var confirm_yes: Button
var confirm_no: Button
var _confirm_action := "" # "delete" / "overwrite"
var _list: VBoxContainer
var _buttons: HBoxContainer


func _init() -> void:
	var sb := S.box(Color(0.035, 0.022, 0.026, 0.95), S.GOLD_DIM, 1, 3, 18)
	sb.shadow_color = Color(0, 0, 0, 0.6)
	sb.shadow_size = 24
	add_theme_stylebox_override("panel", sb)
	custom_minimum_size = Vector2(760, 0)
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 8)
	add_child(col)
	title = S.title("LOAD GAME", 32, S.TEXT)
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	col.add_child(title)
	col.add_child(S.rule())
	_list = VBoxContainer.new()
	_list.add_theme_constant_override("separation", 6)
	col.add_child(_list)
	confirm_bar = HBoxContainer.new()
	(confirm_bar as HBoxContainer).alignment = BoxContainer.ALIGNMENT_CENTER
	confirm_bar.add_theme_constant_override("separation", 12)
	confirm_bar.visible = false
	col.add_child(confirm_bar)
	confirm_label = S.label("", 18, MS.CRIMSON_HI, 3)
	confirm_bar.add_child(confirm_label)
	confirm_yes = S.button("Delete", 18)
	confirm_yes.custom_minimum_size = Vector2(130, 36)
	confirm_yes.pressed.connect(_confirm)
	confirm_bar.add_child(confirm_yes)
	confirm_no = S.button("Cancel", 18)
	confirm_no.custom_minimum_size = Vector2(130, 36)
	confirm_no.pressed.connect(cancel_confirm)
	confirm_bar.add_child(confirm_no)
	col.add_child(S.rule())
	_buttons = HBoxContainer.new()
	_buttons.alignment = BoxContainer.ALIGNMENT_CENTER
	_buttons.add_theme_constant_override("separation", 14)
	col.add_child(_buttons)
	load_button = S.button("Load", 18)
	delete_button = S.button("Delete", 18)
	back_button = S.button("Back", 18)
	for b in [load_button, delete_button, back_button]:
		b.custom_minimum_size = Vector2(150, 38)
		_buttons.add_child(b)
		b.focus_entered.connect(Audio.play.bind("ui_hover", -9.0, 0.05))
	load_button.pressed.connect(func(): _activate(selected))
	delete_button.pressed.connect(func(): ask_delete(selected))
	back_button.pressed.connect(func(): back.emit())


## Rebuild the rows for `mode_` ("load": the three slots and the autosave; "new": the three slots).
func open(mode_: String) -> void:
	mode = mode_
	title.text = "LOAD GAME" if mode == "load" else "NEW GAME  ·  CHOOSE A SLOT TO OVERWRITE"
	title.add_theme_font_size_override("font_size", 32 if mode == "load" else 24)
	load_button.text = "Load" if mode == "load" else "Overwrite"
	delete_button.visible = mode == "load"
	cancel_confirm(false)
	for c in _list.get_children():
		c.queue_free()
	rows.clear()
	var ids: Array = SaveSlots.SLOTS.duplicate()
	if mode == "load":
		ids.append(SaveSlots.AUTO)
	var latest := SaveSlots.latest()
	for id in ids:
		var b := _row(SaveSlots.summary(id), id == latest)
		_list.add_child(b)
		rows[id] = b
	_wire_focus()
	selected = latest if rows.has(latest) and mode == "load" else ""
	if selected == "":
		for id in ids:
			if mode == "new" or SaveSlots.has_save(id):
				selected = id
				break
	if selected == "":
		selected = ids[0]
	first_focus = rows[selected]
	_update_buttons()


func _row(s: Dictionary, latest: bool) -> Button:
	var b := Button.new()
	b.focus_mode = Control.FOCUS_ALL
	b.custom_minimum_size = Vector2(0, 84)
	b.add_theme_stylebox_override("normal", S.box(Color(0.07, 0.045, 0.05, 0.92), Color(0.3, 0.22, 0.14), 1, 2, 10))
	b.add_theme_stylebox_override("hover", S.box(Color(0.13, 0.06, 0.065), S.GOLD, 1, 2, 10))
	b.add_theme_stylebox_override("focus", S.box(Color(0.17, 0.05, 0.06), S.GOLD, 2, 2, 10))
	b.add_theme_stylebox_override("pressed", S.box(Color(0.3, 0.03, 0.05), S.GOLD, 2, 2, 10))
	var h := HBoxContainer.new()
	h.set_anchors_preset(Control.PRESET_FULL_RECT)
	h.offset_left = 16
	h.offset_right = -16
	h.add_theme_constant_override("separation", 18)
	h.mouse_filter = Control.MOUSE_FILTER_IGNORE
	b.add_child(h)
	var name_box := VBoxContainer.new()
	name_box.custom_minimum_size = Vector2(150, 0)
	name_box.alignment = BoxContainer.ALIGNMENT_CENTER
	name_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	h.add_child(name_box)
	var nm := S.label(String(s.label), 26, S.TEXT if s.exists else S.TEXT_DIM, 3)
	nm.add_theme_font_override("font", S.serif())
	name_box.add_child(nm)
	if latest:
		name_box.add_child(S.label("LATEST", 12, S.GOLD, 2))
	elif String(s.get("from", "")) != "":
		name_box.add_child(S.label("from " + SaveSlots.label(String(s.from)), 12, S.TEXT_DIM, 2))
	var info := VBoxContainer.new()
	info.alignment = BoxContainer.ALIGNMENT_CENTER
	info.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	info.mouse_filter = Control.MOUSE_FILTER_IGNORE
	h.add_child(info)
	if not s.exists:
		info.add_child(S.label("Empty", 18, S.TEXT_DIM, 3))
	else:
		var hunts := int(s.hunts)
		var l1 := "%s played   ·   %d Hunt%s completed%s   ·   Best rank %d" % [SaveSlots.format_time(s.time_played), hunts, "" if hunts == 1 else "s",
			(" (%d won)" % int(s.wins)) if int(s.wins) > 0 else "", int(s.best_rank)]
		info.add_child(S.label(l1, 17, S.TEXT, 3))
		var kit := String(s.coat) + ("  ·  " + String(s.hat) if String(s.hat) != "" else "") + "  ·  " + String(s.blade)
		info.add_child(S.label(kit, 15, S.GOLD, 3))
		info.add_child(S.label("Last played " + SaveSlots.format_date(s.last_played), 13, S.TEXT_DIM, 2))
	for c in info.get_children() + name_box.get_children():
		(c as Control).mouse_filter = Control.MOUSE_FILTER_IGNORE
	var id := String(s.id)
	b.focus_entered.connect(func():
		selected = id
		_update_buttons()
		Audio.play("ui_hover", -9.0, 0.05))
	b.mouse_entered.connect(func():
		if not confirm_bar.visible:
			b.grab_focus())
	b.pressed.connect(func(): _activate(id))
	return b


func _wire_focus() -> void:
	var ids := rows.keys()
	for i in ids.size():
		var b: Button = rows[ids[i]]
		b.focus_neighbor_top = (rows[ids[i - 1]] as Button).get_path() if i > 0 else back_button.get_path()
		b.focus_neighbor_bottom = (rows[ids[i + 1]] as Button).get_path() if i < ids.size() - 1 else load_button.get_path()
		b.focus_neighbor_left = b.get_path()
		b.focus_neighbor_right = b.get_path()
	if not ids.is_empty():
		for btn in [load_button, delete_button, back_button]:
			btn.focus_neighbor_top = (rows[ids[-1]] as Button).get_path()
			btn.focus_neighbor_bottom = (rows[ids[0]] as Button).get_path()


func _update_buttons() -> void:
	var has := SaveSlots.has_save(selected)
	load_button.disabled = not has and mode == "load"
	delete_button.disabled = not has or SaveSlots.test_mode


## Enter / click on a slot: load it, or (New Game) start fresh there, asking first if it holds a save.
func _activate(id: String) -> void:
	if confirm_bar.visible or id == "":
		return
	if mode == "load":
		if SaveSlots.has_save(id):
			load_slot.emit(id)
	elif SaveSlots.has_save(id):
		_ask("overwrite", "Overwrite %s? Its progress will be lost." % SaveSlots.label(id), "Overwrite")
	else:
		new_slot.emit(id)


func ask_delete(id: String) -> void:
	if id == "" or not SaveSlots.has_save(id) or SaveSlots.test_mode:
		return
	selected = id
	_ask("delete", "Delete %s? This cannot be undone." % SaveSlots.label(id), "Delete")


func _ask(action: String, text: String, yes: String) -> void:
	_confirm_action = action
	confirm_label.text = text
	confirm_yes.text = yes
	confirm_bar.visible = true
	confirm_no.grab_focus.call_deferred() # the safe choice under the cursor
	confirm_yes.focus_neighbor_right = confirm_no.get_path()
	confirm_no.focus_neighbor_left = confirm_yes.get_path()
	for b in [confirm_yes, confirm_no]:
		b.focus_neighbor_top = b.get_path()
		b.focus_neighbor_bottom = b.get_path()


func _confirm() -> void:
	var action := _confirm_action
	var id := selected
	cancel_confirm(false)
	if action == "delete":
		SaveSlots.delete(id)
		Audio.play("ui_click", -3.0, 0.0)
		open(mode)
		if rows.has(id):
			(rows[id] as Button).grab_focus.call_deferred()
	elif action == "overwrite":
		new_slot.emit(id)


func cancel_confirm(refocus := true) -> void:
	var was := confirm_bar.visible
	confirm_bar.visible = false
	_confirm_action = ""
	if refocus and was and rows.has(selected):
		(rows[selected] as Button).grab_focus.call_deferred()


## Esc / B: out of the confirm bar first. True when it handled the press.
func handle_cancel() -> bool:
	if confirm_bar.visible:
		cancel_confirm()
		return true
	return false


func _unhandled_key_input(event: InputEvent) -> void:
	if not is_visible_in_tree() or confirm_bar.visible:
		return
	var k := event as InputEventKey
	if k != null and k.pressed and not k.echo and k.keycode == KEY_DELETE and mode == "load":
		ask_delete(selected)
		get_viewport().set_input_as_handled()


func _input(event: InputEvent) -> void:
	if not is_visible_in_tree() or confirm_bar.visible or mode != "load":
		return
	var jb := event as InputEventJoypadButton
	if jb != null and jb.pressed and jb.button_index == JOY_BUTTON_X:
		ask_delete(selected)
		get_viewport().set_input_as_handled()


func fit_scale(vs: Vector2) -> float:
	var sz := size if size.y > 0.0 else get_combined_minimum_size()
	return minf(1.0, minf(vs.y * 0.96 / maxf(sz.y, 1.0), vs.x * 0.96 / maxf(sz.x, 1.0)))
