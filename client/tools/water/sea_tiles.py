#!/usr/bin/env python3
"""Bakes systems/water/sea_tiles.png, the water's two tileable maps side by side (imported as a two-layer array).
   layer 0  RG  slopes of a wind sea drawn from a directional spectrum, crests pinched by the waves' own drift
                (0.5 = level, 0.5 +- 0.5 = +- SLOPE_MAX standard deviations; waves run along +u)
            B   its height (0..1, mean 0.5)
            A   sunlight gathered by a rippled surface on the ground below it (caustics; mean MEAN_LIGHT)
   layer 1  R   foam lace: 1 on the bubbles' walls, 0 in the open water of a cell (threshold 1 - cover gives the foam)
            G   the same, finer: froth
            B   soft patches, for breaking up lines
            A   threads: the lace drawn out along +v (foam carried by a current)
   Run: python3 tools/water/sea_tiles.py  (numpy, scipy, pillow)"""
import os
import numpy as np
from PIL import Image
from scipy import ndimage as nd
from scipy.spatial import cKDTree

N = 512
SLOPE_MAX = 3.0
MEAN_LIGHT = 0.30
HERE = os.path.dirname(os.path.abspath(__file__))
OUT = os.path.join(HERE, "../../systems/water/sea_tiles.png")
rng = np.random.default_rng(20261223)
fx = np.fft.fftfreq(N) * N
KX, KY = np.meshgrid(fx, fx)
K = np.hypot(KX, KY)
K0 = np.where(K > 0, K, 1)


def field(lo, hi, power, spread=0.0, seed=0):
    """Periodic gaussian field: waves of lo..hi cycles a tile, amplitude K^-power, cos^spread about +u (the
    higher, the longer the crests); unit variance."""
    g = np.random.default_rng(seed)
    w = np.fft.fft2(g.standard_normal((N, N)))
    a = K0 ** -power * np.exp(-((lo / K0) ** 4)) * np.exp(-((K / hi) ** 2)) * (K > 0)
    if spread:
        a = a * np.abs(KX / K0) ** spread
    f = np.fft.ifft2(w * a)
    f = f.real
    return (f - f.mean()) / f.std()


def grad(f):
    F = np.fft.fft2(f)
    return np.fft.ifft2(2j * np.pi * KX * F).real, np.fft.ifft2(2j * np.pi * KY * F).real


def at(f, u, v):
    return nd.map_coordinates(f, [v % N, u % N], order=3, mode="grid-wrap")


# ---- layer 0: the wind sea
h = 0.86 * field(5.6, 13, 1.6, 1.8, 1) + 0.26 * field(13, 28, 1.5, 0.9, 2) + 0.030 * field(30, 64, 1.2, 0.3, 3)
F = np.fft.fft2(h)
dx, dy = np.fft.ifft2(1j * KX / K0 * F).real, np.fft.ifft2(1j * KY / K0 * F).real
jj, ii = np.mgrid[0:N, 0:N].astype(float)
# choppy: water drifts toward the crests, so they pinch and the troughs widen
chop = 0.72 / max(np.abs(np.gradient(dx, axis=1)).max(), np.abs(np.gradient(dy, axis=0)).max())
u, v = ii.copy(), jj.copy()
for _ in range(24):
    u, v = ii + chop * at(dx, u, v), jj + chop * at(dy, u, v)
hs = at(h, u, v)
hs = nd.gaussian_filter(hs, 0.6, mode="wrap")
gx, gy = grad(hs)
s = np.sqrt((gx ** 2 + gy ** 2).mean() / 2)
gx, gy = gx / s, gy / s
print("slope skew", float((gx ** 3).mean()), "peak", float(np.abs(gx).max()))
hs = np.clip(0.5 + (hs - hs.mean()) / hs.std() / 6.5, 0, 1)

# ---- caustics: rays of a level sun bent by a smooth rippled surface, gathered on the ground
r = field(4.4, 6.2, 0.6, 0.0, 11) + 0.10 * field(8, 11, 0.6, 0.0, 12)
M = 4
uu = (np.arange(N * M) + 0.5) / M - 0.5
rx, ry = grad(r)
UU, VV = np.meshgrid(uu, uu)
RX, RY = (nd.map_coordinates(q, [VV, UU], order=1, mode="grid-wrap") for q in (rx, ry))
light = np.zeros((N, N))
for focus, w in ((1.0, 0.72), (1.5, 0.28)):          # two depths of focus: sharp threads and softer folds
    k = focus * 9.5 / np.hypot(rx, ry).std()
    X, Y = (UU + RX * k) % N, (VV + RY * k) % N
    hist, _, _ = np.histogram2d(Y.ravel(), X.ravel(), bins=N, range=[[0, N], [0, N]])
    light += w * hist / (M * M)
