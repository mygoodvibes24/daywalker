#!/usr/bin/env python3
"""The diegetic soundscape, synthesised offline (no recordings, no credits): ambience beds, rain
under cover, wind gusts, the city's far events, footsteps per surface and the fight's extra layers.

Everything is deterministic (fixed seeds), so re-running rebuilds the same files. Output: Ogg Vorbis
in res://assets/audio/amb/ (beds and far events) and res://assets/audio/sfx/ (steps and combat).

    python3 tools/build_soundscape.py          # from game/

Beds are seamless loops (built long, the tail crossfaded into the head). Levels: beds normalised to
an RMS, one-shots to a peak; scripts/audio/audio.gd sets the in-game gain per place.
"""
import os
import subprocess
import sys
import tempfile

import numpy as np
from scipy import signal
from scipy.io import wavfile

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
AMB = os.path.join(ROOT, "assets", "audio", "amb")
SFX = os.path.join(ROOT, "assets", "audio", "sfx")
TAU = 2.0 * np.pi


# ---------------------------------------------------------------- helpers
def rng(seed):
    return np.random.default_rng(seed)


def sos_bp(lo, hi, sr, order=2):
    return signal.butter(order, [lo, hi], btype="bandpass", fs=sr, output="sos")


def bp(x, lo, hi, sr, order=2):
    return signal.sosfilt(sos_bp(lo, hi, sr, order), x)


def lp(x, f, sr, order=2):
    return signal.sosfilt(signal.butter(order, f, btype="lowpass", fs=sr, output="sos"), x)


def hp(x, f, sr, order=2):
    return signal.sosfilt(signal.butter(order, f, btype="highpass", fs=sr, output="sos"), x)


def brown(n, r):
    b = np.cumsum(r.standard_normal(n))
    b -= signal.savgol_filter(b, 2001 if n > 4000 else 101, 1) # drift out
    return b / (np.max(np.abs(b)) + 1e-9)


def loop_seamless(x, n, xf):
    """x holds n + xf samples: fade the extra tail into the head (equal power)."""
    out = x[:n].copy()
    k = np.linspace(0.0, 1.0, xf)
    out[:xf] = x[:xf] * np.sin(k * np.pi / 2) + x[n:n + xf] * np.cos(k * np.pi / 2)
    return out


def norm_rms(x, db):
    r = np.sqrt(np.mean(x * x)) + 1e-12
    x = x * (10 ** (db / 20.0) / r)
    pk = np.max(np.abs(x))
    if pk > 0.95:
        x *= 0.95 / pk
    return x


def norm_peak(x, db=-1.0):
    return x * (10 ** (db / 20.0) / (np.max(np.abs(x)) + 1e-12))


def fade(x, sr, fin=0.005, fout=0.02):
    a = int(fin * sr)
    b = int(fout * sr)
    if a > 0:
        x[:a] *= np.linspace(0, 1, a)
    if b > 0:
        x[-b:] *= np.linspace(1, 0, b)
    return x


def verb(x, sr, t60=1.2, mix=0.35, seed=7, lpf=3000.0):
    """A cheap diffuse tail: convolve with decaying filtered noise."""
    r = rng(seed)
    n = int(t60 * sr)
    ir = r.standard_normal(n) * np.exp(-6.9 * np.arange(n) / n)
    ir = lp(ir, lpf, sr)
    ir /= np.sqrt(np.sum(ir * ir)) + 1e-9
    wet = np.concatenate([signal.fftconvolve(x, ir), [0.0]])[: len(x) + n]
    dry = np.concatenate([x, np.zeros(n)])
    return dry * (1 - mix) + wet * mix


def blip(sr, f0, f1, dur, decay):
    t = np.arange(int(dur * sr)) / sr
    f = f0 + (f1 - f0) * t / dur
    ph = TAU * np.cumsum(f) / sr
    return np.sin(ph) * np.exp(-t * decay)


def add_at(buf, x, at, wrap=True):
    n = len(buf)
    idx = (np.arange(len(x)) + at)
    if wrap:
        np.add.at(buf, idx % n, x)
    else:
        m = idx < n
        buf[idx[m]] += x[m]


