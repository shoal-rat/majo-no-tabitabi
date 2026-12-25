#!/usr/bin/env python3
"""gen-clouds.py [billow] [solid] [plan] [banks] [--out=render/tex] [--view=<folder>]   the cloud textures (docs/systems/sky.md)

All original, from a fixed seed; needs numpy, scipy and Pillow. Runs in about a minute.
 cloud_solid.png   the clouds, a tile of 12 km and 720 m high: masses about 5 km apart, each a massif of towers with smaller
                   ones on their shoulders, and flocks of small puffs between. Every tower is a pile of round heads. A volume of
                   384 x 24 x 384, its slices under one another (384 wide, 24 lines each): R = metres to the heads' surface
                   (encode), G = how much of the sky a place sees, B = the size of the heads round there.
 cloud_banks.png   a volume like it, 288 x 24 x 288, once round the world: the giants on the horizon, laid out by hand
                   (GIANTS) in front of a ring of low banks. Drawn 1 : BANK_SCALE.
 cloud_billow.png  the cauliflower on them: round lobes of three sizes (RGB), each as high as it is wide, and soft wisps (A) in a
                   tile that repeats on every axis, 96^3. The slices of every mip level lie in rows (systems/sky/sky.gd
                   make_billow).
 cloud_plan.png    where a grey sky closes, seen from above, the same tile of 12 km: RG = height field (16 bit over two channels,
                   still linear to filter), BA = its gradient. A threshold opens the sky: what stands over it is cloud, the
                   higher the thicker; its levels are laid out so that a threshold covers a known share of the sky (COVER).
"""
import sys
import numpy as np
from PIL import Image
from scipy import ndimage

SEED = 20261223
BILLOW_N = 96
BILLOW_CELLS = (5, 11, 23)         # lobes per tile edge: 148, 67 and 32 m at the shader's 740 m a tile
WELL = 0.25                        # the depth of the deepest crease (a lobe's crest is 1)
PLAN_N = 768
PLAN_M = 12000.0                   # tile, m (CLOUD_TILE)
PLAN_TOP = 1.25                    # the height field's full scale
PLAN_GRAD = 0.005                  # its stored gradient's full scale, per m
CLEAR = 0.62                       # the threshold of a fair day, which the masses are laid out for
DEPTH_M = 700.0 * 0.93             # the tallest crown over the foot (systems/sky CLEAR_CLOUD_DEPTH)
FULL = 0.52                        # how far over the threshold the plan stands there (cloud_density cloud_deck)
SOLID_N = 384
SOLID_NY = 24
SOLID_TOP = 720.0                  # m, the volume's height
SOLID_M = 128.0                    # the scale of its distances: inside up to this far, outside halfway to 0 there
ROUND = 11.0                       # how softly two heads join (m)
NECK = 1.3                         # the largest head whose lobes a neck bears, in depths of that neck


def lobes(n, cells, rng):
    """height over the nearest lobe centre (1 on it); jittered grid, sizes vary. Where no lobe is near the height stops at
    WELL, so no crease is a pit."""
    c = (np.stack(np.meshgrid(*[np.arange(cells)] * 3, indexing="ij"), -1) + 0.14 + 0.72 * rng.random((cells,) * 3 + (3,))) / cells
    size = 0.92 * np.exp(rng.normal(0.0, 0.20, (cells,) * 3)).clip(0.7, 1.35) / cells
    g = (np.arange(n) + 0.5) / n
    p = np.stack(np.meshgrid(g, g, g, indexing="ij"), -1).astype(np.float32)
    ip = np.floor(p * cells).astype(int)
    best = np.full((n,) * 3, 9.0, np.float32)
    for o in np.ndindex(5, 5, 5):
        q = ip + np.array(o) - 2
        w = np.mod(q, cells)
        d = p - (c[w[..., 0], w[..., 1], w[..., 2]] + (q - w) / cells).astype(np.float32)
        s = size[w[..., 0], w[..., 1], w[..., 2]].astype(np.float32)
        best = np.minimum(best, (d * d).sum(-1) / (s * s))
    h = WELL + 0.05 * np.logaddexp(0.0, (1.0 - best - WELL) / 0.05)
    lo, hi = np.percentile(h, 0.1), np.percentile(h, 99.95)
    return np.clip((h - lo) / (hi - lo), 0, 1)