light = nd.gaussian_filter(light, 0.9, mode="wrap")
light = light / (1.0 + light * 0.16)                 # the brightest folds saturate softly
light *= MEAN_LIGHT / light.mean()
print("caustic max", float(light.max()), "p99", float(np.percentile(light, 99)))


# ---- layer 1: foam
def cells(n, seed, warp=0.0, relax=2, stretch=1.0):
    """Distance to the nearest wall between n x n / stretch jittered bubbles, in cell sizes (0 on a wall)."""
    g = np.random.default_rng(seed)
    m = max(1, int(round(n / stretch)))
    gx_, gy_ = np.meshgrid(np.arange(n), np.arange(m))
    p = np.stack([(gx_ + 0.5 + g.uniform(-0.46, 0.46, gx_.shape)) / n, (gy_ + 0.5 + g.uniform(-0.46, 0.46, gx_.shape)) / m], -1).reshape(-1, 2)
    X_, Y_ = ii / N, jj / N
    if warp:
        X_ = X_ + warp / n * field(1.5, 3.2, 1.0, 0, seed + 50)
        Y_ = Y_ + warp / m * field(1.5, 3.2, 1.0, 0, seed + 51)
    tile = np.concatenate([p + (a, b) for a in (-1, 0, 1) for b in (-1, 0, 1)])
    asp = np.array([n, m], float)
    t = cKDTree(tile * asp)
    q = np.stack([X_ % 1.0, Y_ % 1.0], -1).reshape(-1, 2) * asp
    d, idx = t.query(q, k=2)
    a, b = t.data[idx[:, 0]], t.data[idx[:, 1]]
    wall = np.einsum("ij,ij->i", (a + b) / 2 - q, b - a) / np.maximum(np.linalg.norm(b - a, axis=1), 1e-6)
    return wall.reshape(N, N)


def lace(n, seed, warp, sizes=0.35):
    w = cells(n, seed, warp)
    # walls thicken in clumps and thin out between them
    clump = field(1.5, 4, 1.3, 0, seed + 90)
    v = 1.0 - np.clip(w / (0.46 * (1.0 + sizes * clump).clip(0.5, 1.7)), 0, 1)
    return np.clip(v, 0, 1)


big, small, tiny = lace(12, 21, 0.24), lace(27, 22, 0.4), lace(60, 23, 0.6)
mixk = np.clip(0.5 + 0.55 * field(1.5, 5, 1.2, 0, 31), 0, 1)
L = np.maximum(big, small * (0.42 + 0.5 * mixk))
L = np.maximum(L, tiny * 0.30 * mixk)
froth = np.clip(np.maximum(small * 0.8, tiny) * 0.75 + 0.25 * np.clip(0.5 + 0.3 * field(20, 90, 0.6, 0, 33), 0, 1), 0, 1)
patch = np.clip(0.5 + 0.21 * (field(2, 7, 1.4, 0, 41) + 0.5 * field(6, 22, 1.2, 0, 42)), 0, 1)
w = cells(20, 61, 0.5, stretch=5.0)
w = nd.gaussian_filter1d(w, 7.0, axis=0, mode="wrap")
thr = 1.0 - np.clip(w / 0.42, 0, 1)
thr *= np.clip(0.62 + 0.34 * field(2, 8, 1.3, 0, 63), 0, 1)
print("means lace %.3f froth %.3f patch %.3f threads %.3f" % (L.mean(), froth.mean(), patch.mean(), thr.mean()))

q = lambda a: np.clip(np.round(a * 255), 0, 255).astype(np.uint8)
a = np.stack([q(0.5 + gx / (2 * SLOPE_MAX)), q(0.5 + gy / (2 * SLOPE_MAX)), q(hs), q(light)], -1)
b = np.stack([q(L), q(froth), q(patch), q(thr)], -1)
Image.fromarray(np.concatenate([a, b], 1), "RGBA").save(OUT, optimize=True)
print("wrote", os.path.relpath(OUT, HERE), os.path.getsize(OUT))
