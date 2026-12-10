extends RefCounted
## STORY: the campaign's readable notes and the safe codes (docs/CAMPAIGN_TREATMENT.md §10).
## Data only: no UI, no furniture. The RE-style interaction agent's note reader, drawers and safes
## hook in through the static API below. Nothing here touches the scene tree.
##
## ---------------------------------------------------------------- API (all static)
##   const NotesData = preload("res://scripts/story/notes_data.gd")
##
##   NotesData.notes_for(night, location, exact := true) -> Array[Dictionary]
##       Notes to place at `location` on campaign night `night` (1..9; Act I = 1-3, Act II = 4-6,
##       Act III = 7-9; see campaign.gd campaign_night()). exact = false also returns every note for
##       that location from earlier nights (a replayed act leaves its old notes lying around).
##       night 0 = any night.
##   NotesData.notes_at(location) -> Array          every note for a location, any night
##   NotesData.note(id) -> Dictionary               one note ({} if unknown)
##   NotesData.all_notes() -> Array                 every note, in campaign order
##   NotesData.code_for(safe_id) -> String          the safe's code ("" if unknown); always 4 digits
##   NotesData.check_code(safe_id, entered) -> bool  true when `entered` opens it (spaces ignored)
##   NotesData.safe_ids() -> Array                   every safe id
##   NotesData.safe(safe_id) -> Dictionary           {code, location, night, hint_note, label}
##   NotesData.hint_for(safe_id) -> Dictionary       the note that gives its code away ({} if none)
##   NotesData.locations() -> Array                  the location ids below
##
## The furniture (world/searchable.gd + search_spots.gd) uses two more:
##   NotesData.for_building(building_id, act) -> Array[String]   campaign note ids to hide in that
##       building's drawers this act (search_spots BUILDINGS ids; "street_N" gets the N-th street note)
##   NotesData.code_for_building(building_id, act, digits) -> String   the campaign's code for that
##       building's safe this act ("" = keep the Hunt's random code)
## Searchable puts a campaign note in a container as "note:@<id>" and reads it with note_text().
##
## A note: {id, title, body, act, night, location, kind, safe?}. `body` is plain text with "\n"
## line breaks, written to be read in a few seconds. `kind` is a hint for the reader's look:
## "note" | "letter" | "log" | "card" | "photo" | "clipping" | "label". `safe` (optional) is the
## safe id whose code the note reveals.
##
## Location ids (the existing spaces): "cemetery" (St. Roch's grounds, Amos's yard), "office" (the
## night-watch office), "club" (Sanguine's lobby and dance floor), "den" (Sanguine's blood den),
## "subway" (the Vesper Line station), "manor" (Belle Rive), "clocktower" (the Vesper Clock Tower),
## "undercroft" (the Undercroft Depths), "streets" (anywhere outdoors: caches, captives, bodies),
## "lair" (the hub).

const LOCATIONS := ["cemetery", "office", "club", "den", "subway", "manor", "clocktower", "undercroft", "streets", "lair"]

## Safe id -> {code, location, night (first night it matters), hint_note, label}.
const SAFES := {
	"office_key_cabinet": {"code": "158", "location": "office", "night": 1, "hint_note": "lionel_log", "label": "The watch strongbox", "building": "office"},
	"sanguine_office_safe": {"code": "4071", "location": "club", "night": 2, "hint_note": "bar_napkin", "label": "Marcus Crane's safe", "building": "club"},
	"den_cage_lock": {"code": "0226", "location": "den", "night": 2, "hint_note": "coat_check", "label": "Cage padlock"},
	"subway_token_booth": {"code": "385", "location": "subway", "night": 4, "hint_note": "booth_log", "label": "Token booth strongbox", "building": "subway"},
	"manor_music_box": {"code": "0314", "location": "manor", "night": 5, "hint_note": "birth_record", "label": "The nursery music box"},
	"manor_master_strongbox": {"code": "1031", "location": "manor", "night": 5, "hint_note": "rive_household", "label": "The study safe", "building": "manor"},
	"clocktower_strongbox": {"code": "1210", "location": "clocktower", "night": 8, "hint_note": "ringer_card", "label": "The bell-loft strongbox", "building": "tower"},
	"undercroft_reliquary": {"code": "7379", "location": "undercroft", "night": 3, "hint_note": "lacombe_log", "label": "The reliquary", "building": "depths"},
	"lair_nia_lockbox": {"code": "0915", "location": "lair", "night": 5, "hint_note": "nia_memo", "label": "Nia's lockbox"},
}