def billow(out, view):
    rng = np.random.default_rng(SEED + 7)
    n = BILLOW_N
    f = [lobes(n, cells, rng) for cells in BILLOW_CELLS]
    q = np.fft.fftfreq(n) * n
    q = np.sqrt(q[:, None, None] ** 2 + q[None, :, None] ** 2 + q[None, None, :] ** 2)
    a = np.fft.ifftn(np.fft.fftn(rng.normal(size=(n,) * 3)) * np.where(q > 0, np.exp(-(q / 20.0) ** 2) / np.maximum(q, 2.0) ** 1.8, 0)).real
    f.append(np.clip(0.5 + 0.2 * a / a.std(), 0, 1))
    v = np.stack(f, -1)                                                      # x, y, z, rgba
    print("billow: means %.3f %.3f %.3f %.3f" % tuple(v.mean((0, 1, 2))))
    if view:
        Image.fromarray((v[:, :, 20, :3] * 255).astype(np.uint8)).resize((768, 768), 1).save(view + "/billow.png")
    rows = []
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
    Image.fromarray((np.concatenate(rows, 0) * 255 + 0.5).astype(np.uint8), "RGBA").save(out + "/cloud_billow.png", optimize=True)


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
    """how far over the threshold the plan must stand for a crown this high (m): cloud_deck backwards"""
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
    for k in range(int(9 + 12 * size)):                                      # foothills, broad and low
        along, d = rng.random() * 2.2 - 1.1, (210.0 + 230.0 * rng.random()) * (0.6 + 0.4 * size) * rng.choice([-1, 1])
        r = 110.0 + 130.0 * rng.random() ** 1.5
        add(axis * along * half + side * d * np.sqrt(max(1.25 - along * along, 0.05)), r, r * (0.45 + 0.45 * rng.random()))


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


def masses(rng):
    """the tile's clouds, seen from above"""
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
    return parts


def warp(rng, n):
    """no turret of the plan stays a perfect round"""
    return 46.0 * noise(rng, n, 420.0, 0.6), 46.0 * noise(rng, n, 420.0, 0.6)


def plan(out, view):
    rng = np.random.default_rng(SEED + 1)
    n = PLAN_N
    ax = (np.arange(n) + 0.5) / n * PLAN_M
    X, Z = np.meshgrid(ax, ax)                                               # lines = z, columns = x
    dx, dz = warp(rng, n)
    f = union(masses(rng), X + dx, Z + dz, PLAN_M)
    # a rolling floor, so a grey sky closes in lumps
    fl = noise(rng, n, 600.0, 0.7)
    share = np.array([c for _, c in COVER][::-1])
    level = np.array([t for t, _ in COVER][::-1])
    fl = np.interp(fl, np.sort(fl.ravel()), np.interp(1.0 - (np.arange(n * n) + 0.5) / (n * n), share, level))
    q = np.hypot(*np.meshgrid(np.fft.fftfreq(n) * n, np.fft.fftfreq(n) * n))
    f = np.fft.ifft2(np.fft.fft2(0.03 * np.logaddexp(f / 0.03, fl / 0.03)) * np.exp(-(q / 170.0) ** 2)).real
    slope = encode(f, PLAN_M, out + "/cloud_plan.png")
    print("plan: top %.2f, gradient p99.9 %.5f / m; covered " % (f.max(), np.percentile(slope, 99.9))
          + " ".join("%.2f:%.2f" % (t, (f > t).mean()) for t in (0.34, 0.41, 0.475, 0.55, 0.6)))
    if view:
        Image.fromarray((np.clip((f - 0.2) / 0.9, 0, 1) * 255).astype(np.uint8)).save(view + "/plan.png")


LEAN = np.array([0.92, 0.39])      # towers lean with the wind


