# The Last Pass: 10,000 to 1

**Status:** design only, nothing built yet. Art style is waiting on the owner's references in `art-reference/`.

**Pitch:** You are King Leonidas. Hold the Hot Gates with a handful of Spartans against an army that never ends. You will fall. The question is how many fall first.

**Genre:** Solo third-person action, endless waves, high score chase. A run lasts about 8-20 minutes.

## Mechanics

Core loop: block, strike, build Glory, unleash a power, reform the line, choose a blessing, face a bigger wave.

| Action | Keyboard and mouse | Touch |
|---|---|---|
| Move / look | WASD / mouse | Left stick / drag right side |
| Light / heavy attack | LMB / hold LMB | ATTACK tap / hold |
| Block | RMB | SHIELD |
| Dodge roll | SPACE | DODGE |
| Sprint | SHIFT | Push stick to edge |
| Shield bash / throw spear | F / E | BASH / THROW |
| Spear / sword | 1 / 2 | SWAP |
| Order: shield wall / charge | Q / R | WALL / CHARGE |
| Wrath of the Gods | C | WRATH |
| Pause | ESC | Pause icon |

| # | Weapon or ability | Behavior |
|---|---|---|
| 1 | Spear | Long reach, pierces 2 enemies. Heavy is a lunge |
| 2 | Sword | Fast 3-hit combo. Heavy is a wide spin |
| 3 | Shield | Blocks the front and drains stamina. A last-moment block parries and staggers |
| 4 | Bash | Knocks enemies back, or off the cliff. 3s cooldown |
| 5 | Spear throw | Heavy damage. Carry 3, refill between waves |
| 6 | Shield Wall | Spartans lock shields around you for 8s and stop arrows. 20s cooldown |
| 7 | Charge | Spartans surge and knock down the front rank. 25s cooldown |
| 8 | Wrath | At full Glory: 6s of slow motion, double damage and lightning strikes |

**Spartans:** 12 fight beside you. They can die, and 2 reinforcements arrive after each wave, up to 12. The rest of the 300 are the reserve. When it runs dry, you stand alone.

| Enemy | First wave | Behavior |
|---|---|---|
| Levy | 1 | Weak, attacks in crowds |
| Archer | 2 | Marks the ground, then fires volleys |
| Shieldbearer | 3 | Blocks light attacks. Break with a heavy or bash |
| Immortal | 4 | Masked and fast, dodges and combos |
| Beast rider | 6 | Charges in a straight line. Dodge it |

**Bosses, every 5th wave, repeating stronger:** the Bronze Giant (slams), the War Elephant (tramples, weak legs), the God-King's Champion (twin blades, summons Immortals).

**Blessings, pick 1 of 3 after each wave:** Ares (+15% damage), Athena (wider parry timing), Hermes (+10% speed), Apollo (heal on kill), Zeus (chain lightning on heavy hits), Hephaestus (+1 spear), Hades (survive death once).

**Scaling:** wave 1 has 20 enemies, and each wave adds about 25%. Up to about 100 on screen, dropping automatically on slower devices, with armies marching behind them.

## Art direction

Owner-supplied, mythology style. To be locked from the images in `art-reference/`. All characters are original, with no movie likenesses, logos or quotes.

## Level: The Hot Gates

A narrow coastal pass with a cliff wall on the left and a sheer drop to the sea on the right. Landmarks: broken Phocian wall at your back, steaming hot springs, a lion statue, Persian ships offshore. Light moves from dawn to storm to blood-red night. The run ends when Leonidas falls.

## Sound

War drums that build with the wave, low choir, lyre in the menu, surf and wind. Effects: bronze clang, parry ring, spear whoosh, arrow volley, Spartan shouts, elephant roar, thunder.

## On-screen text

- **Menu:** "THE LAST PASS", "10,000 TO 1", "STAND AND FIGHT", "CONTROLS", "BEST STAND: WAVE X", "v1.0"
- **Start:** "Click to lock the mouse"
- **HUD:** health, stamina, "GLORY", "SPEARS X", "SPARTANS X", "WAVE X", "FALLEN X", "ODDS X TO 1"
- **Callouts:** "WAVE X", "PARRY!", "SHIELD WALL!", "CHARGE!", "WRATH READY", "YOU STAND ALONE"
- **Between waves:** "THE LINE HOLDS", "CHOOSE A BLESSING"
- **Pause:** "PAUSED", "BACK TO BATTLE", "QUIT"
- **Death:** "YOUR LEGEND ENDURES", "WAVES HELD", "ENEMIES FELLED", "BEST COMBO", "FIGHT AGAIN"

## Tech and launch

- Three.js, plain JavaScript, no build step. Best score is saved on the device.
- All source lives in this `300/` folder. Hosting through Higgsfield is proposed, not yet approved.
- **Thumbnail:** Leonidas in silhouette with a crimson cape facing an endless army, title baked in. **Icon:** crested helmet on a gold shield.
- **Description:** "Hold the pass. Command your Spartans. Defy an endless army in a living Greek myth."
