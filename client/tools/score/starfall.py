"""An updraft from the eastern shore, answered by a chord of water.

Render in the score environment from client/. Timings are seconds from
the sky cut and from impact respectively. The two voices are independent
so changing frame rate or skipping never leaves a stray boom.
"""

from pathlib import Path
from math import tau

import numpy as np
from scipy import signal
import soundfile as sf
import pyloudnorm as pyln

SR = 32000
OUT = Path("assets/story/ep1")
METER = pyln.Meter(SR)
STRIKE = 2.95


def ramp(x, begin, end):
    y = np.clip((x - begin) / (end - begin), 0.0, 1.0)
    return y * y * (3 - 2 * y)


def band(rng, n, low, high):
    filt = signal.butter(3, (low, high), btype="bandpass", fs=SR, output="sos")
    y = signal.sosfilt(filt, rng.standard_normal(n))
    return y / np.std(y)


def put(buff, y, pan, when=0):
    angle = (np.array(pan) + 1) * (tau / 8)
    i = round(SR * when)
    length = min(len(y), len(buff) - i)
    v = np.stack((y * np.cos(angle), y * np.sin(angle)), axis=-1)
    buff[i:i + length] += v[:length]


def glint(buff, at, note, strength, pan, slow=1):
    """Thin suspended metal. The partials spread slightly under stress."""
    t = np.arange(round(SR * 1.39 * slow)) / SR
    f = 440 * 2 ** ((note - 69) / 12)
    y = np.zeros_like(t)
    for partial, k, decay in [(1, 0.62, 4), (1.007, 0.26, 5), (2.01, 0.27, 8),
                               (2.76, 0.15, 13), (4.11, 0.06, 28)]:
        bend = 0.034 * (1 - np.exp(-81 * t))
        y += k * np.exp(-t * decay / slow) * np.sin(tau * (f * partial * t + bend))
    put(buff, y * ramp(t, 0, 0.003) * strength, pan, at)


def descent(rng):
    t = np.arange(round(SR * (STRIKE + 0.113))) / SR
    u = t / STRIKE
    buff = np.zeros((len(t), 2))
    # The first three pitches from the porch, an octave higher.
    for i, note in enumerate([71, 76, 79]):
        glint(buff, [0.034, 0.30, 0.47][i], note, 0.31 - 0.046 * i, 0.57 - i * 0.22, 1.4)
    for side in (-1, 1):
        wobble = band(rng, len(t), 3.2, 14)
        surge = 1.0 + 0.09 * wobble + 0.08 * np.sin(tau * (1.1 + u) * t + side)
        body = 0.29 * band(rng, len(t), 59, 182) + 0.16 * band(rng, len(t), 131, 405)
        noise = band(rng, len(t), 470, 2400)
        air = 0.064 * noise + 0.021 * band(rng, len(t), 3600, 8100)
        gain = ramp(t, 0, 0.51) * (0.20 + u**3) * ramp(t, 3.05, 2.91)
        put(buff, (body + air) * gain * surge, 0.48 * side + 0.4 * (1.0 - u))
    # Air passing the lip starts on the fifth and falls into the strike.
    f = 632 - 234 * u - 260 * u**4 + 0.99 * np.sin(t * 19)
    for rate, amp in [(1, 0.047), (1.013, 0.033), (0.5, 0.096)]:
        tone = np.sin(tau * np.cumsum(rate * f) / SR)
        put(buff, tone * amp * ramp(t, 0.12, 1.8) * ramp(t, 2.98, 2.70), 0.6 - 0.67 * u)
    for i in range(31):
        at = 0.36 + 2.47 * (rng.random() ** 0.54)
        x = np.arange(round(SR * rng.uniform(0.042, 0.23))) / SR
        sparks = band(rng, len(x), 2300, 7100) * ramp(x, 0, 0.004) * np.exp(-38 * x)
        put(buff, 0.055 * sparks, rng.uniform(-0.74, 0.9), at)
    return buff


