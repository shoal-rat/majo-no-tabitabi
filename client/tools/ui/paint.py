#!/usr/bin/env python3
"""The tiles every paper, wash and pen line of the interface is made of (docs/systems/ui.md "Sketchbook").

    python3 tools/ui/paint.py [out_dir]        writes pigment.png, paper.png and ink.png into assets/ui/

All three repeat without a seam: the noise is filtered in the frequency domain, which wraps by itself.
  pigment.png  512², three fields around 0.5: r blooms of a wash, g the grains pigment leaves in the paper's tooth,
               b the unsteady hand (wobble of an edge or a line)
  paper.png    512², multiplied over a page: the tooth of cold-pressed paper lit from the upper left, stains, fibres
  ink.png      512 x 32, repeats along x: one pen line, its alpha rough at the edges and thin where the nib ran dry
Needs numpy and Pillow.
"""
import os
import sys

import numpy as np
from PIL import Image, ImageDraw, ImageFilter

N = 512
OUT = sys.argv[1] if len(sys.argv) > 1 else os.path.join(os.path.dirname(__file__), "..", "..", "assets", "ui")


def noise(shape, beta, lo, hi, seed):
    """Periodic noise with a 1/f^beta spectrum between the wavelengths lo and hi (px), mean 0, deviation 1."""
    rng = np.random.default_rng(seed)
    h, w = shape
    fy = np.fft.fftfreq(h)[:, None]
    fx = np.fft.fftfreq(w)[None, :]
    f = np.hypot(fx, fy)
    f[0, 0] = 1.0
    amp = f ** (-beta / 2.0)
    amp *= 1.0 / (1.0 + (f * lo) ** 8)                   # nothing finer than lo
    amp *= 1.0 / (1.0 + (1.0 / (f * hi)) ** 8)           # nothing wider than hi
    amp[0, 0] = 0.0
    a = np.fft.ifft2(np.fft.fft2(rng.normal(size=shape)) * amp).real
    return (a - a.mean()) / a.std()


def spread(a, k=0.21):
    return np.clip(0.5 + a * k, 0.0, 1.0)


def pigment():
    blooms = noise((N, N), 3.2, 14, 420, 11)
    # where two blooms meet the pigment is pushed into a line
    ridge = -np.abs(noise((N, N), 3.0, 18, 220, 12))
    r = spread(blooms * 0.86 + (ridge + 0.8) * 0.42)
    g = noise((N, N), 1.1, 2.4, 11, 13)
    g = spread(g + 0.35 * np.maximum(g, 0) ** 2 - 0.2, 0.19)
    b = spread(noise((N, N), 2.2, 7, 150, 14))
    im = (np.dstack([r, g, b]) * 255 + 0.5).astype(np.uint8)
    Image.fromarray(im).save(os.path.join(OUT, "pigment.png"), optimize=True)


def paper():
    tooth = noise((N, N), 1.6, 2.6, 16, 21)
    lit = (tooth - np.roll(np.roll(tooth, 1, 0), 1, 1))
    lit /= lit.std()
    stain = noise((N, N), 3.4, 40, 500, 22)
    v = 0.978 + 0.0125 * lit + 0.004 * tooth
    img = np.dstack([v + 0.006 * stain, v - 0.006 + 0.010 * stain, v - 0.030 + 0.020 * stain])
    # fibres, drawn on a 3 x 3 sheet so that they wrap
    rng = np.random.default_rng(23)
    lay = Image.new("L", (N * 3, N * 3), 128)
    d = ImageDraw.Draw(lay)
    for _ in range(120):
        x, y = rng.uniform(0, N, 2)
        a = rng.uniform(0, 2 * np.pi)
        bend = rng.normal(0, 0.05)
        n = int(rng.uniform(10, 34))
        tone = 255 if rng.random() < 0.55 else 40
        pts = []
        for _ in range(n):
            pts.append((x, y))
            x += np.cos(a) * 1.6
            y += np.sin(a) * 1.6
            a += bend
        for ox in range(3):
            for oy in range(3):
                d.line([(px + ox * N, py + oy * N) for px, py in pts], fill=tone, width=1)
    lay = lay.filter(ImageFilter.GaussianBlur(0.55)).crop((N, N, 2 * N, 2 * N))
    img += ((np.asarray(lay, np.float32) - 128.0) / 127.0)[..., None] * np.array([0.016, 0.018, 0.024])
    for _ in range(26):                                    # a few brown specks
        x, y = rng.integers(0, N, 2)
        img[y, x] *= [0.86, 0.80, 0.70]
    im = (np.clip(img, 0, 1) * 255 + 0.5).astype(np.uint8)
    Image.fromarray(im).save(os.path.join(OUT, "paper.png"), optimize=True)


def ink():
    h = 32
    y = (np.arange(h) + 0.5) / h * 2.0 - 1.0
    wide = noise((1, N), 2.0, 10, 260, 31)[0]
    up = noise((1, N), 1.4, 3, 40, 32)[0]
    dn = noise((1, N), 1.4, 3, 40, 33)[0]
    top = 0.70 + 0.07 * wide + 0.035 * up
    bot = 0.70 + 0.07 * wide + 0.035 * dn
    a = np.clip((top[None, :] + np.minimum(y, 0)[:, None]) / 0.16 + 0.5, 0, 1)
    a = np.minimum(a, np.clip((bot[None, :] - np.maximum(y, 0)[:, None]) / 0.16 + 0.5, 0, 1))
    dens = 0.86 + 0.09 * noise((1, N), 1.8, 8, 200, 34)[0][None, :] + 0.05 * noise((h, N), 1.0, 2.5, 14, 35)
    a *= np.clip(dens, 0.45, 1.0)
    im = np.dstack([np.full((h, N), 255), np.full((h, N), 255), np.full((h, N), 255), a * 255 + 0.5]).astype(np.uint8)
    Image.fromarray(im, "RGBA").save(os.path.join(OUT, "ink.png"), optimize=True)


if __name__ == "__main__":
    os.makedirs(OUT, exist_ok=True)
    pigment()
    paper()
    ink()
