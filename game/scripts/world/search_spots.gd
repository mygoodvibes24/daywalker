extends RefCounted
## Where the searchable furniture stands (world/searchable.gd), building by building, and what the
## notes say. A spot: [type, position, yaw in degrees (the front faces (sin yaw, 0, cos yaw)), lock,
## contents]. Positions are in the frame node's space (Belle Rive: house-local; the rest: world).
## "frame" / "vis" name nodes searchable.gd resolves (_resolve): the frame gives the coordinates and
## the baked light pools, vis hides the furniture with the interior it belongs to.
##
## Locks: "" | "pick" | "key:ID" | "code" | "sealed". Contents ("" = rolled by tier when opened):
## "key:ID", "note:ID", "item:ID[:n]", "tier:minor|major|safe|medicine", "pry", "empty".
## Every building's safe opens to its own code, new each Hunt, written on one of its notes ({code}).
## tests/search_checks.gd validates every spot against the colliders, the floor and the reach.

const BUILDINGS := [
	# ---------------------------------------------------------------- Belle Rive (house-local, F0 1.05, F1 6.2)
	{"id": "manor", "name": "Belle Rive", "frame": "manor", "vis": "manor_interior", "amb": 0.3, "code_len": 4,
		"spots": [
			["drawers", Vector3(-5.0, 1.05, 2.6), 180.0, "", ""], # the parlour, under the front window
			["cabinet", Vector3(-3.66, 1.05, -3.4), -90.0, "pick", ""], # the pantry, against the hall wall
			["cabinet", Vector3(6.37, 1.05, 1.9), -90.0, "key:manor_china", "tier:major"], # the dining room's china cabinet
			["footlocker", Vector3(-4.42, 6.2, 0.5), 90.0, "", "key:manor_china,tier:minor"], # bedroom 1, at the foot of the bed
			["wardrobe", Vector3(-3.72, 6.2, -3.6), -90.0, "sealed", "tier:safe"], # bedroom 2, warped by the damp
			["safe", Vector3(6.2, 6.2, 2.5), 180.0, "code", ""], # the study
			["drawers", Vector3(5.0, 6.2, -2.82), 180.0, "", "note:lore_manor,tier:minor"], # the master bedroom's dresser
		],
		"notes": [
			["code_manor", Vector3(-3.65, 6.95, -1.45), 80.0], # on the vanity in bedroom 1
		]},
	# ---------------------------------------------------------------- St. Roch's night-watch office (world)
	{"id": "office", "name": "St. Roch Office", "frame": "office", "amb": 0.42, "code_len": 3,
		"spots": [
			["locker", Vector3(7.0, 0.08, 100.8), 0.0, "pick", "tier:major"],
			["medicine", Vector3(8.4, 0.08, 100.62), 0.0, "", ""],
			["strongbox", Vector3(11.52, 0.08, 105.75), -90.0, "code", ""],
		],
		"notes": [
			["code_office", Vector3(11.0, 0.785, 104.25), -80.0], # on the watch desk
			["lore_office", Vector3(10.95, 0.785, 102.6), -100.0],
		]},
	# ---------------------------------------------------------------- the Vesper Clock Tower (world)
	{"id": "tower", "name": "Vesper Clock Tower", "frame": "tower", "amb": 0.36, "code_len": 4,
		"spots": [
			["toolchest", Vector3(46.26, 0.1, 73.3), 90.0, "", ""], # the entrance hall
			["cabinet", Vector3(53.77, 6.0, 69.5), -90.0, "pick", ""], # the pendulum room
			["toolchest", Vector3(46.25, 12.0, 71.1), 90.0, "", "note:lore_tower,tier:minor"], # by the workbench
			["safe", Vector3(48.0, 18.0, 73.68), 180.0, "code", ""], # the top room
		],
		"notes": [
			["code_tower", Vector3(47.05, 12.93, 69.5), 95.0], # on the workbench
		],
		"whetstones": [[Vector3(47.0, 12.0, 67.9), 90.0]]},
	# ---------------------------------------------------------------- the Vesper Line station (world)
	{"id": "subway", "name": "Velvet Mile Station", "frame": "subway", "vis": "subway_deep", "amb": 0.28, "code_len": 3,
		"spots": [
			["locker", Vector3(153.5, -4.2, -67.74), 0.0, "pick", ""],
			["locker", Vector3(154.06, -4.2, -67.74), 0.0, "", "note:lore_subway,tier:minor"],
			["strongbox", Vector3(154.08, -4.2, -61.4), -90.0, "code", ""], # the token booth's drop box
			["medicine", Vector3(158.92, -4.2, -58.8), -90.0, "", ""],
		],
		"notes": [
			["code_subway", Vector3(154.45, -3.04, -63.4), -90.0], # on the booth counter
		]},
	# ---------------------------------------------------------------- Sanguine (world)
	{"id": "club", "name": "Sanguine", "frame": "club", "vis": "club_deep", "amb": 0.3, "code_len": 4,
		"spots": [
			["safe", Vector3(177.0, -4.2, -41.68), 0.0, "code", ""], # behind the bar's west end
			["locker", Vector3(197.74, -4.2, -40.5), -90.0, "pick", ""], # staff lockers
			["locker", Vector3(197.74, -4.2, -39.94), -90.0, "", "tier:minor"],
			["footlocker", Vector3(179.25, -7.0, -6.0), 90.0, "sealed", "tier:safe"], # the blood den
			["cabinet", Vector3(197.76, -7.0, -9.0), -90.0, "", "note:lore_club,tier:major"],
		],
		"notes": [
			["code_club", Vector3(180.4, -3.035, -40.0), 10.0], # on the bar
		]},
	# ---------------------------------------------------------------- the Undercroft Depths (world)
	{"id": "depths", "name": "The Undercroft Depths", "frame": "depths", "vis": "depths_hall", "amb": 0.26, "code_len": 4,
		"spots": [
			["medicine", Vector3(8.92, -9.0, 20.6), -90.0, "", "tier:medicine"],
			["footlocker", Vector3(8.72, -9.0, 23.5), -90.0, "pick", ""],
			["strongbox", Vector3(-8.7, -9.0, 35.5), 90.0, "code", ""],
			["cabinet", Vector3(-8.75, -9.0, 22.0), 90.0, "", "note:lore_depths,tier:minor"],
		],
		"notes": [
			["code_depths", Vector3(-7.6, -9.0, 30.0), 70.0],
		],
		"whetstones": [[Vector3(8.6, -9.0, 27.0), -90.0]]},
]

