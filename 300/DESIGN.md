# The Last Pass: 10,000 to 1

**Status:** first playable version built in `game/`. Look: 2.5D, made from cut-outs of the owner's own pages in `art-reference/`, seen from behind Perseus like the in-game picture on page 9.

**Pitch:** You are Perseus. Hold the Hot Gates beside King Leonidas and a handful of Spartans against an army that never ends. You will fall. The question is how many fall first.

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

**Spartan classes** (the 12 are 4 shield-bearers, 4 spear warriors, 3 elite hoplites and 1 veteran):

| Class | Gear | Role |
|---|---|---|
| Shield-bearer | Oversized shield, short blade, crouched stance | Anchors the line and protects allies |
| Spear warrior | Long spear, no shield | Reach and flank control |
| Elite hoplite | Sword and shield, full armor | Strongest all-round fighter |
| Battle-worn veteran | Axe, bareheaded, gray beard, torn cloak | Relentless, hits harder when wounded |

**Decided by the owner:** the player is Perseus. King Leonidas (the bearded, laurel-crowned king on page 2) fights beside him.

| Enemy | First wave | Behavior |
|---|---|---|
| Levy | 1 | Poor black-clad fighter. Weak, attacks in crowds |
| Archer | 2 | Marks the ground, then fires volleys |
| Shieldbearer | 3 | Blocks light attacks. Break with a heavy or bash |
| Immortal | 4 | Masked and fast, dodges and combos |
| Beast rider | 6 | Charges in a straight line. Dodge it |

**Bosses, every 5th wave, repeating stronger:** the Bronze Giant (slams), the War Elephant (tramples, weak legs), the God-King's Champion (twin blades, summons Immortals).

**Blessings, pick 1 of 3 after each wave:** Ares (+15% damage), Athena (wider parry timing), Hermes (+10% speed), Apollo (heal on kill), Zeus (chain lightning on heavy hits), Hephaestus (+1 spear), Hades (survive death once).

**Divine relics, one after each boss, kept for the rest of the run:**

| Relic | Effect |
|---|---|
| Golden Laurel | Glory builds 25% faster |
| Winged Sandals | Dodge goes twice as far and costs no stamina |
| Head of Medusa | Wrath also turns nearby enemies to stone for 3s. Bosses are slowed instead |
| Amulet of Light | Health slowly refills between hits |

After all four are earned, later bosses give two blessings instead.

**Shields, unlocked by best wave and chosen before a run:**

| Shield | Unlock | Bonus |
|---|---|---|
| Medusa | From the start | Parries stagger for longer |
| Lambda | Reach wave 5 | Shield Wall lasts 3s longer |
| Pegasus | Reach wave 10 | Shield bash becomes a leaping strike |

**Scaling:** wave 1 has 20 enemies, and each wave adds about 25%. Up to about 100 on screen, dropping automatically on slower devices, with armies marching behind them.

## Art direction

References: `art-reference/01-visual-direction.png` (overall look), `art-reference/02-heroes-of-sparta.png` (heroes, Spartan classes, gear), `art-reference/03-persian-warriors.png` (enemy army), `art-reference/06-arsenal.png` (weapons, shields, armor, relics, materials).

**Locked style:** painterly realism with bold graphic shapes, high-contrast light and bronze-and-crimson drama. Heroic, brutal and mythic. Rough brush and parchment texture over everything, with deep near-black shadows.

