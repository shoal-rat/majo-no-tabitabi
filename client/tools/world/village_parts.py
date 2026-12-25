#!/usr/bin/env python3
"""What stands and grows by the houses outside the City of Magic: wood piles, benches, flower beds, casks, crates, ivy and
climbing roses, what a farm keeps by its walls, and the dress of the crown country's gate. Every place is tested by rays and boxes against the bake and
kept clear of doors, of street.gd's planters and of everybody's spot in the story. Writes data/village_parts.json, the
rows of city_parts.py (whose Town, rays and pigments it uses); systems/world/house_kit.gd holds the shapes.

  uv run --with numpy --with scipy --with pillow python tools/world/village_parts.py        (after wall_frames.py)"""
import collections
import json
import math
import sys

import numpy as np
from scipy import ndimage

import glb
from city_parts import DATA, Town, inn, rnd
from hits import Hits
from wall_frames import ground, heights

VILLAGES = {"5_11": (50.0, 14), "18_10": (19.0, 9), "18_9": (24.0, 1)}    # chunk -> its floor, how many houses
# along a wall: piece -> width, how deep it stands out, how high it is tested; how often it comes in front and at the back
KINDS = {"logs": (2.0, 0.86, 1.6, 1, 6), "bench": (1.7, 0.60, 1.0, 5, 2), "bed": (2.1, 0.66, 1.5, 4, 5), "barrels": (1.34, 0.70, 1.1, 3, 3),
         "crates": (1.34, 0.70, 1.2, 2, 3), "tubs": (1.34, 0.66, 1.0, 4, 2)}


def places():
    """Everything with a place of its own: people, props and steps of the stories, x and z."""
    out = set()

    def walk(o):
        if isinstance(o, dict):
            if isinstance(o.get("x"), (int, float)) and isinstance(o.get("z"), (int, float)):
                out.add((float(o["x"]), float(o["z"])))
            for v in o.values():
                walk(v)
        elif isinstance(o, list):
            if len(o) in (2, 3) and all(isinstance(v, (int, float)) for v in o):
                out.add((float(o[0]), float(o[-1])))
            for v in o:
                walk(v)

    files = [glb.WORLD / "anchors.json", *DATA.glob("story/**/*.json"), *DATA.glob("life/*.json"), *DATA.glob("gen/story*.json"), *DATA.glob("gen/journey*.json"),
             *DATA.glob("gen/gameplay*.json"), DATA / "errands.json", DATA / "gen/errands.json", DATA / "life_city.json"]
    for f in files:
        if f.exists():
            walk(json.loads(f.read_text()))
    return out


