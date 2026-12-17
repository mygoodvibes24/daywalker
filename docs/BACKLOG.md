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
0. **NEXT WEEK (on hold, owner): character model deep dive.** Postponed by the owner on Dec 16; do not start until they say. The owner plans to bring higher-detail models from Tripo 3D (their newest high-detail version) for Sol and the other characters, to push realism toward 10/10. Prep: list every character model and how it is rigged/imported; the new models need full finger bones and face/mouth controls (jaw bone or blendshapes), which also fixes the fixed-fist hand and the painted-on mouth. Keep the web build memory-safe (texture size limits, LODs). Ask before spending any credits.
0. **(Low priority) Touch controls toggle on the main menu.** Turn phone touch controls on or off. Mouse, keyboard and gamepad always work regardless. Assigned to the HUD agent, after its main work.
1. **K, boss presentation (moved down by the owner):** staged entrances, auras only at the intro and enrage, a calmer Curfew wall, boss moves, Seraphine. Work so far is saved on its agent branch; resume after the two priorities.
1. **M, desktop look and Steam:** Windows and Linux presets, Forward+ look and budget, fix the sparkle and the first-shot buildings, a light on Sol at night.
2. **L, faces:** blinks and a voice-driven jaw, reframe the cutscene shots, the neck seam.
3. QA round 5, then critic round 5.


## Done recently
- Real mouth and jaw movement (owner). No rig has a jaw bone or blendshapes (Sol's Tripo bust, the Meshy civilian / vampire / Marcus bodies, Nia's statue all checked), so it stays code-only in one reusable script, `scripts/face_anim.gd` (a new model needs one RIGS entry: eyes, lip line, mouth width, chin, teeth kind). The face material turns the lower face about a jaw hinge (with the condyle's forward glide, so the chin never swings into the neck) and lifts the upper lip (most over the canines); the lips' opening is a smooth lens cut out of the stretched lip line close up (FACE_HOLE variant, under 8-10 m), and a mouth set on the head bone shows through it: a dark wet cavity, gums, upper and lower teeth (fangs on vampires and Marcus, small ones on Sol), a tongue, the lower half turned with the jaw. Further out and in Mobile mode the opening is painted instead (no discard). Overlays (hit rim, ash, boss veins) get the face code so they open with it. Drivers, eased by springs: voiced lines (the existing envelope), the sounds a face makes (hisses and grunts now have envelopes in data/voice_env.json, timed from their start), expressions (snarl on a vampire's tell and lunge, effort on a man's wind-up, pain on a hit, Sol's bite opening wide before it clamps, the slack jaw of the dead until revived). Checks: tests/face_checks.gd (mouth); screenshots tests/shots_mouth.gd (Forward+ and Compatibility).
- Real effects pass 2 and loot circles (owner, Dec 16). Why the iPhone saw plain circles: the telegraph ground shader squared with `pow(x, 2.0)` on signed values (undefined in GLSL; NaN on Apple GPUs), so the stain, the crack front and the line's seam went out and only the rim (written as `dm * dm`) drew; every effect shader also used the `fract(sin(big))` hash, which degenerates on phone GPUs. Both fixed (a `sq()` helper, a sin-free hash in hunt_fx.gd, vfx_kit.gd). Blood (vfx_kit.gd DECAL_SHADER modes 0/3/4): splatter thrown along the blow, kill pools that spread from the body (enemy.gd _die), bite blood off the throat (drain), a wounded enemy's drip trail (own pool of 10, Mobile mode 4), wet dark-red with a soaked halo and a fresnel sheen. Rings: the wolf's pounce cue is a scuffed shadow (ground shader mode 2), the M_RING sprite is a torn front; the Curfew wall's foot is a floodlit haze curtain with a police line (posts, sagging striped tape) instead of a torus. Loot (loot.gd, searchable.gd): no beams, discs, sparkles or glowing balls; items lie still with a star glint (GLINT_SHADER), a coffin / crate's items lie in it, Tithe motes are twinkling flecks, a searched container's inside light is square to its opening and its hint is a glint. Checks: tests/vfx_checks.gd (_effects_pass_2), tests/vfx_only.gd; screenshots tests/shots_fx2.gd. Not verified on a real iPhone or in Forward+ (no Vulkan in the agent box).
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
