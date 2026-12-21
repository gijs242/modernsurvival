"""Synthesises the hit-feedback sounds into assets/sounds/ (they override the in-game synth versions).

    python3 tools/make_hit_sounds.py

hit        body hit: a tight, bright "tick" with a little body underneath
hit_head   headshot: helmet ping (inharmonic metal ring) on top of a crack
hit_armor  Juggernaut / armour plate: duller metal clank
kill       kill confirm: the tick plus a deep, short thump
kill_head  headshot kill: the ping plus a crunch and the thump
Needs numpy. Deterministic (fixed seeds), so re-running gives identical files.
"""
import os
import sys
import wave

import numpy as np

SR = 44100
OUT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "assets", "sounds")


def t(n_sec):
    return np.arange(int(SR * n_sec)) / SR


def env(n_sec, attack, decay):
    x = t(n_sec)
    a = np.clip(x / max(attack, 1e-5), 0, 1)
    e = a * np.exp(-np.maximum(x - attack, 0) / decay)
    n = min(len(e), int(SR * 0.004))          # always land on zero: no click when a layer ends
    e[-n:] *= np.linspace(1, 0, n)
    return e


def onepole_hp(x, fc):
    a = np.exp(-2 * np.pi * fc / SR)
    y = np.zeros_like(x)
    prev_x = prev_y = 0.0
    for i, v in enumerate(x):
        prev_y = a * (prev_y + v - prev_x)
        prev_x = v
        y[i] = prev_y
    return y


def onepole_lp(x, fc):
    a = np.exp(-2 * np.pi * fc / SR)
    y = np.zeros_like(x)
    acc = 0.0
    for i, v in enumerate(x):
        acc = (1 - a) * v + a * acc
        y[i] = acc
    return y


def noise(n_sec, seed):
    return np.random.default_rng(seed).uniform(-1, 1, int(SR * n_sec))


def tone(n_sec, f0, f1=None, phase=0.0):
    f1 = f0 if f1 is None else f1
    x = t(n_sec)
    f = f0 * (f1 / f0) ** (x / n_sec)            # exponential sweep
    return np.sin(phase + 2 * np.pi * np.cumsum(f) / SR)


def mix(length, *parts):
    out = np.zeros(int(SR * length))
    for offset, sig in parts:
        i = int(SR * offset)
        n = min(len(sig), len(out) - i)
        out[i:i + n] += sig[:n]
    return out


def tick(seed=1):
    """The core hitmarker: 1-2 ms broadband snap + two short high partials + a soft knock."""
    snap = onepole_hp(noise(0.02, seed), 2500) * env(0.02, 0.0003, 0.004) * 0.9
    hi = (tone(0.05, 2900) * 0.5 + tone(0.05, 4450) * 0.3) * env(0.05, 0.0005, 0.012)
    knock = tone(0.06, 520, 300) * env(0.06, 0.001, 0.014) * 0.45
    return mix(0.07, (0, snap), (0, hi), (0, knock))


def ping(dur=0.45):
    """Helmet ring: inharmonic partials (like a struck steel shell), slightly detuned pairs for beating."""
    parts = [(3310, 0.5, 0.22), (3332, 0.25, 0.2), (5170, 0.32, 0.15), (7480, 0.2, 0.09), (9930, 0.1, 0.05)]
    sig = np.zeros(int(SR * dur))
    for i, (f, g, d) in enumerate(parts):
        sig += tone(dur, f, f * 0.995, phase=i) * env(dur, 0.0004, d) * g
    return sig


def thump(f0=140, f1=48, dur=0.16, g=0.9):
    return tone(dur, f0, f1) * env(dur, 0.002, dur * 0.28) * g


def crunch(seed):
    grains = [mix(0.03, (0, onepole_lp(onepole_hp(noise(0.03, seed + k), 900), 5000) * env(0.03, 0.0005, 0.006)))
              for k in range(3)]
    return mix(0.08, (0, grains[0] * 0.7), (0.017, grains[1] * 0.55), (0.034, grains[2] * 0.4))


def norm(x, peak_db=-2.0):
    x = x - np.mean(x)
    return x / (np.max(np.abs(x)) + 1e-9) * 10 ** (peak_db / 20)


def fade_out(x, ms=6):
    n = int(SR * ms / 1000)
    x[-n:] *= np.linspace(1, 0, n)
    return x


def save(name, x, peak_db):
    x = fade_out(norm(x, peak_db))
    data = (np.clip(x, -1, 1) * 32767).astype(np.int16)
    path = os.path.join(OUT, name + ".wav")
    with wave.open(path, "wb") as w:
        w.setnchannels(1)
        w.setsampwidth(2)
        w.setframerate(SR)
        w.writeframes(data.tobytes())
    print("wrote", os.path.normpath(path), "%.0f ms" % (len(x) / SR * 1000))


def main():
    os.makedirs(OUT, exist_ok=True)
    save("hit", tick(1), -3.0)
    crack = onepole_hp(noise(0.012, 7), 4000) * env(0.012, 0.0002, 0.0025)
    save("hit_head", mix(0.45, (0, crack * 1.2), (0, tick(2) * 0.8), (0.002, ping(0.44) * 0.9)), -1.5)
    clank = (tone(0.18, 1180, 1100) * 0.5 + tone(0.18, 1870, 1800) * 0.35 + tone(0.18, 2950) * 0.2) * env(0.18, 0.0005, 0.035)
    save("hit_armor", mix(0.18, (0, tick(3) * 0.6), (0, clank), (0, onepole_lp(noise(0.05, 9), 3000) * env(0.05, 0.0005, 0.01) * 0.5)), -3.5)
    save("kill", mix(0.2, (0, tick(4)), (0.004, thump()), (0.0, onepole_lp(noise(0.08, 5), 900) * env(0.08, 0.001, 0.02) * 0.5)), -1.5)
    save("kill_head", mix(0.5, (0, crack * 1.2), (0, tick(6) * 0.8), (0.002, ping(0.48) * 0.85), (0.006, thump(150, 45, 0.18, 1.0)),
                          (0.01, crunch(11) * 0.8)), -1.0)


if __name__ == "__main__":
    sys.exit(main())