class Village(Town):
    def __init__(self, more=()):
        """more: chunks round single farms."""
        self.rows = {k: r for k, r in glb.chunks().items() if k in VILLAGES or k in more}
        tri, mat, tint = [], [], []
        for r in [*self.rows.values(), *(s for s in glb.shells() if any(self.within(s["box"], k) for k in VILLAGES))]:
            for s in glb.surfaces(r):
                tri.append(s["pos"][s["idx"]])
                mat.append(np.full(len(s["idx"]), s["mat"]))
                tint.append(np.ones((len(s["idx"]), 3)) if s["col"] is None else s["col"][s["idx"]][:, :, :3].mean(1))
        self.hits = Hits(np.concatenate(tri), np.concatenate(mat))
        self.tint = np.concatenate(tint)
        self.h = heights()
        self.taken, self.zones, self.keep = [], [], []
        self.spots = places()
        self.out = {k: collections.defaultdict(list) for k in self.rows}

    def within(self, box, key):
        (x, _, z), (u, _, w) = box
        cx, cz = self.rows[key]["centre"] if key in self.rows else (1e9, 1e9)
        return abs((x + u) / 2 - cx) < 128 and abs((z + w) / 2 - cz) < 128

    def lay(self, key, kind, p, yaw, measure=0.0, seed=0):
        self.out[key][kind] += [round(float(v), 2) for v in p] + [round(float(yaw) % math.tau, 3), round(float(measure), 2), 0, int(seed) & 255]

    def homes(self, key):
        """The boxes of its houses at a man's height: x0, z0, x1, z1."""
        floor, _ = VILLAGES[key]
        t = self.hits.tri[np.isin(self.hits.mat, list(glb.kinds("plaster", "wood", "stone")))]
        cx, cz = self.rows[key]["centre"]
        side = np.abs(np.cross(t[:, 1] - t[:, 0], t[:, 2] - t[:, 0]))
        size = np.linalg.norm(side, axis=1)
        ok = (side[:, 1] < 0.1 * size) & (size > 3.0) & (t[:, :, 1].min(1) < floor + 1.4) & (t[:, :, 1].max(1) > floor + 2.0)
        ok &= (abs(t[:, :, 0].mean(1) - cx) < 128) & (abs(t[:, :, 2].mean(1) - cz) < 128)
        grid = np.zeros((520, 520), bool)
        for q in t[ok]:
            for a, b in ((0, 1), (1, 2), (2, 0)):
                for s in np.linspace(0, 1, 1 + int(np.linalg.norm(q[a] - q[b]) / 0.4)):
                    p = q[a] * (1 - s) + q[b] * s
                    grid[int((p[2] - cz + 130) * 2), int((p[0] - cx + 130) * 2)] = True
        each, n = ndimage.label(grid, np.ones((3, 3)))
        out = []
        for v, u in ndimage.find_objects(each):
            w, d = (u.stop - u.start) / 2, (v.stop - v.start) / 2
            if 5.0 < w < 18.0 and 5.0 < d < 18.0:
                out.append((u.start / 2 + cx - 130, v.start / 2 + cz - 130, u.stop / 2 + cx - 130, v.stop / 2 + cz - 130))
        return [b for b in out if key != "18_9" or b[0] < 2070]        # the forest cottage alone


def busy(t):
    """Doors, shop windows and what street.gd and place_detail.gd stand by the walls: x, z, radius."""
    out = [(x, z, 1.5) for x, z in t.spots]
    trim = json.loads((DATA / "window_trim.json").read_text())
    for key, r in ((k, t.rows[k]) for k in VILLAGES):
        cx, cz = r["centre"]
        fit = trim.get(key, {})
        out += [(cx + d[0], cz + d[2], 1.35) for d in fit.get("doors", [])]
        out += [(cx + d[0], cz + d[2], 0.75 + d[4] / 2) for d in fit.get("shop_fronts", [])]
        floor = VILLAGES[key][0]
        for p in fit.get("panes", []):
            x, z = np.float32(p[0]), np.float32(p[2])
            if 1.42 < p[1] - floor < 2.5 and 0.31 <= math.sin(float(x) * 8.1 + float(z) * 5.2) * 417.0 % 1.0 < 0.54:
                out.append((cx + p[0], cz + p[2], 1.15))
    for s in (-1, 1):
        out += [(-1250 + 3.37 * s, 425 + 9.34 * i + 2.14 * k, 0.5) for i in (0, 1) for k in (-1, 1)]
    # street.gd _east(): trellis pots and planters round the hometown square
    east = [(-20, -20, 8.4, 9.3, 0), (-30, -6, 7.7, 8.8, math.pi / 2), (-29, 14, 9, 7.8, 0), (-9, 25, 8.6, 8.9, math.pi), (8, 26, 7.6, 8.2, math.pi),
            (23, 15, 8.1, 7.9, -1.57), (24, -2, 8.3, 9.1, -1.57), (15, -20, 7.5, 8.1, 0), (-2, -26, 9.0, 7.4, 0)]
    cx, cz = t.rows["18_10"]["centre"][0] + 44, t.rows["18_10"]["centre"][1] - 80
    for i, (x, z, w, d, yaw) in enumerate(east):
        def at(a, b, turn=0.0):
            u, v = a * math.cos(turn) + b * math.sin(turn), -a * math.sin(turn) + b * math.cos(turn)
            return cx + x + u * math.cos(yaw) + v * math.sin(yaw), cz + z - u * math.sin(yaw) + v * math.cos(yaw)
        out.append((*at((-1 if i % 2 == 0 else 1) * (w / 2 - 0.46), d / 2), 0.55))
        if i in (0, 2, 3, 6, 8):
            out.append((*at(2.17, d / 2), 1.15))
        for side in (-1, 1):
            if i % 3 == 1 or side > 0:
                out += [(*at(side * w / 2, -0.14 * side), 1.15), (*at(side * w / 2, side * (d / 2 - 0.69)), 0.55)]
    for x, z in ((2220, 56.42), (2055, -26.58)):       # street.gd shell(): her home and the cottage
        out += [(x + s * 6.83, z, 0.5) for s in (-1, 1)] + ([(x + s * 4.61, z, 1.15) for s in (-1, 1)] if z > 0 else []) + [(x, z, 2.6)]
    out.append((1008.0, -486.3, 1.6))                   # countryside.gd: the farm's stacked wood
    return out


