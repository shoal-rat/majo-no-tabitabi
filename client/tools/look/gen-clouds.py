#!/usr/bin/env python3
"""gen-clouds.py [billow] [plan] [--out=render/tex] [--view=<folder>]   the cloud textures (docs/systems/sky.md, "Clouds")

All original, from a fixed seed; needs numpy. Runs in under a minute.
 cloud_billow.png  the cauliflower: three octaves of round lobes (each point's height over its nearest lobe centre, in
                   a tile that repeats on every axis), 96^3, R = height, GBA = its gradient, so one read gives the
                   surface and the way it faces. The slices of every mip level lie in rows (systems/sky make_volume).
 cloud_plan.png    where the clouds stand, seen from above: clusters of turrets about 5 km apart, small puffs between,
                   a tile of 12 km. RG = height field (16 bit over two channels, still linear to filter), BA = its
                   gradient. Its levels are laid out so that a threshold opens a known share of the sky (COVER).
"""
import sys
import numpy as np
from PIL import Image

SEED = 20261223
BILLOW_N = 96
BILLOW_CELLS = (4, 9, 20)          # lobes per tile edge
BILLOW_AMP = (0.60, 0.28, 0.12)    # as high as they are wide
PLAN_N = 512
PLAN_M = 12000.0                   # tile (m); render/look.gdshaderinc MV_CLOUD_TILE


def lobes(n, cells, rng):
    """height 0..1 over the nearest lobe centre, and its gradient per tile; jittered grid, sizes vary"""
    c = (np.stack(np.meshgrid(*[np.arange(cells)] * 3, indexing="ij"), -1) + 0.12 + 0.76 * rng.random((cells,) * 3 + (3,))) / cells
    size = (0.80 + 0.42 * rng.random((cells,) * 3)) / cells
    g = (np.arange(n) + 0.5) / n
    p = np.stack(np.meshgrid(g, g, g, indexing="ij"), -1).astype(np.float32)
    ip = np.floor(p * cells).astype(int)
    best = np.full((n,) * 3, 9.0, np.float32)
    grad = np.zeros((n, n, n, 3), np.float32)
    for o in np.ndindex(5, 5, 5):
        q = ip + np.array(o) - 2
        w = np.mod(q, cells)
        d = p - (c[w[..., 0], w[..., 1], w[..., 2]] + (q - w) / cells).astype(np.float32)
        s = size[w[..., 0], w[..., 1], w[..., 2]].astype(np.float32)
        r2 = (d * d).sum(-1) / (s * s)
        near = r2 < best
        best = np.where(near, r2, best)
        grad = np.where(near[..., None], -2.0 * d / (s * s)[..., None], grad)
    return 1.0 - np.minimum(best, 1.6), grad


