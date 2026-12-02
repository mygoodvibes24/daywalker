class_name Inventory
extends Node
## What Sol carries ("the Coat"): a bag of item instances plus equipment —
## 1 blade, 3 charms and 2 quick-use slots. Items are item_db.gd instances.

signal changed # anything in the bag or the slots moved
signal equipment_changed # the stat-affecting slots changed (blade / charms)
signal item_used(inst: Dictionary)

const ItemDB = preload("res://scripts/items/item_db.gd")
const Vfx = preload("res://scripts/vfx_kit.gd")
const BAG_SIZE := 24
const STARTER := "marrow_silver"

var main
var bag: Array = [] # item instances, packed (no holes)
var weapon: Dictionary = {}
var charms: Array = [{}, {}, {}]
var quick: Array = [{}, {}]
## A Blood Capsule in progress (VFX round): {inst, use, total, over, healed, t, phase "use" | "heal"}.
## "use" is the hand-to-mouth beat (the capsule is only spent when it is swallowed); "heal" pays
## `total` out over `over` seconds. A hit in either phase stops it (a hit during "use" keeps the capsule).
var dose := {}
var doses_done := 0 # capsules swallowed (smoke test)
var doses_broken := 0 # capsule uses a hit interrupted (smoke test)
var _pill_ik: Node # sol_draw_ik.gd on the LEFT arm: the hand-to-mouth gesture
var _gesture_t := 0.0
var _gesture_len := 0.0


func _init() -> void:
	reset()


func reset() -> void:
	bag = []
	weapon = ItemDB.make(STARTER)
	charms = [{}, {}, {}]
	quick = [ItemDB.make("blood_vial", 0, 2), {}]


func equipped_items() -> Array:
	var out: Array = []
	if not weapon.is_empty():
		out.append(weapon)
	for c in charms:
		if not c.is_empty():
			out.append(c)
	return out


func is_full() -> bool:
	return bag.size() >= BAG_SIZE


## Put an item in the coat: stacks onto a matching quick slot or bag stack first.
func add(inst: Dictionary) -> bool:
	inst = inst.duplicate()
	if ItemDB.is_stackable(inst):
		var cap: int = ItemDB.get_def(inst.id).stack
		for i in quick.size():
			var q: Dictionary = quick[i]
			if not q.is_empty() and q.id == inst.id and q.r == inst.r and q.n < cap:
				var moved := mini(cap - q.n, inst.n)
				q.n += moved
				inst.n -= moved
				if inst.n <= 0:
					changed.emit()
					return true
		for s in bag:
			if s.id == inst.id and s.r == inst.r and s.n < cap:
				var moved := mini(cap - s.n, inst.n)
				s.n += moved
				inst.n -= moved
				if inst.n <= 0:
					changed.emit()
					return true
	if is_full():
		return false
	bag.append(inst)
	changed.emit()
	return true


## A supply from the workbench: onto an empty quick slot if there is one, else stacked / the bag.
func add_supply(inst: Dictionary) -> bool:
	for i in quick.size():
		if not quick[i].is_empty() and quick[i].id == inst.id and quick[i].r == inst.r:
			quick[i].n += int(inst.n)
			changed.emit()
			return true
	for i in quick.size():
		if quick[i].is_empty():
			quick[i] = inst.duplicate()
			changed.emit()
			return true
	return add(inst)


## Equip / assign the bag item at index i. Blades swap with the current blade,
## charms go to the first free slot (else replace the last), consumables to a quick slot.
func equip_from_bag(i: int, slot: int = -1) -> bool:
	if i < 0 or i >= bag.size():
		return false
	var inst: Dictionary = bag[i]
	match ItemDB.kind_of(inst):
		"blade":
			bag.remove_at(i)
			if not weapon.is_empty():
				bag.insert(i, weapon)
			weapon = inst
			_after_equip(true)
		"charm":
			if slot < 0:
				slot = charms.find({})
				if slot < 0:
					slot = charms.size() - 1
			bag.remove_at(i)
			if not charms[slot].is_empty():
				bag.insert(i, charms[slot])
			charms[slot] = inst
			_after_equip(true)
		"vial", "flare":
			if slot < 0:
				slot = -1
				for k in quick.size():
					if not quick[k].is_empty() and quick[k].id == inst.id and quick[k].r == inst.r:
						slot = k
				if slot < 0:
					slot = quick.find({})
				if slot < 0:
					slot = 0
			bag.remove_at(i)
			var q: Dictionary = quick[slot]
			if not q.is_empty() and q.id == inst.id and q.r == inst.r:
				q.n += inst.n
			else:
				if not q.is_empty():
					bag.insert(i, q)
				quick[slot] = inst
			_after_equip(false)
		_:
			return false
	return true


## Move an equipped item back into the bag. slot_kind: "weapon" | "charm" | "quick".
func unequip(slot_kind: String, idx: int = 0) -> bool:
	if is_full():
		return false
	match slot_kind:
		"weapon":
			return false # Sol always keeps a blade in hand: equip another one to swap
		"charm":
			if charms[idx].is_empty():
				return false
			bag.append(charms[idx])
			charms[idx] = {}
			_after_equip(true)
		"quick":
			if quick[idx].is_empty():
				return false
			bag.append(quick[idx])
			quick[idx] = {}
			_after_equip(false)
	return true