def along(t, taken):
    """Something by most walls, for work at the back and for show in front."""
    for key, (floor, _) in VILLAGES.items():
        cx, cz = t.rows[key]["centre"]
        middle = {"5_11": (-1250.0, None), "18_10": (2220.0, 45.0), "18_9": (2055.0, 0.0)}[key]
        panes = [(cx + p[0], p[1], cz + p[2], p[4], p[5]) for p in json.loads((DATA / "window_trim.json").read_text()).get(key, {}).get("panes", [])]
        for i, (x0, z0, x1, z1) in enumerate(t.homes(key)):
            mx, mz = (x0 + x1) / 2, (z0 + z1) / 2
            to = np.array([middle[0] - mx, 0.0 if middle[1] is None else middle[1] - mz])
            for f, (n, wide, half) in enumerate((((0, 1), x1 - x0, (z1 - z0) / 2), ((1, 0), z1 - z0, (x1 - x0) / 2), ((0, -1), x1 - x0, (z1 - z0) / 2), ((-1, 0), z1 - z0, (x1 - x0) / 2))):
                front = np.dot(n, to) > 0.7 * np.linalg.norm(to)
                yaw = math.atan2(n[0], n[1])
                out, r = np.array([n[0], 0.0, n[1]]), np.array([math.cos(yaw), 0.0, -math.sin(yaw)])
                left = 3 if front else 2
                for k in range(14):
                    if left == 0:
                        break
                    bag = [name for name, (*_, a, b) in KINDS.items() for _ in range(a if front else b)]
                    kind = bag[int(rnd(i, f, k, 71) * (len(bag) - 0.01))]
                    w, deep, tall, *_ = KINDS[kind]
                    off = (rnd(i, f, k, 72) - 0.5) * (wide - w - 0.3)
                    q = np.array([mx, 0.0, mz]) + r * off + out * (half + 1.8)
                    spots = [q + r * a - out * (1.75 - b) for a in (-w / 2, 0, w / 2) for b in (0.05, deep)]
                    ys = [t.floor(p, floor) for p in spots]
                    if max(ys) - min(ys) > 0.07:
                        continue
                    q[1] = min(ys)
                    hit = [t.hits.ray(q + r * a + (0, y, 0), -out, 3.0) for a in (-w * 0.46, 0, w * 0.46) for y in (0.55, 1.0, min(tall, 1.45))]
                    m = min(v[0] for v in hit)
                    if any(v[1] < 0 or v[2] < 0.99 for v in hit) or max(v[0] for v in hit) - m > 0.17:
                        continue
                    p = q + out * (0.02 - m)
                    if any(math.hypot(b[0] - p[0], b[1] - p[2]) < b[2] + w / 2 for b in taken):
                        continue
                    if min(t.hits.ray(p + out * (deep + 0.05) + (0, y, 0), out, 3.0)[0] for y in (0.5, 1.5)) < 1.7:
                        continue
                    if not t.empty(p + out * (0.06 + deep / 2) + (0, 0.12 + tall / 2, 0), (w, tall, deep - 0.06), yaw):
                        continue
                    t.lay(key, kind, p, yaw, seed=rnd(i, f, k, 73) * 255)
                    taken.append((p[0], p[2], w / 2 + 0.35))
                    left -= 1
                # ivy or a rose up one corner of the backs and sides, where no window looks out
                if rnd(i, f, 80) < (0.35 if front else 0.75):
                    for k in range(16):
                        off = (rnd(i, f, k, 81) - 0.5) * (wide - 3.0)
                        q = np.array([mx, 0.0, mz]) + r * off + out * (half + 1.8)
                        q[1] = t.floor(q - out * 1.6, floor)
                        high = 2.5 + 0.5 * int(4.99 * rnd(i, f, k, 82))
                        hit = [t.hits.ray(q + r * a + (0, y, 0), -out, 3.0) for y in np.arange(0.3, high, 0.3) for a in np.linspace(-1, 1, 7) * min(0.6 + 0.35 * y, 1.3)]
                        m = min(v[0] for v in hit)
                        if any(v[1] < 0 or v[2] < 0.99 for v in hit) or max(v[0] for v in hit) - m > 0.16:
                            continue
                        p = q + out * (0.0 - m)
                        if any(abs((w[0] - p[0]) * out[0] + (w[2] - p[2]) * out[2]) < 0.6 and abs((w[0] - p[0]) * r[0] + (w[2] - p[2]) * r[2]) < w[3] / 2 + 1.15
                               and w[1] - w[4] / 2 < p[1] + high for w in panes):
                            continue
                        if any(math.hypot(b[0] - p[0], b[1] - p[2]) < b[2] * 0.6 + 0.9 for b in taken):
                            continue
                        t.lay(key, "creeper", p, yaw, high, rnd(i, f, k, 83) * 255)
                        break