def write(path, x, sr, q=3):
    x = np.clip(x, -1.0, 1.0)
    with tempfile.NamedTemporaryFile(suffix=".wav", delete=False) as f:
        tmp = f.name
    wavfile.write(tmp, sr, (x * 32767).astype(np.int16))
    subprocess.run(["ffmpeg", "-y", "-loglevel", "error", "-i", tmp, "-c:a", "libvorbis", "-q:a", str(q), path], check=True)
    os.unlink(tmp)
    print("%-28s %5.2f s  rms %6.1f dB  peak %5.1f dB" % (os.path.relpath(path, ROOT), len(x) / sr,
        20 * np.log10(np.sqrt(np.mean(x * x)) + 1e-12), 20 * np.log10(np.max(np.abs(x)) + 1e-12)))


def bed(name, secs, sr, fn, rms_db, xf=1.0):
    n = int(secs * sr)
    m = int(xf * sr)
    x = fn(n + m, sr)
    write(os.path.join(AMB, name + ".ogg"), norm_rms(loop_seamless(x, n, m), rms_db), sr, q=2)


def swell(n, sr, period, lo=0.6, hi=1.0, phase=0.0):
    t = np.arange(n) / sr
    return lo + (hi - lo) * (0.5 + 0.5 * np.sin(TAU * t / period + phase))


# ---------------------------------------------------------------- beds
def street(n, sr):
    """The busy street, at a distance: a traffic rumble that breathes, tyre hiss swells as cars
    pass a block or two away, a far city hum."""
    r = rng(11)
    rum = lp(r.standard_normal(n), 180, sr, 4) * 2.2
    rum *= swell(n, sr, 16.0 / 1, 0.55, 1.0) * swell(n, sr, 16.0 / 3, 0.8, 1.0, 1.3)
    hiss = bp(r.standard_normal(n), 500, 2600, sr, 2)
    t = np.arange(n) / sr
    env = np.zeros(n)
    for c, w, a in [(1.5, 1.4, 0.8), (4.8, 2.0, 0.5), (7.2, 1.1, 1.0), (10.9, 1.7, 0.6), (13.6, 1.3, 0.7), (16.4, 1.5, 0.8)]:
        env += a * np.exp(-((t - c) / w) ** 2)
    hiss *= 0.15 + 0.85 * env
    hum = 0.04 * np.sin(TAU * 60 * t) + 0.02 * np.sin(TAU * 120 * t + 0.4)
    return rum + hiss * 0.55 + hum


def alley(n, sr):
    """An alley: the traffic far behind the walls (darker, quieter), stale air, water dripping off
    a gutter at uneven times, each drip with a slap off the brick."""
    r = rng(23)
    rum = lp(r.standard_normal(n), 110, sr, 4) * 1.6 * swell(n, sr, 13.0, 0.6, 1.0)
    air = bp(r.standard_normal(n), 200, 900, sr, 2) * 0.12
    x = rum + air
    for at, f in [(0.6, 1700), (2.2, 2100), (3.1, 1500), (5.4, 1900), (6.9, 2400), (8.8, 1600), (10.5, 2000), (11.6, 1800)]:
        d = blip(sr, f, f * 0.55, 0.08, 60) * 0.35
        d = np.concatenate([d, np.zeros(int(0.12 * sr))])
        d += np.roll(d, int(0.045 * sr)) * 0.3
        add_at(x, d, int(at * sr))
    return x


def crickets(n, sr, r, voices=4, base=4300.0):
    t = np.arange(n) / sr
    out = np.zeros(n)
    for v in range(voices):
        f = base + r.uniform(-500, 600)
        rate = r.uniform(1.6, 3.2) # chirps per second
        pulses = int(r.integers(3, 5))
        gate = np.zeros(n)
        ph0 = r.uniform(0, 1)
        k = 0
        while True:
            start = (k + ph0) / rate + r.uniform(-0.02, 0.02)
            if start * sr >= n:
                break
            if r.uniform() < 0.85: # the odd pause
                for p in range(pulses):
                    a = int((start + p * 0.028) * sr)
                    l = int(0.018 * sr)
                    if a + l < n and a >= 0:
                        gate[a:a + l] += np.hanning(l)
            k += 1
        out += np.sin(TAU * f * t) * gate * r.uniform(0.35, 1.0) * (0.25 if v % 2 else 1.0) # far ones quieter
    return out