const NOTES := [
	# ------------------------------------------------ ACT I — THE BROKEN ACCORD (nights 1-3)
	{"id": "lionel_log", "title": "Night Watch Log, St. Roch", "kind": "log", "act": 1, "night": 1, "location": "office", "safe": "office_key_cabinet",
		"body": "1:58  Cam 4. Vasseur vault open again.\n2:10  Walked over. Shut. Locked. Chained.\n1:58  Open.\nSame minute every night. I set the strongbox\nto it so I stop doubting myself.\n— L. Batiste"},
	{"id": "vasseur_card", "title": "Vault Card: VASSEUR", "kind": "card", "act": 1, "night": 1, "location": "cemetery",
		"body": "VASSEUR, family of. Perpetual care.\nLast interment: Armand, Duke. (No date. No body\ndelivered. Paid in full, in cash, by a lady.)"},
	{"id": "hollow_notice", "title": "Funeral Notice", "kind": "clipping", "act": 1, "night": 1, "location": "streets",
		"body": "THADDEUS HOLLOW, 61, of Hollow Pines.\nHusband of Wren. Father of Boone.\nServices at the Pines, Saturday, sundown.\nThe family asks: no flowers. Names."},
	{"id": "keeper_tally", "title": "Chalk Tally on Amos's Shed", "kind": "note", "act": 1, "night": 1, "location": "cemetery",
		"body": "Dug: |||| |||| |||| |||| |||| ||\nFilled: |||| ||\nSomebody else is filling the rest."},
	{"id": "duke_invite", "title": "Torn Invitation", "kind": "card", "act": 1, "night": 2, "location": "streets",
		"body": "The Velvet Court requests the pleasure of\nDUKE ARMAND VASSEUR\nat SANGUINE, after midnight.\nDress: black. Appetite: optional."},
	{"id": "marcus_ledger", "title": "Marcus Crane's Ledger", "kind": "log", "act": 1, "night": 2, "location": "club",
		"body": "Vasseur — VIP, the den, 4 bags. Paid.\nGrey lady — paid in 1952 coin (!)\n  asked where the Duke sleeps. Told her.\n  asked about the Daywalker. Told her that too.\nShe tipped. Nobody tips."},
	{"id": "bar_napkin", "title": "Bar Napkin", "kind": "note", "act": 1, "night": 2, "location": "club", "safe": "sanguine_office_safe",
		"body": "40 71\nM. says don't.\nM. says don't write it on a napkin."},
	{"id": "coat_check", "title": "Coat-Check Ticket", "kind": "card", "act": 1, "night": 2, "location": "den", "safe": "den_cage_lock",
		"body": "SANGUINE  ·  No. 0226\nOne grey cape (old). One pair of gloves.\nCollected 3:40 a.m. by \"the lady's man.\"\n(Same number as the cage. Ha.)"},
	{"id": "nephew_scrawl", "title": "Scratched Inside the Cage", "kind": "note", "act": 1, "night": 2, "location": "den",
		"body": "Lady in grey took Uncle Thad's ring off\nbefore they took him. Said she'd need it later.\nTell Mama Wren. — J."},
	{"id": "lacombe_log", "title": "Surgical Log, p. 41 (torn)", "kind": "log", "act": 1, "night": 3, "location": "undercroft", "safe": "undercroft_reliquary",
		"body": "Lot 7 of the Lantern serum to G.M.,\n3 a.m., Port Vesper General, 1979.\nMother lost. Infant thrives. Infant does not burn.\nGod forgive us. The cord blood is in the reliquary.\n— H. Lacombe"},
	{"id": "vigil_roll", "title": "Vigil Roll Call", "kind": "log", "act": 1, "night": 3, "location": "undercroft",
		"body": "Oct. 31, 1989. Midnight watch.\nAnselm — present. Robichaux — present.\nLavergne — present. Tell (lay keeper) — absent.\nCrowe — present.\n(No entries after this line.)"},
	{"id": "crowe_diary", "title": "Silas Crowe's Pocket Diary", "kind": "note", "act": 1, "night": 3, "location": "undercroft",
		"body": "She says I'm the copy.\nShe says the first one was born in a car park\nand never had to earn it.\nI am going to find him and ask him if it hurts."},
	# ------------------------------------------------ ACT II — THE LANTERN (nights 4-6)
	{"id": "court_memo", "title": "Court Memorandum, 1952", "kind": "letter", "act": 2, "night": 4, "location": "subway",
		"body": "The Accord is renewed at the price agreed.\nHer Grace goes to the Lantern at dawn.\nShe is not to be told who signed.\n— L.D."},
	{"id": "booth_log", "title": "Token Booth Logbook", "kind": "log", "act": 2, "night": 4, "location": "subway", "safe": "subway_token_booth",
		"body": "Last shift before they sealed the spur.\nFloat: 385 tokens. Set the box to it.\nSomething walked out of the south tunnel\nin a grey dress. Didn't take a token."},
	{"id": "spur_map", "title": "Hand-Drawn Map", "kind": "note", "act": 2, "night": 4, "location": "subway",
		"body": "VESPER LINE  —  sealed 1890s spur  —>  ST. JEROME\n(under the plaza well)\nGate at the far end opens from the bell.\nThe Vigil wired everything to the bell."},
	{"id": "birth_record", "title": "Birth Record, Port Vesper General", "kind": "card", "act": 2, "night": 5, "location": "manor", "safe": "manor_music_box",
		"body": "MARROW, infant male. Ward 3, bed 14.\nMother: Grace Marrow, RN (deceased).\nFather: Isaac Marrow.\nIn the margin, in violet ink: \"Mine.\""},
	{"id": "rive_household", "title": "Madame Rive's Household Book", "kind": "log", "act": 2, "night": 5, "location": "manor", "safe": "manor_master_strongbox",
		"body": "Her Grace came home to Belle Rive on the 31st\nof October. I have kept the date on her strongbox.\nDeliveries from St. Roch: Tuesdays. Signed A.T.\nShe asks after the boy every night."},
	{"id": "unsent_letter", "title": "Letter, Never Sent", "kind": "letter", "act": 2, "night": 5, "location": "manor",
		"body": "Lucien,\nThey bled me twenty-seven years to make a weapon,\nand then the weapon was born.\nI have him now, in all but blood. Soon in that too.\nDo stay indoors.\n— S."},
	{"id": "nia_memo", "title": "Note in Nia's Hand", "kind": "note", "act": 2, "night": 5, "location": "lair", "safe": "lair_nia_lockbox",
		"body": "Sept. 15. Sample 112.\nThere's someone else in his blood. Old. Female.\nNot a contaminant.\nDon't tell him. Not yet. Not like this."},
	{"id": "lionel_tape", "title": "Tape Label", "kind": "label", "act": 2, "night": 6, "location": "office",
		"body": "CAM 4  ·  10/31/89  ·  23:40-00:20\nDO NOT TAPE OVER.\nDO NOT SHOW AMOS."},
	{"id": "amos_notebook", "title": "Amos's Notebook", "kind": "note", "act": 2, "night": 6, "location": "cemetery",
		"body": "June would have been fifty this spring.\nThe lady says soon. The lady says one more.\nDug two tonight. One for the lady.\nOne for whoever needs it."},
	{"id": "vigil_keys", "title": "Tag on a Vigil Key Ring", "kind": "card", "act": 2, "night": 6, "location": "cemetery",
		"body": "ST. JEROME — crypt, reliquary, bell loft,\nsouth tunnel gate (the boy's place).\nOne hook is empty."},
	# ------------------------------------------------ ACT III — DAYBREAK (nights 7-9)
	{"id": "marcus_receipt", "title": "Receipt Book, Sanguine", "kind": "log", "act": 3, "night": 7, "location": "subway",
		"body": "Hold the spur. Three nights.\nPaid: 1952 coin, a great deal of it.\nNote to self: find out what 1952 coin is worth\nto a man with no head."},
	{"id": "ringer_card", "title": "Bell-Ringer's Card", "kind": "card", "act": 3, "night": 8, "location": "clocktower", "safe": "clocktower_strongbox",
		"body": "The hands stopped at twelve, in October,\nthe night the Vigil fell. The box is set to\nthe hour and the month, so we never forget.\nRing twelve and the spur opens."},
	{"id": "isaac_letter", "title": "Letter to a Boy, Never Delivered", "kind": "letter", "act": 3, "night": 8, "location": "clocktower",
		"body": "Son,\nYour mother's name was Grace. You'll want to know that.\nYou don't burn. I'm sorry. I'm not sorry.\nIf the Vigil comes asking, you never heard of me.\n— I.M."},
	{"id": "last_page", "title": "The Lantern's Last Page", "kind": "log", "act": 3, "night": 9, "location": "undercroft",
		"body": "Subject: S. Duvall. Draw 1,404.\nShe asked my name today. I told her.\nShe said she'd remember it.\n— H.L., 1979"},
]


