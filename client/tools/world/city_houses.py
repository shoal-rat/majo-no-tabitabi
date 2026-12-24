#!/usr/bin/env python3
"""The City of Magic's houses, read back from the bake (assets/world) into data/city_houses.json.

  uv run --with numpy python tools/world/city_houses.py        (after every bake: the file keeps each chunk's hash)

The web builder merges its 539 town houses into one mesh per material, so the client only had one painted window grid
for the whole town. Every upper wall is a separate textured quad (materials FACADE, uv = bays / 2, storeys / 2): four
quads that share corners are one storey block, two blocks on top of each other one house. The jetty of the upper block
gives the street side. Roofs, balconies, turrets and free space come from the collider bake, doors and shops from
data/window_trim.json. systems/world/facades.gd builds the fronts from it.

House record: c chunk · p [x, z] centre of the lower block · yaw street side (its normal is (sin, cos)) · y street
level · a / b [width, depth, storeys, bays] of the lower / upper block · j how far the upper block leans out · roof
[kind, rise] · step 1 = crow-stepped street gable · t [lower, upper] plaster tint of the bake (index into FACADE) ·
s dressed stone of the shop floor (linear, x 1000) · door [x, tall] · shop [x, width, trade] · arc = arches of an open arcade
under the front · bal [[x, y, width, length]] · ori [x, width] bay on storeys 2 and 3 · tim 1 = timber frame modelled
on the upper block's street side and back · tur side of the corner turret, turc its plaster (linear, x 1000) ·
as, vine: a fixed recipe and plant (EXTRA) · free: per face (front, right, back, left) one text, three letters a storey (0 = ground floor): the open space in front of
its left, middle and right part in half metres, 0-9 a-o, at most 12 m.
x runs along the face to its right as seen from the street, y is height over the street."""
import collections
import json
import math
from pathlib import Path

import numpy as np

import glb

FACADE = (44, 41, 38, 39)
FLOOR = 3.9
FH = 3.15
OUT = Path(__file__).resolve().parents[2] / "data/city_houses.json"
# The plum-roofed house by the gate street is a set piece of its own (web bellcrown.js accident()): only its two bare
# side walls take a front. as = recipe, vine = the plant on them (facades.gd).
EXTRA = [{"c": "1_8", "p": [-2174.0, -483.0], "yaw": 0.0, "y": 30.0, "a": [8.4, 9.5, 1, 4], "b": None, "j": 0.0, "t": [0, 0],
          "roof": ["flat", 0], "s": [560, 575, 590], "tim": 0, "turc": [575, 620, 640], "as": "burgher", "vine": 2,
          "free": ["000000", "oooooo", "000000", "hhhhhh"]}]
# The upper storeys of the two inns, which are rooms of parts.json: c = the shell they belong to, lift = how far the bake's
# gable stands before the wall.
INNS = [{"c": c, "p": p, "yaw": 0.0, "y": y, "a": [16.0, 21.0, 3, 7], "b": None, "j": 0.0, "t": [0, 0], "roof": ["gable", 2.94],
         "bal": [[-3.6, 7.05, 3.2, 1.5], [3.6, 7.05, 3.2, 1.5]], "tim": 1, "as": "frame_plaster", "lift": 0.27}
        for c, p, y in (("shell_15", [-2119.0, -515.0], 32.06), ("shell_20", [-1266.0, 459.0], 52.06))]


def quads(rows):
    for key, row in rows.items():
        for s in glb.surfaces(row, FACADE):
            for t in s["idx"].reshape(-1, 6):
                p, u = s["pos"][t], s["uv"][t]
                low, left = u[:, 1] < 1e-4, u[:, 0] < 1e-4
                a, b = p[low & left][0], p[low & ~left][0]
                n = s["nrm"][t[0]]
                yield {"key": key, "a": a, "b": b, "y0": a[1], "y1": p[~low][0][1], "yaw": math.atan2(n[0], n[2]),
                       "w": math.dist(a[[0, 2]], b[[0, 2]]), "n": round(u[:, 1].max() * 2), "bays": round(u[:, 0].max() * 2),
                       "tint": FACADE.index(s["mat"])}


