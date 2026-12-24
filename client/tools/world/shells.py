#!/usr/bin/env python3
"""Bakes data/shells/<chunk>.bin: the solid of what the country's landmarks draw and the web's boxes and cylinders leave
   open (rocks of the wind altar, dry walls, fences, haystacks, roofs, ruins, and what the client adds to them: trestles,
   piles, hives). She walked through all of it. Read by systems/world/bake_fixes.gd: 4 bytes with the size, then zlib over
   the corners (float32 x, y, z in world metres, three to a triangle, wound as Godot wants them). <chunk>_more.bin is what the
   client draws from the second quality tier on.
     hard        materials of stone, wood, tile ...; no leaves, no cloth, nothing one sees through
     bare        outside every solid of the chunk (colliders/<chunk>.json with the roofs of data/world_fixes.json)
     in her way  the piece reaches 0.45 m over the land; what begins above her head counts from 2 m2 on (roofs, decks)
   A piece of many triangles that is full (a haystack, a barrel, a pier) becomes its hull. The towns have shells of their own
   (tools/bake/contacts.mjs) and are left out; the flooded chunks draw the same landmarks.
     tools/godot.sh --headless --path . -s res://tools/world/country_faces.gd -- --nosave
     uv run --with numpy==2.5.5 --with scipy==1.18.1 python tools/world/shells.py [--list=<chunk>,...]"""
import json
import sys
import zlib
from pathlib import Path

import numpy as np
from scipy.sparse import coo_matrix
from scipy.sparse.csgraph import connected_components
from scipy.spatial import ConvexHull

import glb

ROOT = Path(__file__).resolve().parents[2]
OUT = ROOT / "data/shells"
FACES = ROOT / ".tmp/shells"                              # from tools/world/country_faces.gd
ALWAYS = {"cragFalls", "quarry", "tor", "beaconKeep", "watchtower"}   # countryside.gd draws these at the lowest quality too
TOWNS = {"0_7", "0_8", "1_7", "1_8", "2_7", "2_8", "5_11", "18_9", "18_10"}
HARD = {"wood", "tile", "stone", "rock", "plaster", "paint", "metal", "thatch", "bark", "earth"}
MATS = glb.rows("materials.json")["materials"]
FIXES = json.loads((ROOT / "data/world_fixes.json").read_text())


def heights():
    """The land as the game has it: the bake with the patch of data/map laid over it (as tools/water/shelf.py reads it)."""
    n = 2561
    h = np.fromfile(ROOT / "assets/world/terrain/height_f32.bin", "<f4").reshape(n, n).copy()
    patch = json.loads((ROOT / "data/map/landforms.json").read_text())["patch"]
    raw = zlib.decompress((ROOT / "data/map/patch.bin").read_bytes())
    t, c = patch["tiles"], patch["cells"]
    d = np.frombuffer(raw, "<i2", t * c * c, t * 4).reshape(t, c, c).astype(np.int32).cumsum(1).cumsum(2)
    for k in range(t):
        i0, j0, unit = raw[k * 4] * c, raw[k * 4 + 1] * c, raw[k * 4 + 2] / 100
        h[j0:j0 + c, i0:i0 + c] += d[k] * unit
    return h


H = heights()


def land(x, z):
    u, v = (np.asarray(x) + 2560) / 2, (np.asarray(z) + 2560) / 2
    i, j = np.clip(u.astype(int), 0, 2559), np.clip(v.astype(int), 0, 2559)
    a, b = u - i, v - j
    return (H[j, i] * (1 - a) + H[j, i + 1] * a) * (1 - b) + (H[j + 1, i] * (1 - a) + H[j + 1, i + 1] * a) * b


def surface(wm):
    m = MATS[wm]
    if m.get("transparent") or m.get("alphaTest") or m.get("name", "").startswith("flora"):
        return None
    return (m.get("userData") or {}).get("surface")


def local(b, p):
    """Points in the frame of a box row [x, y0, y1, z, hx, hz, turn]."""
    x, z = p[..., 0] - b[0], p[..., 2] - b[3]
    c, s = np.cos(b[6]), np.sin(b[6])
    return x * c - z * s, x * s + z * c