def farms():
    """The farmsteads of the open country: x, z, turn. All four share one plan."""
    return [(r["x"], r["z"], r["angle"]) for r in json.loads((DATA / "gen/landmarks.json").read_text())["LANDMARKS"] if r["kind"] == "farmstead"]


def chunks_at(x, z, reach=0.0):
    return [k for k, c in glb.chunks().items() if abs(c["centre"][0] - x) <= 128 + reach and abs(c["centre"][1] - z) <= 128 + reach]


def farmyard(t, x, z, turn, taken):
    """Wood by the house, casks and crates by the barn and the shed: u along the house, v out of its door, the way they face."""
    c, s = math.cos(turn), math.sin(turn)
    for k, (kind, u, v, way) in enumerate((("logs", 6.2, -1.6, 1), ("logs", 6.2, 0.7, 1), ("logs", 1.6, -4.8, 2), ("barrels", -2.0, -4.8, 2), ("tubs", -6.2, 0.6, 3),
                                           ("crates", 8.4, -2.4, 3), ("barrels", 8.4, -8.6, 3), ("logs", 12.6, 1.9, 0), ("crates", 15.4, 1.9, 0), ("barrels", -10.9, -4.2, 0))):
        w, deep, tall, *_ = KINDS[kind]
        yaw = turn + way * math.pi / 2
        out, r = np.array([math.sin(yaw), 0.0, math.cos(yaw)]), np.array([math.cos(yaw), 0.0, -math.sin(yaw)])
        for slide in (0.0, 0.5, -0.5, 1.0, -1.0, 1.5, -1.5):
            q = np.array([x + u * c + v * s, 0.0, z - u * s + v * c]) + r * slide
            q[1] = t.floor(q, float(ground(t.h, q[0], q[2])))
            hit = [t.hits.ray(q + r * a + (0, y, 0), -out, 3.0) for a in (-w * 0.46, 0, w * 0.46) for y in (0.75, 1.1, min(tall, 1.45))]
            m = min(h[0] for h in hit)
            if any(h[1] < 0 or h[2] < 0.99 for h in hit) or max(h[0] for h in hit) - m > 0.17:
                continue
            p = q + out * (0.02 - m)
            ys = [t.floor(p + r * a + out * b, q[1]) for a in (-w / 2, 0, w / 2) for b in (0.1, deep)]
            if max(ys) - min(ys) > 0.32 or any(math.hypot(b[0] - p[0], b[1] - p[2]) < b[2] + w / 2 for b in taken):
                continue
            p[1] = min(ys)                                 # let into the slope
            if t.empty(p + out * (0.06 + deep / 2) + (0, 0.40 + tall / 2, 0), (w, tall - 0.1, deep - 0.06), yaw):
                t.lay(chunks_at(p[0], p[2])[0], kind, p, yaw, seed=rnd(k, x, 90) * 255)
                taken.append((p[0], p[2], w / 2 + 0.35))
                break


