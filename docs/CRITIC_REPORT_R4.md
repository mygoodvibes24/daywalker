# DAYWALKER: Blood and Moon — Critic Report, Round 4

Reviewed: commit `36e8240` (branch `claude/day-walker-game-concept-mz8vvv`; the live site serves `index-5e7c2c071b.pck`, 45,282,480 bytes), 2026-12-03.
No game code was changed.

**Evidence** is under `/tmp/claude-0/-home-user-daywalker/dd1b8b5c-f35a-5096-ac5f-5ff9b687f52e/scratchpad/critic_r4/`:
- `nat/moves/`: two-handed swings and kicks, side and three-quarter views (`tests/shots_moves.gd`).
- `nat/vfx/`: the VFX kit through Sol's own game camera at night (`tests/shots_vfx.gd`): kick, hit, Arts, trail, Frenzy.
- `nat/cap/`: Marcus in his arena through the gameplay camera, and Sol's walk, run, crouch and dash on the plaza at night (a temporary capture script, deleted). The other bosses' looks are from R3 and QA4 (`qa_r4/sheet_fight.jpg`); their code is unchanged since R3 apart from the VFX hooks.
- `web/`: the deployed build in Playwright Chromium (SwiftShader), desktop 1280×720.
- Contact sheets: `sheet_gs3.jpg`, `sheet_gs_charged.jpg`, `sheet_kicks.jpg`, `sheet_vfx_a.jpg`, `sheet_arts.jpg`, `sheet_trail.jpg`, `sheet_bosses.jpg`, `sheet_sol.jpg`, `sheet_web.jpg`, `sheet_int2.jpg`, `sheet_qa_lair.jpg`.
- **Forward+:** not captured this round. Lavapipe renders at well under 1 fps and the machine was shared, so the time went to the movement and interior evidence. The Forward+ look is unscored beyond the code (`settings.gd:648`).

I also used the **QA round 4 agent's** evidence, captured in parallel on the same commit (`scratchpad/qa_r4/`): the interiors at every tier (`nat_views/`, `sheet_nat_interiors.jpg`), the lair hub (`w_lair/`), the cutscene (`sheet_cutscene*.jpg`), the menu, the office, and a boss fight (`sheet_fight.jpg`). `docs/qa/QA_ROUND_4.md` had not landed on origin when this report was written; its findings should be merged into the round 5 plan when it does.

**Limits (same as every round):** software rendering runs at about 1 fps here (the machine was also shared with the QA agent, load average above 20), so **feel and timing are judged from code and frame sequences, not from play at speed.** No round has had a real-GPU pass yet. Nobody here can hear audio; the audio score is from the files, the loudness numbers and the code.

## The bar

| Area | Categories | Compared with |
|---|---|---|
| Realism and atmosphere | Visuals, Characters (look), Story and presentation | **Until Dawn** |
| Animation and action movement | Characters (motion), Combat (feel) | **The Blade film** |
| Gameplay and features | Loop, Combat (systems), UI | **Elden Ring Nightreign** |

Target: **Steam desktop** (mouse and keyboard plus gamepad). Touch UI is not scored.

## Score table

