"""An answer across the ridge. Take the pickup and the descending line
from the lesson on the porch. Written to the bank, lift and vanishing
point of the glade shot. Render from client/ with the score environment.
"""

import numpy as np
from scipy import signal
import soundfile as sf

from porch import MELODY, BEAT
from starfall import SR, OUT, METER, ramp, band
from render import SR as DESK, strike


AIR = [(0.23, 0, 0.28, 0.55), (0.50, 1, 0.50, 0.88),
       (0.96, 2, 0.67, 1.0), (1.59, 3, 0.22, 0.82),
       (1.81, 4, 0.73, 0.80), (2.76, 5, 0.34, 0.64),
       (3.08, 6, 0.36, 0.47), (3.42, 4, 1.02, 0.41)]


def render():
    rng = np.random.default_rng(216129)
    t = np.arange(round(7.64 * SR)) / SR
    score = np.zeros((round(7.64 * DESK), 2), 'f')
    # One low string under the turn, then open fifths in contrary
    # motion. The hand over the pin comes after the rest.
    line = [(0.044, 40, 0.61), (0.126, 47, 0.53),
            (0.207, 54, 0.46), (0.49, 55, 0.38),
            (0.933, 59, 0.63), (1.45, 50, 0.37),
            (1.813, 45, 0.49), (1.928, 52, 0.38),
            (2.125, 60, 0.29), (2.52, 67, 0.26),
            (2.743, 43, 0.43), (3.42, 54, 0.24)]
    for i, (start, n, gain) in enumerate(line):
        strike(score, start, 1.53 if i % 3 == 0 else 0.96, "harp", n, gain, i)
    for j, (start, i, length, vol) in enumerate(AIR):
        mark = (j not in (0, 5), j not in (4, 7), 0.0)
        strike(score, start, length * 0.94, "flute", MELODY[i] + 12, 0.83 * vol, j, True, mark)
    # A pair of quiet strings dissolves as the broom recedes.
    for i, (start, n, length, v) in enumerate([(0.53, 47, 1.1, 0.15), (1.64, 45, 0.95, 0.18),
                                             (2.59, 43, 1.12, 0.16), (0.73, 62, 1.5, 0.12),
                                             (2.39, 60, 0.49, 0.12), (2.97, 59, 1.12, 0.09)]):
        strike(score, start, length, "vc" if n < 50 else "vln", n, v, i, True)
    # No accompaniment for the answer. Wait until the broom crosses
    # the far ridge and return to the pulse of the porch.
    for i, n in enumerate(MELODY[-3:]):
        strike(score, 4.91 + i * BEAT * 0.79, 1.27, "harp", n, 0.34 - i * 0.041, i)
    strike(score, 6.071, 1.29, "harp", 50, 0.21, 0)
    score = signal.resample_poly(score, SR, DESK, axis=0).astype(float)
    # A wide, soft reflection off the woods, independent on either side.
    dry = score.mean(axis=1)
    rt = np.arange(round(1.94 * SR)) / SR
    for side in range(2):
        ir = band(rng, len(rt), 187, 5080) * np.exp(-3.31 * rt)
        ir *= 0.0071 * ramp(rt, 0.026 + 0.012 * side, 0.109)
        for offset, level in [(0.065, 0.095), (0.136, 0.045), (0.314, 0.033)]:
            ir[round(SR * (offset + 0.017 * side))] += level
        score[:, side] += signal.fftconvolve(dry, ir)[:len(t)]
    score *= ((1 - ramp(t, 6.72, 7.59)) * ramp(t, 0, 0.055))[:, None]
    score *= 10 ** ((-21.1 - METER.integrated_loudness(score)) / 20)
    return 0.85 * np.tanh(score / 0.85)


def main():
    path = OUT / "over_the_hill.ogg"
    wave = render()
    sf.write(path, wave, SR, subtype="VORBIS", compression_level=0.36)
    y, rate = sf.read(path, always_2d=True)
    assert rate == SR and y.shape == wave.shape and np.isfinite(y).all()
    loud = METER.integrated_loudness(y)
    peak = np.max(abs(signal.resample_poly(y, 4, 1, axis=0)))
    print(path, len(y), path.stat().st_size, round(peak, 3), round(loud, 2))
    assert abs(loud + 21.1) < 1 and peak < 0.91
    assert np.max(abs(y[[0, -1]])) < 0.004


if __name__ == "__main__":
    main()
