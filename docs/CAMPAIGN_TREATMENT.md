# Daywalker: Blood and Moon — Campaign Treatment

**Working title of the campaign:** *THE LANTERN*
**Status:** v1. This supersedes STORY_BIBLE.md §8 (the storyline) wherever the two disagree. The bible's world, factions and cast stay; the plot is rebuilt to fit what the game already has on disk (the Hunt loop, the lair, the map's spaces, the bosses, the named NPCs), and to drop the borrowed "mother bitten while pregnant" origin for one of our own.

> **Logline.** Someone is killing both sides of Port Vesper's oldest truce and leaving Sol's blood at every scene. He thinks he's being framed. He's being *harvested*: the killer is the vampire queen whose stolen blood made him, and she wants it back.

---

## 1. How the campaign threads through our loop

We keep the Hunt exactly as it is: lair → Begin the Hunt → the Descent → explore by day → the Red Curfew → the night's boss → dawn → … → the Final Night at the Undercroft. The campaign is laid over it, never in place of it.

| Layer | What it is | Where it lives |
|---|---|---|
| **Act** | One won Hunt = one act. Three acts. Lose a Hunt and the act replays (the city remembers what you read). | `scripts/story/campaign.gd` (save slot's `story.cfg`) |
| **Night** | Each Hunt is three nights (Night 1, Night 2, the Final Night). Campaign nights run 1–9. | `Campaign.campaign_night(act, hunt_night)` |
| **Night card** | The boss is still drawn from the pool. The *why* is now the act's: the same Marcus Crane is a witness in Act I and a turncoat in Act III. | `hunt_story.gd` + `campaign.gd STORY_WHY` |
| **Case lead** | One optional location per night (St. Roch, Sanguine, Belle Rive...). Going there finds the night's notes and the safe codes. Nia names it over comms at dawn. | `campaign.gd LEADS`, `scripts/story/notes_data.gd` |
| **Staged scenes** | A cold open, dawn aftermaths, the Final Night's dusk, the lair's homecomings. All in engine, all skippable (Esc / pad B / Start). | `scripts/story/story_scenes.gd`, `scripts/story/lair_story.gd` |
| **The lair** | Changes per act: the evidence on the map board, who's in the room, what Nia says, candles for the dead. | `lair_story.gd` |

**Rules of presentation.** Subtitles for dialogue only (and only when the subtitle setting is on). Never a caption for a combat move. Lines are short. Nobody explains what the camera already showed.

---

## 2. The cast

**Elijah "Sol" Marrow** — the Daywalker. 47, looks 30. Born 1979 at Port Vesper General with a dead mother and a queen's blood in his veins. Quiet, dry, a man who thinks he knows exactly what he is. The campaign takes that away from him.
> *"I don't do mysteries. I do doors."*

**Seraphine Duvall** — the antagonist. Lucien's queen, sold by her own husband to the Vigil in 1952 as the price of the Accord's renewal, walled up alive under St. Jerome's for thirty-seven years and *bled* — her blood brewed into Dawnwater, the Vigil's serum. She broke out in 1989, the night the Vesper Clock Tower stopped at midnight. She is patient, warm when she wants something, and she has never once raised her voice. **Her personal stake:** Sol is made of what was taken from her. He is the only thing in the world that carries her blood and walks in the sun. She doesn't want him dead. She wants him home — and opened.
> *"Everything you are, Elijah, you borrowed from me."*

**Dr. Nia Okafor** — the ally, with an arc. Hematologist, struck off for chasing "impossible blood." Runs the lab under St. Jerome's, lives on comms and bad tea. **Her arc:** she found the Dawnwater in Sol's bloodwork eleven years ago and never told him, because she was afraid of what he'd do with it. The lie breaks at the midpoint. She earns him back by doing the one thing she swore she never would: going up top. In Act III she walks into the Undercroft with him.
> *"I'm a doctor. I don't run toward the screaming."* (Act I) → *"Move over. I'm coming down."* (Act III)

**Silas Crowe, the Pale Daywalker** — the recurring rival. The last hunter of the old Vigil. Seraphine caught him in '89 and fed him Sol's stolen cord blood, a prototype. It took: he walks in the sun too, bone-white and burning. He carved his own name off the crypt wall and wrote FORSWORN. He wants to know which of them was the real one.
> *"Two of us walked out of that hospital, brother. Only one of us was invited."*

**Marcus Crane, the Velvet Fang** — the second rival. Owns Sanguine, deals blood on the Velvet Mile, sells every secret twice. Sol's mirror: fast, vain, alone. He sells Sol out in Act I, sells Seraphine out in Act III, and is honest about neither.
> *"I'm not on a side, Daywalker. I'm on a margin."*

**Count Lucien Duvall** — the Velvet Court's showman king and the voice of the Red Curfew. He sold his wife for a truce and has been charming ever since. He isn't the villain. He's the reason there is one.
> *"Citizens of Port Vesper. Stay indoors... and stay delicious."*

**Cassius Vane** — Lucien's Blood Knight, the Count's champion. Honour in plate. Act II's messenger.

**Mother Wren Hollow** and **Boone Hollow, the Hollow Alpha** — the Pack's matriarch and her firstborn. Thaddeus Hollow, Wren's husband, is the first body. Boone wants Sol's throat; Wren wants the truth, and she'll take it out of whoever has it.

**Old Amos Tell** — St. Roch's night groundskeeper, forty years on the night shift, digs one fresh grave every evening "for whoever needs it before dawn." Kind, funny, everyone's grandfather. **The betrayer.** He was the Vigil's lay keeper in 1989. He opened Seraphine's cell because she promised him his drowned daughter back. He has been digging her graves ever since.
> *"Mind the hole, son."*

**Lionel Batiste** — St. Roch's night watchman. Five monitors, terrible coffee, a good man who watches too much. He's the witness: camera four keeps showing the Vasseur vault standing open.

**Detective Simone Reyes** — homicide, on the police scanner. She's hunting the "man in the long coat." She's right about the coat and wrong about the man.

**Madame Celestine Rive** — the Mistress of Belle Rive, Seraphine's handmaid of sixty years, keeper of the house and its nursery.

**The dead who matter:** **Grace Marrow** (Sol's mother, a trauma nurse, 1979). **Isaac Marrow** (his father, a Vigil hunter; his name is on the crypt wall, without a date). **Dr. Henri Lacombe** (the Vigil's physician, who brewed the Dawnwater; on the wall, 1979). **Duke Armand Vasseur** (the second body; his family vault is the one at St. Roch that won't stay shut).

---

## 3. The secret history (what the notes reveal, in the order the player pieces it together)

1. **1820s.** The Accord: the Velvet Court takes the city and the night, the Hollow Pack takes the pines and the full moon, nobody feeds on humans in the open. The **Vigil**, a human order seated under St. Jerome's, keeps the ledger and the peace. Its fallen are carved on the crypt wall.
2. **1952.** The Accord is due for renewal; the Court is losing the war. Lucien buys peace with his wife. The Vigil walls Seraphine into the reliquary under the crypt — *the Lantern* — and keeps her alive.
3. **1952–1979.** Dr. Henri Lacombe bleeds her weekly and brews **Dawnwater**: a hunter's serum that lets a man survive a bite. The Vigil fights on borrowed blood.
4. **1979.** Grace Marrow, a trauma nurse at Port Vesper General and seven months pregnant, is mauled by a turned wolf in the hospital car park. She's dying. Her husband **Isaac**, a Vigil hunter, steals a full course of Dawnwater and Lacombe puts it into her himself. It can't save Grace. It saves the baby, and changes him: a child with a queen's blood who doesn't burn. Lacombe keeps the cord blood. Isaac hides his son in foster care so the Vigil never makes a weapon of him, and dies the same winter. Lacombe dies a month later. Both go on the wall.
5. **1989.** Amos Tell opens the Lantern. Seraphine kills the Vigil in one night. The Vesper Clock Tower stops at midnight. The Accord loses its keepers and runs on fear.
6. **1989–now.** Seraphine is weak: thirty-seven years of bleeding left her a husk. She hides in Belle Rive with Madame Rive. She takes Lacombe's cord blood, tries it on the last Vigil hunter (Silas), and learns it works. She needs the source.
7. **Now.** She breaks the Accord with two murders (Thaddeus Hollow, Duke Vasseur) and plants Sol's blood at both. The Court and the Pack will drive him into the open. Their dead — Pack and Court bodies, lifted from St. Roch by Amos — she stitches into the Abominations. And when Sol is tired enough, she'll take him.

---

## 4. Structure at a glance

| Act | Hunt | Nights | Spine | Ends on |
|---|---|---|---|---|
| **I — The Broken Accord** | 1 | 1–3 | Who is framing Sol? Two bodies, his blood, every hand against him. | The first Abomination falls. A woman's voice says his real name. |
| **II — The Lantern** | 2 | 4–6 | Who is Seraphine, and why does she want *him*? | **Midpoint reversal** at Belle Rive (Night 5): he isn't framed, he's farmed — and Nia knew. **Betrayal** (Night 6): Amos opens the lair. Nia is taken. |
| **III — Daybreak** | 3 | 7–9 | Get Nia back, unite the people hunting him, end the queen. | The Lantern. **The choice.** |

Boss pool reminder: the Hollow Alpha, Marcus Crane and Cassius Vane are drawn per Hunt; the Final Night is always Seraphine's Abomination at the Undercroft. Every act has its own *why* line for each of them, so the night card always tells the act's story whichever boss turns up.

---

## 5. ACT I — THE BROKEN ACCORD

### COLD OPEN — "The Man in the Long Coat" (before Night 1; first Hunt only) — *in engine*
**Location:** St. Roch Cemetery, the north-east yard: Amos's shed, his fresh grave, rain, crows. 11:58 PM.

**Beats.**
1. **Black.** Rain. A scanner crackles. *REYES:* "All units. Second body tonight. St. Roch."
2. **Wide, low over the headstones.** Ground fog. The lantern by the open grave. A body lies on the spoil heap: **Thaddeus Hollow**, a big man in a work coat, throat torn.
3. **Push in on boots in the mud.** A long black coat. Sol, crouched over the body. He doesn't touch it yet.
4. **Close: his hand** turns the dead man's chin. Two clean punctures. Sol breathes in, and stops. *SOL:* "...That's me."
5. **Reverse, behind Sol:** Amos steps out of the dark with his lantern. *AMOS:* "Mind the hole, son. I ain't digging two." *SOL:* "You see who did this?" *AMOS:* "Saw a long coat. Same as yours."
6. **A howl** off the north wall. Then three more. *AMOS:* "That'll be his family."
7. **Sol stands** into the lantern light, faces the howls. *SOL:* "Then I'd better not be here." The camera cranes up and away over the cemetery as the blood-fog rolls in from the edge of the city.
8. **Smash to title:** DAYWALKER: BLOOD AND MOON. Then Nia's existing briefing (THE ACCORD IS BROKEN / BOTH SIDES BLAME YOU / THE RED CURFEW / THREE NIGHTS), then the Descent.

### NIGHT 1 — "Scent" (Hunt 1, Night 1)
- **Lead:** **St. Roch's night-watch office** (Lionel) and the Vasseur vault.
- **Objective:** survive the day and the Curfew, kill tonight's hunter; *optional:* see what Lionel's camera four recorded.
- **Dawn comms (Nia):** "Morning. You smell like a crime scene." / "St. Roch's watchman keeps tapes. Go be charming."
- **Boss intro (any pool boss; calls the boss-entrance agent's staging):** a short Sol retort after the boss's own line. Alpha: *SOL:* "I didn't kill your father." *BOONE (howls).* Marcus: *SOL:* "You sold the duke's address." Cassius: *SOL:* "Tell Lucien I'm busy."
- **Dawn aftermath (Night 1 boss down) — *in engine*:** in the ash and the rain, Sol finds a glass ampoule rolling from the boss's coat — no, from its *hand*. Close on it: a hospital label, typed, yellowed: **"MARROW, INFANT. PVG 1979. LOT 7."** *SOL:* "Where'd you get this?" (to a corpse; nobody answers.) *NIA (comms):* "Sol. Is that... your blood?" *SOL:* "Older than me, near enough."
- **Notes that seed the mystery:** Lionel's logbook (the vault opens every night at 1:58); the Vasseur family's vault card; a Pack funeral notice for Thaddeus Hollow; a torn Court invitation to the duke's last party at Sanguine.
- **Lair change (if the Hunt is lost here and replayed):** the vial isn't there yet; the map board has two red pins: St. Roch and the Velvet Mile.

### NIGHT 2 — "Margin" (Hunt 1, Night 2)
- **Lead:** **Sanguine**, its dance floor and the blood den below.
- **Objective:** find out who was at the duke's last party; *optional:* Marcus's office safe (code from the coat-check ledger).
- **Dawn comms (Nia):** "That ampoule's from General's old cold store. Somebody's been keeping you on ice." / "Marcus Crane threw the duke's last party. Ask him nicely. Then ask him the other way."
- **Key beat (the den):** a captive in the den's cage — a Pack boy, Thaddeus's nephew — tells Sol the duke left Sanguine with "a lady in grey, old-fashioned, like a picture." Sol cuts him loose. *BOY:* "You're him. The coat." *SOL:* "I get that a lot."
- **Boss whys (Act I):** Alpha: "Boone Hollow buried his father this morning. He wants the man who smells like the grave." Marcus: "The duke died on Marcus's doorstep. Marcus sold his address to someone. He knows who." Cassius: "Lucien wants you brought before the Court, breathing. His champion is out to collect."
- **Notes:** Marcus's ledger ("Grey lady. Paid in 1952 coin. Asked about the Daywalker"); a duke's calling card with a Belle Rive address crossed out; a bar napkin with four digits and "M. says don't."
- **Lair change:** the map board's string runs from St. Roch to Sanguine. Nia has the ampoule under a lamp.

### NIGHT 3, THE FINAL NIGHT — "Stitches" (Hunt 1, Final Night)
- **Location:** the Undercroft Plaza (the Abomination), with the **Undercroft Depths** and **Silas Crowe** as the night's optional duel.
- **Final dusk — *in engine*:** the blood-fog closes on the cathedral. The bells of St. Jerome's ring once, though there's no one in the loft. Lucien's Curfew broadcast starts — and is cut off. A second voice on the same frequency, a woman's, close to the microphone. *SERAPHINE:* "Hush now, Lucien." / "Elijah. You've grown." *SOL:* "Who is this?" *SERAPHINE:* "Come to the cathedral and I'll show you what you're made of." *NIA (comms):* "Sol... nobody's called you Elijah but me."
- **Boss:** Seraphine's Abomination. **Reveal on its death:** among the stitched flesh, a Pack tattoo (Thaddeus Hollow's) and a Court signet ring (Duke Vasseur's). The two murder victims didn't stay buried. *SOL:* "She didn't kill them for the war. She killed them for parts."
- **Optional duel (the Depths):** Silas Crowe's first fight. Intro: *SILAS:* "Two of us walked out of that hospital, brother." *SOL:* "I walked. You crawled." He dies hard and leaves Crowe's Penance; his body is gone the next time anyone looks.
- **Notes:** Lacombe's surgical log, page torn ("Lot 7 to G.M., 3 a.m. God forgive us"); a Vigil roll call ending in '89; Silas's pocket diary ("She says I'm the copy").
- **Act I epilogue (results screen):** "Two murders, one queen, and a coat that isn't his. Act I is closed. The Lantern is not."
- **Lair change (Act I won) — *in engine*:** the homecoming. Nia at the bench with the ampoule. *NIA:* "Lot seven. General's cold store. Signed out by a Dr. Lacombe." *SOL:* "Name on the crypt wall." *NIA:* "So's yours, nearly." (Beat: she doesn't look at him.) *NIA:* "Get some sleep, Elijah." The map board gains a photo of a woman in grey.

---

## 6. ACT II — THE LANTERN

### NIGHT 4 — "Terms" (Hunt 2, Night 1)
- **Lead:** **the Vesper Line**: the station, the platform, the derelict car.
- **Objective:** Lucien wants a parley; meet his champion in the dead train.
- **Staged beat:** Cassius Vane waits in the derelict car, helmet off, unarmed. *CASSIUS:* "The Count requests your company." *SOL:* "The Count can request a lot of things." *CASSIUS:* "He says to tell you: her name is Seraphine. And he's sorry." (If Cassius is tonight's boss, the parley ends in steel.)
- **Boss whys (Act II):** Alpha: "Wren has stopped asking whether you did it. Boone never started." Marcus: "Marcus sold you once. Somebody's paying him to finish the job." Cassius: "Lucien asked nicely. Cassius is here for the other answer."
- **Notes:** a Court memo, 1952 ("The Accord is renewed at the price agreed. Her Grace goes to the Lantern."); a token booth logbook; a hand-drawn map of the sealed 1890s spur that runs from the Vesper Line toward St. Jerome's.
- **Lair change:** the photo on the board now has a name: SERAPHINE DUVALL, d. 1952?

### NIGHT 5 — "The Nursery" (Hunt 2, Night 2) — **MIDPOINT REVERSAL**
- **Lead:** **Belle Rive**, the half-sunk plantation house. The master bedroom behind the locked door; the brass key on the Mistress.
- **Objective:** get into the master bedroom.
- **Staged beat — the reversal:** the bedroom is a nursery. A cradle, kept clean for seventy years. Above it, framed, a Port Vesper General birth record for "MARROW, infant male" and a photo of a baby in a NICU incubator — and beside it, in the same frame, Seraphine's own hand: *"Mine."* A wax cylinder plays when the door opens. *SERAPHINE (recorded):* "They bled me for twenty-seven years to make a weapon. And then the weapon was born." / "Everything you are, Elijah, you borrowed from me." Sol, very still: *SOL:* "Nia. Tell me you didn't know." Silence on comms. Then: *NIA:* "...Eleven years. I found her in your blood eleven years ago." *SOL:* "And you kept the kettle on." He pulls the earpiece out.
- **What reverses:** the framing was never about blame. The Court and the Pack were herding him. He's not the scapegoat; he's the harvest. And the one person he trusted was keeping a secret about his own body.
- **Madame Rive:** if Sol kills the Mistress, she says only: *RIVE:* "She'll forgive you. She forgives all her children."
- **Notes:** Rive's household book (a list of "deliveries" from St. Roch, signed A.T.); the nursery's music box (a safe; code from the birth record's ward and bed); Seraphine's letter to Lucien, never sent.
- **Lair change:** Nia's chair is empty when he comes home. Her lab is lit. Sol walks it alone (there's no comms banter in the hub this act until Night 6's dawn).

### NIGHT 6, THE FINAL NIGHT — "Open House" (Hunt 2, Final Night) — **THE BETRAYAL**
- **Lead:** **St. Roch** again: the office, and Amos's yard.
- **Dawn comms (Nia, back on the line, flat):** "I'm not asking you to forgive me. I'm asking you to look at Lionel's tapes from 1989."
- **Staged beat — the betrayal:** the office is wrecked, the monitors smashed but one. Lionel is on the floor, alive, a fresh bite on his wrist. The surviving monitor plays a loop: a man with a lantern carrying a body into the Vasseur vault. The lantern lifts. It's Amos. *LIONEL:* "He said he was digging for whoever needed it." Then, over comms, Nia — and behind her, a voice we know. *AMOS (on Nia's line):* "Evenin', son. Mind the hole." *NIA:* "Sol, the tunnel gate — someone opened the gate—" The line dies.
- **The Final Night** is still at the Undercroft Plaza, but the cathedral above the lair is burning. The second Abomination comes up out of the well.
- **After the Abomination — *in engine (later)*:** the lair, torn open. Candles knocked over. The fridges smashed. Nia's earpiece on the bench in a pool of tea. On the chalkboard, in Nia's handwriting under someone else's grip: **COME HOME, ELIJAH.**
- **Notes:** Lionel's 1989 tape label; Amos's notebook ("June would have been fifty this spring. The lady says soon."); a Vigil key ring, with the lair's gate key missing.
- **Act II epilogue:** "The lair is open, the line is dead, and the gravedigger finally dug the right hole."
- **Lair change (Act II won):** half-wrecked. Scorch marks, Nia's station dark, Sol sleeping in the chair with the earpiece in his hand. Lionel, bandaged, on the cot with a thermos: he moved in. *LIONEL:* "Somebody's got to watch the monitors."

---

## 7. ACT III — DAYBREAK

### NIGHT 7 — "Margin Call" (Hunt 3, Night 1)
- **Lead:** **the Vesper Line**, the sealed spur to St. Jerome's — and **Marcus Crane**, who's been paid to hold it.
- **Staged beat:** Marcus, on the platform, counting money. *MARCUS:* "She pays in 1952 coin, Daywalker. Do you know what that's worth now?" *SOL:* "Less than your teeth." *MARCUS:* "...Fine. The spur opens from the clock tower. The old Vigil wired it to the bell." He tosses Sol a key. *MARCUS:* "This isn't loyalty. It's a hedge."
- **Boss whys (Act III):** Alpha: "Wren has read the funeral book. Boone hasn't. He comes anyway." Marcus: "Marcus has sold both sides. Tonight he finds out which one he can't afford." Cassius: "Lucien has made his choice. Cassius disagrees."
- **Notes:** Marcus's receipt book; a spur maintenance plate (the signal box combination).
- **Lair change:** Lionel at the monitors, Sol's coat repaired with Nia's stitching kit (he did it badly).

### NIGHT 8 — "Midnight, '89" (Hunt 3, Night 2)
- **Lead:** **the Vesper Clock Tower**: the pendulum room, the mechanism, the bell at the top.
- **Objective:** restart the clock. The bell is the Vigil's old signal; ringing it opens the spur and tells every hunter in the city where to come.
- **Staged beat — the rival's last stand:** Silas Crowe waits under the bell, hat off, the city behind him. *SILAS:* "She promised me I'd be the real one if I brought you." *SOL:* "And?" *SILAS:* "She lies, brother. Everybody does." **The choice (minor):** kill him, or hand him the hammer. Spared, he rings the bell himself and comes to the Undercroft on the Final Night ("Somebody's got to carve my name back on"). Killed, Sol rings it. Either way the clock starts, and from the top of the tower the whole city hears it.
- **Unity beats (comms, as the bell rings):** *WREN (scanner, gruff):* "That bell means the Vigil's back." *SOL:* "It means I'm out of friends." *WREN:* "Then you'll take family." / *LUCIEN (Curfew frequency, quiet for once):* "I sold her for a truce. Let me buy it back." / *REYES:* "All units. Evacuate the Quarter. And if you see the long coat... help him."
- **Notes:** the clock tower's strongbox (code on the bell-ringer's card); a Vigil bell-ringer's card; Isaac Marrow's last letter to his son, never delivered ("Your mother's name was Grace. You'll want to know that.").
- **Lair change:** Pack and Court trophies left at the gate overnight: a silver ring, a wolf's tooth on a string. Offerings, not threats.

### NIGHT 9, THE FINAL NIGHT — "The Lantern" (Hunt 3, Final Night)
- **Location:** the Undercroft Plaza → the Depths → the Lantern (the reliquary cell under the crypt wall).
- **Final dusk — staged:** the bell tolls. Wolves on the rooftops. Courtiers on the cathedral steps. Neither attacks the other. *SOL:* "Nobody bites anybody till she's dead." *BOONE (if alive, in human form):* "And after?" *SOL:* "After, we'll talk."
- **The Abomination** (the last one, stitched from the dead of both sides). Then down into the Depths.
- **The Lantern — the confrontation:** Nia strapped to the old bleeding chair, alive, furious. Seraphine is beautiful again; she's been drinking from her. Amos stands by the wall with his lantern. *SERAPHINE:* "You came home." *SOL:* "I came for her." *SERAPHINE:* "She lied to you. I never have." *SOL:* "You never had to. You just took." Amos, quietly: *AMOS:* "She promised me June." *SERAPHINE:* "I lied, Amos." Amos drops the lantern. (He doesn't survive the night either way.)
- **Final boss:** Seraphine (design note: three phases — the lady in grey, the blood-storm, the Lantern itself, the room bleeding with her). Not in engine yet; needs a model.
- **THE CHOICE.** Seraphine on her knees, the last of her blood pooling toward the reliquary's drain. Nia holds up the brewing flask from Lacombe's bench: everything left of the Dawnwater, and of her. Three answers:
  1. **"Burn it."** Sol pours the blood into the brazier. *SOL:* "Nobody else gets made." He stays what he is, the last of his kind. The Accord is re-signed on the crypt wall with a new keeper's name: his. *(The Vigil Reborn.)*
  2. **"Drink it."** Sol takes her blood, all of it. The sun stays his; the night bows. Lucien kneels. Nia walks out. *SOL:* "Stay indoors." *(The Sun Court.)* — available always; Hunger-heavy runs push toward it.
  3. **"Give it to Nia."** Only if Nia's arc closed (Sol let her come down to the Undercroft; he put the earpiece back in at Night 6's dawn). She brews a cure from the source. *NIA:* "It'll make you human." *SOL:* "Mortal?" *NIA:* "Same thing, Elijah." He takes it. Final shot: a man in a long coat squinting at a sunrise, without the shades, and it hurts, and he keeps looking. *(Grace.)*
- **Post-credits:** Lionel at the monitors. Camera four. The Vasseur vault is shut. Then, quietly, it isn't.

---

## 8. Staging notes (for every scene)

- **Open cold, end hard.** No scene starts on dialogue; each opens on an image (boots in mud, a cradle, a smashed monitor) and ends on a cut, not a fade, unless it's the act's last shot.
- **Camera grammar:** low and close for Sol (boots, hands, the shades); high and wide for the city; Seraphine is heard before she's seen and seen first in reflections (a monitor, the cradle's glass, the water under the crypt).
- **Lines:** under ten words wherever possible. Sol's lines are the shortest in any scene.
- **Skipping:** every scene: Esc / pad B / Start (and Enter / Space / pad A, as the cutscene helper already does). A skip jumps to the scene's end state.
- **Subtitles:** dialogue only, through the Dialogue autoload, so the Options subtitle toggle governs them. No captions for combat moves, ever.
- **Voice:** new lines are subtitle-only (`audio: ""`) until we record them; existing TTS lines are reused where the words match.

## 9. In-engine status (this pass)

| Scene | Status |
|---|---|
| Cold open, "The Man in the Long Coat" | **Built** (`story_scenes.gd cold_open`), before the first Hunt's briefing, Act I only |
| Act-specific night-card *why* lines (all acts) | **Built** (`campaign.gd STORY_WHY`) |
| Dawn comms naming the night's lead (all nights) | **Built** (`campaign.gd LEADS` → subtitle-only Nia lines) |
| Night 1 dawn aftermath, "Lot 7" | **Built** (`story_scenes.gd aftermath`, after Night 1's boss falls) |
| Act I Final Night dusk, Seraphine on the Curfew frequency | **Built** (`story_scenes.gd dusk`, once, as the Final Night falls) |
| Act I boss retorts (after the boss's own intro line) | **Hook built** (`hunt_story.on_boss_spawned`); defers to the boss-entrance staging |
| Act I epilogue + act advance on a won Hunt | **Built** |
| Lair homecoming after Act I (Nia, the ampoule) | **Built** (`lair_story.gd`): plays once on the first lair visit after Act I; the Lot 7 ampoule stays on the bench from then on |
| Acts II–III scenes, Seraphine's fight, the ending choice | Treatment only |

## 10. Notes and safes (hooked into the searchable furniture)

The furniture (`world/searchable.gd`, `world/search_spots.gd`) hides the act's campaign notes in each building's drawers (`NotesData.for_building`) and reads them through the same note reader (`ui/note_ui.gd`) as its own notes. In the act whose note gives a building's safe its code, that campaign code replaces the Hunt's random one (`NotesData.code_for_building`), and the building's own code note shows the same digits; in other acts the safes keep their random per-Hunt codes.

`scripts/story/notes_data.gd` holds 26 notes (title, body, act, campaign night, location) and the safe codes. Safe ids and where their codes are hinted:

| Safe id | Where | Code hint (note) |
|---|---|---|
| `office_key_cabinet` | St. Roch night-watch office (the watch strongbox) | Lionel's logbook: the minute the vault opens (1:58 → 158) |
| `sanguine_office_safe` | Sanguine, Marcus's office | the bar napkin ("M. says don't") |
| `den_cage_lock` | Sanguine's blood den | the coat-check ledger, ticket stub |
| `subway_token_booth` | Vesper Line ticket hall | the booth logbook's last float count (385) |
| `manor_music_box` | Belle Rive nursery | the birth record: ward 3, bed 14 → 0314 |
| `manor_master_strongbox` | Belle Rive master bedroom | Rive's household book: the date Her Grace came home (1989-10-31 → 1031) |
| `clocktower_strongbox` | Vesper Clock Tower, top room | the bell-ringer's card: the hour and the month the hands stopped (twelve, October) → 1210 |
| `undercroft_reliquary` | the Undercroft Depths | Lacombe's surgical log: Lot 7, 3 a.m., 1979 → 7379 |
| `lair_nia_lockbox` | the lair, Nia's bench | Nia's note to herself: the day she found it ("Sept. 15. Don't tell him.") → 0915 |
