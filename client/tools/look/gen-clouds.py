#!/usr/bin/env python3
"""gen-clouds.py [billow] [plan] [banks] [--out=render/tex] [--view=<folder>]   the cloud textures (docs/systems/sky.md)

All original, from a fixed seed; needs numpy and Pillow. Runs in about a minute.
 cloud_billow.png  the cauliflower: three octaves of round lobes, each as high as it is wide (a point's height over its
                   nearest lobe centre), in a tile that repeats on every axis, 96^3. R = height, GBA = its gradient, so one
                   read gives the surface and the way it faces. The slices of every mip level lie in rows
                   (systems/sky/sky.gd make_billow).
 cloud_plan.png    where the clouds stand, seen from above, a tile of 12 km: masses about 5 km apart, each a massif of
                   towers with smaller ones on their shoulders, and flocks of small puffs between. RG = height field (16 bit
                   over two channels, still linear to filter), BA = its gradient. A threshold opens the sky: what stands
                   over it is cloud, the higher the taller; its levels are laid out so that a threshold covers a known
                   share of the sky (COVER).
 cloud_near.png    the same tile, coarse: RGB = the tallest of the plan within 120, 360 and 1000 m of a point (and the lobes'
                   own reach). A ray that finds nothing tall enough there jumps that far.
 cloud_banks.png   a plan like it, once round the world: the giants on the horizon, laid out by hand (GIANTS) in front of a
                   ring of low banks. Drawn 1 : BANK_SCALE.
"""
import sys
import numpy as np
from PIL import Image

SEED = 20261223
BILLOW_N = 96
BILLOW_CELLS = (5, 11, 24)         # lobes per tile edge: 148, 67 and 31 m at the shader's 740 m a tile
BILLOW_AMP = (0.54, 0.30, 0.16)
WELL = 0.42                        # the depth of the deepest crease (a lobe's crest is 1)
GRAD = 24.0                        # the stored gradient spans -GRAD .. GRAD per tile (cloud_density.gdshaderinc BILLOW_GRAD)
PLAN_N = 768
PLAN_M = 12000.0                   # tile, m (CLOUD_TILE)
PLAN_TOP = 1.25                    # the height field's full scale
PLAN_GRAD = 0.005                  # its stored gradient's full scale, per m
CLEAR = 0.62                       # the threshold of a fair day, which the masses are laid out for
NEAR_N = 256
NEAR_M = (120.0, 360.0, 1000.0)    # how far a ray may jump (cloud_trace.gdshaderinc CLOUD_JUMP)
LOBE_M = 62.0                      # how far a lobe stands out of the smooth body at most (cloud_density cloud_ruffle)
DEPTH_M = 700.0 * 0.93             # the tallest smooth crown over the foot (systems/sky CLEAR_CLOUD_DEPTH, cloud_density CROWN)
FULL = 0.52                        # how far over the threshold the plan stands there (cloud_density cloud_full)


def lobes(n, cells, rng):
    """height over the nearest lobe centre (1 on it), and its gradient per tile; jittered grid, sizes vary. Where no lobe is
    near the height stops at WELL, so no crease is a pit."""
    c = (np.stack(np.meshgrid(*[np.arange(cells)] * 3, indexing="ij"), -1) + 0.14 + 0.72 * rng.random((cells,) * 3 + (3,))) / cells
    size = 0.92 * np.exp(rng.normal(0.0, 0.20, (cells,) * 3)).clip(0.7, 1.35) / cells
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
    h = 1.0 - best
    k = 1.0 / (1.0 + np.exp(-(h - WELL) / 0.07))
    return WELL + 0.07 * np.logaddexp(0.0, (h - WELL) / 0.07), grad * k[..., None]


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


# share of the sky covered at a threshold (systems/sky _cloud_field: .70 - .52 cover, + .07 on a clear day); under .55 the
# rolling floor closes the deck by these shares
COVER = [(0.20, 1.0), (0.27, 0.99), (0.34, 0.90), (0.41, 0.64), (0.475, 0.34), (0.55, 0.08), (0.585, 0.015), (0.61, 0.0)]


def wrap(d, tile=PLAN_M):
    return d - np.round(d / tile) * tile


def noise(rng, n, wave, fall=1.0):
    """smooth tiling noise, standard deviation 1; wave = its shortest wave in m"""
    q = np.hypot(*np.meshgrid(np.fft.fftfreq(n) * n, np.fft.fftfreq(n) * n))
    k = PLAN_M / wave
    a = np.fft.ifft2(np.fft.fft2(rng.normal(size=(n, n))) * np.where(q > 0, np.exp(-(q / k) ** 2) / np.maximum(q, 2.0) ** fall, 0)).real
    return a / a.std()