| # | Category | R3 | **R4** | One-line reason |
|---|---|---|---|---|
| 1 | Visuals | 5.5 | **6** | **Up:** real interiors with mood (the manor's dining room and bedroom, the club's den and dance floor, the clock face from inside), generated 1970s cars, a capped Silver Nova, warm close-ups in the cutscene. **Still down:** Sol is a black cut-out on the night streets, the pavements and stone facades still sparkle on Medium/High, boss arenas are a magenta wash, the greatsword scabbard is a flat black plank, and there is no desktop Forward+ build with volumetrics. |
| 2 | Characters and animation | 5.5 | **6.5** | **Up:** the biggest movement gain yet. Real mocap kicks (push, roundhouse, spin, flying, kick-into-slash), a two-handed grip with a 0.000 m hand gap, a weighty jumping overhead, a real walk and crouch, a calm idle with neck limits, dash afterimages in Sol's own shape. **Still down:** no face moves (no blink, no jaw), the boss auras and bubbles are still on (Marcus, the Knight, Lady Sabine), an orange seam glows on Sol's neck in the close-ups, and there are no acrobatics (no flip, wall-run or aerial combo). |
| 3 | Combat and feel | 6.5 | **7** | **Up:** a kick button with routes (kick, double, slash-kick, finisher, sprint and air), guard breaks that read the wind-up, buffered kick-into-cut, hit-stop on every connect, the fresnel hit rim, per-Art VFX, Blood Tablets and Capsules with an interruptible drink, controller rumble. **Still down:** at the 4.8 m gameplay camera Sol is a sixth of the screen tall, so the kicks read as a white ring and a silhouette; boss move sets haven't changed since R3 (no delayed swings, no riposte stance); nothing tuned on a real pad at speed. |
| 4 | Loop and level design | 6.5 | **7.5** | **Up:** Nightreign's "enterable structures with loot" arrived in force: the two-storey Belle Rive manor with chests, a guard and a locked room; the Vesper Line subway; the Sanguine club with a blood den and a named elite; the St. Roch office with an NPC; the climbable clock tower with a chest at the top; the walkable lair hub with stations and a stat wardrobe; save slots. **Still down:** no traversal (vault, rooftops), no map events, one character kit, small interiors where the camera can't fit. |
| 5 | Audio | 7 | **7.5** | **Up:** Sol's new Gideon voice (the owner's ask, 22 files directed per line), boss music only during boss fights, the web audio fix, kick and clash SFX, one footstep per planted foot. **Still down:** boss themes are still 29–33 s loops (6+ repeats per fight), there are no boss pre-fight or phase lines, and still nobody has listened to the music on real speakers. |
| 6 | UI/UX (desktop) | 6.5 | **7** | **Up:** Continue / Load / New with 3 slots and an autosave, the wardrobe with stat deltas and a mirror try-on, the quick-use HUD, no move-name captions, pad-aware prompt text. **Still down:** the HUD is still all words with a two-row key strip on screen at all times, big centre banners over combat ("FRENZY / The beast is loose", "SUNRISE…"), no button-glyph icons, the map is still a schematic. |
| 7 | Story and presentation | 5 | **5.5** | **Up:** the Begin the Hunt cutscene is the first staged scene in the game: letterboxed shots, arm IK on the laces, lapels and shades, Nia's voiced line, a walk-out down the tunnel. Lionel at the office. **Still down:** shots 1–3 crop Sol's head out of frame, faces don't move, bosses still never speak before the fight, and Seraphine is still never seen. |
| 8 | Code | 6.5 | **6.5** | **Up:** about 560 checks across the smoke test and 9 feature suites, the skinned-mesh compression guard, a reusable cutscene helper, clean save-slot migration. **Still down:** `city.gd` is 4,291 lines (R3: 4,148), `.get()` / `has_method` calls rose to 538 (R3: 404), 13 `class_name`s, three `get_node()` errors on every web boot, and still no Windows or Linux export preset. |
| 9 | Web and performance | 6.5 | **7** | **Up:** the `.pck` is down to 45.3 MB (R3: 50.9) despite five new places, interiors cost 81–230 draws on High, quality tiers and the pre-warm work, the Forward+ path already toggles SSAO/SSR/volumetrics by tier. **Still down:** no desktop export preset or Forward+ budget, and still no number from real hardware. |
| 10 | **Overall** | 6 | **6.5** | The round the game got bodies and places. Blade's kicks and two-handed weight are in, and Nightreign's "go inside and loot it" is in. What still holds it at 6.5 is the presentation layer the Until Dawn bar measures: faces that never move, bosses with no staged entrance, a black silhouette hero at night, sparkle, the magenta arenas and a word-heavy HUD. |

### R3 fix groups: what landed

| R3 group | Landed | Still open |
|---|---|---|
| **F, Blade movement** | **Most of it.** 8 mocap clips installed (kicks and two-handed). Kick input with routes for every type, guard break, buffered kick-into-cut, jump cut and plunge attacks, the two-handed grip IK on the heavy types (gap 0.000 m in `sheet_gs3.jpg`), the VFX kit with per-Art meshes and capped HDR, hit-stop, the fresnel rim (C7), kick SFX. | Acrobatics (no flip or wall move; the dodge body is still a lean), stomp finishers on downed enemies, per-type swing SFX families, the two-hand stance toggle on the longsword. |
| **G, bosses, voice, cinematics** | **Only the voice** (A2: Gideon). | The cine camera kit (S2), boss pre-fight beats and phase lines (S1, A3), no auras or veins outside the intro (C4; `boss_base.gd:186` still builds the aura for the whole fight), jaw flap and blinks (C5), 120 s themes (A1), boss delayed swings (G4), Seraphine (S3). **This is the round's biggest gap.** |
| **H, desktop look and Steam** | Rumble (G5). The wet shader floors roughness at 0.3 (part of V2). The Forward+ environment toggles by tier in `settings.gd`. | **No desktop export preset** (K3), no GodotSteam, no volumetric light shafts tuned for the lamps or the rose window (V1), the **sparkle on pavements and stone facades** (V2, fourth report running), the **magenta arena wash** (V3). |
| **I, interiors** | **All of it and more.** The manor (L2), the club and its blood den (L3), plus the subway, the office and the clock tower. | Small rooms need a camera arm cap (see V7). |
| **J, HUD and code health** | The message queue in part (night card collapses after 4 s; no move names). Pad-aware prompt text. | The HUD diet (U3), glyph icons (U2), the parchment map (U4), the `city.gd` split and typing (K1, K2). |
| **QA-fix and lair agents** | The Descent T-pose fix, the crypt bed, pck trim, Sol's rim at night (stronger, not enough), the walkable lair and wardrobe. | — |

### Owner's requests: status

