extends RefCounted
## The controls list shown on the Controls screen (main menu and pause menu).
## Data only: add a row here when a binding is added in main.gd `_setup_input()`
## (or by another system). Rows are [action, keyboard / mouse, controller].
## A row whose first element starts with "#" is a section heading.
## Buttons are bracket tokens drawn as glyphs (ui/glyphs.gd): keycaps in the keyboard column, the
## pad's own buttons in the controller column (Xbox names; PlayStation pads show their symbols).

const ROWS := [
	["# Movement", "", ""],
	["Move", "[W][A][S][D] / arrows", "[LS]  ([D-left])"],
	["Camera", "[Mouse]", "[RS]"],
	["Walk (stick: tilt part way)", "[Alt] / [Z] (toggle)", "Tilt [LS] part way"],
	["Sprint", "[Shift]", "[LT] (hold)"],
	["Crouch / stand (quieter: enemies notice you later)", "[X]  ([Ctrl] on desktop)", "[D-down]"],
	["Jump (double jump)", "[Space]", "[A]"],
	["# Combat", "", ""],
	["Blade combo (3 hits)", "[LMB] / [J]", "[X]  or  [RT]"],
	["Charged slash (hold attack)", "Hold [LMB] / [J]", "Hold [X]  or  [RT]"],
	["Thrust (attack out of a Blood Dash)", "Dash, then attack", "Dash, then attack"],
	["Running slash (attack while sprinting)", "[Shift] + attack", "[LT] + attack"],
	["Execute a staggered enemy", "Attack next to it", "Attack next to it"],
	["Parry (during an enemy's wind-up)", "[C] / [Mouse 4]", "[L3]"],
	["Lock on / off (flick to switch target)", "[Q] / [MMB]", "[R3]"],
	["Blood Dash (3 charges, costs stamina)", "[RMB] / [K]", "[B]"],
	["Weapon Art (each weapon type its own)", "[V] / [Mouse 5]", "[D-up]"],
	["Kick (knocks back; breaks a guard mid wind-up)", "[F]", "[D-right]"],
	["# Special combos", "", ""],
	["Chain finisher", "Attack, attack, HOLD attack", "[X] [X] hold [X]"],
	["Blood Chain (spends 12 blood)", "[V] right after the 3rd hit", "[D-up] right after the 3rd hit"],
	["Heavy after a dodge", "Dash, then hold attack", "[B], then hold [X]"],
	["Sprint heavy", "Sprint + hold attack", "[LT] + hold [X]"],
	["Jump cut / Plunge", "Attack in the air / hold it", "[X] in the air / hold it"],
	["Riposte", "Attack right after a parry", "[X] right after a parry"],
	["# Kicks (every weapon)", "", ""],
	["Kick, cut (a leaping cut down)", "[F], then attack", "[D-right], then [X]"],
	["Roundhouse", "[F] [F]", "[D-right] twice"],
	["Spinning heel finisher", "Attack, attack, [F]", "[X] [X] [D-right]"],
	["Flying kick", "[F] while sprinting or in the air", "[D-right] sprinting or in the air"],
	["Bite a staggered enemy", "[E]", "[Y]"],
	["# System", "", ""],
	["Pause menu", "[Esc]", "[Back] (inside the Coat)"],
	["Restart after death", "[R]", "[Start]"],
	["# World", "", ""],
	["Interact / take loot", "[E]", "[Y]"],
	["Drink bagged blood (Undercroft)", "[F] (at the blood bank)", "[LB]"],
	["Quick-use slots 1 / 2", "[1] / [2]", "[LB] / [RB]"],
	["Rain on / off", "[T]", "[Back] (outside a Hunt)"],
	["# The Hunt", "", ""],
	["Map (doesn't pause)", "[M]", "[Back] / [Touchpad]"],
	["Keep vigil / trade / pry a coffin", "[E]", "[Y]"],
	["Skip the Descent", "[Space] / [LMB]", "[A] or [X]"],
	["# The Coat (inventory)", "", ""],
	["Open / close the Coat", "[Tab] / [I]", "[Start]"],
	["Equip", "[Enter] / click", "[A]"],
	["Use", "[U]", "[Y]"],
	["Drop", "[X] / [Del]", "[X]"],
]

const NOTES := "Interact and Bite share a button: next to a staggered enemy, Bite wins.\nF kicks in the street; at the Undercroft's blood bank it drinks.\nLB drinks bagged blood when you are at the Undercroft, otherwise it quick-uses slot 1.\nControllers: Xbox, PlayStation and Switch Pro (button icons follow the pad; Options can force them). Press any button to wake one in a browser."