def leaves(n, sr, r, amt=1.0):
    x = bp(r.standard_normal(n), 400, 3500, sr, 2)
    env = swell(n, sr, 12.0 / 2, 0.2, 1.0) * swell(n, sr, 12.0 / 5, 0.6, 1.0, 2.0)
    return x * env * 0.35 * amt


def park(n, sr):
    """The cemetery, the pines: crickets near and far, leaves moving, no traffic to speak of."""
    r = rng(37)
    return crickets(n, sr, r, 5) * 0.5 + leaves(n, sr, r) + lp(r.standard_normal(n), 90, sr, 4) * 0.25


def bayou(n, sr):
    """The bayou: crickets, a chorus of frogs (rasping low croaks), still water air."""
    r = rng(41)
    x = crickets(n, sr, r, 4, 4800.0) * 0.4 + leaves(n, sr, r, 0.4)
    t = np.arange(n) / sr
    for k in range(14):
        at = r.uniform(0, n / sr - 0.8)
        f = r.uniform(170, 330)
        dur = r.uniform(0.25, 0.55)
        tt = np.arange(int(dur * sr)) / sr
        rasp = (np.sin(TAU * r.uniform(18, 32) * tt) > 0.2).astype(float)
        body = np.sign(np.sin(TAU * f * tt)) * rasp
        body = bp(body, 250, 1200, sr, 2) * np.hanning(len(tt)) * r.uniform(0.25, 0.7)
        add_at(x, body, int(at * sr))
    return x + lp(r.standard_normal(n), 120, sr, 4) * 0.2


def room(n, sr):
    """Room tone: still air, the fridge-and-wiring hum of an old house, a faint draught."""
    r = rng(53)
    t = np.arange(n) / sr
    air = lp(r.standard_normal(n), 300, sr, 4)
    hum = 0.05 * np.sin(TAU * 60 * t) + 0.03 * np.sin(TAU * 120 * t) + 0.012 * np.sin(TAU * 180 * t)
    draught = bp(r.standard_normal(n), 300, 1400, sr, 2) * 0.05 * swell(n, sr, 8.0, 0.2, 1.0)
    return air + hum + draught


def docks(n, sr):
    """The waterfront: water slapping the pilings at uneven times, a low harbour rumble."""
    r = rng(61)
    x = lp(r.standard_normal(n), 140, sr, 4) * 0.9
    for k in range(16):
        at = r.uniform(0, n / sr)
        dur = r.uniform(0.4, 0.9)
        l = int(dur * sr)
        s = bp(r.standard_normal(l), 150, 900, sr, 2) * np.exp(-np.linspace(0, 6, l)) * np.minimum(1, np.linspace(0, 8, l))
        add_at(x, s * r.uniform(0.5, 1.2), int(at * sr))
    return x + leaves(n, sr, r, 0.3)


def rain_muffled(n, sr):
    """Rain heard from inside: the outdoor bed through a wall (everything above ~500 Hz gone) and a
    soft drumming on the roof."""
    r = rng(71)
    src = os.path.join(SFX, "rain_loop.ogg")
    raw = subprocess.run(["ffmpeg", "-loglevel", "error", "-i", src, "-ac", "1", "-ar", str(sr), "-f", "f32le", "-"],
        check=True, capture_output=True).stdout
    rain = np.frombuffer(raw, dtype=np.float32).astype(np.float64)
    reps = int(np.ceil(n / len(rain))) + 1
    long = np.tile(rain, reps + 1)
    m = lp(long, 480, sr, 4)[len(rain):len(rain) + n] # filtered past the start transient
    roof = lp(r.standard_normal(n), 220, sr, 2) * 0.6
    for k in range(int(n / sr * 30)):
        add_at(roof, blip(sr, r.uniform(120, 260), 90, 0.05, 70) * r.uniform(0.1, 0.4), int(r.uniform(0, n)))
    return m + roof * 0.5


def rain_patter(n, sr):
    """Rain on an awning or a porch roof overhead: dense drops on taut fabric and tin, close."""
    r = rng(83)
    x = bp(r.standard_normal(n), 900, 5000, sr, 2) * 0.06
    for k in range(int(n / sr * 55)):
        f = r.uniform(700, 2600)
        d = blip(sr, f, f * 0.8, 0.035, r.uniform(90, 160)) * r.uniform(0.05, 0.4)
        add_at(x, d, int(r.uniform(0, n)))
    for k in range(int(n / sr * 3)): # a fat drip off the edge now and then
        add_at(x, blip(sr, 900, 500, 0.06, 50) * 0.5, int(r.uniform(0, n)))
    return x


