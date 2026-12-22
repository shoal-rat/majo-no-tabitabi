#!/usr/bin/env python3
"""What hangs over a wall, how far the next wall is and which roof lies above, per half metre of every settlement, for
render/toon.gdshader.

  uv run --with numpy --with scipy --with pillow python tools/world/wall_frames.py        (after every bake)

Writes render/tex/wall_frames.png and data/wall_frames.json (chunk key -> the hash it was made from). The picture is one
atlas; its first 20 rows are the index, three texels a 256 m chunk: corner in the chunk (half metres, from 4 m outside
it), corner in the atlas, size, each two numbers of 12 bits. Channels, all relative to the ground at that spot:
  r  underside of the lowest thing overhead (balcony, awning, jetty, eave), 0.1 m, 255 = open sky
  g  underside of the roof there, 0.1 m, 255 = none within 25.4 m
  b  distance to the nearest house wall, 0 .. 4 m
  a  number of the nearest house, 1 .. 254 (its own lime wash); 0 in the City of Magic, whose houses have their recipes
A wall reads r and g a hand outside its own face: metres below the eave = value - its own height.
The lower half of the picture holds the roofs, same corners: 11 bits eave height (0.2 m from -50 m), 6 bits rise to the
ridge (0.25 m), 7 bits the way the eave runs, or the wall where there is no roof (180 degrees: a hand-built wall's own
normals waver, its pattern must not), a = metres to where a wall or another roof rises over it (0 .. 4 m)."""
import json
import math
from pathlib import Path

import numpy as np
from PIL import Image
from scipy import ndimage, sparse

import glb

ROOT = Path(__file__).resolve().parents[2]
CELL = 0.5
FAR = 4.0
HEAD = 1.9            # lower things are furniture, not cover
WIDE = 1024
HALF = 2560.0
RIM = 24              # metres read round a chunk, so a house on its edge gets the same number from both sides
CITY = 3              # chunk columns of the City of Magic
FLOOR, FH = 3.9, 3.15 # its storeys


def heights():
    t = json.loads((glb.WORLD / "world.json").read_text())["terrain"]
    return np.fromfile(glb.WORLD / t["file"], "<f4").reshape(t["n"], t["n"])


def ground(h, x, z):
    u, v = (np.asarray(x) + HALF) / 2.0, (np.asarray(z) + HALF) / 2.0
    i, j = np.clip(u.astype(int), 0, 2559), np.clip(v.astype(int), 0, 2559)
    f, g = u - i, v - j
    return (h[j, i] * (1 - f) + h[j, i + 1] * f) * (1 - g) + (h[j + 1, i] * (1 - f) + h[j + 1, i + 1] * f) * g