## search_spots.gd building id -> the location ids its drawers hold.
const BUILDING_LOCATIONS := {"manor": ["manor"], "office": ["office", "cemetery"], "tower": ["clocktower"],
	"subway": ["subway"], "club": ["club", "den"], "depths": ["undercroft"]}


static func act_of_night(night: int) -> int:
	return clampi((night - 1) / 3 + 1, 1, 3)


static func for_building(building_id: String, act: int) -> Array:
	var out := []
	if building_id.begins_with("street_"):
		var street := []
		for n in NOTES:
			if n.location == "streets" and act_of_night(int(n.night)) == act:
				street.append(n.id)
		var k := int(building_id.substr(7))
		return [street[k]] if k < street.size() else []
	var locs: Array = BUILDING_LOCATIONS.get(building_id, [])
	for n in NOTES:
		if n.location in locs and act_of_night(int(n.night)) == act:
			out.append(n.id)
	return out


static func code_for_building(building_id: String, act: int, digits: int) -> String:
	for id in SAFES:
		var sf: Dictionary = SAFES[id]
		if String(sf.get("building", "")) == building_id and act_of_night(int(sf.night)) == act and String(sf.code).length() == digits:
			return String(sf.code)
	return ""


static func all_notes() -> Array:
	return NOTES.duplicate(true)


static func note(id: String) -> Dictionary:
	for n in NOTES:
		if n.id == id:
			return (n as Dictionary).duplicate(true)
	return {}


## Notes for a location on a campaign night (1..9). exact = false: that night and every earlier one.
static func notes_for(night: int, location: String, exact := true) -> Array:
	var out := []
	for n in NOTES:
		if n.location != location:
			continue
		var nn := int(n.night)
		if night <= 0 or nn == night or (not exact and nn <= night):
			out.append((n as Dictionary).duplicate(true))
	return out


static func notes_at(location: String) -> Array:
	return notes_for(0, location)


static func safe_ids() -> Array:
	return SAFES.keys()


static func safe(safe_id: String) -> Dictionary:
	return (SAFES.get(safe_id, {}) as Dictionary).duplicate(true)


static func code_for(safe_id: String) -> String:
	return String(SAFES.get(safe_id, {}).get("code", ""))


static func check_code(safe_id: String, entered: String) -> bool:
	var c := code_for(safe_id)
	return c != "" and entered.replace(" ", "").strip_edges() == c


static func hint_for(safe_id: String) -> Dictionary:
	return note(String(SAFES.get(safe_id, {}).get("hint_note", "")))


static func locations() -> Array:
	return LOCATIONS.duplicate()