# ---------------------------------------------------------------- far events
def siren(sr):
    """A police siren blocks away: a wail that comes and goes, dull and smeared by the streets."""
    d = 9.0
    t = np.arange(int(d * sr)) / sr
    f = 900 + 380 * np.sin(TAU * t / 3.2 - np.pi / 2)
    f *= 1.0 - 0.03 * (t / d) # it drives off: a touch of drop
    ph = TAU * np.cumsum(f) / sr
    x = np.sin(ph) + 0.4 * np.sin(2 * ph) + 0.2 * np.sin(3 * ph)
    x = lp(x, 1600, sr, 2)
    x *= np.sin(np.pi * t / d) ** 1.5
    x = verb(x, sr, 1.8, 0.6, 5, 1800)
    return norm_peak(fade(x, sr, 0.3, 0.6), -3)


def dog(sr, seed):
    """A dog a few yards over: three or four barks, far and echoing."""
    r = rng(seed)
    out = np.zeros(int(3.2 * sr))
    at = 0.05
    for k in range(int(r.integers(2, 5))):
        dur = r.uniform(0.12, 0.2)
        t = np.arange(int(dur * sr)) / sr
        f0 = r.uniform(380, 520) * (1 - 0.35 * t / dur)
        ph = TAU * np.cumsum(f0) / sr
        src = signal.sawtooth(ph) + 0.4 * r.standard_normal(len(t))
        v = bp(src, 600, 1000, sr, 2) * 1.0 + bp(src, 1400, 2200, sr, 2) * 0.6
        env = np.minimum(1, t / 0.01) * np.exp(-t * 9)
        add_at(out, v * env, int(at * sr), wrap=False)
        at += dur + r.uniform(0.25, 0.55)
    out = lp(out, 2200, sr, 2)
    return norm_peak(fade(verb(out, sr, 1.0, 0.5, seed, 2000), sr, 0.002, 0.3), -3)


def car_pass(sr):
    """A car going past the end of the street: tyre hiss on wet road and an engine note that drops."""
    r = rng(97)
    d = 5.0
    n = int(d * sr)
    t = np.arange(n) / sr
    env = np.exp(-((t - 2.4) / 0.9) ** 2)
    hiss = bp(r.standard_normal(n), 500, 4000, sr, 2) * env
    f = 75 + 25 * np.tanh((2.4 - t) * 2.0)
    eng = signal.sawtooth(TAU * np.cumsum(f) / sr) * env
    x = hiss + lp(eng, 400, sr, 2) * 0.5
    return norm_peak(fade(x, sr, 0.2, 0.4), -3)


def gust(sr, seed, d):
    """A gust of wind: a rush that rises and falls, its pitch following its strength, a faint whistle."""
    r = rng(seed)
    n = int(d * sr)
    t = np.arange(n) / sr
    env = np.sin(np.pi * np.clip(t / d, 0, 1)) ** 2 * (0.8 + 0.2 * np.sin(TAU * t * r.uniform(0.6, 1.2)))
    src = r.standard_normal(n)
    # a time-varying band: three overlapping bands faded by the envelope
    low = bp(src, 120, 500, sr, 2)
    mid = bp(src, 350, 1300, sr, 2)
    high = bp(src, 900, 2600, sr, 2)
    x = low * (0.6 + 0.4 * env) * env + mid * env ** 1.5 * 0.8 + high * env ** 3 * 0.35
    wf = r.uniform(700, 1100)
    whistle = bp(src, wf * 0.97, wf * 1.03, sr, 2) * env ** 3 * 2.5
    return norm_peak(fade(x + whistle, sr, 0.2, 0.5), -2)


def foghorn(sr):
    d = 6.0
    t = np.arange(int(d * sr)) / sr
    env = np.minimum(1, t / 0.4) * np.clip((3.2 - t) / 0.6, 0, 1)
    x = signal.sawtooth(TAU * 98 * t) * env + signal.sawtooth(TAU * 98.6 * t) * env * 0.5
    x = lp(x, 500, sr, 2)
    return norm_peak(fade(verb(x, sr, 2.5, 0.55, 9, 700)[: int(d * sr)], sr, 0.05, 0.5), -3)