| Request | Status at `36e8240` | Evidence |
|---|---|---|
| Two-handed swings and kicks | **Done and good.** The overhead greatsword chop (`gs_charged`) has a real crouch-and-leap anticipation and a planted follow-through; the kicks are real mocap. | `sheet_gs_charged.jpg`, `sheet_gs3.jpg`, `sheet_kicks.jpg` |
| A more aggressive voice for Sol | **Done** (Gideon, 7.38 credits). Not heard here. | `assets/audio/CREDITS.md` |
| Enter the plantation house and loot it | **Done.** | `qa_r4/nat_views/medium_manor_*.png` |
| Lair hub with a wardrobe that gives stats | **Done.** | `sheet_qa_lair.jpg` |
| Real walk, crouch, relaxed arm, sword on his back | **Done.** | `sheet_sol.jpg` |
| Blade-style hip-hop only in boss fights | **Done.** Loops are still 30 s. | `audio.gd`, `docs/assets_r4/LEDGER.md` |
| Dash "coats" are Sol's silhouette | **Done.** | `sheet_sol.jpg` |
| No on-screen move names | **Done.** The Frenzy and Sunrise banners are still centred, large and long. | `sheet_trail.jpg` |
| Save slots, main menu, the cutscene | **Done.** The cutscene crops his head in shots 1–3. | `qa_r4/sheet_cutscene.jpg` |
| Graveyard with crows, clock tower, subway, club, office | **Done.** | `sheet_nat_interiors.jpg` |
| Distorted characters | **Fixed and guarded** (`tools/compress_char_meshes.gd` skips skinned meshes; the smoke test checks it). No shredded mesh in any capture this round. | all sheets |

---

## 1. Visuals — 6 / 10 (against Until Dawn)

**What's good**
- **The Belle Rive dining room and bedroom** (`medium_manor_dining.png`, `medium_manor_bedroom.png`): candle pools on a long table, damask wallpaper, a portrait, a four-poster in red. The closest the game has come to an Until Dawn room.
- **The Sanguine den and dance floor** (`medium_club_blood_den.png`, `medium_club_dance_floor.png`): crimson booths, a chandelier, a lit floor with a dancing crowd. Concept art 09 is recognisable.
- **The clock tower top** (`medium_tower_top.png`): the backlit clock faces from inside are a striking, original image.
- **The cutscene close-ups** (`sheet_cutscene2.jpg`): warm bench light on Sol's face, the shades going on. Real cinematic lighting on a character for the first time.
- **The lair and menu** stay the strongest set in the game.
- **Silver Nova** is now a ring, not a white disc (`sheet_vfx_a.jpg`; frame luminance +0.00–0.02 over the base).
- **Cars** are real 1970s models now, not boxes (the sedans and pickups on the plaza, `sheet_sol.jpg`, `web/autohunt_debug_2.png`).
- **The plaza at night on Medium** (`sheet_sol.jpg`): the Undercroft arch with its angels and red uplight, cobbles, lit shopfronts and gas lamps. It now matches concept 01 in layout and mood.

**Deductions**