def blocks(qs):
    """Quads chained corner to corner: [front-ish … four quads], and the single quads (oriel fronts)."""
    at = collections.defaultdict(list)
    for i, q in enumerate(qs):
        at[round(q["a"][0]), round(q["a"][2])].append(i)
    after = {}
    for i, q in enumerate(qs):
        x, z = round(q["b"][0]), round(q["b"][2])
        for k in [(x + i, z + j) for i in (-1, 0, 1) for j in (-1, 0, 1)]:
            for j in at.get(k, ()):
                r = qs[j]
                if j != i and abs(r["y0"] - q["y0"]) < 0.02 and abs(r["y1"] - q["y1"]) < 0.02 \
                        and math.dist(r["a"][[0, 2]], q["b"][[0, 2]]) < 0.06:
                    after[i] = j
    seen, rings, single = set(), [], []
    for i in range(len(qs)):
        if i in seen:
            continue
        ring = [i]
        while after.get(ring[-1], i) != i and len(ring) < 5:
            ring.append(after[ring[-1]])
        seen.update(ring)
        (rings if len(ring) == 4 else single).append([qs[k] for k in ring])
    return rings, [s[0] for s in single]


def turn(a):
    return (a + math.pi) % (2 * math.pi) - math.pi


class House:
    def __init__(self, low, up):
        self.low, self.up = low, up
        self.c = sum((q["a"] + q["b"]) / 2 for q in low)[[0, 2]] / 4
        d = sum((q["a"] + q["b"]) / 2 for q in up)[[0, 2]] / 4 - self.c
        self.jet = math.hypot(*d)
        front = min(low, key=lambda q: abs(turn(q["yaw"] - math.atan2(*d)))) if self.jet > 0.05 \
            else min(low, key=lambda q: abs(turn(q["yaw"])))
        self.yaw = front["yaw"]
        self.y = low[0]["y0"] - FLOOR
        self.top = up[0]["y1"]
        self.key = front["key"]

    def size(self, ring):
        f = min(ring, key=lambda q: abs(turn(q["yaw"] - self.yaw)))
        s = min(ring, key=lambda q: abs(turn(q["yaw"] - self.yaw - math.pi / 2)))
        return [f["w"], s["w"], f["n"], f["bays"]]

    def local(self, x, z):
        dx, dz = np.asarray(x) - self.c[0], np.asarray(z) - self.c[1]
        c, s = math.cos(self.yaw), math.sin(self.yaw)
        return dx * c - dz * s, dx * s + dz * c


def reach(p, d, box, far):
    """Distance from p along the unit direction d to an upright box [x, y0, y1, z, hw, hd, yaw]."""
    c, s = math.cos(box[6]), math.sin(box[6])
    x, z = p[0] - box[0], p[1] - box[3]
    ox, oz = x * c - z * s, x * s + z * c
    dx, dz = d[0] * c - d[1] * s, d[0] * s + d[1] * c
    lo, hi = 0.0, far
    for o, v, h in ((ox, dx, box[4]), (oz, dz, box[5])):
        if abs(v) < 1e-6:
            if abs(o) > h:
                return far
            continue
        a, b = sorted(((-h - o) / v, (h - o) / v))
        lo, hi = max(lo, a), min(hi, b)
        if lo > hi:
            return far
    return lo