def drip(sr, seed):
    r = rng(seed)
    f = r.uniform(1400, 2400)
    d = blip(sr, f, f * 0.5, 0.09, 55)
    out = np.zeros(int(0.6 * sr))
    add_at(out, d, 0, wrap=False)
    add_at(out, d * 0.3, int(0.05 * sr), wrap=False)
    add_at(out, d * 0.12, int(0.11 * sr), wrap=False)
    return norm_peak(fade(out, sr, 0.001, 0.1), -4)


def creak(sr, seed):
    """Old timber settling: a stick-slip buzz through the floorboards' body resonances."""
    r = rng(seed)
    d = r.uniform(0.8, 1.6)
    n = int(d * sr)
    t = np.arange(n) / sr
    rate = r.uniform(35, 70) + r.uniform(20, 60) * np.sin(np.pi * t / d)
    ph = np.cumsum(rate) / sr
    imp = np.zeros(n)
    idx = np.nonzero(np.diff(np.floor(ph)) > 0)[0]
    imp[idx] = r.uniform(0.5, 1.0, len(idx))
    x = np.zeros(n)
    for f, q in [(r.uniform(250, 350), 18), (r.uniform(600, 800), 25), (r.uniform(1200, 1500), 30)]:
        b, a = signal.iirpeak(f, q, fs=sr)
        x += signal.lfilter(b, a, imp)
    x *= np.sin(np.pi * t / d) ** 0.7
    return norm_peak(fade(x, sr, 0.01, 0.1), -4)


# ---------------------------------------------------------------- footsteps
def step(sr, seed, kind):
    """One footfall: a heel strike and, a beat later, the roll onto the toe, shaped by the ground."""
    r = rng(seed)
    n = int(0.3 * sr)
    t = np.arange(n) / sr
    x = np.zeros(n)

    def thump(f0, dec, amp, at=0.0):
        l = int(0.12 * sr)
        tt = np.arange(l) / sr
        y = np.sin(TAU * np.cumsum(f0 * (1 + 0.6 * np.exp(-tt * 60))) / sr) * np.exp(-tt * dec) * amp
        add_at(x, y, int(at * sr), wrap=False)

    def burst(lo, hi, dur, amp, at=0.0, dec=None):
        l = int(dur * sr)
        y = bp(r.standard_normal(l), lo, hi, sr, 2)
        y *= np.exp(-np.arange(l) / sr * (dec if dec else 5.0 / dur)) * amp
        add_at(x, y, int(at * sr), wrap=False)

    def grains(lo, hi, dur, count, amp, at=0.0):
        l = int(dur * sr)
        y = np.zeros(l)
        for k in range(count):
            g = int(r.uniform(0.0015, 0.004) * sr)
            p = int(r.uniform(0, 1) ** 1.6 * (l - g))
            y[p:p + g] += r.standard_normal(g) * np.hanning(g) * r.uniform(0.3, 1.0)
        y = bp(y, lo, hi, sr, 2) * np.exp(-np.arange(l) / sr * 3.0 / dur) * amp
        add_at(x, y, int(at * sr), wrap=False)

    toe = r.uniform(0.045, 0.075)
    if kind == "stone": # a hard heel on cobbles and pavement
        thump(r.uniform(90, 120), 45, 0.8)
        burst(1500, 7000, 0.018, 0.9, dec=300)
        burst(800, 4000, 0.05, 0.35, toe, dec=90)
        grains(2500, 8000, 0.06, 10, 0.25, toe)
    elif kind == "wood": # a hollow board, a dull knock with some body
        thump(r.uniform(85, 110), 30, 1.0)
        for f, a in [(r.uniform(180, 230), 0.5), (r.uniform(380, 470), 0.35), (r.uniform(700, 850), 0.15)]:
            l = int(0.15 * sr)
            tt = np.arange(l) / sr
            add_at(x, np.sin(TAU * f * tt) * np.exp(-tt * 35) * a, 0, wrap=False)
        burst(1000, 5000, 0.015, 0.5, dec=280)
        thump(r.uniform(100, 140), 45, 0.4, toe)
        burst(900, 4000, 0.03, 0.2, toe, dec=120)
    elif kind == "grass": # soft earth, blades and leaves crushed under the sole
        thump(r.uniform(60, 80), 40, 0.6)
        grains(1500, 7000, 0.14, 40, 0.8)
        grains(1200, 6000, 0.1, 25, 0.5, toe)
        burst(300, 1500, 0.08, 0.2, dec=30)
    elif kind == "gravel": # cemetery paths: stones grinding
        thump(r.uniform(70, 95), 45, 0.6)
        grains(2000, 9000, 0.16, 70, 0.9)
        grains(1500, 8000, 0.12, 40, 0.6, toe)
    elif kind == "metal": # a grate or a plate: a thud and a short ring
        thump(r.uniform(90, 110), 40, 0.7)
        for f, a, d in [(r.uniform(380, 460), 0.3, 18), (r.uniform(1050, 1250), 0.25, 22), (r.uniform(2200, 2600), 0.18, 30)]:
            l = int(0.25 * sr)
            tt = np.arange(l) / sr
            add_at(x, np.sin(TAU * f * tt) * np.exp(-tt * d) * a, 0, wrap=False)
        burst(2000, 8000, 0.012, 0.6, dec=350)
        burst(1500, 6000, 0.03, 0.25, toe, dec=120)
    elif kind == "mud": # the bayou's mud and shallow water: a suck and a slap
        thump(r.uniform(55, 70), 35, 0.6)
        burst(250, 1400, 0.12, 0.7, dec=25)
        grains(600, 3000, 0.12, 30, 0.35, toe)
    x = hp(x, 45, sr, 2)
    return norm_peak(fade(x, sr, 0.0005, 0.03), -1.5)


