#!/usr/bin/env python3
"""Precomputes a mouth envelope for every voiced line (data/dialogue.json) and for the sounds a face
makes (SFX below: hisses, grunts) -> data/voice_env.json.

The jaw (scripts/face_anim.gd) reads it while the line plays: no audio-bus analyser, which the web
build's sample playback would bypass anyway. 30 frames a second, one hex digit per frame (0-f):
the RMS of the speech band (150-3500 Hz), normalised to the clip's own loud speech, with a noise
gate so breaths and room tone keep the mouth shut.

Run from game/:  python3 tools/build_voice_env.py   (needs ffmpeg and numpy)
"""
import json
import os
import subprocess
import sys

import numpy as np

RATE = 30  # envelope frames per second
SR = 16000


# creature / body sounds a face moves to (scripts/face_anim.gd follow): a hiss is mostly air noise,
# so these keep the band up to 7 kHz
SFX = ["vamp_hiss", "vampire_hiss", "grunt_1", "grunt_2", "grunt_3"]


def decode(path: str, top: int = 3500) -> np.ndarray:
    raw = subprocess.run(["ffmpeg", "-v", "error", "-i", path, "-ac", "1", "-ar", str(SR),
                          "-af", "highpass=f=150,lowpass=f=%d" % top, "-f", "s16le", "-"],
                         check=True, capture_output=True).stdout
    return np.frombuffer(raw, dtype=np.int16).astype(np.float32) / 32768.0


def envelope(x: np.ndarray) -> str:
    hop = SR // RATE
    n = max(1, len(x) // hop)
    rms = np.array([np.sqrt(np.mean(x[i * hop:(i + 1) * hop] ** 2) + 1e-12) for i in range(n)])
    db = 20.0 * np.log10(rms + 1e-9)
    top = np.percentile(db, 95)
    gate = top - 30.0
    k = np.clip((db - gate) / (top - gate), 0.0, 1.0) ** 1.4
    return "".join("%x" % int(round(v * 15)) for v in k)


def main() -> int:
    here = os.path.dirname(os.path.abspath(__file__))
    game = os.path.dirname(here)
    with open(os.path.join(game, "data", "dialogue.json")) as f:
        d = json.load(f)
    out = {"rate": RATE, "clips": {}}
    for line in d["lines"]:
        a = line.get("audio", "")
        if not a:
            continue
        p = os.path.join(game, a.replace("res://", ""))
        if not os.path.exists(p):
            continue
        out["clips"][a] = envelope(decode(p))
    for name in SFX:
        p = os.path.join(game, "assets", "audio", "sfx", name + ".ogg")
        if os.path.exists(p):
            out["clips"]["res://assets/audio/sfx/%s.ogg" % name] = envelope(decode(p, 7000))
    with open(os.path.join(game, "data", "voice_env.json"), "w") as f:
        json.dump(out, f, indent=0, sort_keys=True)
    print("voice envelopes: %d clips" % len(out["clips"]))
    return 0


if __name__ == "__main__":
    sys.exit(main())