- **Palette:** parchment cream, aged bronze, blood crimson, charcoal. Lightning gold is saved for divine power.
- **Perseus (player):** bareheaded, dark curls, scarred, engraved bronze cuirass, torn crimson cape with gold meander trim, lion-face greaves, short straight leaf-shaped sword, large round shield with a Medusa relief.
- **Spartans:** bronze Corinthian helmets with crimson crests, crimson cloaks, round shields with a red lambda, heroic but realistic proportions, worn bronze and leather. Each class has its own silhouette (see Spartan classes).
- **Persians:** an all-black army. Black turbans, face wraps with only the eyes showing, long layered black robes and cloaks, broad belts with a round bronze buckle, black boots and gloves. Leaf-bladed spears, round black shields and tall black banners, both with a bronze winged emblem.
  - **Levy:** ragged robe, spear only, no shield, armor or bronze.
  - **Archer:** bow and quiver, shorter cloak.
  - **Shieldbearer:** the full look on the sheet, with studded chest armor, spear and winged shield.
  - **Immortal:** dark metal mask under the turban, twin curved blades, bronze trim.
  - **Beast rider:** black-robed rider on an armored black warhorse.
  - **Readability:** pale storm light and dust behind them, warm rim light on edges, and bronze glints so black figures never vanish into the ground.
  - **Army backdrop:** ranks of black silhouettes with spears and banners along the ridge, as in the formation panel.
- **Monsters:** scenery only (sky, sea, shield relief), not enemies.
- **World:** sheer cliffs, temples and waterfalls above the pass, ruined columns in a rough sea, a sea serpent offshore, storm clouds shaped like gods and Medusa, a winged horse in the distance.
- **Violence:** blood on blades and skin, as in the reference. No dismemberment.
- **Materials:** aged bronze with patina, riveted leather straps, woven crimson cloth, engraved reliefs. Motifs: meander, snakes, lion heads, laurel, trident. Weapons have lion or meander fittings and leather-wrapped grips.
- **UI:** cream and crimson engraved serif capitals, thin rules, meander borders, laurel, temple and trident icons on charcoal.
- **In engine:** painted textures, hard key light with warm rim light, color grading to the palette, and a paper-grain pass, so real-time 3D approaches the painting.

All characters are original, with no movie likenesses, logos or quotes.

## Level: The Hot Gates

A narrow coastal pass with a cliff wall on the left and a sheer drop to the sea on the right. Landmarks: broken Phocian wall at your back, steaming hot springs, a lion statue, Persian ships offshore. Light moves from dawn to storm to blood-red night. The run ends when Perseus falls.

## Sound

War drums that build with the wave, low choir, lyre in the menu, surf and wind. Effects: bronze clang, parry ring, spear whoosh, arrow volley, Spartan shouts, elephant roar, thunder.

## On-screen text

- **Menu:** "THE LAST PASS", "10,000 TO 1", "STAND AND FIGHT", "CONTROLS", "BEST STAND: WAVE X", "v1.0"
- **Start:** "Click to lock the mouse"
- **HUD:** health, stamina, "GLORY", "SPEARS X", "SPARTANS X", "WAVE X", "FALLEN X", "ODDS X TO 1"
- **Callouts:** "WAVE X", "PARRY!", "SHIELD WALL!", "CHARGE!", "WRATH READY", "YOU STAND ALONE"
- **Between waves:** "THE LINE HOLDS", "CHOOSE A BLESSING", "RELIC CLAIMED"
- **Shield select:** "CHOOSE YOUR SHIELD", "REACH WAVE X TO UNLOCK"
- **Pause:** "PAUSED", "BACK TO BATTLE", "QUIT"
- **Death:** "YOUR LEGEND ENDURES", "WAVES HELD", "ENEMIES FELLED", "BEST COMBO", "FIGHT AGAIN"

## Tech and launch

- Own small WebGL2 renderer, plain JavaScript, no build step and no libraries. Best score is saved on the device.
- `python3 tools/make_art.py` (needs numpy, opencv, pillow) cuts all game art out of the reference pages. The war elephant, bronze giant, rider, archer and Spartan-from-behind come from one generated sheet, `art-reference/extra-enemies-generated.png`.
- To run locally: `python3 -m http.server` inside `game/`, then open the address it prints.
- All source lives in this `300/` folder. Hosted as a private Claude page.
- **Thumbnail:** Perseus in silhouette with a crimson cape facing an endless army, title baked in. **Icon:** crested helmet on a gold shield.
- **Description:** "Hold the pass. Command your Spartans. Defy an endless army in a living Greek myth."