# ---------------------------------------------------------------- combat layers
def knife_slash(sr, seed):
    """A short blade cutting the air: a fast, bright whoosh with a thin steel edge on it."""
    r = rng(seed)
    d = 0.32
    n = int(d * sr)
    t = np.arange(n) / sr
    env = np.exp(-((t - 0.09) / 0.045) ** 2)
    src = r.standard_normal(n)
    x = bp(src, 1800, 5200, sr, 2) * env + bp(src, 700, 1800, sr, 2) * env * 0.5
    edge = np.sin(TAU * r.uniform(5200, 6400) * t) * np.exp(-((t - 0.1) / 0.03) ** 2) * 0.12
    return norm_peak(fade(x + edge, sr, 0.002, 0.05), -1.5)


def heavy_whoosh(sr, seed):
    """A big blade or a hammer swung round: a deep, longer rush."""
    r = rng(seed)
    d = 0.6
    n = int(d * sr)
    t = np.arange(n) / sr
    env = np.exp(-((t - 0.22) / 0.11) ** 2)
    src = r.standard_normal(n)
    x = bp(src, 150, 700, sr, 2) * env * 1.4 + bp(src, 600, 2200, sr, 2) * env ** 2 * 0.6
    return norm_peak(fade(x, sr, 0.005, 0.08), -1.5)


def flesh_hit(sr, seed):
    """A blow landing on a body: a deep punch, a wet slap and a crunch of cloth."""
    r = rng(seed)
    n = int(0.35 * sr)
    t = np.arange(n) / sr
    f = r.uniform(55, 75) * (1 + 1.2 * np.exp(-t * 40))
    x = np.sin(TAU * np.cumsum(f) / sr) * np.exp(-t * 16) * 1.0
    slap = bp(r.standard_normal(n), 400, 2600, sr, 2) * np.exp(-t * 70) * 0.9
    crunch = bp(r.standard_normal(n), 2500, 7000, sr, 2) * np.exp(-t * 120) * 0.3
    x = np.tanh((x + slap + crunch) * 1.6)
    return norm_peak(fade(x, sr, 0.0005, 0.05), -1.0)


