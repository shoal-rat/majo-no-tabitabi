"""On the steps. A wordless four-bar answer to the woodwind call in forest().
Run with the score environment from client/. All excitation and noise are local.
"""

from pathlib import Path
import math

import numpy as np
import pyloudnorm as pyln
import soundfile as sf
from scipy import signal

SR = 32000
BEAT = 0.72
MELODY = (59, 64, 67, 66, 64, 62, 59, 54, 55, 59, 64, 62, 60, 59, 57, 55)
WEIGHT = (0.82, 0.94, 1, 0.84, 0.87, 0.76, 0.85, 0.62,
          0.84, 0.79, 0.98, 0.85, 0.91, 0.81, 0.76, 0.68)
LENGTH = len(MELODY) * BEAT
OUT = Path("assets/story/ep1")


def band_noise(rng, size, low, high):
    filt = signal.butter(3, (low, high), btype="bandpass", fs=SR, output="sos")
    noise = signal.sosfilt(filt, rng.standard_normal(size))
    return noise / noise.std()


def ease(x):
    v = np.clip(x, 0, 1)
    return v * v * (3 - 2 * v)


def voice(rng):
    # A single phase runs through each phrase. Sing through the changes of
    # pitch, leaving room for a breath at the end of each second bar.
    t = np.arange(round(SR * LENGTH)) / SR
    pitch = np.zeros_like(t)
    volume = np.zeros_like(t)
    air = np.zeros_like(t)
    ticks = np.zeros_like(t)
    for i, (n, v) in enumerate(zip(MELODY, WEIGHT)):
        beat = i * BEAT
        u = t - beat
        slope = 0.09 + 0.012 * abs(n - MELODY[i-1])
        tail = 0.481 if i % 8 == 7 else BEAT + (0.117 if i % 4 < 2 else 0.057)
        note = ease((u + 0.006) / 0.113) * ease((tail - u) / (0.18 if i % 8 == 7 else 0.187))
        pitch += (n - MELODY[i-1] if i else n) * ease((u + 0.082) / slope)
        pitch -= (0.51 if i % 8 == 0 else 0.153) * np.exp(-((u - 0.024) / 0.084) ** 2)
        volume += v * note * (0.77 + 0.22 * np.sin(u * 5.2 + 0.34))
        # A small pickup on the descent, then an answering turn.
        if i in (3, 10, 13):
            turn = {3: -2, 10: 2, 13: -2}[i]
            pitch += turn * (ease((u-0.31)/0.123) - ease((u-0.568)/0.139))
            volume -= 0.20 * np.exp(-((u-0.334)/0.079)**2)
        pitch += 0.079*np.exp(-((u - 0.14) / 0.094)**2) - 0.072*note*ease((u - 0.35)/0.28)
        air += 0.52 * np.exp(-((u - 0.052) / 0.08)**2)
        if i % 8 == 7:
            air += 1.8 * np.exp(-((u - 0.576) / 0.078)**2)
        # A soft, pitched wooden attack gives the ear the same edge as the
        # on-screen beat, including the two quiet ends of the phrase.
        for f, a in [(481, 0.17), (845, 0.078), (1205, 0.033)]:
            ticks += v * a * np.sin(math.tau*f*u) * ease(u/0.004) * np.exp(-28*np.maximum(u, 0))
    hz = 440 * 2**((pitch - 69) / 12)
    vibrato = np.sin(math.tau*5.38*t + 1.4*np.sin(math.tau*0.49*t))
    wobble = np.interp(t, t[::815], rng.normal(0, 0.0015, len(t[::815])))
    hz *= 1 + wobble + vibrato * (0.0048 - 0.0042*np.cos(8.7*t))
    phase = (math.tau / SR) * hz.cumsum()
    # Closed lips, nasal resonances, and moving second resonance.
    mouth = 1010 + 181*np.sin(t * 3.2) + 35*np.cos(t*10.1)
    tone = np.zeros_like(t)
    for k in range(1, 17):
        f = hz*k
        weight = (0.83 if k == 1 else 0.21) + 0.46*np.exp(-((f - 311) / 147)**2)
        weight += 0.24*np.exp(-((f - mouth) / 201)**2)
        weight += 1.45*np.exp(-((f - 2110) / 339)**2) + 1.32*np.exp(-((f - 3130) / 166)**2)
        tone += np.sin(k*phase + 0.9*math.sqrt(k)) * weight / k**1.48
    breath = band_noise(rng, len(t), 690, 4150)
    voice = volume * (tone + 0.011*breath) + 0.012 * air*breath + ticks
    # Short wood reflections. Fold the tail across the seam.
    x = np.arange(round(SR * 0.63)) / SR
    impulse = 0.0105 * band_noise(rng, len(x), 240, 4600) * np.exp(-8.1*x) * ease((x-0.017)/0.07)
    for d, g in [(0.019, 0.08), (0.037, 0.048), (0.06, 0.031)]:
        impulse[round(d*SR)] += g
    tail = signal.fftconvolve(voice, impulse)
    voice += tail[:len(t)]
    voice[:len(tail)-len(t)] += tail[len(t):]
    return voice


def tap(rng):
    t = np.arange(round(SR*0.24)) / SR
    # Folded wool over felt. No pitched ring after the hand lifts.
    contact = 0.37*band_noise(rng, len(t), 164, 660) * np.exp(-95*t)
    contact += 0.067*band_noise(rng, len(t), 960, 4200) * np.exp(-64*t)
    contact += np.sin(math.tau*(122*t + 1 - np.exp(-39*t))) * np.exp(-44*t)
    contact += 0.43*np.sin(math.tau*249*t + 0.6) * np.exp(-58*t)
    contact += 0.019*band_noise(rng, len(t), 480, 2260) * np.exp(-((t-0.061)/0.037)**2)
    return contact * ease(t/0.0025) * ease((0.23-t)/0.060)


def main():
    rng = np.random.default_rng(2215)
    y = voice(rng)
    y *= 10**((-20.0 - pyln.Meter(SR).integrated_loudness(y)) / 20)
    hit = tap(rng)
    hit *= 0.47 / abs(hit).max()
    for name, data in [("porch_hum", y), ("porch_tap", hit)]:
        path = OUT / (name + ".ogg")
        sf.write(path, data, SR, subtype="VORBIS", compression_level=0.25)
        back, sr = sf.read(path)
        assert np.isfinite(back).all() and len(back) == len(data) and sr == SR
        assert abs(back).max() < 0.84 and abs(back[0] - back[-1]) < 0.004
        print(name, len(back), path.stat().st_size, round(abs(back).max(), 3))


if __name__ == "__main__":
    main()
