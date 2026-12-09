extends RefCounted
## STORY: the campaign's state and its per-act data (docs/CAMPAIGN_TREATMENT.md).
## One won Hunt = one act (I The Broken Accord, II The Lantern, III Daybreak). A Hunt's three nights
## are campaign nights 1-3 in Act I, 4-6 in Act II, 7-9 in Act III. State lives in the save slot's
## story.cfg (hunt_story.gd seen_path), section "campaign": act, flags, the pending lair homecoming.
##
## Read by hunt_story.gd (night cards, dawn leads, boss retorts, epilogues, the staged scenes),
## lair/lair_hub.gd via story/lair_story.gd (the homecoming), and anyone who wants the act
## (the notes / safes: NotesData.notes_for(Campaign.night_now(day), location)).

const MAX_ACT := 3
const ACT_NAMES := ["", "THE BROKEN ACCORD", "THE LANTERN", "DAYBREAK"]

## Tests / screenshots: pin the act (0 = read the save).
static var force_act := 0
## Tests: keep the campaign in memory only (never written).
static var memory_only := false
static var _mem := {}


static func _path() -> String:
	return load("res://scripts/hunt/hunt_story.gd").seen_path


static func _read(key: String, def):
	if memory_only:
		return _mem.get(key, def)
	var cf := ConfigFile.new()
	if cf.load(_path()) != OK:
		return def
	return cf.get_value("campaign", key, def)


static func _write(key: String, v) -> void:
	if memory_only:
		_mem[key] = v
		return
	var cf := ConfigFile.new()
	cf.load(_path())
	cf.set_value("campaign", key, v)
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(_path().get_base_dir()))
	cf.save(_path())


static func act() -> int:
	if force_act > 0:
		return clampi(force_act, 1, MAX_ACT)
	return clampi(int(_read("act", 1)), 1, MAX_ACT)


static func set_act(a: int) -> void:
	_write("act", clampi(a, 1, MAX_ACT))


static func act_name(a := 0) -> String:
	return ACT_NAMES[a if a > 0 else act()]


## hunt_night 0 / 1 / 2 (the director's `day`) -> campaign night 1..9.
static func campaign_night(a: int, hunt_night: int) -> int:
	return (clampi(a, 1, MAX_ACT) - 1) * 3 + clampi(hunt_night, 0, 2) + 1


static func night_now(day: int) -> int:
	return campaign_night(act(), day)


static func flag(id: String) -> bool:
	return bool(_read("flag_" + id, false))


static func set_flag(id: String, on := true) -> void:
	_write("flag_" + id, on)


## A Hunt ended (hunt_director._end_run): a win closes the act and queues its lair homecoming.
## Returns the act that was played.
static func on_hunt_end(won: bool) -> int:
	var a := act()
	if won:
		set_flag("act_%d_won" % a)
		_write("homecoming", a)
		if a < MAX_ACT and force_act == 0:
			set_act(a + 1)
	return a


## The lair's homecoming scene for the act just won (0 = none waiting). take = mark it played.
static func pending_homecoming(take := false) -> int:
	var h := int(_read("homecoming", 0))
	if take and h != 0:
		_write("homecoming", 0)
	return h


# ---------------------------------------------------------------- per-act data
## The night card's "why" for each pool boss, per act (the boss is drawn at random; the story
## around it is the act's). The Final Night's Abomination has its own per act.
const STORY_WHY := {
	1: {"alpha": "Boone Hollow buried his father this morning. He wants the man who smells like the grave.",
		"marcus": "The duke died on Marcus's doorstep. Marcus sold his address to someone. He knows who.",
		"knight": "Lucien wants you brought before the Court, breathing. His champion is out to collect.",
		"abomination": "Something is waiting under the cathedral, stitched from the dead. Somebody dug them up for it."},
	2: {"alpha": "Wren has stopped asking whether you did it. Boone never started.",
		"marcus": "Marcus sold you once. Somebody is paying him to finish the job.",
		"knight": "Lucien asked nicely. Cassius is here for the other answer.",
		"abomination": "She made another. This one came up out of the well under your own roof."},
	3: {"alpha": "Wren has read the funeral book. Boone hasn't. He comes anyway.",
		"marcus": "Marcus has sold both sides. Tonight he finds out which one he can't afford.",
		"knight": "Lucien has made his choice. Cassius disagrees.",
		"abomination": "The last of her children, stitched from the dead of both sides. Then the Lantern."},
}

## Nia's dawn comms per campaign night: the night's lead (where the notes are).
const LEADS := {
	1: ["story_lead_1a", "story_lead_1b"], 2: ["story_lead_2a", "story_lead_2b"], 3: ["story_lead_3a", "story_lead_3b"],
	4: ["story_lead_4a", "story_lead_4b"], 5: ["story_lead_5a", "story_lead_5b"], 6: ["story_lead_6a", "story_lead_6b"],
}
## The location id (notes_data.gd LOCATIONS) each night's lead points at.
const LEAD_PLACE := {1: "office", 2: "club", 3: "undercroft", 4: "subway", 5: "manor", 6: "office", 7: "subway", 8: "clocktower", 9: "undercroft"}

## Sol's answer after a boss's own intro line (Act I only for now).
const RETORTS := {1: {"alpha": "story_retort_alpha", "marcus": "story_retort_marcus", "knight": "story_retort_knight", "abomination": "story_retort_abomination"}}

const EPILOGUES := {
	1: "Two murders, one queen, and a coat that isn't his. Act I is closed. The Lantern is not.",
	2: "The lair is open, the line is dead, and the gravedigger finally dug the right hole.",
	3: "Dawn over Port Vesper. The Lantern is dark. Whatever Sol chose, he chose it in the sun.",
}


static func why(a: int, boss_id: String, fallback: String) -> String:
	return String(STORY_WHY.get(a, {}).get(boss_id, fallback))


static func leads(night: int) -> Array:
	return LEADS.get(night, [])


static func retort(a: int, boss_id: String) -> String:
	return String(RETORTS.get(a, {}).get(boss_id, ""))


static func epilogue(a: int) -> String:
	return String(EPILOGUES.get(a, ""))