def space(a, b, c, yaw, jet, floor, boxes):
    """Open metres in front of each face, storey by storey (other solids; its own boxes are behind the ray)."""
    cx, cz = c
    close = boxes[np.hypot(boxes[:, 0] - cx, boxes[:, 3] - cz) < 26 + np.hypot(boxes[:, 4], boxes[:, 5])]
    close = close[(np.hypot(close[:, 0] - cx, close[:, 3] - cz) > 0.7) | (abs(close[:, 4] - a[0] / 2) > 0.4)]
    free = []
    for f in range(4):
        fy = yaw + f * math.pi / 2
        n = (math.sin(fy), math.cos(fy))
        along = (n[1], -n[0])
        col = []
        for st in range(1 + a[2] + (b[2] if b else 0)):
            block = b if st > a[2] and b else a
            lean = jet if block is b else 0.0
            half = (block[1] if f % 2 == 0 else block[0]) / 2
            base = (cx + math.sin(yaw) * lean, cz + math.cos(yaw) * lean)
            y = floor + (1.8 if st == 0 else FLOOR + (st - 0.5) * FH)
            for t in (-0.36, 0.0, 0.36):
                best = 12.0
                w = (block[0] if f % 2 == 0 else block[1]) * t
                p = (base[0] + n[0] * (half + 0.12) + along[0] * w, base[1] + n[1] * (half + 0.12) + along[1] * w)
                for bx_ in close:
                    if bx_[1] < y < bx_[2]:
                        best = min(best, reach(p, n, bx_, best))
                col.append("0123456789abcdefghijklmno"[int(best * 2)])
        free.append("".join(col))
    return free