def heads(rng, parts):
    """the plan's parts as round heads: balls (x, y, z, radius), trunks (from, radius, to, radius) and flat domes (x, z, radius,
    height), and the cores (x, y, z) all of them hang on to"""
    balls, trunks, flats, cores = [], [], [], []
    for x, z, r, high, bell in parts:
        if bell:
            flats.append((x, z, r * 0.80, high))
            cores.append((x, 0.0, z))
        elif high > 230.0:                                                   # a tower: a broad trunk and a head on top ..
            r *= 0.86
            lean = LEAN * high * (0.10 + 0.16 * rng.random()) + rng.normal(0, 0.05, 2) * high
            rh = r * (0.62 + 0.10 * rng.random())
            a, b = np.array([x, -0.1 * r, z]), np.array([x + lean[0], max(high - rh, rh * 0.45), z + lean[1]])
            trunks.append((*a, r * 0.98, *b, rh * 0.92))
            cores.append(0.5 * (a + b))
            balls.append((*b, rh))
            n, turn = int(5 + 7 * min(high / 650.0, 1.0)), rng.random() * 6.28
            for j in range(n):                                               # .. heads going round its flanks like a stair, the lower the broader
                t = 0.20 + 0.66 * (j + 0.5 * rng.random()) / n
                c, wide, f = a + (b - a) * t, r * 0.98 + (rh * 0.92 - r * 0.98) * t, turn + 2.4 * j + rng.normal(0, 0.35)
                s, d = wide * (0.62 - 0.16 * t) * (0.80 + 0.40 * rng.random()), wide * (0.72 + 0.14 * rng.random())
                balls.append((c[0] + np.cos(f) * d, c[1] + 0.10 * s, c[2] + np.sin(f) * d, s))
            for j in range(rng.integers(4, 7)):                              # .. and on its crown
                f, e, s, d = rng.random() * 6.28, 0.25 + 0.75 * rng.random(), rh * (0.42 + 0.20 * rng.random()), rh * 0.74
                balls.append((b[0] + np.cos(f) * np.cos(e) * d, b[1] + np.sin(e) * d * 0.92, b[2] + np.sin(f) * np.cos(e) * d, s))
        else:                                                                # a low one: sunk into the foot, two to four beside it
            r *= 0.9
            q = max(min(r, high * 0.95), 40.0)
            balls.append((x, high - q, z, q))
            cores.append((x, high - q, z))
            for j in range(rng.integers(2, 5)):
                f, s, d = rng.random() * 6.28, q * (0.54 + 0.24 * rng.random()), q * 0.62 + 0.1 * r
                balls.append((x + np.cos(f) * d, max(high - q, 0.0) + s * (0.25 * rng.random() - 0.1), z + np.sin(f) * d, s))
    return balls, trunks, flats, cores


def necks(d, at):
    """how deep inside the neck lies that joins a place to the nearest core (at: voxels), m: a grey reconstruction of d"""
    r = np.full(d.shape, -1e4, np.float32)
    r[at] = d[at]
    while True:
        q = np.maximum.reduce([r] + [np.roll(r, k, ax) for ax in (0, 2) for k in (1, -1)])
        q[:, 1:] = np.maximum(q[:, 1:], r[:, :-1])
        q[:, :-1] = np.maximum(q[:, :-1], r[:, 1:])
        q = np.minimum(q, d)
        if np.array_equal(q, r):
            return r
        r = q


