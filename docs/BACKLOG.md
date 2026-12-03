# Owner backlog

Requests from the owner's playtests that aren't built yet, in the order they'll be picked up. Agents remove an item when it lands. The coordinator keeps this current.

## In progress
- (nothing)

## Next, in this order
1. **QA round 4**, then **critic round 4**, then a fix round from their reports.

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