def ivy(t, key, x, z, way, floor, high, seed):
    """A climbing plant on the wall met from x, z in the direction way (turns about the upright), where it is even enough."""
    d = np.array([math.sin(way), 0.0, math.cos(way)])
    r = np.array([d[2], 0.0, -d[0]])
    at = np.array([x, floor, z])
    a, b = (t.hits.ray(at + r * s * 0.8 + (0, 1.6, 0), d, 30.0) for s in (-1, 1))
    if a[1] < 0 or b[1] < 0:
        return
    along = r * 1.6 + d * (b[0] - a[0])
    along /= np.linalg.norm(along)
    n = np.array([along[2], 0.0, -along[0]])
    n = n if n @ d < 0 else -n
    q = at + d * (a[0] + b[0]) / 2 + n * 1.5
    hit = [t.hits.ray(q + along * s + (0, y, 0), -n, 4.0) for y in np.arange(0.6, high, 0.6) for s in (-1.1, 0.0, 1.1)]
    if any(v[1] < 0 for v in hit) or max(v[0] for v in hit) - min(v[0] for v in hit) > 0.2:
        print("no ivy at", x, z)
        return
    p = q - n * min(v[0] for v in hit)
    p[1] = t.floor(p + n * 0.3, floor)
    t.lay(key, "creeper", p, math.atan2(n[0], n[2]), high, seed)


def gate(t):
    """The crown country's front: arms, box and grille over the gate, cloth and fires on its towers, ivy up its walls."""
    t.lay("5_11", "crown_gate", (-1250.0, 50.0, 413.7), math.pi, seed=0)
    t.lay("5_11", "crown_gate", (-1250.0, 50.0, 416.3), 0.0, seed=1)
    for x, z, way, high, seed in ((-1244.6, 405, 0.0, 7.0, 0), (-1255.7, 405, 0.0, 5.5, 4), (-1230.4, 404, 0.0, 8.0, 0), (-1227.6, 404, 0.0, 6.0, 0), (-1270.2, 404, 0.0, 6.5, 2),
                                  (-1273.0, 404, 0.0, 8.5, 0), (-1262.6, 402, 0.0, 7.5, 0), (-1236.9, 402, 0.0, 5.0, 2), (-1280.5, 406, 0.0, 6.0, 0), (-1220.0, 406, 0.0, 7.0, 0)):
        ivy(t, "5_11", x, z, way, 50.0, high, seed)
    for i, x in enumerate((-9.35, 9.35)):
        turn = math.atan2(x, -41.5)                    # the way the tower looks: out from the middle of the town
        n, r = np.array([math.sin(turn), 0, math.cos(turn)]), np.array([math.cos(turn), 0, -math.sin(turn)])
        c = np.array([-1250.0, 0, 455.0]) + n * 60.0
        d = [t.hits.ray(c + r * a + (0, y, 0), -n, 30.0)[0] for a in (-1.4, 0, 1.4) for y in (55.0, 59.0, 63.0)]
        p = c - n * min(d)
        t.lay("5_11", "pennon", p + (0, 61.4, 0), turn, 7.5, i)
        for a in (-2.0, 2.0):
            t.lay("5_11", "torch", p + r * a + (0, 53.4, 0), turn, seed=i)
        top = t.hits.ray(p - n * 2.2 + (0, 90.0, 0), (0, -1, 0), 60.0)[0]
        t.lay("5_11", "mast", p - n * 2.2 + (0, 90.0 - top, 0), turn, seed=i)
    for s in (-1, 1):
        d = t.hits.ray((-1250.0 + 3.2 * s, 53.2, 405.0), (0, 0, 1), 20.0)
        t.lay("5_11", "torch", (-1250.0 + 3.2 * s, 53.2, 405.0 + d[0]), math.pi, seed=s)


