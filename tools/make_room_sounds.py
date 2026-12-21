"""Synthesises the looping room ambiences in assets/sounds/room_*.ogg (needs numpy + ffmpeg).

    python3 tools/make_room_sounds.py

Every loop is exactly periodic (noise layers are cross-faded end-to-start), so it repeats without a seam.
room_fridge  supermarket: chiller hum, compressor and fans
room_clock   bookshop: a wall clock and a quiet room
room_muzak   fashion: soft shop music from ceiling speakers
room_tech    phone shop: electronics hum and the odd notification chime
room_buzz    hardware store: fluorescent tube buzz
room_drip    looted shop: dripping water and a failing tube
room_aircon  jeweller / photo studio: ventilation
"""
import os
import subprocess
import sys
import tempfile
import wave

import numpy as np

SR = 22050
OUT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "assets", "sounds")
rng = np.random.default_rng(1234)


def T(sec):
    return np.arange(int(SR * sec)) / SR


def lp(x, fc):
    a = np.exp(-2 * np.pi * fc / SR)
    y = np.empty_like(x)
    acc = 0.0
    for i, v in enumerate(x):
        acc = (1 - a) * v + a * acc
        y[i] = acc
    return y


def hp(x, fc):
    return x - lp(x, fc)


def loop_noise(sec, fc_lo, fc_hi):
    """Band-limited noise that loops: render extra, then cross-fade the tail into the head."""
    n = int(SR * sec)
    fade = int(SR * 0.5)
    x = rng.uniform(-1, 1, n + fade)
    x = lp(hp(x, fc_lo), fc_hi)
    out = x[:n].copy()
    w = np.linspace(0, 1, fade)
    out[:fade] = x[:fade] * w + x[n:n + fade] * (1 - w)
    return out / (np.max(np.abs(out)) + 1e-9)


def hum(sec, f0, harmonics):
    x = T(sec)
    return sum(g * np.sin(2 * np.pi * f0 * (k + 1) * x + k) for k, g in enumerate(harmonics))


def place(buf, t0, sig, gain=1.0):
    i = int(t0 * SR) % len(buf)
    n = len(sig)
    end = i + n
    if end <= len(buf):
        buf[i:end] += sig * gain
    else:
        k = len(buf) - i
        buf[i:] += sig[:k] * gain
        buf[:n - k] += sig[k:] * gain


def decay(sec, tau, attack=0.002):
    x = T(sec)
    e = np.clip(x / attack, 0, 1) * np.exp(-x / tau)
    e[-int(SR * 0.004):] *= np.linspace(1, 0, int(SR * 0.004))
    return e


def tone(sec, f, tau, attack=0.002):
    return np.sin(2 * np.pi * f * T(sec)) * decay(sec, tau, attack)


def fridge(sec=8.0):
    b = hum(sec, 50, [0.5, 0.35, 0.18, 0.08, 0.05]) * 0.35
    b += loop_noise(sec, 80, 900) * 0.25                       # fans
    b += hum(sec, 117.5, [0.12]) * (0.6 + 0.4 * np.sin(2 * np.pi * T(sec) / sec))   # compressor beating
    return b


def clock(sec=8.0):
    b = loop_noise(sec, 60, 500) * 0.05
    for k in range(int(sec)):
        tick = hp(rng.uniform(-1, 1, int(SR * 0.02)), 2000) * decay(0.02, 0.003)
        tick += tone(0.02, 3100 if k % 2 == 0 else 2700, 0.006) * 0.6
        place(b, k + 0.0, tick, 0.7)
    return b


