# Owner backlog

Requests from the owner's playtests that aren't built yet, in the order they'll be picked up. Agents remove an item when it lands. The coordinator keeps this current.

## In progress
- **PRIORITY 1: lag in fights and interiors** (the Undercroft, Belle Rive, Sanguine, the subway). Dedicated performance agent.
- **PRIORITY 2: over-the-shoulder camera** like the Resident Evil remakes. Close behind Sol, Sol on the left third of the screen, looking past his right shoulder, with a shoulder swap and a Classic option. The owner's reference screenshots are in the scratchpad at camera_ref/ (ignore the streamer webcams).
- **Round 5 fixes** from docs/CRITIC_REPORT_R4.md (R4: 6.5 overall):
  - **K, boss presentation:** staged entrances, auras only at the intro and enrage, a calmer Curfew wall, boss moves, Seraphine.
  - **N, combat camera:** a closer camera in fights, interior camera limits, kick knockdowns, a real scabbard.
  - **O, HUD diet:** fewer words, pad button icons, a parchment map.
  - QA round 4 finishing.

## Next, in this order
0. **(Low priority) Touch controls toggle on the main menu.** Turn phone touch controls on or off. Mouse, keyboard and gamepad always work regardless. Assigned to the HUD agent, after its main work.
1. **M, desktop look and Steam:** Windows and Linux presets, Forward+ look and budget, fix the sparkle and the first-shot buildings, a light on Sol at night.
2. **L, faces:** blinks and a voice-driven jaw, reframe the cutscene shots, the neck seam.
3. QA round 5, then critic round 5.


## Done recently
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