| # | Sev | Where | Evidence | Fix | Effort | Credits |
|---|---|---|---|---|---|---|
| V1 | High | Steam renderer: `export_presets.cfg`, `project.godot`, `scripts/settings.gd`, `scripts/atmosphere.gd` | **Carried from R3.** `export_presets.cfg` has only the Web preset. The desktop Forward+ path toggles SSAO / SSR / volumetric fog per tier (`settings.gd:648`), but nobody has tuned it, captured it or shipped it. | Windows and Linux presets on Forward+. A tuned High/Ultra look: volumetric fog density 0.02–0.04 with per-light `light_volumetric_fog_energy` on the gas lamps, the rose window and the club spots; SSR on puddles; glow capped. Capture the plaza, manor hall and club through lavapipe as the reference. | M | 0 |
| V2 | High | `scripts/wet_materials.gd`, `city.gd` stone and sidewalk materials | **Fourth report running.** The roads are calmer, but the **sidewalks and the cathedral facade still sparkle white per pixel** on Medium (`qa_r4/nat_views/medium_plaza.png`). The 0.3 roughness floor is in the wet shader; the sidewalks and stone use another material path. | Apply the same footprint-based detail fade and roughness floor to the sidewalk, cobble and facade materials; drop their normal strength to ≤0.3; on Forward+ let SSR carry the wet look. Add a CI luminance-variance check on a fixed plaza frame. | S | 0 |
| V3 | High | `hunt/hunt_fx.gd`, `hunt/curfew_ring.gd`, boss arena | **Better on some arenas, still heavy.** On the Drowned Lawn the floor now stays cold and readable, but the Curfew wall and the sky fill the top half with saturated red, and a glowing ring disc sits under the boss at the intro (`sheet_bosses.jpg`). In the street arena the floor is still a flat magenta disc (`qa_r4/sheet_fight.jpg`). | Tint only the sky and the wall; halve the wall's emissive during the boss state; replace the solid floor disc with a thin edge decal everywhere. | S | 0 |
| V4 | High | Sol's lighting at night: `player.gd`, `atmosphere.gd` | Sol is still a black cut-out on the night street (`medium_plaza.png`, `medium_crypt_stairfoot.png`) and in the wardrobe mirror (`sheet_qa_lair.jpg`). The QA3 rim helped in the crypt only. | A camera-relative key and rim on a character-only light layer (cull mask), warm from the nearest lamp, plus a small ambient floor on Sol's materials at night. | S | 0 |
| V5 | Med | `scripts/sol_sheath.gd` (`back_great` mount) | **The greatsword and halberd scabbard is a flat black plank** taller than Sol's back (`sheet_gs_charged.jpg`, `sheet_gs3.jpg`), visible in every heavy-weapon frame. | A proper scabbard mesh (leather wrap, metal throat and chape, bevelled), or hang the heavy blades bare on a strap like the hammer. | S | 0 (optional: 1 generated mesh, about 2) |
| V6 | Med | `vfx_kit.gd` sparks | Spark and debris particles render as **grey squares** in daylight frames (`sheet_gs3.jpg`, side 2–5). | Soft round or streak textures with additive blending; size by distance. | S | 0 |
| V7 | Med | Camera in small interiors: `player.gd` `arm_cap` (only the manor sets it), `map/clock_tower.gd`, `map/cemetery_office.gd`, `lair/lair_hub.gd` | In the office and the tower hall the camera ends up **inside Sol's coat or a wall** (`medium_office_door.png`, `medium_tower_hall.png`, `medium_office_desk.png`); in the lair it clips into furniture (`w_lair/l13.png`, `l14.png`), and the web `?lair` start frames a blurry pillar across the right third (`web/lair_0.png`). | Set `arm_cap` (2.2–2.6 m) and a higher pitch inside every interior volume, as the manor does; fade Sol's coat when the camera is within 0.6 m. | S | 0 |
| V9 | Med | The Descent (first shot of every Hunt): HLOD / impostor buildings in `city.gd` | From the drop-in height the far city is **grey boxes with window grids** under a pink haze (`web/autohunt_debug_0.png`). It's the first image of every run. | Start the Descent lower and closer to the landing street, or fog the HLOD band out; give the impostors roof silhouettes (spires, water towers). | S | 0 |
| V10 | Med | `player.gd` `spawn_afterimage` colours | The dash ghosts are near-black (`Color(0.08, 0.06, 0.12)`) on a near-black Sol, so the trail reads as a smudge, not afterimages (`qa_r4/crop_dash.png`, `sheet_dash_tab.jpg`). | A cold fresnel rim (blue-white or crimson) on the ghost material, alpha falling off along the trail. | S | 0 |
| V8 | Low | Concept 03, 05 | The Velvet Mile street and the Docks were not touched this round. | As R3 V5. | M | 0 |

## 2. Characters and animation — 6.5 / 10

**What's good (Blade)**
- **The two-handed overhead** (`sheet_gs_charged.jpg`): wind-up over the head, a small leap, the blade buried low with both hands on the grip and a deep lunge. This is the first move in the game that reads like the film.
- **The two-handed grip IK** holds: the log prints a hand gap of 0.000–0.002 m through `gs3` and `gs_charged`, and the left hand lets go cleanly at the end.
- **Kicks** (`sheet_kicks.jpg`): push kick, roundhouse, spin kick, flying kick and kick-into-slash from real mocap, with the sword kept in the right hand.
- **Locomotion** (`sheet_sol.jpg`): a calm walk, a low crouch creep, a relaxed idle with a fidget and neck limits. The dash ghosts are Sol-shaped now, though too dark to read (V10).
- **The cutscene** uses arm IK to tie his boots, tug his lapels and put on the shades. That's real staging.

**Deductions**

| # | Sev | Where | Evidence | Fix | Effort | Credits |
|---|---|---|---|---|---|---|
| C1 | High | Faces: `sol_modular_anim.gd`, the Nia, Marcus, Silas and Lionel rigs | **Carried from R3 (C5).** The cutscene holds 5 s close-ups on a face that never blinks or moves its mouth while Nia speaks (`sheet_cutscene2.jpg`). Until Dawn's entire presentation rests on faces. | Blinks (scale the lid region or a 2-frame eyelid texture swap every 3–6 s) and a jaw bone or jaw-region flap from the voice RMS (`AudioEffectSpectrumAnalyzer` on the Voice bus). About 40 lines per rig. | M | 0 |
| C2 | High | `hunt/bosses/boss_base.gd:186`, `hunt/elite.gd:32` | **Carried from R3 (C4).** The fresnel aura (the pink or red bubble) stays on every boss and elite for the whole fight (Lady Sabine in `medium_club_blood_den.png`, Dame Corvina in `sheet_fight.jpg`, the bosses in `sheet_bosses.jpg`). It makes grounded creatures look like game pickups. | Aura only while `intro_t > 0` and on the enrage beat; an emissive rim on the body instead; no vein overlay on the Knight and the Abomination outside phase 2. | S | 0 |
| C3 | Med | Sol's neck region texture | **A glowing orange seam on Sol's neck** in every cutscene close-up (`sheet_cutscene2.jpg`, cs07–cs09). | Fix the region mask or the emissive bleed at the head–body join (`assets/characters/sol/sol_body_regions.png`, `tools/build_sol_regions.gd`). | S | 0 |
| C4 | Med | Acrobatics: `sol_moves.gd`, `player.gd` | Blade flips over attackers and rolls out. The dodge is still a lean plus afterimages. | Use the owned `jump` and `kick_fly` clips for a short aerial evade; a "flip over" when dashing through a staggered enemy (a root-motion arc over the target). More clips need credits (see Credits). | M | 0 (8 per new clip) |
| C5 | Med | Cutscene framing: `cutscene/hunt_cutscene.gd` shots 1–3 | **Shots 1–3 crop Sol's head out of frame** (`qa_r4/sheet_cutscene.jpg` cs01–cs03): the boots shot shows a headless torso and shot 3 shows only legs. | Frame the boots shot from low and wide with the face in the top third, or cut to an insert of the hands; re-aim shot 2 at the chest and face. | S | 0 |
| C6 | Low | Scanned head | Still off. | As R3 C6. | M | 1 |