def muzak(sec=8.0):
    b = np.zeros(int(SR * sec))
    chords = [[57, 60, 64, 67], [53, 57, 60, 64], [55, 59, 62, 67], [52, 55, 59, 64]]   # Am7 Fmaj7 G Em
    beat = sec / 16
    for ci, ch in enumerate(chords):
        t0 = ci * sec / 4
        for n in ch:
            f = 440 * 2 ** ((n - 69) / 12)
            pad = (np.sin(2 * np.pi * f * T(sec / 4)) + 0.3 * np.sin(2 * np.pi * 2 * f * T(sec / 4)))
            env = np.minimum(1, T(sec / 4) / 0.15) * np.minimum(1, (sec / 4 - T(sec / 4)) / 0.2)
            place(b, t0, pad * env, 0.12)
        bass = 440 * 2 ** ((ch[0] - 12 - 69) / 12)
        for k in range(4):
            place(b, t0 + k * beat, tone(beat, bass, 0.18, 0.01), 0.35)
        mel = [ch[2] + 12, ch[3] + 12, ch[1] + 12, ch[3] + 12]
        for k, n in enumerate(mel):
            place(b, t0 + k * beat + beat * 0.5, tone(beat * 1.5, 440 * 2 ** ((n - 69) / 12), 0.25, 0.005), 0.12)
    for k in range(16):
        place(b, k * beat + beat / 2, hp(rng.uniform(-1, 1, int(SR * 0.03)), 6000) * decay(0.03, 0.008), 0.08)
    # small ceiling speaker: no lows, no highs, a little room noise
    b = lp(hp(b, 300), 4500)
    return b + loop_noise(sec, 100, 2000) * 0.015


def tech(sec=8.0):
    b = hum(sec, 100, [0.1, 0.04]) + loop_noise(sec, 200, 3000) * 0.05
    for t0, notes in [(1.3, [1318, 1760]), (5.1, [1568, 2093, 2637])]:
        for k, f in enumerate(notes):
            place(b, t0 + k * 0.09, tone(0.4, f, 0.12), 0.25)
    return b


def buzz(sec=6.0):
    x = T(sec)
    b = hum(sec, 100, [0.4, 0.25, 0.3, 0.15, 0.12, 0.08]) * 0.3
    b += np.sign(np.sin(2 * np.pi * 100 * x)) * 0.03          # mains rasp
    b = lp(b, 3500)
    return b + loop_noise(sec, 100, 1500) * 0.04


def drip(sec=8.0):
    b = buzz(sec) * 0.6
    flick = np.ones(len(b))
    for t0, d in [(2.1, 0.12), (2.35, 0.05), (6.4, 0.2)]:      # tube stutters
        i = int(t0 * SR)
        flick[i:i + int(d * SR)] = 0.15
    b *= lp(flick, 60)
    for t0 in [0.4, 1.9, 3.1, 4.6, 5.3, 7.0]:
        f = rng.uniform(900, 1500)
        sig = np.sin(2 * np.pi * (f + 600 * np.exp(-T(0.08) / 0.01)) * T(0.08)) * decay(0.08, 0.018, 0.001)
        place(b, t0, sig, 0.5)
    return b


def aircon(sec=8.0):
    return loop_noise(sec, 40, 700) * 0.3 + hum(sec, 60, [0.05, 0.03])


def save(name, x, peak_db=-9.0):
    x = x - np.mean(x)
    x = x / (np.max(np.abs(x)) + 1e-9) * 10 ** (peak_db / 20)
    data = (np.clip(x, -1, 1) * 32767).astype(np.int16)
    with tempfile.NamedTemporaryFile(suffix=".wav", delete=False) as f:
        tmp = f.name
    with wave.open(tmp, "wb") as w:
        w.setnchannels(1)
        w.setsampwidth(2)
        w.setframerate(SR)
        w.writeframes(data.tobytes())
    out = os.path.join(OUT, name + ".ogg")
    subprocess.run(["ffmpeg", "-y", "-loglevel", "error", "-i", tmp, "-c:a", "libvorbis", "-q:a", "3", out], check=True)
    os.remove(tmp)
    print("wrote", os.path.normpath(out), "%d KB" % (os.path.getsize(out) // 1024))


def main():
    os.makedirs(OUT, exist_ok=True)
    save("room_fridge", fridge())
    save("room_clock", clock(), -12.0)
    save("room_muzak", muzak(), -8.0)
    save("room_tech", tech(), -12.0)
    save("room_buzz", buzz(), -12.0)
    save("room_drip", drip(), -10.0)
    save("room_aircon", aircon(), -14.0)


if __name__ == "__main__":
    sys.exit(main())