## Quick-use in the field: 1 / 2 on the keyboard, LB / RB on a controller.
func _process(delta: float) -> void:
	_tick_dose(delta)
	_tick_gesture(delta)
	if main == null or not main.started or main.game_over or main.menu_open():
		return
	for i in quick.size():
		if not Input.is_action_just_pressed("quick_%d" % (i + 1)):
			continue
		# LB doubles as "drink bagged blood" at the Undercroft; the lair wins there
		if Input.is_action_just_pressed("drink") and main.player.global_position.distance_to(main.lair_pos) < 3.5:
			continue
		if quick[i].is_empty():
			main.hud.popup("QUICK SLOT %d IS EMPTY  ·  assign one in the Coat" % (i + 1))
		else:
			use_quick(i)


func _after_equip(stats: bool) -> void:
	changed.emit()
	if stats:
		equipment_changed.emit()


## Use a quick slot (key 1 / 2). Returns true if something was used.
func use_quick(idx: int) -> bool:
	if idx < 0 or idx >= quick.size() or quick[idx].is_empty():
		return false
	var inst: Dictionary = quick[idx]
	if not _consume(inst):
		return false
	if inst.n <= 0:
		quick[idx] = {}
	changed.emit()
	return true


func use_bag(i: int) -> bool:
	if i < 0 or i >= bag.size() or not ItemDB.is_consumable(bag[i]):
		return false
	var inst: Dictionary = bag[i]
	if not _consume(inst):
		return false
	if inst.n <= 0:
		bag.remove_at(i)
	changed.emit()
	return true


func _consume(inst: Dictionary) -> bool:
	var p = main.player if main != null else null
	if p == null or p.dead:
		return false
	var d := ItemDB.get_def(inst.id)
	match d.kind:
		"vial":
			if p.hp >= p.max_hp and d.get("hunger", 0.0) >= 0.0:
				if main.hud != null:
					main.hud.popup("ALREADY AT FULL BLOOD")
				return false
			if d.has("over"): # a Blood Capsule: the gesture first, spent when swallowed (_tick_dose)
				return _start_dose(inst, d)
			_gesture(0.32)
			if d.family == "tablet":
				Audio.play("pill_pop", -4.0, 0.08) # AUDIO HOOK
			Vfx.heal_wisp(main, 0.9)
			p.heal(ItemDB.heal_amount(inst))
			p.hunger = clampf(p.hunger + d.get("hunger", 0.0), 0.0, 100.0)
			if main.hud != null:
				main.hud.popup("%s  +%d" % [d.name.to_upper(), roundi(ItemDB.heal_amount(inst))])
		"flare":
			if main.fx != null:
				main.fx.dawn_flare(p.global_position + p._forward() * 2.5, d.radius, ItemDB.flare_power(inst))
		_:
			return false
	inst.n -= 1
	item_used.emit(inst)
	return true


# ---------------------------------------------------------------- the Blood Capsule
func _start_dose(inst: Dictionary, d: Dictionary) -> bool:
	if not dose.is_empty():
		if main.hud != null:
			main.hud.popup("STILL SWALLOWING")
		return false
	var p = main.player
	dose = {"inst": inst, "use": float(d.get("use_time", 0.5)), "total": ItemDB.heal_amount(inst), "over": float(d.over),
		"hunger": float(d.get("hunger", 0.0)), "healed": 0.0, "t": 0.0, "phase": "use", "hurt0": float(p.since_hurt)}
	_gesture(float(dose.use) + 0.15)
	p.attack_cd = maxf(p.attack_cd, float(dose.use)) # both hands busy for the beat
	Audio.play("pill_pop", -2.0, 0.05) # AUDIO HOOK
	return true


## A hit since the last frame? player.gd's since_hurt only grows, and drops to 0 on a hit that lands.
func _hit_since(p) -> bool:
	var h := float(p.since_hurt)
	var hit := h < float(dose.hurt0) - 0.0001
	dose.hurt0 = h
	return hit


func _tick_dose(delta: float) -> void:
	if dose.is_empty() or main == null or main.player == null:
		return
	var p = main.player
	dose.t += delta
	if p.dead or _hit_since(p):
		if dose.phase == "use":
			doses_broken += 1
			if main.hud != null:
				main.hud.popup("CAPSULE DROPPED  ·  the hit knocked it from your hand")
			_gesture_t = 0.0
		else:
			doses_broken += 1
			if main.hud != null:
				main.hud.popup("THE SERUM IS CUT SHORT  +%d" % roundi(dose.healed))
		Vfx.heal_stop(main)
		dose = {}
		return
	if dose.phase == "use":
		if dose.t >= dose.use: # swallowed: spend it, start the slow heal
			var inst: Dictionary = dose.inst
			inst.n -= 1
			if inst.n <= 0:
				var qi := quick.find(inst)
				if qi >= 0:
					quick[qi] = {}
				else:
					var bi := bag.find(inst)
					if bi >= 0:
						bag.remove_at(bi)
			item_used.emit(inst)
			changed.emit()
			doses_done += 1
			p.hunger = clampf(p.hunger + float(dose.hunger), 0.0, 100.0)
			dose.phase = "heal"
			dose.t = 0.0
			Vfx.heal_wisp(main, float(dose.over))
			if main.hud != null:
				main.hud.popup("BLOOD CAPSULE  +%d over %.1f s" % [roundi(dose.total), float(dose.over)])
		return
	var step: float = minf(float(dose.total) / float(dose.over) * delta, float(dose.total) - float(dose.healed))
	p.heal(step)
	dose.healed += step
	if dose.healed >= dose.total - 0.001:
		dose = {}