def over(height):
    """how far over the threshold the plan must stand for a crown this high (m): cloud_mass backwards"""
    return FULL * (1.0 - np.sqrt(1.0 - np.minimum(height / DEPTH_M, 0.97)))


def massif(rng, hub, size, parts):
    """One mass: a low broad body that thins out at its ends, and out of it a row of towers with deep notches between them:
    the tallest off the middle, the others stepping down from it, each with smaller ones on its shoulders, and foothills
    round the foot. parts gets (x, z, radius, height, bell), all in m; a bell runs out thin, a dome stands."""
    heading = rng.random() * np.pi
    axis = np.array([np.cos(heading), np.sin(heading)])
    side = np.array([-axis[1], axis[0]])
    half = 1050.0 * size + 150.0
    add = lambda p, r, high, bell=0: parts.append((hub[0] + p[0], hub[1] + p[1], r, high, bell))
    for k in range(5):                                                       # the common body
        along = (k / 4.0 - 0.5) * 1.7
        add(axis * (along * half + rng.normal(0, 60.0)) + side * rng.normal(0, 90.0 * size), (430.0 + 170.0 * rng.random()) * (0.62 + 0.38 * size),
            (170.0 + 90.0 * rng.random()) * (0.6 + 0.4 * size) * (1.0 - 0.35 * abs(along)), 1)
    lead = (0.10 + 0.25 * rng.random()) * rng.choice([-1, 1]) * half         # the tallest, off the middle
    tall = 655.0 * (0.66 + 0.34 * min(size, 1.0))
    row = [(lead, tall)]
    for way in (-1, 1):                                                      # the others step down from it to both ends
        at, high = lead, tall
        while True:
            high *= 0.56 + 0.32 * rng.random()
            at += way * (0.46 * high + 150.0) * (0.95 + 0.35 * rng.random())
            if abs(at) > half or high < 110.0:
                break
            row.append((at, high))
            if rng.random() < 0.3:
                high *= 1.45                                                 # now and then one rises again
    for at, high in row:
        p = axis * at + side * rng.normal(0, 110.0 * size)
        r = (0.33 + 0.09 * rng.random()) * high + 55.0
        add(p, r, high)
        for j in range(rng.integers(5, 9)):                                  # their shoulders, a step or two lower
            a, d = rng.random() * 2.0 * np.pi, r * (0.62 + 0.55 * rng.random())
            add(p + d * np.array([np.cos(a), np.sin(a)]), r * (0.40 + 0.26 * rng.random()), high * (0.34 + 0.48 * rng.random()))
    for k in range(int(14 + 20 * size)):                                     # foothills
        along, d = rng.random() * 2.2 - 1.1, (210.0 + 230.0 * rng.random()) * (0.6 + 0.4 * size) * rng.choice([-1, 1])
        r = 85.0 + 95.0 * rng.random()
        add(axis * along * half + side * d * np.sqrt(max(1.25 - along * along, 0.05)), r, r * (0.55 + 0.65 * rng.random()))


def puff(rng, at, wide, parts):
    """a fair-weather cloud wide m from its middle to its end: broader than high, a few heads on one flat foot"""
    a = rng.random() * np.pi
    axis, side = np.array([np.cos(a), np.sin(a)]), np.array([-np.sin(a), np.cos(a)])
    tall = wide * (0.56 + 0.26 * rng.random())
    parts.append((at[0], at[1], wide * 1.05, tall * 0.50, 1))
    lean = 0.5 * rng.random() - 0.25
    count = rng.integers(4, 7)
    for j in range(count):
        along = (j + 0.5 + 0.5 * (rng.random() - 0.5)) / count * 2.0 - 1.0
        p = at + axis * along * wide * 0.72 + side * rng.normal(0, 0.16 * wide)
        r = wide * (0.30 + 0.16 * rng.random())
        parts.append((p[0], p[1], r, tall * (1.05 - 0.75 * abs(along - lean) ** 1.4) * (0.75 + 0.35 * rng.random()), 0))


def union(parts, X, Z, tile, kk=0.013):
    """the height field of all the domes (rounded paraboloids) and bells, joined smoothly, over nothing"""
    acc = np.zeros(X.shape)
    for x, z, r, high, bell in parts:
        top = over(high) + 0.02
        r2 = (wrap(X - x, tile) ** 2 + wrap(Z - z, tile) ** 2) / (r * r)
        lift = np.where(r2 < 1.0, (1.0 - np.minimum(r2, 1.0)) ** 2, 5.0 * (1.0 - r2)) if bell else 1.0 - r2 * (0.55 + 0.45 * np.minimum(r2, 4.0))
        acc += np.exp(np.clip((top * lift - 0.02) / kk, -60.0, 60.0)) - np.exp(-60.0)
    return CLEAR + np.clip(kk * np.log(acc + 1e-26), -0.6, None)


