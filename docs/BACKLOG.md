# Owner backlog

Requests from the owner's playtests that aren't built yet, in the order they'll be picked up. Agents remove an item when it lands. The coordinator keeps this current.

## In progress
- **PRIORITY 1: RE Requiem-style interaction and combat** (Next 1 below). Agent running.
- **PRIORITY 2: story campaign** (Next 2 below). Agent running.
- **Soundscape (owner):** no music in the street or regular fights. Music only in the lair/basement before a Hunt and in boss fights. Otherwise footsteps, blade and kick impacts, enemy attacks, place-dependent ambience, light rain when rain is on, occasional wind. Agent running.
- Lag fix and over-the-shoulder camera: landed (a browser timing check is still due).
- **Round 5 fixes** from docs/CRITIC_REPORT_R4.md (R4: 6.5 overall):
  - **N, combat camera:** a closer camera in fights, interior camera limits, kick knockdowns, a real scabbard.
  - **O, HUD diet:** fewer words, pad button icons, a parchment map.
  - QA round 4 finishing.

## Next, in this order
0. **Sol's sword hand (owner, next after faces).** The hand holding a weapon looks wrong: the fingers don't wrap the grip, the handle seems to pass through the fist, and the wrist and guard placement are off. Fix the finger curl, the wrist angle and the grip point per weapon class (longsword, katana, daggers, greatsword, cleaver, hammer, polearms); verify with tests/shots_gear.gd --set=weapons close-ups.
1. **Resident Evil Requiem-style action and interaction (owner, high).** Reference: Leon's sections.
   - Searchable world: drawers, cabinets, lockers, desks and wardrobes open with a short animation and hand IK to reveal items. Locked ones need a lockpick (consumed) or a key. Safes and strongboxes take codes found as notes in the world. A few "sealed" cabinets need a later tool.
   - Combat: stagger-then-finish. Kick or shoot a leg to stagger, then a contextual finisher on [E]: a roundhouse, a blade execution, a stomp.
   - Pick up a downed enemy's weapon for a few swings.
   - Melee weapon sharpness: it dulls with use and is sharpened at a whetstone or the lair bench. Parry is weaker or impossible when dull.
   - Keep our loadout, crates and Blood Rite.
