extends RefCounted
## Save slots: three manual slots plus an autosave. Each slot is a folder under `root` holding the
## files every system already writes, so nothing about how they save changes:
##   save.json        progression.gd (rank, Tithe, Vows) and the inventory (the Coat)
##   hunt_meta.json   hunt/hunt_meta.gd: wardrobe, blades, charms, supplies, Sunmarks, the record
##   undercroft.json  map/undercroft.gd: the rival's record
##   story.cfg        hunt/hunt_story.gd: story flags (the intro seen)
##   slot.json        this file's own: created, last played, time played, (autosave) which slot it came from
## activate() points every system's save path at a slot's folder. Settings stay global (settings.cfg).
##
## The game plays in the active slot (written live, as before). Autosave points (back in the lair after
## a Hunt, buying or equipping there) flush it, update its clock and copy it into the autosave slot,
## so the autosave is always the latest safe point of whichever slot was played last.
##
## The single save from before slots (user://save.json, hunt_meta.json, undercroft.json, story.cfg) is
## copied into slot 1 the first time (ensure_migrated); the old files are left in place as a backup.
## The default paths in those scripts point at the throwaway TEST slot, so anything that starts without
## the menu choosing a slot (?autohunt, ?bench, ?lair, tools, the smoke test) never writes a real slot.
## With a test flag on the URL (`test_mode`), loading a real slot plays a copy of it in the test slot.

const SLOTS := ["slot1", "slot2", "slot3"]
const AUTO := "auto"
const TEST := "test"
const FILES := ["save.json", "hunt_meta.json", "undercroft.json", "story.cfg"]
const META_FILE := "slot.json"
const ENGINE_KEY := "dw_save_slot"
const ENGINE_T0 := "dw_save_slot_t0"

## Overridden by the smoke test (an isolated sandbox), like progression.gd's save_path.
static var root := "user://slots"
static var legacy_dir := "user://"
## A test flag is on (?autohunt, ?shorthunt, ?lair, ?bench...): real slots are read, never written.
static var test_mode := false


static func dir_of(id: String) -> String:
	return root.path_join(id)


static func file_of(id: String, f: String) -> String:
	return dir_of(id).path_join(f)


static func label(id: String) -> String:
	if id == AUTO:
		return "Autosave"
	if id == TEST:
		return "Test"
	return "Slot %d" % (SLOTS.find(id) + 1)


# ---------------------------------------------------------------- paths
## Point every system's save file at slot `id` (no copy, no reset of what is in memory except the
## Hunt meta, which reloads from the new file on next use).
static func apply_paths(id: String) -> void:
	load("res://scripts/progression.gd").save_path = file_of(id, "save.json")
	var meta = load("res://scripts/hunt/hunt_meta.gd")
	meta.path = file_of(id, "hunt_meta.json")
	meta._loaded = false
	load("res://scripts/map/undercroft.gd").record_path = file_of(id, "undercroft.json")
	load("res://scripts/hunt/hunt_story.gd").seen_path = file_of(id, "story.cfg")


## The slot being played ("" before the menu picks one).
static func active() -> String:
	return String(Engine.get_meta(ENGINE_KEY, ""))


## Scenes call this on start (the lair, main.tscn): static paths can reset if a script reloads, the
## Engine meta does not. Does nothing when no slot was chosen (tests set their own paths).
static func restore() -> void:
	var id := active()
	if id != "":
		apply_paths(id)


## Play slot `id`. In test mode a real slot is copied into the test slot and that copy is played.
static func activate(id: String) -> void:
	ensure_migrated()
	var play := id
	if test_mode and id != TEST:
		_wipe(TEST)
		if has_save(id):
			_copy(id, TEST, "")
		play = TEST
	DirAccess.make_dir_recursive_absolute(_g(dir_of(play)))
	apply_paths(play)
	if not FileAccess.file_exists(file_of(play, META_FILE)):
		var now := Time.get_unix_time_from_system()
		_write_info(play, {"created": now, "last_played": now, "time_played": 0.0})
	Engine.set_meta(ENGINE_KEY, play)
	Engine.set_meta(ENGINE_T0, Time.get_ticks_msec())


