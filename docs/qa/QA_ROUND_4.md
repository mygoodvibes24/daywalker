# QA Round 4: test pass

**Builds tested**
- **Local web exports**, served like `.github/scripts/web_render_check.js` (`python3 -m http.server`). The deployed site was stale while testing (CI for `4fa9505` went red, see the CI note), so:
  - `4fa9505` (`index.pck` 45.24 MB) for the `?lair` session (stations, wardrobe, workbench, gate, intro) and the first Hunt (kick, Art, dash, quick slot).
  - `5e7c2c0` (45.28 MB, with save slots and the Begin the Hunt cutscene) for a **real Start** from the main menu (New Game, lair, gate, cutscene, intro, Hunt, Map, Coat, Quit to Menu, Continue, Load Game, page reload), plus `?autohunt&club`, `?autohunt&office` and `?autohunt&undercroft`.
  - `36e8240` (cars) went live on Pages (45.15 MB `.pck`) as this report was being finished. It wasn't played beyond confirming that it is deployed; the cars are not covered here.
- **Native (`4fa9505`, game content identical to `a01b72e`):**
  - `tests/smoke_test.gd` **PASS, 546 checks**, with 0 `Lambda capture` errors.
  - Compatibility renderer under xvfb at 1280×720: real draw and primitive counts at the new interiors on all 4 tiers, interior stills, and NPC close-ups.

**How it was played**
- Playwright Chromium (SwiftShader) at 1280×720, keyboard and mouse, with the autoplay policy on.
- The browser runs at **0.7–2 fps**, so a keypress lasts one or two game frames. Feel, timing and anything that lasts under a second (afterimages, hit-stop) can't be judged there; those rely on the smoke checks.
- Gamepad bindings were checked in code and in the smoke test ("kick: F and D-pad Right", "D-pad Right no longer moves"). No pad was simulated in the browser.

**Evidence**
- Everything is under `/tmp/claude-0/-home-user-daywalker/dd1b8b5c-f35a-5096-ac5f-5ff9b687f52e/scratchpad/qa_r4/`, written below as `qa_r4/…`.
- **Browser sessions:**
  - `w_lair/`: `?lair`.
  - `w_hunt/`: the Hunt after the lair.
  - `w_menu/`: the real Start, the cutscene, saves.
  - `w_club/`, `w_office/`, `w_crypt/`: the interiors. Each session has a `console.txt`.
- **Contact sheets:** `sheet_cutscene*.jpg`, `sheet_fight.jpg`, `sheet_kick_art.jpg`, `sheet_dash_tab.jpg`, `sheet_hunt2.jpg`, `sheet_menu.jpg`, `sheet_quit.jpg`, `sheet_office.jpg`, `sheet_crypt.jpg`.
- **Native:**
  - `nat_views/medium_*.png` and `nat_<tier>.log` (draws per tier).
  - `sheet_nat_interiors.jpg`.
  - `nat_chars/*.png`, `sheet_nat_chars.jpg`, `sheet_lionel.jpg` (NPC close-ups).
  - `smoke.log`, `ci_4fa9505.log`.

## Summary