## Street spots are found at run time (searchable.gd _place_street): containers against alley walls.
const STREET_COUNT := 8
const STREET_TYPES := ["footlocker", "toolchest", "locker", "footlocker", "toolchest", "drawers", "footlocker", "locker"]
const STREET_LOCKS := ["", "pick", "", "", "pick", "", "sealed", "pick"]

const NOTES := {
	"code_manor": {"title": "To my Celestine",
		"body": "The study safe is set to our day again: {code_spaced}. Do not write it down, my love, and do not leave this letter where the help can read it.\n\nThe gentleman from the Court asks after the house. I told him Belle Rive is not for sale. He smiled as if he already owned the stairs.\n\n- A."},
	"lore_manor": {"title": "Ledger, final page",
		"body": "Paid in full: the levee crew, the priest, the doctor.\n\nOwed: one daughter, at the Countess's pleasure.\n\nShe was supposed to be dead a hundred years. She walked up the drive at sundown like she'd only stepped out for air."},
	"code_office": {"title": "Note to self",
		"body": "Strongbox: {code}.\nBecause I KEEP forgetting.\n\nRounds every two hours. Stay out of row 14 after midnight. Coffee's in the cabinet. If the phone rings and nobody's there, hang up and don't call back.\n\n- Lionel"},
	"lore_office": {"title": "Night log, Oct. 9",
		"body": "02:10  Gate chain cut again.\n02:40  Plots 14 and 15 open. Dirt thrown OUT, not in.\n03:15  Tall man in a long coat by the angel. Didn't run. Nodded at me like we'd met.\n03:16  Decided we had."},
	"code_tower": {"title": "Keeper's reminder",
		"body": "The upper box opens to the minute the old clock stopped in '27, read straight across: {code}.\n\nOil the escape wheel on Sundays. Never ring the bell after dark, no matter who asks you to. They will ask."},
	"lore_tower": {"title": "A child's drawing",
		"body": "Crayon on the back of a tide table: the tower, a black sun over it, and a man with no shadow standing at the door.\n\nUnder it, in a careful hand: THE DAY MAN CAME AND THE BELL WAS QUIET."},
	"code_subway": {"title": "Booth 3, nights",
		"body": "Drop box is {code}. Empty it before the 1:40 or the night crew helps themselves.\n\nDo not open the platform doors for anyone after the last car. Anyone. I don't care how nicely they're dressed."},
	"lore_subway": {"title": "Transit memo, 1958",
		"body": "Effective immediately the Velvet Mile platform is closed to the public. Staff are reminded that the line's 'night cars' are not on any timetable, are not our concern, and are not to be boarded.\n\nCondolences to the family of Mr. Pruitt."},
	"code_club": {"title": "From the desk of M.C.",
		"body": "Floor safe behind the bar: {code}. Change it after the weekend.\n\nAnd tell the new girl the den is VIP. If she goes down those stairs again, she doesn't come back up as staff.\n\n- Velvet"},
	"lore_club": {"title": "Tonight's pour",
		"body": "SANGUINE  ·  RESERVE LIST\n\nThe Debutante (AB-, 19, very fresh)\nThe Night Shift (O+, over-caffeinated)\nThe Pack Run (do not serve to the Countess's guests)\n\nCourtesy of the house: one bite of anything on the floor."},
	"code_depths": {"title": "Carved in the wall",
		"body": "Under the names, older than the rest, scratched with a blade:\n\nTHE VIGIL KEEPS ITS OATH IN THE BOX OF NAMES.\n{code_spaced}\n\nAnd under that, fresher, in the same hand that cut Crowe off the wall: I KEPT IT LONGER THAN ANY OF THEM."},
	"lore_depths": {"title": "A torn page",
		"body": "Grace, if this finds the boy: he is not what they'll say he is. The sun takes him in. It never took me.\n\nTell him the Vigil was real once. Tell him we failed, and that he doesn't have to.\n\n- S.C."},
	"street_1": {"title": "Eviction notice",
		"body": "To the occupant: rent is three weeks late and the landlord will no longer accept payment 'after sundown only'. Remove your coffins from the cellar by Friday."},
	"street_2": {"title": "Flyer",
		"body": "HAVE YOU SEEN THIS MAN?\nTall. Long dark coat. Dark glasses at night.\nIf seen, do NOT approach. Call Det. S. Reyes, Port Vesper Homicide."},
}
