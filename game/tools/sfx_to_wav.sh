#!/bin/bash
# FIGHT SMOOTH 3: the fight's short one-shots as IMA-ADPCM .wav next to their .ogg (scripts/audio/audio.gd
# stream() prefers the .wav). Each play() of an Ogg Vorbis clip builds a new decoder (0.36 ms natively,
# a few ms on a phone); a .wav playback costs nothing to start. Run from game/ after changing an .ogg
# below, then import (the .wav.import files keep compress/mode=1, IMA-ADPCM).
set -e
cd "$(dirname "$0")/../assets/audio/sfx"
for f in sword_swing_1 sword_swing_2 sword_hit_1 sword_hit_2 flesh_hit_1 flesh_hit_2 flesh_hit_3 \
		kick_impact_1 kick_impact_2 knife_slash_1 knife_slash_2 heavy_whoosh_1 heavy_whoosh_2 block_hit_1 block_hit_2 \
		grunt_1 grunt_2 grunt_3 claw_swipe pounce_whoosh vampire_lunge_whoosh body_fall vamp_hiss vampire_hiss \
		parry_clang metal_ring bite blood_dash tithe_collect step_*.ogg; do
	f="${f%.ogg}"
	ffmpeg -v error -y -i "$f.ogg" -ac 1 -c:a pcm_s16le "$f.wav"
done