def encode(f, tile, name, scale=PLAN_GRAD):
    """a height field and its gradient into four bytes a texel"""
    step = tile / len(f)
    gx = (np.roll(f, -1, 1) - np.roll(f, 1, 1)) / (2 * step)
    gz = (np.roll(f, -1, 0) - np.roll(f, 1, 0)) / (2 * step)
    v = np.floor(np.clip(f / PLAN_TOP, 0, 1) * 65535 + 0.5)
    hi = np.floor(v / 256.0)
    enc = lambda g: np.clip(g / (2 * scale) + 0.5, 0, 1) * 255 + 0.5
    Image.fromarray(np.stack([hi, v - hi * 256.0, enc(gx), enc(gz)], -1).astype(np.uint8), "RGBA").save(name, optimize=True)
    return np.hypot(gx, gz)


def plan(out, view):
    rng = np.random.default_rng(SEED + 1)
    n = PLAN_N
    ax = (np.arange(n) + 0.5) / n * PLAN_M
    X, Z = np.meshgrid(ax, ax)                                               # lines = z, columns = x
    warp = 46.0                                                              # no turret stays a perfect round
    X, Z = X + warp * noise(rng, n, 420.0, 0.6), Z + warp * noise(rng, n, 420.0, 0.6)
    hubs = []                                                                # six masses, no two closer than 4 km
    while len(hubs) < 6:
        p = rng.random(2) * PLAN_M
        if all(np.hypot(*wrap(p - q)) > 4000.0 for q in hubs):
            hubs.append(p)
    parts = []
    for hub, size in zip(hubs, (1.0, 0.62, 1.15, 0.45, 0.85, 0.7)):
        massif(rng, hub, size, parts)
    for k in range(80):                                                      # fair-weather puffs over the open land, one to three together
        at, wide = rng.random(2) * PLAN_M, 170.0 + 210.0 * rng.random() ** 1.8
        if min(np.hypot(*wrap(at - q)) for q in hubs) < 1500.0:
            continue
        for j in range(rng.integers(1, 4)):
            puff(rng, at, wide, parts)
            a = rng.random() * 2.0 * np.pi
            at, wide = at + (1.5 * wide + 130.0) * np.array([np.cos(a), np.sin(a)]), max(wide * (0.55 + 0.4 * rng.random()), 150.0)
    f = union(parts, X, Z, PLAN_M)
    # a rolling floor, so a grey sky closes in lumps
    fl = noise(rng, n, 600.0, 0.7)
    share = np.array([c for _, c in COVER][::-1])
    level = np.array([t for t, _ in COVER][::-1])
    fl = np.interp(fl, np.sort(fl.ravel()), np.interp(1.0 - (np.arange(n * n) + 0.5) / (n * n), share, level))
    q = np.hypot(*np.meshgrid(np.fft.fftfreq(n) * n, np.fft.fftfreq(n) * n))
    f = np.fft.ifft2(np.fft.fft2(0.03 * np.logaddexp(f / 0.03, fl / 0.03)) * np.exp(-(q / 170.0) ** 2)).real
    slope = encode(f, PLAN_M, out + "/cloud_plan.png")
    print("plan: %d parts, top %.2f, gradient p99 %.5f p99.9 %.5f max %.5f / m; covered " % (len(parts), f.max(), *np.percentile(slope, (99, 99.9, 100)))
          + " ".join("%.2f:%.2f" % (t, (f > t).mean()) for t in (0.34, 0.41, 0.475, 0.55, 0.6, 0.64, 0.68, 0.72, 0.8, 0.9)))
    near = []
    for reach in NEAR_M:                                                     # the tallest within a round of that reach
        k = int(np.ceil((reach + LOBE_M + PLAN_M / NEAR_N) / (PLAN_M / n)))
        top = f.copy()
        for dz in range(-k, k + 1):
            w = int(np.sqrt(k * k - dz * dz))
            row = np.roll(f, dz, 0)
            run, best = 1, row                                               # the tallest of 2 w + 1 along the line, by doubling
            while run * 2 <= 2 * w + 1:
                best = np.maximum(best, np.roll(best, -run, 1))
                run *= 2
            best = np.maximum(np.roll(best, w, 1), np.roll(best, run - 1 - w, 1))
            top = np.maximum(top, best)
        per = n // NEAR_N
        near.append(np.ceil(np.clip(top.reshape(NEAR_N, per, NEAR_N, per).max((1, 3)) / PLAN_TOP, 0, 1) * 255.0))
    Image.fromarray(np.stack(near, -1).astype(np.uint8), "RGB").save(out + "/cloud_near.png", optimize=True)
    if view:
        Image.fromarray((np.clip((f - 0.55) / 0.55, 0, 1) * 255).astype(np.uint8)).save(view + "/plan.png")