## 3. Combat and feel — 7 / 10

**Systems (Nightreign), about 8:** everything from R3, plus the kick button and its routes (`arsenal_moves.gd:182–210`), guard breaks, jump cut and plunge, Blood Tablets and Capsules with a hand-to-mouth beat a hit interrupts, merchant and workbench pharmacy, quick-use slots, rumble on hits (`main.gd:161`, 19 call sites).

**Motion (Blade), about 6:** the moves exist now. What holds it back is how they read at play distance and the enemies they land on.

| # | Sev | Where | Evidence | Fix | Effort | Credits |
|---|---|---|---|---|---|---|
| G1 | High | Combat camera: `player.gd:120` (`cam_arm := 4.8`), `_lock_camera` | At the default arm and pitch Sol is about a sixth of the frame tall, so a roundhouse reads as a white ring and a silhouette (`sheet_vfx_a.jpg`, `sheet_arts.jpg`). Blade's fights are shot close. | A combat camera: 3.4–3.8 m arm and a lower pitch while a fight is on (an enemy within `COMBAT_RANGE`), easing out for bosses; a short camera punch-in on kick and finisher connects (the finisher already does this at 2.7 m). | S | 0 |
| G2 | High | Boss move sets: `hunt/bosses/*.gd` | **Carried from R3 (G4).** No delayed swings, no riposte stance, no grab. The kick and guard break have nothing on the bosses to answer. | One delayed swing per boss, the Knight's riposte stance (punished by a kick), the Alpha's pounce, Marcus's feint blink. | M | 0 |
| G3 | Med | Hit reactions on enemies | The roundhouse does throw the dummy out of frame (`sheet_kicks.jpg`), but enemies have no stagger-back, knockdown or get-up clip, so a kick lands as a slide plus a white impact ring. | A stagger-back and a knockdown with get-up on the enemy rigs (2 library clips, see Credits; until then a tweened fall), triggered by `kick` and `knock` rows. Swap the flat white ring for a dust burst and a short camera punch. | M | 0 (16 for clips) |
| G4 | Med | Real-pad tuning | Never felt at speed. | A one-hour real-GPU session with a pad and a checklist (cancel windows, kick buffer, lock-on swaps). | S | 0 |

## 4. Loop and level design — 7.5 / 10

**What's good:** five enterable places, each with loot and a reason to go in; the manor's locked room ("the mistress of the house keeps the key") is exactly Nightreign's guarded-loot loop; the lair hub turns between-runs into a place with stations; the wardrobe feeds stats.

| # | Sev | Where | Evidence | Fix | Effort | Credits |
|---|---|---|---|---|---|---|
| L1 | High | Traversal | **Carried from R3.** No vault, no rooftops. The clock tower is the only vertical space. | A sprint-vault on low walls and car bonnets, walkable roofs on 2 Old Quarter blocks, a "blood leap" between them. | M–L | 8 (vault clip) |
| L2 | Med | Map events | **Carried from R3.** Every night is the same shape plus a modifier. | One roaming event per Hunt: a Court procession to ambush, or the burning chapel. | M | 0 |
| L3 | Med | Interiors in the Hunt flow | The interiors are POIs; nothing in the night pushes you into them. | Make the night's boss clue or a Rite drop live in one interior per run (the manor's strongbox, the den, the tower chest). | S | 0 |
| L4 | Low | Character kits | One hunter. The wardrobe sets are a start. | Three named loadouts (blade + outfit + charm) that change the kit, picked at the rack. | M | 0 |

## 5. Audio — 7.5 / 10

| # | Sev | Where | Evidence | Fix | Effort | Credits |
|---|---|---|---|---|---|---|
| A1 | High | `assets/audio/music/boss_*.ogg`, `rival_crowe.ogg` | Still 29.4–32.8 s each (ffprobe). A 3-minute fight hears one loop six times. | The owner listens first. Then longer takes (see Credits) and a phase-2 crossfade under 50% HP. | S | needs a top-up |
| A2 | Med | `data/dialogue.json`, boss intros | No pre-fight exchange and no phase lines; Sol's new voice has nothing to answer. | 14 lines (a taunt and a phase line per boss, Sol's replies). | S | needs a top-up |
| A3 | Low | Swing families | The 9 weapon types still share the sword swing SFX. | 4 families made with ffmpeg from the existing hits (pitch, low-pass, layered whoosh). | S | 0 |

