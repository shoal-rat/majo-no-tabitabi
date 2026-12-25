#!/usr/bin/env python3
"""The walls' brush work, one tile for every painted house wall and roof (render/wall.gdshaderinc).

  uv run --with numpy --with scipy --with pillow python tools/look/gen-wall.py      writes render/tex/wall.png, 512 x 512 RGBA

r  tone: a wall laid in with a broad brush, big strokes first, smaller ones over them, dry bristle ends
g  hue: the same with fewer, wider strokes (warm above, cool below the middle in the shader)
b  runs: rain water down a wall, tapering strokes of different length and width (0 = clean wall)
a  breaks: a height field whose islands above a threshold are where plaster came off: angular, none smaller than a hand
Every channel wraps. r and g are centred on 0.5."""
from pathlib import Path

import numpy as np
from PIL import Image
from scipy import ndimage

N = 512
rng = np.random.default_rng(20261223)
OUT = Path(__file__).resolve().parents[2] / "render/tex/wall.png"


def noise(cells, seed, stretch=(1, 1)):
    """Periodic value noise, cells per tile."""
    g = np.random.default_rng(seed).random((cells * stretch[1], cells * stretch[0]))
    y, x = np.meshgrid(np.arange(N) / N * g.shape[0], np.arange(N) / N * g.shape[1], indexing="ij")
    i, j = np.floor(y).astype(int), np.floor(x).astype(int)
    f, h = y - i, x - j
    f, h = f * f * f * (f * (f * 6 - 15) + 10), h * h * h * (h * (h * 6 - 15) + 10)
    at = lambda a, b: g[a % g.shape[0], b % g.shape[1]]
    return (at(i, j) * (1 - h) + at(i, j + 1) * h) * (1 - f) + (at(i + 1, j) * (1 - h) + at(i + 1, j + 1) * h) * f


def fbm(cells, seed, octaves=4, gain=0.5):
    out, amp, tot = np.zeros((N, N)), 1.0, 0.0
    for o in range(octaves):
        out += amp * noise(cells << o, seed + 17 * o)
        tot += amp
        amp *= gain
    return out / tot


def smooth(a, b, x):
    t = np.clip((x - a) / (b - a), 0, 1)
    return t * t * (3 - 2 * t)


def strokes(canvas, count, length, width, tilt, strength, spread):
    """Lay `count` strokes: a bar with ragged bristle sides and a dry far end."""
    for _ in range(count):
        L, W = length * rng.uniform(0.7, 1.3), width * rng.uniform(0.7, 1.25)
        a = rng.normal(0, tilt) + (np.pi if rng.random() < 0.5 else 0)
        r = int(L / 2 + W + 2)
        y, x = np.mgrid[-r:r + 1, -r:r + 1].astype("f8")
        u, v = x * np.cos(a) + y * np.sin(a), -x * np.sin(a) + y * np.cos(a)
        v = v + 0.10 * W * np.sin(u / L * rng.uniform(3, 6) + rng.uniform(0, 6))
        hairs = np.interp(v / W, np.linspace(-0.7, 0.7, 23), rng.random(23))
        end = smooth(L * 0.5, L * (0.5 - 0.22 - 0.25 * 1), u + (hairs - 0.5) * L * 0.35)
        start = smooth(-L * 0.5, -L * 0.40, u + (hairs - 0.5) * L * 0.06)
        side = smooth(W * 0.5, W * 0.36, np.abs(v) + (hairs - 0.5) * W * 0.12)
        k = side * start * end * (0.72 + 0.28 * hairs) * strength
        cy, cx = rng.integers(0, N, 2)
        iy, ix = np.ix_((np.arange(-r, r + 1) + cy) % N, (np.arange(-r, r + 1) + cx) % N)
        canvas[iy, ix] += (0.5 + rng.normal(0, spread) - canvas[iy, ix]) * k


def level(x, spread):
    x = (x - x.mean()) / x.std()
    return np.clip(0.5 + spread * x, 0, 1)


tone = np.full((N, N), 0.5)
strokes(tone, 90, 230, 92, 0.30, 0.85, 0.26)
strokes(tone, 260, 130, 46, 0.34, 0.75, 0.24)
strokes(tone, 700, 64, 20, 0.45, 0.55, 0.22)
tone = level(tone + 0.10 * (fbm(24, 3) - 0.5), 0.17)