def solid(name, tile, nx, balls, trunks, flats, cores, view):
    """a volume of the distance to the heads, the sky a place sees and the heads' size, repeating along x and z"""
    vx, vy = tile / nx, SOLID_TOP / SOLID_NY
    gy, reach = (np.arange(SOLID_NY) + 0.5) * vy, 170.0
    acc = np.zeros((nx, SOLID_NY, nx), np.float32)
    voxel = lambda c: ((c[:, 0] // vx).astype(int) % nx, np.clip(c[:, 1] // vy, 0, SOLID_NY - 1).astype(int), (c[:, 2] // vx).astype(int) % nx)

    def put(into, by, cx, cz, r, depth):                                     # all joined in a round (the logarithm below)
        ii, kk = (np.arange(int(np.floor((c - r - reach) / vx)), int(np.ceil((c + r + reach) / vx)) + 1) for c in (cx, cz))
        X, Z = ((ii + 0.5) * vx).astype(np.float32)[:, None, None], ((kk + 0.5) * vx).astype(np.float32)[None, None, :]
        into[np.ix_(ii % nx, np.arange(SOLID_NY), kk % nx)] += by * np.exp(np.clip(depth(X, gy.astype(np.float32)[None, :, None], Z) / ROUND, -30, 60))

    def lay(into, wide=None):
        """all heads into a volume, each by its weight (1 without)"""
        by = iter(np.ones(len(balls) + len(trunks) + len(flats)) if wide is None else wide)
        for x, y, z, r in balls:
            put(into, next(by), x, z, r, lambda X, Y, Z: r - np.sqrt((X - x) ** 2 + (Y - y) ** 2 + (Z - z) ** 2))
        for x0, y0, z0, r0, x1, y1, z1, r1 in trunks:
            way = np.array([x1 - x0, y1 - y0, z1 - z0])

            def trunk(X, Y, Z):
                t = np.clip(((X - x0) * way[0] + (Y - y0) * way[1] + (Z - z0) * way[2]) / (way ** 2).sum(), 0, 1)
                return r0 + (r1 - r0) * t - np.sqrt((X - x0 - way[0] * t) ** 2 + (Y - y0 - way[1] * t) ** 2 + (Z - z0 - way[2] * t) ** 2)
            put(into, next(by), 0.5 * (x0 + x1), 0.5 * (z0 + z1), max(r0, r1) + 0.5 * np.hypot(way[0], way[2]), trunk)
        for x, z, r, high in flats:
            def dome(X, Y, Z):
                r2 = (X - x) ** 2 + (Z - z) ** 2
                q = np.sqrt(r2 / (r * r) + (Y / high) ** 2) + 1e-6
                return q * (1.0 - q) / (np.sqrt(r2 / r ** 4 + Y * Y / high ** 4) + 1e-9)
            put(into, next(by), x, z, r, dome)
        return into

    lay(acc)
    near = (ROUND * np.log(acc + np.exp(-30.0))).astype(np.float32)
    # the lobes on a head are as large as the head allows, but never so large that they cut the neck it hangs on by: no crumb
    # of cloud comes loose
    neck = ndimage.maximum_filter(necks(near, voxel(np.array(cores))), 3, mode="wrap")
    wide = np.concatenate([np.minimum([b[3] for b in balls], np.maximum(neck[voxel(np.array(balls))], 0.0) * NECK), [t[3] for t in trunks], [0.6 * f[3] for f in flats]])
    size = ndimage.gaussian_filter((lay(np.zeros_like(acc), wide) + 100.0 * np.exp(-29.0)) / (acc + np.exp(-29.0)), 0.6, mode="wrap")
    # farther out the plain distance to the nearest
    pad = int(1300 / vx)
    far = ndimage.distance_transform_edt(~np.pad(near > 0, ((pad, pad), (0, 0), (pad, pad)), mode="wrap"), sampling=(vx, vy, vx))[pad:-pad, :, pad:-pad]
    k = np.clip((near + 130.0) / 60.0, 0, 1)
    d = np.where(near > -70.0, near, k * near + (1 - k) * -np.maximum(far - 0.5 * vx, 70.0))
    # how much of the sky a place sees: soft shade gathered over the dome
    thick = np.clip(0.5 + np.minimum(d, (gy - 16.0)[None, :, None]) / 36.0, 0, 1).astype(np.float32)
    seen, total = np.zeros_like(thick), 0.0
    for up, count in ((80, 4), (55, 8), (32, 10), (12, 12), (-15, 8)):
        for j in range(count):
            a, e = (j + 0.5 * (up % 2)) / count * 2 * np.pi, np.radians(up)
            share = 0.25 + np.sin(e) if up > 0 else 0.10
            tau, t, go = np.zeros_like(thick), 40.0, 40.0
            for step in range(8):
                sx, sy, sz = (int(round(c * t / v)) for c, v in ((np.cos(e) * np.cos(a), vx), (np.sin(e), vy), (np.cos(e) * np.sin(a), vx)))
                q = np.roll(thick, (-sx, -sz), (0, 2))
                none = np.zeros((nx, min(abs(sy), SOLID_NY), nx), np.float32)
                q = np.concatenate([q[:, sy:], none], 1)[:, :SOLID_NY] if sy > 0 else np.concatenate([none, q[:, :SOLID_NY + sy]], 1)[:, :SOLID_NY] if sy < 0 else q
                tau += q * go
                t += go * 0.5
                go *= 1.35
                t += go * 0.5
            seen += share * np.exp(-tau / 95.0)
            total += share
    code = np.where(d >= 0, 0.5 + 0.5 * np.minimum(d / SOLID_M, 1.0), 0.5 * SOLID_M / (SOLID_M - np.minimum(d, 0.0)))
    v = (np.clip(np.stack([code, seen / total, size / 255.0], -1), 0, 1) * 255 + 0.5).astype(np.uint8)
    Image.fromarray(v.transpose(2, 1, 0, 3).reshape(nx * SOLID_NY, nx, 3), "RGB").save(name, optimize=True)          # columns = x, lines = y, slices = z
    skin = np.abs(d) < 25
    print("%s: %d heads, plan cover %.3f, deepest %.0f m, farthest off %.0f m; at the surface: sky p5 %.2f p50 %.2f, head p10 %.0f p50 %.0f p90 %.0f m"
          % (name.split("/")[-1], len(balls), (d > 0).any(1).mean(), d.max(), -d.min(), *np.percentile((seen / total)[skin], (5, 50)), *np.percentile(size[skin], (10, 50, 90))))
    if view:
        high = ((d > 0) * gy[None, :, None]).max(1).T
        Image.fromarray((np.clip(high / SOLID_TOP, 0, 1) * 255).astype(np.uint8)).resize((768, 768)).save(view + "/" + name.split("/")[-1])


def clouds(out, view):
    rng = np.random.default_rng(SEED + 1)
    warp(rng, PLAN_N)                                                        # in step with plan()
    solid(out + "/cloud_solid.png", PLAN_M, SOLID_N, *heads(np.random.default_rng(SEED + 5), masses(rng)), view)


# The giants round the horizon: compass (degrees from east through south), how far off, height of the tallest, towers, how
# wide the row spreads (degrees). Their gaps are the clean sky a view needs as much as the clouds.
BANK_N = 288
BANK_M = 9000.0                    # tile, in the banks' own metres (cloud_banks.gdshader)
BANK_SCALE = 4.5                   # one of them is this many of the world's
GIANTS = [(8, 9400, 1650, 3, 15), (50, 10800, 1200, 3, 16), (80, 9000, 2550, 3, 15), (120, 11000, 1350, 3, 14), (155, 9200, 1950, 3, 14),
          (196, 9600, 2850, 4, 18), (236, 11200, 1100, 4, 20), (264, 9200, 2250, 3, 14), (300, 10600, 1400, 3, 15), (332, 9400, 2600, 4, 17)]


def banks(out, view):
    rng = np.random.default_rng(SEED + 22)
    for k in range(2):
        noise(rng, 768, 420.0, 0.6)                                          # keeps the draw of the layout chosen by eye
    parts = []
    mid = 0.5 * BANK_M                                                       # the island lies in the tile's middle
    add = lambda az, r, wide, high: parts.append((mid + r * np.cos(np.radians(az)), mid + r * np.sin(np.radians(az)), wide, high, 0))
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
    solid(out + "/cloud_banks.png", BANK_M, BANK_N, *heads(np.random.default_rng(SEED + 6), parts), view)


if __name__ == "__main__":
    opt = {a.split("=")[0]: a.split("=")[1] for a in sys.argv[1:] if a.startswith("--")}
    names = [a for a in sys.argv[1:] if not a.startswith("--")] or ["billow", "solid", "plan", "banks"]
    for name in names:
        {"billow": billow, "solid": clouds, "plan": plan, "banks": banks}[name](opt.get("--out", "render/tex"), opt.get("--view"))