## A fresh game in slot `id`: whatever was there is wiped, then it becomes the active slot with a
## brand-new Hunt meta (the starting wardrobe and blade) saved at once.
static func new_game(id: String) -> void:
	ensure_migrated()
	var play := TEST if test_mode else id
	_wipe(play)
	Engine.set_meta(ENGINE_KEY, "")
	activate(play)
	var meta = load("res://scripts/hunt/hunt_meta.gd")
	meta.reset_meta()
	meta.save_meta()
	load("res://scripts/map/undercroft.gd").record = {}
	touch()


static func delete(id: String) -> bool:
	if test_mode or id == TEST or not (id in SLOTS or id == AUTO):
		return false
	_wipe(id)
	if active() == id:
		Engine.set_meta(ENGINE_KEY, "")
	return not has_save(id)


## Forget the active slot (tests).
static func deactivate() -> void:
	Engine.set_meta(ENGINE_KEY, "")


# ---------------------------------------------------------------- the clock and the autosave
## Add the time since the last mark to the active slot's time played and stamp it as last played.
static func touch() -> void:
	var id := active()
	if id == "":
		return
	var info := read_info(id)
	var t0 := int(Engine.get_meta(ENGINE_T0, Time.get_ticks_msec()))
	var now_ms := Time.get_ticks_msec()
	info["time_played"] = float(info.get("time_played", 0.0)) + maxf(float(now_ms - t0) / 1000.0, 0.0)
	info["last_played"] = Time.get_unix_time_from_system()
	if not info.has("created"):
		info["created"] = info.last_played
	_write_info(id, info)
	Engine.set_meta(ENGINE_T0, now_ms)


## Flush the active slot and copy it into the autosave. False when nothing is active (tests, flags).
static func autosave() -> bool:
	var id := active()
	if id == "" or id == TEST:
		return false
	load("res://scripts/hunt/hunt_meta.gd").save_meta()
	touch()
	if id != AUTO:
		_wipe(AUTO)
		_copy(id, AUTO, id)
	return true


# ---------------------------------------------------------------- reading slots
static func has_save(id: String) -> bool:
	return FileAccess.file_exists(file_of(id, META_FILE)) or FileAccess.file_exists(file_of(id, "hunt_meta.json"))


static func any_save() -> bool:
	ensure_migrated()
	for id in SLOTS + [AUTO]:
		if has_save(id):
			return true
	return false


## The slot Continue loads: the most recently played (a manual slot wins a tie with its autosave).
static func latest() -> String:
	ensure_migrated()
	var best := ""
	var best_t := -1.0
	for id in SLOTS + [AUTO]:
		if not has_save(id):
			continue
		var t := float(read_info(id).get("last_played", 0.0))
		if t > best_t + 0.5 or (best == AUTO and absf(t - best_t) <= 0.5 and id != AUTO):
			best = id
			best_t = maxf(t, best_t)
	return best


static func first_empty() -> String:
	ensure_migrated()
	for id in SLOTS:
		if not has_save(id):
			return id
	return ""


static func read_info(id: String) -> Dictionary:
	var p := file_of(id, META_FILE)
	if FileAccess.file_exists(p):
		var d = JSON.parse_string(FileAccess.get_file_as_string(p))
		if d is Dictionary:
			return d
	return {}


## What the Load Game list shows for a slot.
static func summary(id: String) -> Dictionary:
	var out := {"id": id, "label": label(id), "exists": has_save(id)}
	if not out.exists:
		return out
	var info := read_info(id)
	out["last_played"] = float(info.get("last_played", 0.0))
	out["time_played"] = float(info.get("time_played", 0.0))
	out["from"] = String(info.get("from", ""))
	var m := {}
	var mp := file_of(id, "hunt_meta.json")
	if FileAccess.file_exists(mp):
		var d = JSON.parse_string(FileAccess.get_file_as_string(mp))
		if d is Dictionary:
			m = d
	out["hunts"] = int(m.get("hunts", 0))
	out["wins"] = int(m.get("wins", 0))
	out["best_rank"] = int(m.get("best_rank", 1))
	out["sunmarks"] = int(m.get("sunmarks", 0))
	var W = load("res://scripts/items/wardrobe_data.gd")
	var ItemDB = load("res://scripts/items/item_db.gd")
	var outfit: Dictionary = m.get("outfit", {}) if m.get("outfit", {}) is Dictionary else {}
	var coat := String(outfit.get("coat", W.DEFAULT_OUTFIT.get("coat", "")))
	var hat := String(outfit.get("hat", ""))
	out["coat"] = String(W.get_def(coat).get("name", coat.capitalize()))
	out["hat"] = String(W.get_def(hat).get("name", "")) if hat != "" else ""
	var blade := String(m.get("start_blade", "marrow_silver"))
	out["blade"] = String(ItemDB.get_def(blade).get("name", blade.capitalize()))
	return out