def solids(key):
    d = json.loads((glb.WORLD / "colliders" / (key + ".json")).read_text()) if (glb.WORLD / "colliders" / (key + ".json")).exists() else {}
    for r in FIXES["roofs"].get(key, []):
        for b in d.get("boxes", []):
            if abs(b[0] - r["at"][0]) + abs(b[3] - r["at"][1]) < 0.03:
                b[2] = r["top"] if "top" in r else r["ridge"] - r["slope"] * b[5]
                r["box"] = b
    return d


def covered(tri, d, key, grow=0.1):
    y = tri[:, :, 1]
    inside = np.zeros(y.shape, bool)
    for b in d.get("boxes", []) + d.get("plats", []):
        if b[5] < 0:
            flat = (tri[:, :, 0] - b[0]) ** 2 + (tri[:, :, 2] - b[3]) ** 2 <= (b[4] + grow) ** 2
        else:
            u, v = local(b, tri)
            flat = (np.abs(u) <= b[4] + grow) & (np.abs(v) <= b[5] + grow)
        inside |= flat & (y <= b[2] + grow) & (y >= b[1] - grow)
    for c in d.get("cyls", []):
        inside |= ((tri[:, :, 0] - c[0]) ** 2 + (tri[:, :, 2] - c[3]) ** 2 <= (c[4] + grow) ** 2) & (y <= c[2] + grow) & (y >= c[1] - grow)
    out = inside.all(1)
    for r in FIXES["roofs"].get(key, []):                 # the tiles of a roof that has its smooth slopes already
        if "ridge" in r and "box" in r:
            mid = tri.mean(1)
            u, v = local(r["box"], mid)
            plane = r["ridge"] - r["slope"] * np.abs(v)
            out |= (np.abs(u) < r["box"][4] + r["over"][0] + 0.2) & (np.abs(v) < r["box"][5] + r["over"][1] + 0.2) & (np.abs(mid[:, 1] - plane) < 0.45)
    return out


def pieces(tri):
    """Which piece a triangle belongs to: corners closer than 12 cm hang together."""
    _, ids = np.unique(np.round(tri.reshape(-1, 3) / 0.12).astype(int), axis=0, return_inverse=True)
    ids = ids.reshape(-1, 3)
    n = ids.max() + 1
    a, b = np.concatenate([ids[:, 0], ids[:, 1]]), np.concatenate([ids[:, 1], ids[:, 2]])
    return connected_components(coo_matrix((np.ones(len(a)), (a, b)), shape=(n, n)), directed=False)[1][ids[:, 0]]


def section(tri, y):
    """The area its outline covers at a height."""
    p = []
    for a, b in ((0, 1), (1, 2), (2, 0)):
        s, e = tri[:, a], tri[:, b]
        k = (s[:, 1] - y) * (e[:, 1] - y) < 0
        w = ((y - s[k, 1]) / (e[k, 1] - s[k, 1]))[:, None]
        p.append((s[k] + (e[k] - s[k]) * w)[:, ::2])
    p = np.concatenate(p)
    return ConvexHull(p, qhull_options="QJ").volume if len(p) > 3 and np.ptp(p, axis=0).min() > 0.01 else 0.0


def hull(tri):
    """The hull of a piece, or None where that would fill what is open (a lamp on its arm, a sign on its post)."""
    q = ConvexHull(np.unique(np.round(tri.reshape(-1, 3) / 0.06) * 0.06, axis=0))
    t = q.points[q.simplices]
    flip = np.einsum("ij,ij->i", np.cross(t[:, 1] - t[:, 0], t[:, 2] - t[:, 0]), q.equations[:, :3]) < 0
    t[flip] = t[flip][:, ::-1]
    lo, hi = tri[:, :, 1].min(), tri[:, :, 1].max()
    for k in (0.12, 0.3, 0.5, 0.7, 0.88):
        y = lo + (hi - lo) * k
        if section(tri, y) < 0.6 * section(t, y):
            return None
    return t