hue = np.full((N, N), 0.5)
strokes(hue, 60, 300, 130, 0.5, 0.8, 0.26)
strokes(hue, 160, 150, 60, 0.5, 0.6, 0.22)
hue = level(hue, 0.17)

runs = np.zeros((N, N))
for _ in range(110):
    L, W = rng.uniform(70, 420), rng.uniform(2.5, 8.0) * rng.choice([1, 1, 2.2])
    x0, y0, k = rng.integers(0, N), rng.integers(0, N), rng.uniform(0.3, 1.0)
    h, w = min(int(L), N - 1), int(W * 3 + 3)
    y, x = np.mgrid[0:h, -w:w + 1].astype("f8")
    t = y / L
    wide = W * (0.45 + 0.55 * smooth(0, 0.12, t)) * (1.0 - 0.6 * t)
    sway = 2.5 * np.sin(t * rng.uniform(2, 5) + rng.uniform(0, 6))
    m = np.exp(-((x - sway) / wide) ** 2) * smooth(0, 0.10, t) * (1 - t) ** 1.3 * k
    iy, ix = np.ix_((np.arange(h) + y0) % N, (np.arange(-w, w + 1) + x0) % N)
    runs[iy, ix] = 1 - (1 - runs[iy, ix]) * (1 - m)
runs = np.clip(runs * smooth(0.30, 0.62, fbm(5, 9, 3) + 0.25 * (noise(48, 11, (1, 1)) - 0.5)) * 1.15, 0, 1)

# breaks: Voronoi plates, each at its own height, their borders bent by noise
wy, wx = (fbm(6, 31) - 0.5) * 60, (fbm(6, 53) - 0.5) * 60
gy, gx = np.mgrid[0:N, 0:N].astype("f8")
gy, gx = gy + wy + 5 * (noise(40, 61) - 0.5), gx + wx + 5 * (noise(40, 67) - 0.5)
C = 11
seedy, seedx, plate = rng.random((C, C)), rng.random((C, C)), rng.random((C, C))
best, second, val = np.full((N, N), 9e9), np.full((N, N), 9e9), np.zeros((N, N))
for dj in range(-2, 3):
    for di in range(-2, 3):
        cj, ci = np.floor(gy / N * C).astype(int) + dj, np.floor(gx / N * C).astype(int) + di
        py, px = cj + seedy[cj % C, ci % C], ci + seedx[cj % C, ci % C]
        d = np.maximum(np.abs(gy / N * C - py), np.abs(gx / N * C - px)) * 0.5 + 0.5 * np.hypot(gy / N * C - py, gx / N * C - px)
        nearer = d < best
        second = np.where(nearer, best, np.minimum(second, d))
        val = np.where(nearer, plate[cj % C, ci % C], val)
        best = np.minimum(best, d)
broad = fbm(3, 71, 3)
breaks = 0.42 * val + 0.75 * broad + 0.10 * smooth(0.0, 0.3, second - best) + 0.06 * noise(64, 73)
order = np.argsort(np.argsort(breaks.ravel())).reshape(N, N) / (N * N - 1)      # an even ramp: threshold = covered share


def settle(h, least):
    """Take every peak of fewer than `least` pixels down to its surroundings, whatever the threshold."""
    h = h.copy()
    for level_ in np.arange(0.40, 1.0, 1 / 256):
        parts, n = ndimage.label(np.tile(h > level_, (2, 2)))      # twice each way: whole across the tile's edge
        size = np.bincount(parts.ravel())[parts].reshape(2, N, 2, N).max((0, 2))
        h = np.where((h > level_) & (size < least), level_, h)
    return h


soft = 1 - settle(1 - settle(order, 420), 160)
for _ in range(2):
    soft = (soft + np.roll(soft, 1, 0) + np.roll(soft, -1, 0) + np.roll(soft, 1, 1) + np.roll(soft, -1, 1)) / 5

img = np.stack([tone, hue, runs, soft], -1)
Image.fromarray(np.round(img * 255).astype("u1"), "RGBA").save(OUT, optimize=True)
print(OUT.name, OUT.stat().st_size // 1024, "KB", [round(float(img[..., c].mean()), 3) for c in range(4)])