static func format_time(seconds: float) -> String:
	var m := int(seconds) / 60
	return "%dh %02dm" % [m / 60, m % 60] if m >= 60 else "%dm" % m


static func format_date(unix: float) -> String:
	if unix <= 0.0:
		return "-"
	var bias := int(Time.get_time_zone_from_system().get("bias", 0))
	var d := Time.get_datetime_dict_from_unix_time(int(unix) + bias * 60)
	const MON := ["Jan", "Feb", "Mar", "Apr", "May", "Jun", "Jul", "Aug", "Sep", "Oct", "Nov", "Dec"]
	return "%d %s %d, %02d:%02d" % [d.day, MON[clampi(int(d.month) - 1, 0, 11)], d.year, d.hour, d.minute]


# ---------------------------------------------------------------- migration
## The single pre-slot save moves into slot 1, once. Returns true if it migrated something this call.
static func ensure_migrated() -> bool:
	var marker := root.path_join("migrated.cfg")
	if FileAccess.file_exists(marker):
		return false
	DirAccess.make_dir_recursive_absolute(_g(root))
	var moved := false
	var newest := 0.0
	if not has_save("slot1"):
		for f in FILES:
			var src := legacy_dir.path_join(f)
			if FileAccess.file_exists(src):
				DirAccess.make_dir_recursive_absolute(_g(dir_of("slot1")))
				_copy_file(src, file_of("slot1", f))
				newest = maxf(newest, float(FileAccess.get_modified_time(src)))
				moved = true
	if moved:
		var now := Time.get_unix_time_from_system()
		_write_info("slot1", {"created": newest if newest > 0.0 else now, "last_played": newest if newest > 0.0 else now,
			"time_played": 0.0, "migrated": true})
	var cf := ConfigFile.new()
	cf.set_value("slots", "migrated", true)
	cf.set_value("slots", "from_legacy", moved)
	cf.save(marker)
	return moved


# ---------------------------------------------------------------- files
static func _write_info(id: String, info: Dictionary) -> void:
	DirAccess.make_dir_recursive_absolute(_g(dir_of(id)))
	var f := FileAccess.open(file_of(id, META_FILE), FileAccess.WRITE)
	if f != null:
		f.store_string(JSON.stringify(info, "\t"))


static func _copy_file(src: String, dst: String) -> void:
	var f := FileAccess.open(dst, FileAccess.WRITE)
	if f != null:
		f.store_buffer(FileAccess.get_file_as_bytes(src))


## Copy slot `from` into slot `to` (which should be empty); `source` is noted in the copy's slot.json.
static func _copy(from: String, to: String, source: String) -> void:
	DirAccess.make_dir_recursive_absolute(_g(dir_of(to)))
	for f in FILES:
		if FileAccess.file_exists(file_of(from, f)):
			_copy_file(file_of(from, f), file_of(to, f))
	var info := read_info(from)
	if source != "":
		info["from"] = source
	_write_info(to, info)


static func _wipe(id: String) -> void:
	for f in FILES + [META_FILE]:
		var p := file_of(id, f)
		if FileAccess.file_exists(p):
			DirAccess.remove_absolute(_g(p))
	if DirAccess.dir_exists_absolute(_g(dir_of(id))):
		DirAccess.remove_absolute(_g(dir_of(id)))


static func _g(p: String) -> String:
	return ProjectSettings.globalize_path(p)