| Area | Result |
|---|---|
| **Distorted characters** | **Fixed.** No shredded or warped skinned meshes seen in the browser or natively. **Browser:** Sol (menu, lair, wardrobe close-ups, cutscene close-ups, Hunt), Nia (menu, lair), Dame Corvina, the Silas Crowe name plate in the crypt. **Native (same GL Compatibility renderer):** vampires, a werewolf, the dancers, Amos, Lionel, the captive and Lady Sabine. The smoke test guards against compression of skinned meshes. One cutscene frame shows a torn-looking chest patch (#2). |
| Front end | **Works.** Fresh menu (Load Game disabled, New Game), lair, the 5 stations, the wardrobe try-on (coat and hat change on the mirror model, Turn works), the workbench, gate, Begin the Hunt, cutscene, intro, Hunt. The camera is a problem in the lair's tight corners (#3). |
| Saves | **Work.** After Quit to Menu the menu shows **Continue** ("Slot 1 · 0 Hunts · date"). It survives a page reload. Load Game lists Slots 1–3 plus Autosave with playtime, outfit and blade. |
| Begin the Hunt cutscene | Plays end to end: boots, jacket, shades, a word with Nia, the tunnel walk-out, then the intro. Shot 1 has posing issues (#2). |
| Combat (browser) | Kick (F), Silver Nova (V) ring, dash (K), lock-on (Q), the attack chain and quick slot 1 all respond. **No move names** for kicks, Arts or combos. Two captions remain (#5). |
| Combat (smoke) | All 5 kick clips; kick→cut, roundhouse, spinning heel, flying kick; guard break; every weapon type kicks. Greatsword left hand on the grip (1.00), freed for kicks. The nine Arts each have their own effect. Tablets (instant) and Capsules (over time, interrupted by a hit). Afterimages are Sol's real body and coat (16 meshes, pose matched, pooled). Sheathe after calm, stamina, lock-on, crouch. |
| Places | **Club:** dance floor, dancers, Lady Sabine's den (native). A Landmark field boss spawned on Sanguine's door in the browser (#1). **Others:** subway platform and car, Belle Rive hall and gallery, clock tower hall, works and top with chest, office with Lionel, crypt with Silas's name plate. Graveyard and crows: smoke. |
| Audio | **Menu and lair:** audible after the first click (lair 0.019 RMS). **Hunt:** 0.018–0.08. **Crypt:** now 0.035 after the click (R3: 0.00006). **Music:** smoke confirms boss music waits for an engaged fight, exploring and street fights stay on the original `explore` / `combat` tracks, and the club has its own loop. One footstep per plant (smoke). **Sol's voice:** 24 Gideon lines load. **Peaks:** 0.23 RMS during the Corvina fight and the crypt walk (#14). |
| Performance | **Most new interiors are cheap:** subway 89–133 draws, club 81–185, office and tower 93–230, Very Low to High. **Belle Rive is over budget on primitives:** 656k (Medium hall), 700k (High dining) (#4). |
| CI | `4fa9505` failed on the clock-tower gear check, so nothing deployed. Fixed in `a01b72e`; the site is now at `36e8240`. |

**Counts:** 0 blocker · 6 major · 9 minor · 6 polish.

---

## Blockers
None open. The red CI on `4fa9505` blocked the deploy, but `a01b72e` fixed it (a test-only change: the gear check now waits on the tower's own clock). Evidence: `qa_r4/ci_4fa9505.log` line 1404, `FAIL the gears turn and the pendulum swings (gear 7.560 -> 7.560 …)`.

## Majors

### 1. MAJOR: Hunt sites can spawn on the new landmark entrances: a field boss and an untextured block filled Sanguine's doorway
- **Steps:** `?autohunt&club` on `5e7c2c0`, click through the Descent.
- **Actual:**
  - Sol lands at Sanguine's door straight into **DAME CORVINA, BLOOD KNIGHT** (a Landmark field boss) in daylight. She takes him from full blood to about 25% in a few frames.
  - A big flat-grey untextured block (the Landmark's relic plinth) stands in front of the club door.
  - Under lock-on the camera rises over the club's marquee, looks straight down, and Sol is barely visible.
  - On `4fa9505`, on another seed, the same door was clear (velvet ropes only).
- **Evidence:** `qa_r4/w_club/c02.png`, `c03.png`, `f00`–`f07`, `sheet_fight.jpg`.
- **Cause:** `hunt/poi_spawner.gd candidate_spots()` only keeps sites away from the plaza, the boss arenas and the deploy points. There is no keep-out round Sanguine's door, the Vesper Line's mouth, Belle Rive, the office or the clock tower.
- **Fix:** add a keep-out radius (about 10 m) round each landmark's door and entrance anchor, and a smoke check over many seeds.

### 2. MAJOR: Begin the Hunt cutscene, shot 1 (the boots): the hands never reach the boots, the head bends hard, and the chest shows a torn patch
- **Steps:** a real Start (New Game, walk to the subway gate, E, Begin the Hunt).
- **Actual:**
  - Sol crouches by the table. His hands hang at knee height, far above the boots.
  - His head is bent sharply down beside the table edge.
  - A jagged light patch on his chest reads as a hole in the shirt or jacket (`cs02.png`).
  - The next shot crops him at the thighs (`cs03.png`).
  - Glowing red veins show on his neck through the shades shot (`cs07`–`cs09`). The R3 critic asked for no veins outside the intro.
- **Evidence:** `qa_r4/w_menu/cs01.png`–`cs03.png`, `cs07`–`cs09`, `sheet_cutscene.jpg`, `sheet_cutscene2.jpg`.
- **What works:** shots 4–13 read well (`sheet_cutscene2.jpg`, `sheet_cutscene3.jpg`): jacket, shades on, Nia, the tunnel walk-out.

### 3. MAJOR: the follow camera breaks in tight interiors: Lionel is never in frame, and the lair camera gets stuck in props
- **Office (`?autohunt&office`):**
  - Inside the gatehouse the camera sits against the side wall. Sol fills the left of the frame and the watchman is off screen, even with "[E] TALK TO THE WATCHMAN" up (`w_office/o02`–`o06`).
  - Mouse look doesn't free it.
  - No subtitle appeared within 6 s of pressing E. The smoke test shows the talk and subtitle work, so this may be the 1 fps run.
- **Lair (`?lair`):**
  - After closing the Wardrobe and backing away toward the front wall, the view sticks inside geometry: a red ceiling and floor smear, with Sol gone (`w_lair/l12`–`l14`). It doesn't recover after moving sideways.
  - At the fridges a hanging blood bag fills half the frame (`l25`, `l26`).
- **Club door:** the camera ends up inside the door frame (`w_club/c04`).
- **Fix:**
  - Give the camera an indoor collision probe with a minimum distance.
  - Give the office a fixed or wider framing, or a talk camera that frames Lionel on E.
  - Exclude hanging props from the camera's view.

### 4. MAJOR: Belle Rive (and High-tier interiors) go over the primitive budget
- Real native counts (Compatibility, 1280×720; `qa_r4/nat_<tier>.log`). Draws are fine everywhere; primitives are the problem.

| View | Very Low | Low | Medium | High |
|---|---|---|---|---|
| Plaza (street reference) | 175 / 160k | 207 / 199k | 253 / 348k | 282 / 373k |
| Subway ticket hall | 89 / 110k | 89 / 110k | 91 / 110k | 91 / 110k |
| Subway platform | 130 / 126k | 131 / 133k | 128 / 113k | 133 / 146k |
| Subway car (inside) | 92 / 94k | 93 / 94k | 94 / 94k | 98 / 94k |
| Club lobby | 118 / 245k | 130 / 239k | 157 / 347k | 185 / **514k** |
| Club dance floor | 106 / 141k | 106 / 136k | 106 / 134k | 117 / 162k |
| Club bar | 101 / 140k | 105 / 140k | 104 / 139k | 117 / 165k |
| Blood den | 83 / 205k | 81 / 197k | 93 / 193k | 89 / 140k |
| Office, door | 93 / 147k | 128 / 188k | 160 / 348k | 181 / 380k |
| Office, desk | 154 / 175k | 179 / 208k | 208 / 354k | 230 / 391k |
| Tower hall | 140 / 174k | 166 / 194k | 203 / 358k | 212 / 368k |
| Tower works | 134 / 70k | 159 / 94k | 194 / 159k | 207 / 172k |
| Tower top | 135 / 141k | 143 / 150k | 180 / 286k | 187 / 294k |
| Manor front | 178 / 107k | 189 / 186k | 216 / 269k | 216 / 273k |
| **Manor hall** | 162 / 312k | 166 / 348k | 197 / **656k** | 202 / **568k** |
| Manor gallery | 174 / 246k | 180 / 269k | 195 / 430k | 222 / 472k |
| **Manor dining** | 149 / 213k | 164 / 343k | 203 / 448k | 214 / **700k** |
| Manor bedroom | 117 / 212k | 117 / 223k | 151 / 390k | 154 / 389k |

- **Notes on the counts:**
  - Views are draws / primitives, the max over 4 frames, with free-roam enemies present.
  - The probe's "Undercroft" drop landed on a street in free roam, because the Depths are only built in a Hunt. It was dropped from the table.
  - The office and tower poses use `landmark_checks.gd`'s camera poses. Some stills sit close to geometry.
- **The issue:** the manor's ground floor exceeds the 300–500k triangle budget on Medium (the default desktop-web tier). Very Low and Low are fine.
- **Suspects:** the hall's high-poly props and portraits, and the gallery seen from the hall. Add LODs or visibility ranges to the manor props, and occlude the upper floor from the ground floor.

### 5. MAJOR (owner request): two move captions are still on screen
- **"PERFECT DODGE":** `main.gd:552 perfect_dodge()` calls `hud.popup("PERFECT DODGE")` on every perfect dodge (from `player.gd`, `enemy.gd`, `boss_base.gd` and `undercroft_rival.gd`).
- **"FRENZY\nThe beast is loose":** `player.gd:1639` calls `hud.announce(...)` when Frenzy triggers.
- **Why it matters:** the owner asked for no text when doing moves. Commit `305d364` muted the arsenal titles and "PARRY" but missed these two. The slow-mo, the dash refund and the bark already sell the perfect dodge; the veins and the bark sell Frenzy.
- **What was seen in the browser:** no caption for the kick, Silver Nova, lock-on or the attack chain (`sheet_kick_art.jpg`, `sheet_fight.jpg`). "ALREADY AT FULL BLOOD" on quick-use is feedback, not a move name, and is fine.

### 6. MAJOR: Sol's lighting: a black silhouette outdoors and at the lair gate, bleached white at the Undercroft stair foot
- **Too dark:**
  - In daylight on Hollow Pines (backlit) Sol is a solid black shape (`w_hunt/h03_walk.png`, `sheet_kick_art.jpg`).
  - At the lair's subway gate he is invisible in the dark, both with the prompt up and in the gate's own framing (`w_lair/l28`, `l29`, `w_menu/m05_walk.png`).
- **Too bright:** at the crypt stair foot a light by the wall blows out to a white rectangle and washes Sol to beige-white (`w_crypt/u00`–`u02`, `sheet_crypt.jpg`). This is probably the R4 crypt fill or rim placed too close to a wall, or an emissive panel.
- **Where he reads well:** front-lit he looks good (the office door `w_office/o00`, `o01`; the club door `w_club/c00`).
- This is QA3 #10 half-fixed. Clamp the fill's energy and range in the crypt. Give the lair gate and the trail a rim from the camera side.

## Minors

### 7. MINOR: the landmark test flags need `&autohunt`
- `?manor`, `?subway`, `?club`, `?office` and `?clocktower` alone stay on the main menu.
- `main_menu.gd _autohunt_wanted()` only accepts `autohunt`, `bench` and `undercroft` (the QA3 #11 fix covered the Undercroft only). Add the other five.

### 8. MINOR: one civilian model is reused for Amos, Lionel, the captive and most dancers
- Same face, tan jacket and jeans (`qa_r4/sheet_nat_chars.jpg`, `sheet_lionel.jpg`). It breaks the Until Dawn bar when Amos and Lionel stand 30 m apart.
- Lionel also has a dark lump on the back of his head and neck (a collar or hood artifact): `nat_chars/lionel_dir0.png`, `lionel_dir3.png`.

### 9. MINOR: Lionel (9 lines) and Amos (4 lines) are unvoiced
- `data/dialogue.json` has `"audio": ""` for every `watchman` and `keeper` line. It's subtitles only, next to a fully voiced cast and Sol's new voice.

### 10. MINOR: the boss HP bar covers the key-hint strip, and the boss's 3D name is cut off at the top
- During the Corvina fight the bar sits over the first hint line ("WASD move SHIFT sprint SPAC…"). The "DAME CORVINA" Label3D is clipped at the top edge (`w_club/f06_art.png`).
- **Fix:** hide the key strip during a boss fight, or lift the bar.

### 11. MINOR: wardrobe list details
- **Truncated prices:** long rows cut off the price ("— 60 …", "— …", for the Iron-lined Coat and the Wide-brim Hunter's Hat) (`w_lair/l06_ironcoat.png`, `l07_hat.png`).
- **Two gold borders:** the [WORN] row and the highlighted row look the same (`l05_duster.png`).
- **Arrow keys after a tab click:** after clicking a tab (Hat), ArrowDown doesn't move into the list (`l07_hat.png`; a click on the row does work, `l09_widebrim.png`).

### 12. MINOR: boss and rival themes are ~30 s loops
- Boss 30 s, Marcus 33 s, Abomination 29 s, Knight 31 s, Hollow 31 s, Crowe 32 s (smoke "music loads and loops"). A 2–3 minute fight hears the same 30 s four to six times.

### 13. MINOR: the clock tower's works floor is near black
- `nat_views/medium_tower_works.png`: only the gear silhouette reads. The climb's set piece is invisible without a light on the works.

### 14. MINOR: loudness spikes
- Peak output RMS hits **0.23** during the Corvina fight (`w_club`) and on the crypt walk (`w_crypt`). Elsewhere it's 0.02–0.08 (menu, lair, street, crypt idle). That can't be heard here.
- Check for stacked boss music, hits and voice on the same frame, or a missing limiter on Master.

### 15. MINOR: the Map has no clear "you are here"
- The opaque map (`w_menu/h01_map.png`) shows the districts, the legend, landmark and site icons and the Curfew line. Sol's marker is only a small blue arrow, hard to find among the icons. Make it larger and pulsing.

## Polish

### 16. POLISH: console errors on every web load
- **"get_node() with absolute paths" (36 times over 6 sessions):** `USER ERROR: Can't use get_node() with absolute paths from outside the active scene tree`. A script calls `get_node_or_null("/root/…")` before it's in the tree.
- **"toggle_rain" (twice):** `The InputMap action "toggle_rain" doesn't exist`, from `ui/pause_menu.gd:130` in the lair, where `atmosphere.gd` never adds the action.
- **Clean:** no PAGEERROR and no SCRIPT ERROR (`qa_r4/w_*/console.txt`).

### 17. POLISH: the Weapon Art icon ("V") draws over the intro's letterbox
See `w_lair/l31_begin.png`. Hide it during the intro and cutscene like the rest of the HUD.

### 18. POLISH: the disabled Load Game takes the highlight
On a fresh profile, clicking the greyed Load Game highlights it as if selectable (`w_menu/m01_load.png`). Skip it in focus and hover while there are no saves.

### 19. POLISH: the shades' arm sticks out past the head
In the cutscene's shades shot, the left temple arm extends past the face into the hair (`w_menu/cs09.png`).

### 20. POLISH: headless runs still log `Parameter "m" is null`
8,580 times in `smoke.log` (R3: 6,734). It's dummy-renderer noise, but it hides real errors in the CI log.

### 21. POLISH: the lair's gate framing shows almost nothing
The SUBWAY GATE camera looks into the dark tunnel. Sol and the gate are black, and only the map board reads (`w_lair/l29_gate.png`). Light the gate or frame the board.

---

## Re-check of round 3

| R3 # | Issue | R4 status | Evidence |
|---|---|---|---|
| 1 | Coat can't be closed on a phone | **Fixed** (the Coat fits any viewport, with a corner ✕). Not re-tested on a phone: touch is off by default and desktop is the target. | `w_menu/h02_coat.png` (✕ top right); smoke "Coat phone check" |
| 2 | Sol T-poses through the Descent | **Fixed** | `w_hunt/h00_descent.png`, `w_club/c00.png`, `c01.png` |
| 3 | Mirrored, floating HOLLOW PINES sign | **Fixed** (on its board, reads correctly) | `w_hunt/h01_ready.png` |
| 4 | 50.1 MB `.pck` | **Improved:** 45.2 MB (`36e8240`: 45.15 MB), plus a 35.4 MB wasm. New interiors, voice and cars took back part of the ~38 MB win. | `curl -sI …index-36e824043b.pck` |
| 5 | Night card too big | **Fixed** (collapses to one line under the compass) | `w_hunt/h20_dash.png` |
| 6 | Touch buttons over the map | **N/A** (touch is off by default) | — |
| 7 | Rite card text overflow | **Fixed** per smoke (Rite fit check). Not seen in the browser (no boss kill at 1 fps). | `smoke.log` |
| 8 | Map is the most expensive frame | **Fixed** per commit `1c6a8ce` (the map is opaque, stops the 3D world, bakes its static layer: about 86 draws) | `w_menu/h01_map.png` |
| 9 | Crypt silent | **Fixed:** 0.035 RMS after the click (was 0.00006) | `w_crypt` audio |
| 10 | Sol is a black silhouette | **Partly:** fine front-lit; still black backlit and at the lair gate; now blown out in the crypt (#6) | #6 |
| 11 | `?undercroft` alone stays on the menu | **Fixed** for the Undercroft; the five new landmark flags have the same problem (#7) | `main_menu.gd` |
| 12 | Subtitles on two tabs | **Fixed** (only under Accessibility, `dee17e7`) | code |
| 13 | Key strip lacks V | **Fixed** ("V Weapon Art" on the strip) | `w_hunt/h01_ready.png` |
| 14 | Pointer Lock PAGEERROR on Esc-resume | **Not reproduced** (0 PAGEERROR in 6 sessions, including Esc-resume in the lair) | `w_*/console.txt` |
| 15 | Bench reports the wrong renderer | **Fixed** (`bench.gd running_renderer()`) | code |
| 16 | Lambda capture errors, "m is null" | Lambda errors **fixed** (0 in smoke). "m is null" **remains** (#20). | `smoke.log` |

## Works well
- **Characters:** no shredding anywhere. Sol's close-ups in the wardrobe and the cutscene (`w_lair/l05`, `w_menu/cs04`–`cs13`) are the best he has looked, and Nia holds up in the menu and lair.
- **Front end and saves:**
  - A real Start flows cleanly from the menu to New Game, the lair, the gate, the cutscene, the intro and the Hunt.
  - Continue and Load Game show useful slot details (playtime, outfit, blade) and persist in the browser.
- **The wardrobe try-on** is immediate and readable: coat colour, hat silhouette, Turn, and the stat deltas in green and red.
- **The lair** reads as a place: candle light, stained glass, the map board, the blade rack, Nia at the fridges.
- **Combat breadth** (smoke):
  - 5 kick moves and 4 kick combos, with a guard break.
  - The two-handed greatsword grip.
  - 9 distinct Arts.
  - Pooled VFX with zero allocations over 60 hits.
  - Afterimages that are Sol's real coat silhouette.
  - Capsules with the hit-interrupted hand-to-mouth beat.
- **The owner's music rule holds:** hip-hop only once a boss or the rival is engaged, the original beds elsewhere, and the club's own loop.
- **The new interiors are cheap to draw:** subway and club stay at 81–185 draws on every tier.
- **The club's crowd:** 24 staggered dancers who flee when a swing starts the fight, plus the den boss.
- **The intro, Descent and HUD:** the Descent animates, the trail sign is fixed, the night card collapses, and the key strip is complete.

## Top 10 to fix next
1. **#1** Keep Hunt sites (field bosses and plinths) off the landmark entrances: a keep-out in `poi_spawner.candidate_spots()` plus a many-seed smoke check.
2. **#3** Indoor camera: a collision probe and minimum distance, and office framing or a talk camera so Lionel is seen. Stop the lair camera sticking in props and blood bags.
3. **#2** The cutscene boots shot: hand IK to the boots, a softer head bend, fix the chest tear, frame shot 2. Drop the neck veins outside the intro.
4. **#5** Remove the "PERFECT DODGE" popup and the "FRENZY / The beast is loose" announce (owner: no move text).
5. **#6** Sol's lighting: tame the crypt light that blows him out, and add a camera-side rim for backlit daylight and the lair gate.
6. **#4** Belle Rive primitives: 656k on Medium (hall) and 700k on High (dining). Add LODs and visibility ranges, and cull the upper floor from the hall.
7. **#8 + #9** Give Amos, Lionel, the captive and the dancers distinct looks, fix Lionel's head lump, and voice the watchman and Amos lines.
8. **#10 + #15** Boss bar against the key strip and the clipped boss name; a clear "you are here" on the map.
9. **#12 + #14** Longer boss and rival themes (or a phase-2 layer), and check the 0.23 RMS peaks against a Master limiter.
10. **#7 + #16** Make every landmark flag imply a Hunt; clean the console errors (the absolute `get_node` calls, `toggle_rain` in the lair).