def fronts(t):
    """Timber for the two houses the story lives in, field stones under their walls, but for the doors; a rose up the blank
    ground floor across from the crown country's inn."""
    ivy(t, "5_11", -1276.0, 478.15, math.pi / 2, 50.0, 6.0, 89)
    t.lay("18_9", "front", (2055.0, 24.0, -26.74), 0.0, seed=0)
    t.lay("18_10", "front", (2220.0, 19.0, 56.26), 0.0, seed=1)
    for v in (t.out["18_9"]["front"], t.out["18_10"]["front"]):
        v[5] = 0xB5562F                            # the tiles of the hood over the door
    for v, x in enumerate((2060.76, 2049.24)):
        t.lay("18_9", "border", (x, 24.0, -26.74), 0.0, seed=v)
    for key, floor, (x, z), (a, b) in (("18_9", 24.0, (2055.0, -12.0), (0, -1)), ("18_9", 24.0, (2041.0, -35.0), (1, 0)), ("18_9", 24.0, (2071.0, -35.0), (-1, 0)),
                                       ("18_10", 19.0, (2220.0, 64.0), (0, -1))):
        n, r = np.array([a, 0.0, b]), np.array([-b, 0.0, a])
        yaw = math.atan2(-a, -b)
        run = []
        for k in np.arange(-9, 9.01, 0.25):
            p = np.array([x, 0, z]) + r * k
            low = [t.hits.ray((p[0], floor + h, p[2]), n, 20.0) for h in (0.15, 0.42)]
            far = max(v[0] for v in low)
            run.append((k, far) if low[0][1] >= 0 and low[1][1] >= 0 and 5.5 < far < 16.0 else None)
        start = None
        for k in range(len(run) + 1):
            same = k < len(run) and run[k] and (start is None or abs(run[k][1] - run[start][1]) < 0.12)
            if start is None:
                start = k if same else None
            elif not same:
                long = (k - 1 - start) * 0.25
                if long >= 0.75:
                    m = (run[start][0] + run[k - 1][0]) / 2
                    p = np.array([x, 0, z]) + r * m + n * min(v[1] for v in run[start:k])
                    p[1] = float(ground(t.h, p[0], p[2])) - 0.02
                    t.lay(key, "footing", p, yaw, long + 0.2, k)
                start = k if k < len(run) and run[k] else None


def main():
    def floor(self, p, about):
        d = self.hits.ray((p[0], about + 1.2, p[2]), (0, -1, 0), 2.4)
        return max(float(ground(self.h, p[0], p[2])), about + 1.2 - d[0] if d[1] >= 0 else -1e9)
    Village.floor = floor
    yards = farms()
    t = Village({k for x, z, _ in yards for k in chunks_at(x, z, 40.0)})
    taken = busy(t)
    for spot in yards:
        farmyard(t, *spot, taken)
    gate(t)
    along(t, taken)
    fronts(t)
    inn(t, 16, -1266.0, 50.0, 459.0, lambda p: float(ground(t.h, p[0], p[2])) - 0.02)
    count = collections.Counter({k: 0 for k in KINDS})
    text = []
    t.out = {k: v for k, v in t.out.items() if v}
    for key, kinds in t.out.items():
        for kind, v in kinds.items():
            count[kind] += len(v) // 7
        text.append('"%s": {%s}' % (key, ", ".join('"%s": %s' % (k, json.dumps([int(x) if float(x).is_integer() else x for x in v], separators=(",", ":"))) for k, v in sorted(kinds.items()))))
    (DATA / "village_parts.json").write_text('{"note": "written by tools/world/village_parts.py",\n"chunks": %s,\n"parts": {\n%s\n}}\n' % (
        json.dumps({k: r["hash"] for k, r in t.rows.items() if k in t.out} | {r["id"]: r["tris"] for r in glb.shells() if r["id"] in t.out}), ",\n".join(text)))
    print(dict(count))
    if "--spots" in sys.argv:                    # where to look: piece, place, the way it faces
        for key, kinds in t.out.items():
            for kind, v in kinds.items():
                for k in range(0, len(v), 7):
                    print(kind, v[k:k + 5])


if __name__ == "__main__":
    main()