## The hand-to-mouth gesture: a two-bone IK on Sol's LEFT arm (sol_draw_ik.gd, mirrored) that brings the
## hand to his mouth and back over `seconds`. Made once per body; nothing runs at weight 0.
func _gesture(seconds: float) -> void:
	var p = main.player if main != null else null
	if p == null or p.get("visual") == null:
		return
	if _pill_ik == null or not is_instance_valid(_pill_ik):
		var sk := (p.visual as Node).find_child("Skeleton3D", true, false) as Skeleton3D
		if sk == null:
			return
		_pill_ik = load("res://scripts/sol_draw_ik.gd").new()
		_pill_ik.name = "PillIK"
		_pill_ik.upper_name = "LeftArm"
		_pill_ik.lower_name = "LeftForeArm"
		_pill_ik.hand_name = "LeftHand"
		_pill_ik.pole = Vector3(0.6, -0.55, 0.35) # the elbow out to his left and down
		sk.add_child(_pill_ik) # last on the skeleton: over the grip IK for the beat
	_gesture_len = seconds
	_gesture_t = seconds


func _tick_gesture(delta: float) -> void:
	if _pill_ik == null or not is_instance_valid(_pill_ik):
		return
	if _gesture_t <= 0.0:
		_pill_ik.weight = 0.0
		return
	_gesture_t = maxf(_gesture_t - delta, 0.0)
	var f := 1.0 - _gesture_t / maxf(_gesture_len, 0.01)
	_pill_ik.weight = clampf(sin(PI * clampf(f * 1.15, 0.0, 1.0)) * 1.25, 0.0, 1.0) # up fast, hold, down
	var sk: Skeleton3D = _pill_ik.get_skeleton()
	if sk == null:
		return
	var hb := sk.find_bone("Head")
	if hb < 0:
		return
	var head: Transform3D = sk.global_transform * sk.get_bone_global_pose(hb)
	var p = main.player
	var fwd: Vector3 = p._forward() if p.has_method("_forward") else Vector3.FORWARD
	_pill_ik.target = Transform3D(Basis(), head.origin + fwd * 0.12 - Vector3(0, 0.1, 0))


## Remove the bag item at i and return it (the caller drops it in the world).
func take_from_bag(i: int) -> Dictionary:
	if i < 0 or i >= bag.size():
		return {}
	var inst: Dictionary = bag[i]
	bag.remove_at(i)
	changed.emit()
	return inst


func take_from_slot(slot_kind: String, idx: int) -> Dictionary:
	var inst := {}
	match slot_kind:
		"weapon":
			return {} # the blade can be swapped, not thrown away
		"charm":
			inst = charms[idx]
			charms[idx] = {}
			_after_equip(true)
		"quick":
			inst = quick[idx]
			quick[idx] = {}
			_after_equip(false)
	return inst


# ---------------------------------------------------------------- save
func to_dict() -> Dictionary:
	return {"bag": bag.duplicate(true), "weapon": weapon.duplicate(), "charms": charms.duplicate(true), "quick": quick.duplicate(true)}


func from_dict(d: Dictionary) -> void:
	reset()
	dose = {}
	if d.is_empty():
		return
	bag = []
	for inst in d.get("bag", []):
		var v := _valid(inst)
		if not v.is_empty() and bag.size() < BAG_SIZE:
			bag.append(v)
	var w := _valid(d.get("weapon", {}))
	weapon = w if not w.is_empty() and ItemDB.kind_of(w) == "blade" else ItemDB.make(STARTER)
	var cs: Array = d.get("charms", [])
	for i in charms.size():
		var c := _valid(cs[i] if i < cs.size() else {})
		charms[i] = c if not c.is_empty() and ItemDB.kind_of(c) == "charm" else {}
	var qs: Array = d.get("quick", [])
	for i in quick.size():
		var q := _valid(qs[i] if i < qs.size() else {})
		quick[i] = q if not q.is_empty() and ItemDB.is_consumable(q) else {}
	changed.emit()
	equipment_changed.emit()


## JSON numbers come back as floats; rebuild a clean instance or {} if unknown.
func _valid(inst) -> Dictionary:
	if not inst is Dictionary or not inst.has("id") or ItemDB.get_def(str(inst.id)).is_empty():
		return {}
	return ItemDB.make(str(inst.id), int(inst.get("r", 0)), maxi(int(inst.get("n", 1)), 1))