2. **Story campaign (owner).** An original, strong, staged storyline in the RE style. A story treatment first (acts, characters, the Seraphine reveal, boss motives), then cutscenes using the cutscene helper.
0. **Combat VFX pass (owner, next after the sword hand).** The boss ground circles, the line marks before a boss attack, and the explosions/bursts look cheap. Rebuild them to read as real: telegraphs as cracked/glowing ground, blood or ash on the floor instead of flat neon rings; line attacks as a scorched streak; explosions with a flash, smoke, embers, debris, a light pop and a scorch decal left behind. Keep them readable, cheap on the web build (CPUParticles, no new heavy shaders on phones), and checked by close-up screenshots. Files: hunt/hunt_fx.gd (circle_telegraph, line_telegraph), vfx_kit.gd, bosses.
0. **Smoother gameplay (owner, after the VFX pass).** Owner's specifics, do these first: (a) characters slide too much in fights. Root the feet during attacks, hits and turns; no ice-skating; match move speed to the stride and stop sliding on hit-reacts. (b) The enemy idle animation looks wrong: their hands are folded/bent upward. Replace it with a natural, menacing idle (arms hanging or weapon held low, weight shifting), checked with close-up screenshots on every enemy type. Then: Hunt down frame hitches and stutter (web and desktop), smooth animation blends between moves, run/stop/turn, dodge and attack chaining, and make the camera follow steadier. Measure frame times in a real Hunt before and after.
0. **Moon Shrine prop bug (owner, playtest Dec 16, low priority).** At a Moon Shrine micro-POI (scripts/hunt/micro_poi.gd "shrine") there is a weird 3D object on it by the candles. Find what mesh is there (wrong/placeholder/misplaced) and fix it; screenshot before/after.
0. **Real effects pass 2 (owner, playtest Dec 16, NEXT after smoother gameplay part 2).** The owner still sees plain circles where there should be real-looking effects:
   (a) BLOOD ON THE GROUND: hit/bite/kill blood pools and splatter are flat round discs. Make them real: irregular splatter and drip shapes, a wet dark-red sheen that soaks into the street, spray direction from the hit, pools that spread from bodies, and trails. Keep them cheap and capped (respect Mobile mode).
   (b) BOSS ATTACK CIRCLES: the owner still sees plain rings in a real playtest after the VFX pass went live. Find every telegraph code path that bypasses the new hunt_fx circle_telegraph/line_telegraph (per-boss custom rings, enemy.gd, bosses/*, Mobile mode or low-tier fallbacks) and check on the web build in iPhone emulation with Mobile mode on as well as desktop. NOTE: the owner saw plain circles ON THE IPHONE (web, Mobile mode on by default). Suspect the new ground shader (hunt_fx _ground_mats: crack/soot noise, progress uniform) compiles differently or fails on iPhone Safari WebGL2 / GL Compatibility, or Mobile mode's lower mip/texture settings wash out the 48 px noise, leaving only the rim. Verify the shader on WebGL2 with mobile=1 and make it robust (precision qualifiers, no unsupported built-ins, enough noise contrast).
   Also check the Curfew boss's closing ring wall ("Ring's almost shut") on the iPhone: the owner was fighting it when reporting plain circles; make the wall read as a real barrier (light/smoke/police-line), not a flat ring.
   (c) LOOT RINGS: see the next entry; fold it into this pass.
0. **Loot circles (owner, playtest Dec 16).** When items appear after opening coffins, cabinets and other containers, they show circles (likely pickup marker rings/halos on the items or the floor). Make loot read RE-style instead: the item itself sits visibly in the container with a subtle glint, no gamey rings. Check every container type (searchable.gd cabinets/drawers, Hunt coffins/crates) and screenshot before/after.
0. **Real mouth and jaw movement (owner, after smoother gameplay).** The current talking mouth is a dark line painted on the lips. Add mouth/jaw controls (jaw bone or blendshapes) to the character models so lips actually move.
0. **NEXT WEEK (on hold, owner): character model deep dive.** Postponed by the owner on Dec 16; do not start until they say. The owner plans to bring higher-detail models from Tripo 3D (their newest high-detail version) for Sol and the other characters, to push realism toward 10/10. Prep: list every character model and how it is rigged/imported; the new models need full finger bones and face/mouth controls (jaw bone or blendshapes), which also fixes the fixed-fist hand and the painted-on mouth. Keep the web build memory-safe (texture size limits, LODs). Ask before spending any credits.
0. **(Low priority) Touch controls toggle on the main menu.** Turn phone touch controls on or off. Mouse, keyboard and gamepad always work regardless. Assigned to the HUD agent, after its main work.
1. **K, boss presentation (moved down by the owner):** staged entrances, auras only at the intro and enrage, a calmer Curfew wall, boss moves, Seraphine. Work so far is saved on its agent branch; resume after the two priorities.
1. **M, desktop look and Steam:** Windows and Linux presets, Forward+ look and budget, fix the sparkle and the first-shot buildings, a light on Sol at night.
2. **L, faces:** blinks and a voice-driven jaw, reframe the cutscene shots, the neck seam.
3. QA round 5, then critic round 5.


## Done recently
- Smoother gameplay, part 1 (sliding and enemy idles): Sol's sword and hit clips now carry their own steps (a foot lock in `sol_modular_anim.gd`: the stance foot's travel moves the body, the same tick, via `mixer_applied`); swings root him (the stick cancels the follow-through after the strike); lunges only glide to close on a target beyond 2.2 m and ease in and out; the run plays at its stride (3.75 m/s clip pace, cadence up to 1.4x). Enemies: run/sprint rates from each rig's measured pace, eased acceleration, the swipe and hit clips' steps applied (foot lock), a short shove instead of a 0.7 m glide on a hit, chasers face their path when circling (head on Sol), clips follow the ground actually covered. Enemy idle: `scripts/enemy_pose.gd` lets the arms hang (they were Sol's sword-ready idle, forearms up), with breathing, a trunk weight shift, glances and per-type shapes (vampire, Hollow, wolf). Checks: tests/slide_checks.gd (foot-slip metric), tests/clip_stride_probe.gd, screenshots tests/shots_enemy_idle.gd. Still open: enemy foot slip at a true 60 fps in the hit reaction and circling (see the round report), mocap drag-steps in the light combo, the start plaza's undercroft cover lip that stops chasers.
- Mobile mode (testing only; remove for Steam): Options > Graphics "Mobile mode (phone testing)", default On on phone browsers, hidden with feature `steam`. Everything is in `game/scripts/mobile_mode.gd` (values beyond Very Low: render 0.5, view 40 m, no shadows, lights fade at 14 m, static coat, crowd 0.5, effects 0.2 with 4 decals and smaller blood sprays, no post FX/fog/rain, texture mip bias +1, mesh LOD threshold 4, 30 fps); the other hooks are one-liners marked `MOBILE MODE`. `?mobile=1` / `?mobile=0` overrides it for a page load. Checks: tests/mobile_mode_checks.gd.
- World scale matched to RE Requiem: one constants file (`game/scripts/world_scale.gd`); street doors 2.3 m (were 3.1), street floors 3.9-4.4 m and upper storeys 3.1-3.6 m (were 4.4-5.0 and 3.2-4.0), shopfronts 2.85 m, sedans 1.45 m tall, stair risers 0.175 m, a closer over-the-shoulder arm (1.45 m exploring, 1.3 m fighting; was 2.3 and 1.95). Checks: tests/scale_checks.gd.
- Vehicles: generated 1970s sedans and pickups park across the city, each with its own paint, grime, wet gloss and the odd light glint (10 credits).
- Kicks and two-handed sword moves.
- QA3 fixes (touch off, boss-only hip-hop, smaller download, one footstep per step).
- Gear visuals: generated hats, weapons and chest; a calm idle with neck limits; captives; the wardrobe preview.
- Belle Rive manor.
- VFX kit, Blood Tablets and Capsules.
- No on-screen move names.
- Dash afterimages are now silhouettes of Sol. The owner's "coats" note meant these, not the wardrobe.
- The Vesper Line subway and the Sanguine nightclub with dancers.
- The St. Roch night-watch office (Lionel) and the Vesper Clock Tower.
- Save slots (3 slots plus an autosave; the old save moved into slot 1) and a main menu with Continue, Load Game and New Game.
- The Begin the Hunt cutscene (boots, jacket, shades, out through the tunnel), skippable, with an Options toggle.

## Rules learned
- Never vertex-compress skinned meshes. It shreds characters in Godot 4.3. `tools/compress_char_meshes.gd` skips them, and the smoke test guards it.

## The loop
- QA round, then critic round, then fix round, repeated until 10/10 or a documented ceiling.
- Bar: Until Dawn for realism, the Blade film for animation and action, Elden Ring Nightreign for gameplay. Target platform: Steam.