## 6. UI/UX (desktop) — 7 / 10

| # | Sev | Where | Evidence | Fix | Effort | Credits |
|---|---|---|---|---|---|---|
| U1 | High | `hud.gd`, `ui/hunt_hud.gd` | **Carried from R3 (U3).** BLOOD, HUNGER, DAYWALKER (sunlight heals you), DASH 3/3, RANK, TITHE and three counters, plus a **two-row key strip on screen at all times** (`medium_plaza.png`, `sheet_hunt2.jpg`). Nightreign shows two bars and a few icons. | Bars without labels, dash pips under the blood bar, counters on the map only, the key strip off after the first Hunt (Settings toggle, on by default for a new save). | M | 0 |
| U2 | High | `hud.gd` announce, `player.gd` Frenzy, `hunt_director` Sunrise | Big centred banners over combat: "FRENZY / The beast is loose" stays up through the whole Frenzy (`sheet_trail.jpg`), "SUNRISE / Vampires burn…" in three lines over the manor (`medium_manor_dining.png`). | One small top-centre line for 1.5 s; Frenzy shown by the edge veins and a timer ring on the blood bar. | S | 0 |
| U5 | High | Boss intro: `boss_base.gd` title, `hunt_story.gd` phase line, the boss bar | **The boss's name is on screen three times at once** (top phase line, a two-line centre title over the fight, the bar label), for the whole of the first seconds of the fight (`sheet_bosses.jpg`). | The centre title only during a staged entrance (S1), then gone; the bar carries the name; the phase line shows the night only. | S | 0 |
| U3 | Med | Glyphs | Prompts switch text ("[Y]", "LB") but there are no button icons; Steam Deck players expect glyphs. | An icon font or 2 small atlases (Xbox, PlayStation) through one `Glyphs.for_action()` helper. | M | 0 |
| U4 | Med | `ui/map_screen.gd` | The map is a clean schematic (`sheet_hunt2.jpg`), now cheap to draw. | A parchment texture behind the baked layer, hand-drawn district edges. | S–M | 0 |

## 7. Story and presentation — 5.5 / 10

| # | Sev | Where | Evidence | Fix | Effort | Credits |
|---|---|---|---|---|---|---|
| S1 | High | Boss entrances: `boss_base.gd`, `hunt_director._spawn_boss`, reuse `cutscene/cutscene.gd` | **Carried from R3 (S1), asked for since R2.** The cutscene helper now exists (shot list, letterbox, skip). Bosses still pop in with a puff. | A 4–6 s beat per boss on the cutscene helper: a low cut to the boss (roar or idle clip), one taunt, Sol's reply, then the bar. Can ship silent with subtitles first and get voiced later. | M | 0 (voice later) |
| S2 | Med | Seraphine | Never seen. | A rooftop silhouette over the Final arena with two subtitled lines. | S | 0 |
| S3 | Med | Silas, Lionel | One-line characters. | 3 lines before and 1 after the Silas duel; Lionel trades a rumour per night. | S | 0 (voice later) |

## 8. Code — 6.5 / 10

| # | Sev | Where | Evidence | Fix | Effort |
|---|---|---|---|---|---|
| K1 | High | `export_presets.cfg`, new `scripts/platform/steam.gd` | **Carried from R3 (K3).** No desktop preset, no Steamworks. This is now the main blocker to the stated platform. | Windows and Linux presets; GodotSteam behind a flag: achievements, cloud saves on the 3 slots, rich presence. | M |
| K2 | Med | `scripts/city.gd` | 4,291 lines and growing. | Split into materials, batcher, quarters and props. | M |
| K3 | Med | Whole codebase | 538 `.get()` / `has_method` calls (R3: 404). | Type `main`, `director` and `player` references in the new map scripts first (`manor.gd`, `velvet_club.gd`, `vesper_subway.gd` use `has_method("_url_flag")`). | M |
| K4 | Low | Boot | Three `get_node() with absolute paths from outside the active scene tree` errors on every web boot (`web/plain_log.txt`, 10.2 s). | Defer the lookup to `_ready()` or use the autoload directly. | S |

## 9. Web and performance — 7 / 10

| # | Sev | Where | Evidence | Fix | Effort |
|---|---|---|---|---|---|
| W1 | High | Desktop Forward+ budget | No preset, no budget, no capture. | With V1: a Forward+ frame budget (≤1,500 draws on a GTX 1060-class GPU) and a lavapipe capture in CI. | M |
| W2 | High | Real hardware | Every number is still software rendering. | The owner runs `?bench` (web) or `--bench` (native) on a desktop GPU and pastes `BENCH_RESULT`. | S |
| W3 | Low | Web `.pck` 45.3 MB | Fine for a test build. | — | — |

## 10. Overall — 6.5 / 10