def billow(out, view):
    rng = np.random.default_rng(SEED)
    h = 0.0
    g = 0.0
    for cells, amp in zip(BILLOW_CELLS, BILLOW_AMP):
        a, b = lobes(BILLOW_N, cells, rng)
        h, g = h + amp * a, g + amp * b
    lo, hi = np.percentile(h, 0.05), np.percentile(h, 99.95)
    h, g = (h - lo) / (hi - lo), g / (hi - lo)
    print("billow: mean %.3f std %.3f, gradient p99 %.1f per tile" % (h.mean(), h.std(), np.percentile(np.abs(g), 99)))
    v = np.concatenate([h[..., None], g / (2.0 * GRAD) + 0.5], -1)          # x, y, z, rgba
    rows = []
    n = BILLOW_N
    while True:
        s = np.clip(v, 0, 1)
        per = 1152 // n
        for z0 in range(0, n, per):
            row = np.zeros((n, 1152, 4))
            for k, z in enumerate(range(z0, min(n, z0 + per))):
                row[:, k * n:(k + 1) * n] = s[:, :, z].transpose(1, 0, 2)    # columns = x, lines = y, slices = z
            rows.append(row)
        if n == 1:
            break
        if n % 2:                                                            # 3 -> 1
            v = v.mean((0, 1, 2), keepdims=True)
            n = 1
        else:
            v = v.reshape(n // 2, 2, n // 2, 2, n // 2, 2, 4).mean((1, 3, 5))
            n //= 2
    img = np.concatenate(rows, 0)
    Image.fromarray((img * 255 + 0.5).astype(np.uint8), "RGBA").save(out + "/cloud_billow.png", optimize=True)
    if view:
        Image.fromarray((np.clip(np.concatenate([h[:, :, 20], h[:, :, 50], h[:, 30, :]], 1), 0, 1) * 255).astype(np.uint8)).resize((1152, 384), 1).save(view + "/billow.png")


GRAD = 24.0      # the stored gradient spans -GRAD .. GRAD per tile (render: MV_BILLOW_GRAD)

# share of the sky covered at a threshold (systems/sky _cloud_field: .75 - .55 cover, + .07 on a clear day); under .55 the
# rolling floor closes the deck by these shares
COVER = [(0.20, 1.0), (0.27, 0.99), (0.34, 0.90), (0.41, 0.64), (0.475, 0.34), (0.55, 0.12), (0.60, 0.02), (0.66, 0.0)]


def wrap(d):
    return d - np.round(d / PLAN_M) * PLAN_M


def plan(out, view):
    rng = np.random.default_rng(SEED + 1)
    n = PLAN_N
    ax = (np.arange(n) + 0.5) / n * PLAN_M
    X, Z = np.meshgrid(ax, ax)                                               # lines = z, columns = x
    # Every turret is the same paraboloid, only more or less of it rises over the threshold: a small cloud is a low one.
    # The masses: six, no two closer than 4 km; each a wandering row of turrets, tallest near its middle.
    hubs = []
    while len(hubs) < 6:
        p = rng.random(2) * PLAN_M
        if all(np.hypot(*wrap(p - q)) > 4000.0 for q in hubs):
            hubs.append(p)
    parts = []                                                               # x, z, radius, peak
    for i, hub in enumerate(hubs):
        size = [1.0, 0.62, 1.15, 0.45, 0.85, 0.7][i]
        heading = rng.random() * np.pi
        axis = np.array([np.cos(heading), np.sin(heading)])
        side = np.array([-axis[1], axis[0]])
        count = int(4 + 6 * size)
        crown = rng.random() * 0.7 - 0.35                                    # where along the row the tallest stands
        for k in range(count):
            along = (k / max(count - 1, 1) - 0.5) * 2.0
            off = axis * (along * 1150.0 * size + rng.normal(0, 90.0)) + side * rng.normal(0, 260.0 * size)
            peak = 1.13 * (0.75 + 0.25 * size) - 0.30 * abs(along - crown) - 0.13 * rng.random()
            parts.append((hub[0] + off[0], hub[1] + off[1], TURRET * (0.85 + 0.5 * rng.random()), peak))
        for k in range(3):                                                   # the common body they rise from
            off = axis * ((k - 1) * 720.0 * size + rng.normal(0, 120.0)) + side * rng.normal(0, 150.0)
            parts.append((hub[0] + off[0], hub[1] + off[1], 1250.0 * (0.6 + 0.4 * size), 0.73 + 0.05 * rng.random()))
        for k in range(int(8 + 9 * size)):                                   # shoulders round its foot
            along, d = rng.random() * 2.4 - 1.2, (330.0 + 480.0 * rng.random()) * (1 if rng.random() < 0.5 else -1)
            off = axis * along * 1150.0 * size + side * d
            parts.append((hub[0] + off[0], hub[1] + off[1], TURRET * (0.7 + 0.4 * rng.random()), 0.70 + 0.13 * rng.random()))
    for k in range(120):                                                     # fair-weather puffs over the open land between
        at = rng.random(2) * PLAN_M
        for j in range(rng.integers(1, 4)):
            parts.append((at[0] + rng.normal(0, 130.0), at[1] + rng.normal(0, 130.0), TURRET * (0.7 + 0.5 * rng.random()), 0.56 + 0.21 * rng.random() ** 1.3))
    kk = 0.03                                                                # how softly neighbours grow together
    acc = np.zeros((n, n))
    for x, z, r, peak in parts:
        acc += np.exp((peak - 0.42 * (wrap(X - x) ** 2 + wrap(Z - z) ** 2) / (r * r)) / kk)
    f = kk * np.log(acc + 1e-300)
    # a rolling floor, so a grey sky closes in lumps
    fx, fz = np.meshgrid(np.fft.fftfreq(n) * n, np.fft.fftfreq(n) * n)
    q = np.hypot(fx, fz)
    spec = np.where(q > 0, np.exp(-(q / 20.0) ** 2) / np.maximum(q, 2.0) ** 0.7, 0)
    fl = np.fft.ifft2(np.fft.fft2(rng.normal(size=(n, n))) * spec).real
    share = np.array([c for _, c in COVER][::-1])
    level = np.array([t for t, _ in COVER][::-1])
    fl = np.interp(fl, np.sort(fl.ravel()), np.interp(1.0 - (np.arange(n * n) + 0.5) / (n * n), share, level))
    f = np.fft.ifft2(np.fft.fft2(kk * np.logaddexp(f / kk, fl / kk)) * np.exp(-(q / 110.0) ** 2)).real
    fr = np.clip(f / PLAN_TOP, 0, 1)
    gx = (np.roll(f, -1, 1) - np.roll(f, 1, 1)) / (2 * PLAN_M / n)
    gz = (np.roll(f, -1, 0) - np.roll(f, 1, 0)) / (2 * PLAN_M / n)
    print("plan: top %.2f, gradient p99.9 %.5f / m; covered " % (f.max(), np.percentile(np.hypot(gx, gz), 99.9))
          + " ".join("%.2f:%.2f" % (t, (f > t).mean()) for t in (0.34, 0.41, 0.475, 0.55, 0.6, 0.64, 0.68, 0.72, 0.8, 0.9)))
    v = np.floor(fr * 65535 + 0.5)
    hi = np.floor(v / 256.0)
    lo = v - hi * 256.0
    enc = lambda g: np.clip(g / (2 * PLAN_GRAD) + 0.5, 0, 1) * 255 + 0.5
    Image.fromarray(np.stack([hi, lo, enc(gx), enc(gz)], -1).astype(np.uint8), "RGBA").save(out + "/cloud_plan.png", optimize=True)
    if view:
        Image.fromarray((fr * 255).astype(np.uint8)).save(view + "/plan.png")
        Image.fromarray(((f > 0.68) * 120 + (f > 0.475) * 70 + (f > 0.8) * 65).astype(np.uint8)).save(view + "/plan_t.png")


TURRET = 385.0      # m: a turret's radius where it stands .42 over the threshold
PLAN_TOP = 1.25     # the height field's full scale (render: MV_PLAN_TOP)
PLAN_GRAD = 0.004   # per metre (render: MV_PLAN_GRAD)

if __name__ == "__main__":
    opt = {a.split("=")[0]: a.split("=")[1] for a in sys.argv[1:] if a.startswith("--")}
    names = [a for a in sys.argv[1:] if not a.startswith("--")] or ["billow", "plan"]
    for name in names:
        {"billow": billow, "plan": plan}[name](opt.get("--out", "render/tex"), opt.get("--view"))