def main():
    rows = {k: r for k, r in glb.chunks().items() if set(r["mats"]) & set(FACADE)}
    rings, bays = blocks(list(quads(rows)))
    rings.sort(key=lambda r: r[0]["y0"])
    centre = lambda r: sum((q["a"] + q["b"]) / 2 for q in r)[[0, 2]] / 4
    houses, open_ = [], collections.defaultdict(list)
    for r in rings:
        c = centre(r)
        below = next((h for h in open_[round(r[0]["y0"], 2)] if math.dist(h[1], c) < 0.6), None)
        if below:
            below[0].append(r)
            stack = below[0]
            open_[round(r[0]["y0"], 2)].remove(below)
        else:
            stack = [r]
            houses.append(stack)
        open_[round(r[0]["y1"], 2)].append((stack, c))
    houses = [House(h[0], h[-1]) for h in houses]
    houses.sort(key=lambda h: (h.key, round(h.c[0], 2), round(h.c[1], 2)))

    solids = [json.loads((glb.WORLD / "colliders" / (k + ".json")).read_text()) for k in rows]
    boxes = np.array([b[:7] for c in solids for b in c["boxes"]])
    round_ = np.array([b[:5] for c in solids for b in c["cyls"]])
    slabs = np.array([b[:7] for c in solids for b in c["plats"] if b[5] >= 0])
    trim = json.loads((OUT.parent / "window_trim.json").read_text())
    doors, shops = [], []
    for k, r in rows.items():
        for name, to in (("doors", doors), ("shop_fronts", shops)):
            for a in trim.get(k, {}).get(name, []):
                to.append([a[0] + r["centre"][0], a[2] + r["centre"][1], *a[3:]])
    timber = np.concatenate([s["pos"] for r in rows.values() for s in glb.surfaces(r, glb.kinds("wood"))])
    timber = timber[np.lexsort((timber[:, 0],))]
    stones = [s for r in rows.values() for s in glb.surfaces(r, glb.kinds("stone")) if s["col"] is not None]
    stone, tone = np.concatenate([s["pos"] for s in stones]), np.concatenate([s["col"] for s in stones])
    order = np.argsort(stone[:, 0])
    stone, tone = stone[order], tone[order]
    plain = [s for r in rows.values() for s in glb.surfaces(r, glb.kinds("plaster"))]
    plaster = np.concatenate([s["pos"][s["idx"]] for s in plain])
    paint, hue = np.concatenate([s["pos"] for s in plain]), np.concatenate([s["col"] for s in plain])

    out = []
    for h in houses:
        a, b = h.size(h.low), h.size(h.up)
        yaw, top = h.yaw, h.top
        rec = {"c": h.key, "p": [round(float(v), 3) for v in h.c], "yaw": round(yaw, 5), "y": round(float(h.y), 2),
               "a": [round(a[0], 3), round(a[1], 3), *a[2:]], "b": [round(b[0], 3), round(b[1], 3), *b[2:]] if h.up is not h.low else None,
               "j": round(h.jet, 3), "t": [h.low[0]["tint"], h.up[0]["tint"]]}
        wide, deep = b[0] / 2, b[1] / 2
        near = lambda t, r=9.0: np.hypot(t[:, 0] - h.c[0], t[:, -1] - h.c[1]) < r
        # the roof: five steps under a pitched one, one deck on a flat one
        lx, lz = h.local(slabs[:, 0], slabs[:, 3])
        on = (abs(lx) < wide) & (abs(lz - h.jet) < deep) & (slabs[:, 2] > top - 0.2) & (slabs[:, 2] < top + 12)
        rise = float(slabs[on][:, 2].max() - top - 0.22) if on.any() else 0.0
        if rise < 0.6:
            rec["roof"] = ["flat", 0]
        else:
            t = plaster[(plaster[:, :, 1].min(1) > top - 0.05) & (plaster[:, :, 1].max(1) > top + rise * 0.8)
                        & (plaster[:, :, 1].max(1) < top + rise + 0.5)]
            tx, tz = h.local(t[:, :, 0], t[:, :, 2])
            inside = (abs(tx).max(1) < wide + 0.3) & (abs(tz - h.jet).max(1) < deep + 0.3)
            tx, tz = tx[inside], tz[inside]
            front = (np.ptp(tz, axis=1) < 0.05).any()
            side = (np.ptp(tx, axis=1) < 0.05).any()
            if len(tx):
                rise = float(t[inside][:, :, 1].max() - top)
            rec["roof"] = ["gable" if front else "side" if side else "hip", round(rise, 3)]
            if front:
                i, j = np.searchsorted(stone[:, 0], [h.c[0] - 9, h.c[0] + 9])
                sx, sz = h.local(stone[i:j, 0], stone[i:j, 2])
                sy = stone[i:j, 1]
                if ((abs(sz - h.jet - deep - 0.07) < 0.004) & (abs(sx) > wide * 0.5) & (abs(sx) < wide + 0.01) & (sy > top + 0.2) & (sy < top + rise + 2)).sum() > 6:
                    rec["step"] = 1
        # the shop floor's dressed stone: the colour of the box behind the street front
        i, j = np.searchsorted(stone[:, 0], [h.c[0] - 9, h.c[0] + 9])
        sx, sz = h.local(stone[i:j, 0], stone[i:j, 2])
        m = (abs(abs(sx) - a[0] / 2 - 0.05) < 0.003) & (abs(stone[i:j, 1] - h.y - 3.9) < 0.003) & (abs(sz) < a[1] / 2 + 0.06)
        if m.any():
            rec["s"] = [int(v) for v in np.round(np.median(tone[i:j][m][:, :3], 0) * 1000)]
        # balconies: walkable slabs 1.55 m deep on the street side
        bal = []
        for s, x, z in zip(slabs, lx, lz):
            if abs(s[5] - 0.775) < 0.01 and abs(turn(s[6] - yaw)) < 0.01 and abs(x) < wide and 0 < z - a[1] / 2 < 1.5:
                bal.append([round(float(x), 2), round(float(s[2] - h.y - 0.08), 2), round(float(s[4] * 2), 2), 1.55])
        if bal:
            rec["bal"] = sorted(bal, key=lambda v: v[1])
        for x, z, dyaw, tall in doors:
            px, pz = h.local(x, z)
            if abs(turn(dyaw - yaw)) < 0.02 and abs(px) < wide and -2.5 < pz - a[1] / 2 < 0.4 and abs(h.y - 30) < 1:
                rec["door"] = [round(float(px), 2), int(tall)]
        for x, z, dyaw, width, kind, _full in shops:
            px, pz = h.local(x, z)
            if abs(turn(dyaw - yaw)) < 0.02 and abs(px) < wide and -2.5 < pz - a[1] / 2 < 0.6 and abs(h.y - 30) < 1:
                rec["shop"] = [round(float(px), 2), round(width, 2), kind]
        px, pz = h.local(boxes[:, 0], boxes[:, 3])
        piers = ((abs(boxes[:, 4] - 0.27) < 0.005) & (abs(px) < wide) & (abs(pz - a[1] / 2) < 0.5) & (abs(boxes[:, 1] - h.y) < 0.1)).sum()
        if piers:
            rec["arc"] = int(piers) - 1
        for q in bays:
            m = (q["a"] + q["b"]) / 2
            qx, qz = h.local(m[0], m[2])
            if abs(turn(q["yaw"] - yaw)) < 0.02 and abs(qx) < wide and 0.5 < qz - a[1] / 2 < 1.3:
                rec["ori"] = [round(float(qx), 2), round(q["w"], 2)]
        # a modelled frame: many timber corners in the 0.12 m in front of the upper block's street face, out to both edges
        i, j = np.searchsorted(timber[:, 0], [h.c[0] - 8, h.c[0] + 8])
        t = timber[i:j]
        t = t[(abs(t[:, 2] - h.c[1]) < 8) & (t[:, 1] > top - b[2] * FH + 0.3) & (t[:, 1] < top - 0.3)]
        qx, qz = h.local(t[:, 0], t[:, 2])
        qx = qx[(abs(qx) < wide + 0.1) & (abs(qz - h.jet - deep - 0.09) < 0.06)]
        rec["tim"] = int(len(qx) > 60 * b[2] and min((s * qx > wide - 0.1).sum() for s in (-1, 1)) > 3)
        cx, cz = h.local(round_[:, 0], round_[:, 3])
        tur = (abs(round_[:, 4] - 1.05) < 0.01) & (abs(abs(cx) - wide) < 0.3) & (abs(cz - h.jet - deep) < 0.3)
        if tur.any():
            rec["tur"] = int(np.sign(cx[tur][0]))
            px, pz = h.local(paint[:, 0], paint[:, 2])
            on = np.hypot(px - rec["tur"] * wide, pz - h.jet - deep)
            on = (abs(on - 1.05) < 0.03) & (paint[:, 1] > top - 3) & (paint[:, 1] < top + 3)
            if on.any():
                rec["turc"] = [int(v) for v in np.round(np.quantile(hue[on][:, :3], 0.7, axis=0) * 1000)]
        rec["free"] = space(a, b if h.up is not h.low else None, h.c, yaw, h.jet, h.y, boxes)
        out.append(rec)
    out += EXTRA
    chunks = {k: r["hash"] for k, r in rows.items()}
    more = np.array([b[:7] for k in ("4_11", "5_11", "5_12") if (glb.WORLD / "colliders" / (k + ".json")).exists()
                     for b in json.loads((glb.WORLD / "colliders" / (k + ".json")).read_text())["boxes"]])
    for r in INNS:
        chunks[r["c"]] = next(s["tris"] for s in glb.shells() if s["id"] == r["c"])
        free = space(r["a"], None, r["p"], 0.0, 0.0, r["y"], np.concatenate([boxes, more]))
        out.append({**r, "free": ["000" + v[3:] for v in free]})        # the ground floor is the room's own
    doc = {"note": "written by tools/world/city_houses.py", "chunks": chunks}
    text = json.dumps(doc)[:-1] + ',\n"houses": [\n' + ",\n".join(json.dumps(r, separators=(",", ":")) for r in out) + "\n]}\n"
    OUT.write_text(text)
    count = collections.Counter(r["roof"][0] for r in out)
    print(len(out), "houses", dict(count), {k: sum(1 for r in out if r.get(k)) for k in ("door", "shop", "arc", "bal", "ori", "tim", "tur")},
          len(text) // 1024, "KB")


if __name__ == "__main__":
    main()