R4 delivered the two things R3 said were missing most from the Blade and Nightreign bars: **bodies that kick and swing with two hands**, and **places to go inside**. The Until Dawn bar barely moved, because the R3 presentation group (boss beats, faces, auras, the cine camera) did not land, and the desktop look (Forward+, sparkle, arena wash, Sol's rim) was not finished. Round 5 should be about presentation, not content.

---

## Round 5 fix plan

All groups are 0-credit unless marked. They own separate files so they can run in parallel.

### Group K — Boss presentation (agent 1; the top priority)
**Files:** `scripts/hunt/bosses/*.gd`, `scripts/hunt/elite.gd`, `scripts/hunt/hunt_director.gd` (`_spawn_boss` only), `scripts/cutscene/*` (reuse), `scripts/hunt/hunt_fx.gd`, `scripts/hunt/curfew_ring.gd`.
1. **S1:** boss entrance beats on the cutscene helper, subtitled (voiced later). *(Story +0.5, Characters +0.25.)*
2. **C2:** auras only during the intro and enrage; no veins outside phase 2. *(Characters +0.25, Visuals +0.25.)*
3. **V3:** cold arena floor, thin ring edge, dimmer Curfew wall in the boss state. *(Visuals +0.25.)*
4. **G2:** a delayed swing per boss and the Knight's riposte stance. *(Combat +0.25.)*
5. **S2:** Seraphine's silhouette over the Final arena. *(Story +0.25.)*
**Effort:** M–L. **Credits:** 0.

### Group L — Faces and close-ups (agent 2)
**Files:** `scripts/sol_modular_anim.gd`, a new `scripts/face_anim.gd`, the Nia / Marcus / Silas / Lionel rig scripts, `scripts/audio/dialogue.gd` (RMS tap), `scripts/cutscene/hunt_cutscene.gd`, `tools/build_sol_regions.gd`.
1. **C1:** blinks and a voice-driven jaw on Sol, Nia, Lionel, Marcus and Silas. *(Characters +0.25, Story +0.5.)*
2. **C5:** re-frame cutscene shots 1–3. *(Story +0.25.)*
3. **C3:** the neck seam. *(Characters +0.1.)*
**Effort:** M. **Credits:** 0.

### Group M — Desktop look and Steam (agent 3)
**Files:** `project.godot`, `export_presets.cfg`, `scripts/settings.gd`, `scripts/atmosphere.gd`, `scripts/wet_materials.gd`, `scripts/city.gd` (material functions only), new `scripts/platform/steam.gd`, `player.gd` (character light layer only, coordinate with Group N).
1. **V1 + W1 + K1:** Windows and Linux Forward+ presets, a tuned volumetric High/Ultra look, a Forward+ budget, GodotSteam behind a flag. *(Visuals +0.5, Web +0.5, Code +0.5.)*
2. **V2 + V9:** sidewalk, cobble, facade and pine-needle sparkle, with a CI variance check; a lower Descent that hides the HLOD boxes. *(Visuals +0.25.)*
3. **V4:** Sol's character key and rim at night. *(Visuals +0.25, Characters +0.1.)*
**Effort:** M. **Credits:** 0.

### Group N — Combat camera and reads (agent 4)
**Files:** `scripts/player.gd` (camera functions only), `scripts/enemy.gd` (reactions), `scripts/vfx_kit.gd` (sparks), `scripts/sol_sheath.gd` (the heavy scabbard), interior scripts' camera caps (`clock_tower.gd`, `cemetery_office.gd`, `lair_hub.gd`; one line each).
1. **G1:** the close combat camera and connect punch-ins. *(Combat +0.25, Characters +0.25.)*
2. **V7:** `arm_cap` in every interior. *(Visuals +0.1, UI +0.1.)*
3. **G3:** kick stagger-back and knockdown reactions. *(Combat +0.25.)*
4. **V5, V6, V10:** a real scabbard for the heavy blades; round spark sprites; a readable rim on the dash ghosts. *(Visuals +0.1, Characters +0.1.)*
5. **C4:** an aerial evade from the owned `jump` / `kick_fly` clips. *(Characters +0.1.)*
**Effort:** M. **Credits:** 0.

### Group O — HUD diet (agent 5)
**Files:** `scripts/hud.gd`, `scripts/ui/hunt_hud.gd`, `scripts/ui/map_screen.gd`, `scripts/ui/ui_style.gd`, a new `scripts/ui/glyphs.gd`.
1. **U1 + U2 + U5:** label-free bars, dash pips, key strip off after the first Hunt, one small top line for banners, the boss name once. *(UI +0.5.)*
2. **U3:** glyph icons for Xbox and PlayStation. *(UI +0.25.)*
3. **U4:** the parchment map. *(UI +0.1.)*
**Effort:** M. **Credits:** 0.

### Later — Traversal and code health
- **L1** (vault, roofs, blood leap) after Group N frees `player.gd`. Needs the vault clip (8 credits) or a procedural vault.
- **K2, K3, K4:** split `city.gd`, type the map scripts, fix the boot errors (after Group M).
- **L2, L3:** one map event per Hunt, and route a clue through one interior per run.

**Expected after round 5 if K–O land:**

| Visuals | Chars/Anim | Combat | Loop | Audio | UI | Story | Code | Web | Overall |
|---|---|---|---|---|---|---|---|---|---|
| 7 | 7.25 | 7.75 | 7.5 | 7.5 | 7.75 | 6.75 | 7 | 7.5 | 7 |

---

## Credits

**Balance: 3.24** (checked with `balance` on 2026-12-03). That buys almost nothing useful: one 56 s music take (3.59) is already out of reach. **Every spend below needs the owner to top up.** Prices are quotes or ledger prices from earlier rounds:
- **Library animation clip** on Sol's body: **8 credits each** (ledger, `docs/animation_reference/README.md`).
- **Music**, `elevenlabs_music_v2`: **3.59** for a 56 s take, **7.68** for 120 s (quoted in R3 and in `docs/assets_r4/LEDGER.md`).
- **Voice**, `elevenlabs_v4`, Sol's preset Gideon: about **0.46** per short line (R3 quote; the R4 voice job cost 7.38 for 22 files with tests).

| # | Spend | What it buys | Cost | Needs top-up |
|---|---|---|---|---|
| 1 | **Boss and Sol lines for the entrance beats:** a taunt and a phase line per boss (4 bosses) plus Sol's 6 replies, and 4 for Silas: about 18 short lines | Voices Group K's beats (S1, A2, S3) | **about 8.5** | yes |
| 2 | **Boss themes at 120 s**, 4 night bosses, after the owner listens to the current loops | Ends the 6× loop repetition (A1) | **30.72** | yes |
| 3 | **Acrobatic clips:** `Backflip_Sweep_Kick_inplace` (604) and `Run_Jump_and_Roll` (459) | Blade's flip-out and a real dodge body (C4) | **16** | yes |
| 4 | **Vault clip** `Parkour_Vault_with_Roll_inplace` (651) | Traversal (L1) | **8** | yes |
| 5 | **Knockdown and get-up for the street enemies** (2 library clips on the enemy rig) | Kick reactions (G3) | **16** | yes |
| 6 | **Rival theme at 120 s** | Silas's duel | **7.68** | yes |
| 7 | Sol ±30° re-capture for the scanned head | Face realism (C6) | **1** | no (fits the 3.24) |

**Recommended:** a top-up of **about 65** covers items 1–4 (63.2) with a small reserve. If the owner tops up less, spend in order 1 → 3 → 2 (2 only after the listening test). **Within the current 3.24, spend nothing** except item 7 if the scanned-head work starts; keep the rest as a retake reserve.

**Don't buy:** video generation, new enemy bodies, or more props. Round 5's gaps are code and staging, not assets.

---

## Ceiling (Steam desktop, this pipeline)

| Category | Realistic max | R3 | **R4** | What stops it | What would raise it |
|---|---|---|---|---|---|
| Visuals (vs Until Dawn) | **7–7.5** | 5.5 | 6 | AI textures with baked light, no photogrammetry, no hand-lit pass. | Forward+ volumetrics, a hand-lit pass on the plaza, manor and club, photoscanned materials. |
| Characters and animation | **7–7.5** | 5.5 | 6.5 | No facial capture; library mocap has few Blade-style sword verbs. | Blink and jaw now; blendshapes from a phone capture; a paid mocap session of 20–30 Blade moves (still the single biggest lift). |
| Combat and feel | **8.5** | 6.5 | 7 | Boss AI depth, never tuned on real hardware. | The combat camera, boss move sets, a pad session. |
| Loop and level design (vs Nightreign) | **8** | 6.5 | 7.5 | No co-op (out of scope); hand-made content. | Traversal, map events, loadout kits. |
| Audio | **8** | 7 | 7.5 | AI voice range; short loops. | Longer themes, boss lines, a human actor for Sol later. |
| UI/UX | **8.5–9** | 6.5 | 7 | Nothing technical. | The HUD diet, glyphs, the map. |
| Story and presentation (vs Until Dawn) | **6.5–7** | 5 | 5.5 | No facial performance means no close-up drama. | Boss beats, jaw and blinks, then blendshape faces. |
| Code | **9** | 6.5 | 6.5 | Nothing. | Steam presets, the splits, the typing. |
| Desktop performance | **8.5** | 6.5 | 7 | Nothing hard on desktop. | A Forward+ budget and a real bench. |
| **Overall** | **about 7.5–8** | 6 | 6.5 | The AI-asset and library-mocap pipeline. | Facial capture and a mocap session move the ceiling; code alone tops out near 7.5. |

**For the owner:** this round closed most of the Blade gap you can close with library clips (kicks and two-handed weight are in and look right in frame sequences) and most of the Nightreign "enterable places" gap. What's left under 7 is almost all **presentation**: bosses that arrive without a staged entrance, faces that never move, a black silhouette hero at night, the magenta arenas and the word-heavy HUD. None of it needs credits. The one thing only you can do is **run `?bench` on a real PC and play 15 minutes with a pad**, because every feel judgement so far has been made at 1 frame per second.