def land(rng):
    t = np.arange(round(SR * 4.12)) / SR
    buff = np.zeros((len(t), 2))
    # A pitch drop with loudspeaker harmonics and a short answer from
    # either wall. Keep the centre available for breaking stone.
    phase = tau * (49 * t + 6.4 * (1 - np.exp(-t * 21)))
    thump = (np.sin(phase) + 0.37 * np.sin(2.05*phase) + 0.23*np.sin(3.21*phase))
    thump *= np.exp(-t * 4.4) * ramp(t, 0, 0.0031)
    put(buff, thump, 0)
    for side, delay in [(-1, 0.192), (1, 0.311)]:
        put(buff, thump * 0.25, side * 0.59, delay)
        shudder = band(rng, len(t), 53, 144) * np.exp(-t * 3.2)
        tear = band(rng, len(t), 200, 820) * np.exp(-t * 7.3)
        put(buff, (0.45 * shudder + 0.37 * tear) * ramp(t, 0, 0.007), side * 0.43)
        lip = band(rng, len(t), 124, 730) * 0.164
        foam = band(rng, len(t), 1090, 8400) * 0.066
        chop = 1.0 + 0.11 * band(rng, len(t), 2.6, 9.1)
        first = ramp(t, 0.073, 0.45) * ramp(t, 1.94, 0.59)
        recoil = ramp(t, 1.25, 1.73) * ramp(t, 3.9, 1.71) * 0.59
        bed = band(rng, len(t), 1110, 2860) * ramp(t, 0.64, 1.21) * ramp(t, 3.65, 1.6)
        put(buff, bed * 0.017, side*0.49)
        put(buff, chop * (lip + foam) * (first + recoil), side * (0.22 + 0.67*ramp(t, 0.35, 1.74)))
    for i in range(82):
        # Ejected drops and bubbles returning at different depths.
        at = rng.uniform(0.26, 3.43)
        x = np.arange(round(SR * 0.138)) / SR
        f = rng.uniform(1100, 4450)
        rise = np.sin(tau * f * x * (1 + x * 1.21))
        y = rise * np.exp(-x * 139) * ramp(x, 0, 0.0016)
        y += 0.48 * band(rng, len(x), 2100, 7200) * np.exp(-x * 71) * ramp(x, 0, 0.002)
        k = rng.uniform(0.018, 0.063) * ramp(at, 3.85, 1.97)
        put(buff, k * y, rng.uniform(-0.91, 0.91), at)
    for note, at, level, pan in [(79, 1.33, 0.168, 0.61), (78, 1.59, 0.114, -0.5),
                                  (76, 1.97, 0.194, -0.18), (71, 2.43, 0.101, 0.2),
                                  (88, 2.93, 0.045, -0.28)]:
        glint(buff, at, note, level, pan, 1.67)
    return buff


def main():
    rng = np.random.default_rng(180385)
    for name, cue, target in [("falling_star", descent, -20.1), ("first_water", land, -18.3)]:
        wave = cue(rng)
        wave[-1700:] *= np.linspace(1.0, 0.0, 1700)[:, None]
        wave *= 10 ** ((target - METER.integrated_loudness(wave)) / 20)
        wave = 0.82 * np.tanh(wave / 0.82)
        path = OUT / (name + ".ogg")
        sf.write(path, wave, SR, subtype="VORBIS", compression_level=0.36)
        data, sr = sf.read(path, always_2d=True)
        assert np.isfinite(data).all() and sr == SR and data.shape == wave.shape
        loud = METER.integrated_loudness(data)
        print(name, len(data), path.stat().st_size, round(abs(data).max(), 3), round(loud, 2))
        assert np.max(abs(data)) < 0.93 and abs(loud - target) < 1.35
        assert np.max(abs(data[-1])) < 0.004


if __name__ == "__main__":
    main()