def grunt(sr, seed):
    """A man's hurt grunt (formant-synthesised): a short voiced 'uh' that falls, breathy."""
    r = rng(seed)
    d = r.uniform(0.2, 0.32)
    n = int(d * sr)
    t = np.arange(n) / sr
    f0 = r.uniform(105, 140) * (1.15 - 0.3 * t / d)
    ph = np.cumsum(f0) / sr
    glot = (ph % 1.0)
    glot = np.where(glot < 0.6, np.sin(np.pi * glot / 0.6) ** 2, 0.0) # a soft glottal pulse
    src = np.diff(glot, prepend=0.0) * 30 + r.standard_normal(n) * 0.25
    x = np.zeros(n)
    for f, q, a in [(r.uniform(550, 680), 6, 1.0), (r.uniform(1000, 1200), 8, 0.6), (2500, 10, 0.25)]:
        b, a_ = signal.iirpeak(f, q, fs=sr)
        x += signal.lfilter(b, a_, src) * a
    env = np.minimum(1, t / 0.015) * np.exp(-t * 5) * np.clip((d - t) / 0.04, 0, 1)
    return norm_peak(fade(x * env, sr, 0.002, 0.03), -2)


def body_impact_light(sr, seed):
    """A block: a glancing blade turned on a forearm guard, short and woody-metallic."""
    r = rng(seed)
    n = int(0.3 * sr)
    t = np.arange(n) / sr
    x = np.sin(TAU * r.uniform(90, 120) * t) * np.exp(-t * 35) * 0.8
    for f, a in [(r.uniform(900, 1100), 0.3), (r.uniform(2300, 2700), 0.2)]:
        x += np.sin(TAU * f * t) * np.exp(-t * 45) * a
    x += bp(r.standard_normal(n), 1500, 6000, sr, 2) * np.exp(-t * 150) * 0.7
    return norm_peak(fade(x, sr, 0.0005, 0.05), -1.5)


def main():
    os.makedirs(AMB, exist_ok=True)
    SR = 22050
    bed("street", 16.0, SR, street, -22.0)
    bed("alley", 12.0, SR, alley, -26.0)
    bed("park", 12.0, SR, park, -24.0)
    bed("bayou", 12.0, SR, bayou, -24.0)
    bed("room", 8.0, SR, room, -30.0)
    bed("docks", 12.0, SR, docks, -24.0)
    bed("rain_muffled", 12.0, SR, rain_muffled, -24.0)
    bed("rain_patter", 6.0, SR, rain_patter, -22.0, 0.5)
    write(os.path.join(AMB, "siren_far.ogg"), siren(SR), SR)
    write(os.path.join(AMB, "dog_far_1.ogg"), dog(SR, 3), SR)
    write(os.path.join(AMB, "dog_far_2.ogg"), dog(SR, 4), SR)
    write(os.path.join(AMB, "car_pass.ogg"), car_pass(SR), SR)
    write(os.path.join(AMB, "foghorn_far.ogg"), foghorn(SR), SR)
    for i, (s, d) in enumerate([(101, 6.5), (102, 8.0), (103, 5.5)]):
        write(os.path.join(AMB, "wind_gust_%d.ogg" % (i + 1)), gust(SR, s, d), SR)
    for i in range(3):
        write(os.path.join(AMB, "drip_%d.ogg" % (i + 1)), drip(SR, 200 + i), SR)
        write(os.path.join(AMB, "creak_%d.ogg" % (i + 1)), creak(SR, 300 + i), SR)
    SR = 44100
    for kind in ["stone", "wood", "grass", "gravel", "metal", "mud"]:
        for i in range(3):
            write(os.path.join(SFX, "step_%s_%d.ogg" % (kind, i + 1)), step(SR, sum(map(ord, kind)) * 7 + i, kind), SR, q=4)
    for i in range(2):
        write(os.path.join(SFX, "knife_slash_%d.ogg" % (i + 1)), knife_slash(SR, 400 + i), SR, q=4)
        write(os.path.join(SFX, "heavy_whoosh_%d.ogg" % (i + 1)), heavy_whoosh(SR, 410 + i), SR, q=4)
        write(os.path.join(SFX, "block_hit_%d.ogg" % (i + 1)), body_impact_light(SR, 430 + i), SR, q=4)
    for i in range(3):
        write(os.path.join(SFX, "flesh_hit_%d.ogg" % (i + 1)), flesh_hit(SR, 420 + i), SR, q=4)
        write(os.path.join(SFX, "grunt_%d.ogg" % (i + 1)), grunt(SR, 440 + i), SR, q=4)


if __name__ == "__main__":
    sys.exit(main())