def solid(tri, firm, key, tell=False):
    """What of these triangles she should bump into or stand on; firm: which of them have a hard material of their own."""
    if not len(tri):
        return np.zeros((0, 3, 3))
    area = np.linalg.norm(np.cross(tri[:, 1] - tri[:, 0], tri[:, 2] - tri[:, 0]), axis=1) / 2
    over = tri[:, :, 1].max(1) - land(tri[:, :, 0].mean(1), tri[:, :, 2].mean(1))
    keep = (area > 1e-4) & (over > 0.05) & ~covered(tri, solids(key), key)
    tri, firm, area = tri[keep], firm[keep], area[keep]
    if not len(tri):
        return tri
    of, out = pieces(tri), [tri[:0]]
    order = np.argsort(of, kind="stable")
    for part in np.split(order, np.nonzero(np.diff(of[order]))[0] + 1):
        t, a = tri[part], area[part]
        lo, hi = t.reshape(-1, 3).min(0), t.reshape(-1, 3).max(0)
        g = land(t[:, :, 0], t[:, :, 2])
        up, size, total = (t[:, :, 1] - g).max(), hi - lo, a.sum()
        low = (t[:, :, 1] - g).min() < 1.6
        if up < 0.45 or a[firm[part]].sum() < 0.35 * total or max(size[0], size[2]) < 0.22:
            continue
        if total < 0.25 if low else total < 2.0 or min(size[0], size[2]) < 0.5:
            continue
        new = hull(t) if len(t) > 160 and max(size[0], size[2]) < 3.5 else None
        if new is None:
            e = np.stack([t[:, 1] - t[:, 0], t[:, 2] - t[:, 1], t[:, 0] - t[:, 2]], 1)
            wide = 2 * a / np.sqrt((e ** 2).sum(2)).max(1)
            new = t[(wide > 0.045) & (a > (0.004 if len(t) < 2500 else 0.03))]
        out.append(new)
        if tell:
            print(f"    {len(t):6d} -> {len(new):5d}  {total:7.1f} m2, {up:5.1f} m up, at {np.round((lo + hi) / 2, 1)}, size {np.round(size, 1)}")
    return np.concatenate(out)


def baked(row):
    """The hard triangles of a chunk of the bake."""
    tris, firm = [np.zeros((0, 3, 3))], [np.zeros(0, bool)]
    for s in glb.surfaces(row):
        kind = surface(s["mat"])
        if kind in HARD or kind == "none":
            tris.append(s["pos"][s["idx"]].astype("f8"))
            firm.append(np.full(len(s["idx"]), kind != "none"))
    return np.concatenate(tris), np.concatenate(firm)


def write(name, tri):
    file = OUT / (name + ".bin")
    if not len(tri):
        file.unlink(missing_ok=True)
        return np.zeros(2, int)
    raw = np.round(tri[:, [0, 2, 1]] * 128).astype("<f4") / 128
    blob = len(raw).to_bytes(4, "little") + zlib.compress(raw.astype("<f4").tobytes(), 9)
    file.write_bytes(blob)
    print(name, len(raw), "triangles", len(blob) // 1024, "kB")
    return np.array([len(raw), len(blob)])


if __name__ == "__main__":
    ask = next((a[7:].split(",") for a in sys.argv if a.startswith("--list=")), [])
    faces = np.fromfile(FACES / "country.bin", "<f4").reshape(-1, 3, 3).astype("f8")
    added = {}
    for r in json.loads((FACES / "country.json").read_text()):
        added.setdefault(r["key"], []).append((r["kind"] in ALWAYS, faces[r["first"]:r["first"] + r["count"]]))
    OUT.mkdir(exist_ok=True)
    sums = np.zeros(2, int)
    chunks = glb.chunks()
    for key in sorted(chunks | added):
        tri, firm = baked(chunks[key]) if key in chunks and key not in TOWNS else (np.zeros((0, 3, 3)), np.zeros(0, bool))
        mine = added.get(key, [])
        first = solid(tri, firm, key, key in ask)
        first = np.concatenate([first] + [solid(t, np.ones(len(t), bool), key, key in ask) for always, t in mine if always])
        more = np.concatenate([tri[:0]] + [solid(t, np.ones(len(t), bool), key, key in ask) for always, t in mine if not always])
        sums += write(key, first) + write(key + "_more", more)
    print("all", sums[0], "triangles", sums[1] // 1024, "kB")