# The giants round the horizon: compass (degrees from east through south), how far off, height of the tallest, towers, how
# wide the row spreads (degrees). Their gaps are the clean sky a view needs as much as the clouds.
BANK_N = 768
BANK_M = 9000.0                    # tile, in the banks' own metres (cloud_banks.gdshader)
BANK_SCALE = 4.5                   # one of them is this many of the world's
BANK_GRAD = 0.012
GIANTS = [(8, 9400, 1650, 3, 15), (50, 10800, 1200, 3, 16), (80, 9000, 2550, 3, 15), (120, 11000, 1350, 3, 14), (155, 9200, 1950, 3, 14),
          (196, 9600, 2850, 4, 18), (236, 11200, 1100, 4, 20), (264, 9200, 2250, 3, 14), (300, 10600, 1400, 3, 15), (332, 9400, 2600, 4, 17)]


def banks(out, view):
    rng = np.random.default_rng(SEED + 22)
    n = BANK_N
    ax = ((np.arange(n) + 0.5) / n - 0.5) * BANK_M
    X, Z = np.meshgrid(ax, ax)
    X, Z = X + 34.0 * noise(rng, n, 420.0, 0.6), Z + 34.0 * noise(rng, n, 420.0, 0.6)
    parts = []
    add = lambda az, r, wide, high: parts.append((r * np.cos(np.radians(az)), r * np.sin(np.radians(az)), wide, high, 0))
    for az, far, tall, count, spread in GIANTS:
        far, tall = far / BANK_SCALE, tall / BANK_SCALE
        lead = rng.integers(0, count)
        for k in range(count):
            at = az + ((k + 0.5) / count - 0.5) * spread + rng.normal(0, 0.8)
            high = tall * (1.0 if k == lead else 0.42 + 0.36 * rng.random())
            r, wide = far + rng.normal(0, 90.0), (0.34 + 0.12 * rng.random()) * high + 45.0
            add(at, r, wide, high)
            for j in range(rng.integers(5, 9)):                              # shoulders
                a, d = rng.random() * 2.0 * np.pi, wide * (0.55 + 0.65 * rng.random())
                add(at + np.degrees(d * np.cos(a) / r), r + d * np.sin(a), wide * (0.40 + 0.28 * rng.random()), high * (0.42 + 0.48 * rng.random()))
        for end in (-1, 1):                                                  # the row steps down at both ends
            at, step = az + end * spread * 0.5, 1.0
            for j in range(3):
                step *= 0.45 + 0.25 * rng.random()
                high = max(tall * step, 60.0)
                at += end * np.degrees((0.30 * high + 40.0) / far)
                add(at, far + rng.normal(0, 60.0), 0.40 * high + 45.0, high)
        for j in range(int(spread * 1.1)):                                   # foothills
            h = 50.0 + 110.0 * rng.random()
            add(az + (rng.random() - 0.5) * (spread + 9.0), far + rng.normal(0, 130.0), h * (0.9 + 0.5 * rng.random()), h)
    for az in np.arange(0.0, 360.0, 1.5):                                    # the low banks behind them
        if np.sin(np.radians(az * 5.0 + 40.0)) + 0.7 * np.sin(np.radians(az * 11.0)) > -0.35:
            h = 40.0 + 95.0 * rng.random() ** 1.4
            add(az + rng.normal(0, 0.8), 3350.0 + rng.normal(0, 130.0), h * (1.1 + 0.7 * rng.random()), h)
    f = union(parts, X, Z, BANK_M)
    slope = encode(f, BANK_M, out + "/cloud_banks.png", BANK_GRAD)
    print("banks: %d parts, top %.2f, gradient p99.9 %.5f" % (len(parts), f.max(), np.percentile(slope, 99.9)))
    if view:
        Image.fromarray((np.clip((f - 0.55) / 0.55, 0, 1) * 255).astype(np.uint8)).save(view + "/banks.png")


if __name__ == "__main__":
    opt = {a.split("=")[0]: a.split("=")[1] for a in sys.argv[1:] if a.startswith("--")}
    names = [a for a in sys.argv[1:] if not a.startswith("--")] or ["billow", "plan", "banks"]
    for name in names:
        {"billow": billow, "plan": plan, "banks": banks}[name](opt.get("--out", "render/tex"), opt.get("--view"))
