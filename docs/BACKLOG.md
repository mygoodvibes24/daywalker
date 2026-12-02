# Owner backlog

Requests from the owner's playtests that aren't built yet, in the order they'll be picked up. Agents remove an item when it lands. The coordinator keeps this current.

## In progress
- **Kicks and two-handed sword moves (top priority).** 8 bought clips: two-handed chains with a left-hand grip, a kick input, kick combos.
- **QA3 fixes.** Coat fits the phone, Descent T-pose, floating sign, pck size (52 to about 38 MB), map cost, Rite text, night card, crypt ambience, a rim light on Sol. Music: hip-hop only once a boss fight is engaged. Touch buttons off (behind `?touch`). The duplicate sound when walking.
- **Gear visuals** (58 credits approved).
  - Generated models for 3 hats, 6 weapons and a loot chest, plus a calm idle clip.
  - Gloves, boots and scarves fitted properly.
  - The wardrobe menu shows the item you've selected.
  - The idle look-around that twists the neck is replaced.
  - Better captive models and loot pickup visuals.
- **Belle Rive manor (bayou).** Enterable two-storey plantation house with loot, a guard and a locked room.

## Next, in this order
0. **Wardrobe coats (owner, high priority).** The coats on show in the wardrobe, such as the duster, must be the real coat Sol wears, not a stand-in. Make each coat variant a better 3D model that moves like his coat (driven by the coat cloth sim), on Sol and on display.
1. **Better VFX:** sword clashes, special powers and moves, power-ups, getting hit.
2. **Blood capsules and blood tablets:** healing items you can carry and use.
3. **Velvet Mile underground.** Stairs down at the Vesper Line station into an underground subway area. A nightclub in the Velvet Mile you can walk into, with dancers.
4. **Saint Roch cemetery.** An enterable building, a cemetery security office, with a friendly NPC inside to talk to (the cemetery worker; not an enemy).
5. **Clock tower.** Climb up inside to the top, with loot there.
6. **Vehicles.** The parked car models don't look good yet; they need better models.
7. **Main menu.** Continue, Load Game and New Game (save slots).
8. **Begin the Hunt cutscene.** Sol tightens his boots, straightens his jacket, puts on his shades and leaves the bunker, then cut to the spawn area.

## Rules learned
- Never vertex-compress skinned meshes. It shreds characters in Godot 4.3. `tools/compress_char_meshes.gd` skips them, and the smoke test guards it.

## After that
- QA round 4, then critic round 4, then the next fix round. The loop runs until 10/10 or a documented ceiling.
- Bar: Until Dawn for realism, the Blade film for animation and action, Elden Ring Nightreign for gameplay. Target platform: Steam.