def scatter(t, step):
    """Points no further than step apart on every triangle, and whose they are."""
    side = np.linalg.norm(t - np.roll(t, 1, 1), axis=2).max(1)
    n = np.maximum(np.ceil(side / step).astype(int), 1)
    for k in np.unique(n):
        own = np.nonzero(n == k)[0]
        a = t[own]
        i, j = np.meshgrid(np.arange(k + 1), np.arange(k + 1), indexing="ij")
        m = i + j <= k
        w = np.stack([i[m], j[m], k - i[m] - j[m]], -1) / k
        for part, name in zip(*(np.array_split(v, max(1, len(a) * len(w) // 4_000_000 + 1)) for v in (a, own))):
            yield np.einsum("pw,twc->ptc", w, part).reshape(-1, 3), np.tile(name, len(w))


def roofs_of(top, way, x0, z0, town):
    """Label the roofs of a height map (top surfaces, -999 none): eave, ridge, way of the eave, metres to a rising
    neighbour."""
    n = top.shape[0]
    on = top > -900
    if not on.any():
        return np.zeros((n, n)), np.zeros((n, n)), np.zeros((n, n)), np.full((n, n), 99.0)
    own = np.full((n, n), -1)
    zz, xx = np.meshgrid(z0 + (np.arange(n) + 0.5) * CELL, x0 + (np.arange(n) + 0.5) * CELL, indexing="ij")
    for k, r in enumerate(town):                       # the City of Magic's houses touch: cut them by their own plans
        b = r["b"] or r["a"]
        lean, c, s = (r["j"] if r["b"] else 0.0), math.cos(r["yaw"]), math.sin(r["yaw"])
        dx, dz = xx - r["p"][0], zz - r["p"][1]
        if abs(dx).min() > 1 or abs(dz).min() > 1:
            continue
        y = r["y"] + FLOOR + (r["a"][2] + (r["b"][2] if r["b"] else 0)) * FH
        own[on & (abs(dx * c - dz * s) < b[0] / 2 + 0.6) & (abs(dx * s + dz * c - lean) < b[1] / 2 + 0.7) & (top > y - 1.2)] = k
    at = np.arange(n * n).reshape(n, n)
    a, b = [], []
    for cut in ((np.s_[:, :-1], np.s_[:, 1:]), (np.s_[:-1], np.s_[1:])):
        p, q = cut
        ok = on[p] & on[q] & (abs(top[p] - top[q]) < 1.4) & (own[p] == own[q])
        a.append(at[p][ok])
        b.append(at[q][ok])
    a, b = np.concatenate(a), np.concatenate(b)
    _, lab = sparse.csgraph.connected_components(sparse.coo_matrix((np.ones(len(a)), (a, b)), shape=(n * n, n * n)), directed=False)
    lab = lab.reshape(n, n)
    ids, lab_on = np.unique(lab[on], return_inverse=True)
    eave, ridge = np.full(len(ids), 1e9), np.full(len(ids), -1e9)
    np.minimum.at(eave, lab_on, top[on])
    np.maximum.at(ridge, lab_on, top[on])
    out = np.zeros((n, n), int)
    out[on] = lab_on
    near = ndimage.distance_transform_edt(~on, return_distances=False, return_indices=True)
    out = out[near[0], near[1]]
    # where another roof, or the wall under it, rises from this one: rain gathers there
    rises = np.zeros((n, n), bool)
    for v, u in ((0, 1), (0, -1), (1, 0), (-1, 0), (1, 1), (1, -1), (-1, 1), (-1, -1)):
        there, name = np.roll(top, (v, u), (0, 1)), np.roll(lab, (v, u), (0, 1))
        rises |= on & (there > top + 0.8) & (name != lab)
    damp = ndimage.distance_transform_edt(~rises) * CELL if rises.any() else np.full((n, n), 99.0)
    far = ndimage.distance_transform_edt(~on) * CELL > 1.6
    eave, ridge, way = eave[out], ridge[out], way[near[0], near[1]]
    eave[far], ridge[far], way[far], damp[far] = 0, 0, 0, 99
    return eave, ridge, way, damp


def main():
    h = heights()
    town = json.loads((ROOT / "data/city_houses.json").read_text())["houses"]
    chunks = glb.chunks()
    houses = glb.kinds("plaster", "tile", "thatch")
    walls_of = glb.kinds("plaster", "stone")
    roofs, cover = glb.kinds("tile", "thatch"), glb.kinds("tile", "thatch", "wood", "paint", "cloth", "plaster", "stone")
    cover -= {r["id"] for r in glb.rows("materials.json")["materials"] if (r.get("userData") or {}).get("surface") == "bark"}
    plates, index = [], {}
    rooms = glb.shells()
    lived = {(int((x + HALF) // 256), int((z + HALF) // 256)) for r in rooms for x, z in (r["box"][0][::2], r["box"][1][::2])}
    for key, row in chunks.items():
        if not set(row["mats"]) & houses and (row["i"], row["j"]) not in lived:
            continue
        x0, z0 = row["centre"][0] - 128 - RIM, row["centre"][1] - 128 - RIM
        span = 256 + 2 * RIM
        n = int(span / CELL)
        low, roof, top = np.full((n, n), 99.0), np.full((n, n), 99.0), np.full((n, n), -999.0)
        way, best = np.zeros((n, n)), np.zeros((n, n))
        course, widest = np.zeros((n, n)), np.zeros((n, n))      # the same for walls
        wall = np.zeros((n, n), bool)
        near = [chunks[k] for k in ("%d_%d" % (row["i"] + a, row["j"] + b) for a in (-1, 0, 1) for b in (-1, 0, 1)) if k in chunks]
        near += [r for r in rooms if r["box"][1][0] > x0 and r["box"][0][0] < x0 + span and r["box"][1][2] > z0 and r["box"][0][2] < z0 + span]
        for r in near:
            for s in glb.surfaces(r, cover):
                t = s["pos"][s["idx"]]
                keep = ((t[:, :, 0].max(1) > x0) & (t[:, :, 0].min(1) < x0 + span) & (t[:, :, 2].max(1) > z0) & (t[:, :, 2].min(1) < z0 + span))
                t = t[keep]
                if not len(t):
                    continue
                nrm = np.cross(t[:, 1] - t[:, 0], t[:, 2] - t[:, 0])
                size = np.linalg.norm(nrm, axis=1)
                up = np.abs(nrm[:, 1]) / np.maximum(size, 1e-9)
                flat = (up > 0.15) & (size > 0.004)
                run = np.arctan2(nrm[flat, 0], -nrm[flat, 2]) % math.pi         # along the eave: across the way down
                big = size[flat]
                for p, of in scatter(t[flat], 0.24):
                    g = ground(h, p[:, 0], p[:, 2])
                    i, j = ((p[:, 0] - x0) / CELL).astype(int), ((p[:, 2] - z0) / CELL).astype(int)
                    m = (i >= 0) & (j >= 0) & (i < n) & (j < n) & (p[:, 1] - g > HEAD)
                    np.minimum.at(low, (j[m], i[m]), (p[:, 1] - g)[m])
                    if s["mat"] in roofs:
                        np.minimum.at(roof, (j[m], i[m]), (p[:, 1] - g)[m])
                        np.maximum.at(top, (j[m], i[m]), p[m, 1])
                        order = np.argsort(big[of[m]], kind="stable")          # the largest plate of a cell says how it runs
                        v, u, w = j[m][order], i[m][order], big[of[m]][order]
                        ok = w > best[v, u]
                        way[v[ok], u[ok]] = run[of[m]][order][ok]
                        np.maximum.at(best, (v, u), w)
                if s["mat"] in walls_of:
                    tall = np.ptp(t[:, :, 1], axis=1)
                    big = (up < 0.2) & (size > 1.2) & (tall > 0.7)
                    run, big_ = np.arctan2(-nrm[big, 0], nrm[big, 2]) % math.pi, size[big]
                    for p, of in scatter(t[big], 0.24):
                        i, j = ((p[:, 0] - x0) / CELL).astype(int), ((p[:, 2] - z0) / CELL).astype(int)
                        ok = np.nonzero((i >= 0) & (j >= 0) & (i < n) & (j < n))[0]
                        ok = ok[np.argsort(big_[of[ok]], kind="stable")]
                        v, u, w = j[ok], i[ok], big_[of[ok]]
                        more = w > widest[v, u]
                        course[v[more], u[more]] = run[of[ok]][more]
                        np.maximum.at(widest, (v, u), w)
                        a = p[:, 1] - ground(h, p[:, 0], p[:, 2])
                        m = (a > 0.3) & (a < 2.2)
                        i, j = ((p[m, 0] - x0) / CELL).astype(int), ((p[m, 2] - z0) / CELL).astype(int)
                        ok = (i >= 0) & (j >= 0) & (i < n) & (j < n)
                        wall[j[ok], i[ok]] = True
        number = np.zeros((n, n), "u1")
        if row["i"] >= CITY and (roof < 90).any():
            each, count = ndimage.label(ndimage.binary_opening(roof < 90, iterations=1), np.ones((3, 3)))
            mid = ndimage.center_of_mass(each > 0, each, np.arange(1, count + 1))
            own = np.zeros(count + 1, int)
            for k, (v, u) in enumerate(mid):
                own[k + 1] = 1 + (round((x0 + u * CELL) / 3) * 73 + round((z0 + v * CELL) / 3) * 151) % 254
            at = ndimage.distance_transform_edt(each == 0, return_distances=False, return_indices=True)
            number = own[each[at[0], at[1]]].astype("u1")
        # an eave reaches the cell its wall reads even where the grid cuts it: spread by one cell
        spread = lambda v: np.minimum(v, ndimage.minimum_filter(np.where(v < 90, v, 99.0), 3))
        low, roof = spread(low), spread(roof)
        far = ndimage.distance_transform_edt(~wall) * CELL
        near = ndimage.distance_transform_edt(widest == 0, return_indices=True) if widest.any() else None
        cut = int((RIM - 4) / CELL)
        eave, ridge, way, damp = roofs_of(top, way, x0, z0, town if row["i"] < CITY else [])
        if near is not None:                        # beside a wall without a roof, the wall's way
            bare = (eave == 0) & (near[0] * CELL < 1.6)
            way[bare] = course[near[1][0], near[1][1]][bare]
        low, roof, far, number, eave, ridge, way, damp = (v[cut:-cut, cut:-cut] for v in (low, roof, far, number, eave, ridge, way, damp))
        n = low.shape[0]
        inner = np.zeros((n, n), bool)
        inner[8:n - 8, 8:n - 8] = True
        use = (far < FAR) & inner & ndimage.binary_dilation(roof < 90, iterations=12)
        if not use.any():
            continue
        jj, ii = np.where(use)
        a, b, c, d = max(jj.min() - 1, 0), min(jj.max() + 2, n), max(ii.min() - 1, 0), min(ii.max() + 2, n)
        rgb = np.stack([np.clip(low * 10, 0, 255), np.clip(roof * 10, 0, 255), np.clip(far / FAR, 0, 1) * 255, number], -1)[a:b, c:d]
        rgb[..., :2][np.stack([low, roof], -1)[a:b, c:d] > 25.4] = 255
        e, u = np.clip(np.round((eave + 50) * 5), 0, 2047).astype(int), np.clip(np.round((ridge - eave) * 4), 1, 63).astype(int)
        w = np.round(way / math.pi * 128).astype(int) % 128
        tiles = np.stack([e >> 3, (e & 7) << 5 | u >> 1, (u & 1) << 7 | w, np.round(np.clip(damp / 4, 0, 1) * 255).astype(int)], -1)[a:b, c:d]
        plates.append((key, np.round(rgb).astype("u1"), tiles.astype("u1")))
        index[key] = {"hash": row["hash"], "at": [int(c), int(a)], "ij": [row["i"], row["j"]]}
        print(key, rgb.shape[:2], round(float((low < 90).mean()), 3))
    # shelves, tallest first
    plates.sort(key=lambda p: -p[1].shape[0])
    x, y, shelf = 0, 20, 0
    for key, im, _ in plates:
        hh, ww = im.shape[:2]
        if x + ww > WIDE:
            x, y, shelf = 0, y + shelf, 0
        index[key].update(tex=[x, y], size=[ww, hh])
        x += ww
        shelf = max(shelf, hh)
    tall = y + shelf
    atlas = np.full((2 * tall, WIDE, 4), 255, "u1")
    for key, im, tiles in plates:
        (u, v), (w, hh) = index[key]["tex"], index[key]["size"]
        atlas[v:v + hh, u:u + w] = im
        atlas[tall + v:tall + v + hh, u:u + w] = tiles
        i, j = index[key]["ij"]
        for k, (p, q) in enumerate((index[key]["at"], index[key]["tex"], index[key]["size"])):
            atlas[j, i * 3 + k] = p >> 4, (p & 15) << 4 | q >> 8, q & 255, 255
    Image.fromarray(atlas).save(ROOT / "render/tex/wall_frames.png", optimize=True)
    (ROOT / "data/wall_frames.json").write_text(json.dumps({"note": "written by tools/world/wall_frames.py",
                                                            "chunks": {k: v["hash"] for k, v in sorted(index.items())}}, indent=1) + "\n")
    print(atlas.shape, (ROOT / "render/tex/wall_frames.png").stat().st_size // 1024, "KB")


if __name__ == "__main__":
    main()
