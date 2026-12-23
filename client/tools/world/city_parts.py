#!/usr/bin/env python3
"""Where the City of Magic's fittings go: balcony sets, washing lines, chimneys, dormers, vanes, roof gardens, turrets,
stair towers, drainpipes, signs, buttresses and what is left standing by a street wall, each tested by rays and boxes
against the baked town so that nothing floats or cuts through anything. Writes data/city_parts.json for
systems/world/house_parts.gd; systems/world/house_kit.gd holds the shapes.

  uv run --with numpy --with pillow python tools/world/city_parts.py        (after city_houses.py and wall_frames.py)

parts: chunk key -> piece -> flat rows of seven: x, y, z (world metres), yaw, its measure (a chimney's lift to the ridge,
a dormer's slope, a pipe's height, a line's length, a stair tower's height to the eave, in metres), the roof's pigment
0xRRGGBB, seed 0 .. 255. towers: house -> where along its back wall (x, metres, as seen from there) a stair tower stands,
piers: house -> its faces with a buttress at either end: facades.gd paints no window behind them."""
import collections
import json
import math
import re
import sys
from pathlib import Path

import numpy as np
from PIL import Image

import glb
from hits import Hits

ROOT = Path(__file__).resolve().parents[2]
DATA = ROOT / "data"
FLOOR, FH = 3.9, 3.15
STEP = 0.25                 # washing lines come in lengths this far apart, their ends in the wall
STREET = 30.0
BALCONY = ["bal_garden", "bal_linen", "bal_parlour", "bal_herbs", "bal_witch", "bal_garden", "bal_parlour"]


def rnd(*k):
    h = 2166136261
    for v in k:
        h = ((h ^ (int(v) & 0xffffffff)) * 16777619) & 0xffffffff
        h ^= h >> 15
    return ((h * 2246822519 & 0xffffffff) >> 8) / 0xffffff


class Town:
    def __init__(self):
        self.houses = json.loads((DATA / "city_houses.json").read_text())["houses"]
        keys = {h["c"] for h in self.houses}
        self.rows = {k: r for k, r in glb.chunks().items() if k in keys}
        tri, mat, tint = [], [], []
        for r in [*self.rows.values(), *glb.shells()]:
            if "centre" not in r and r["box"][0][0] > -1800:
                continue
            for s in glb.surfaces(r):
                tri.append(s["pos"][s["idx"]])
                mat.append(np.full(len(s["idx"]), s["mat"]))
                tint.append(np.ones((len(s["idx"]), 3)) if s["col"] is None else s["col"][s["idx"]][:, :, :3].mean(1))
        self.hits = Hits(np.concatenate(tri), np.concatenate(mat))
        self.tint = np.concatenate(tint)
        self.roof = glb.kinds("tile")
        self.frames = np.asarray(Image.open(ROOT / "render/tex/wall_frames.png")).astype(int)
        table = re.search(r"KILN\[8\] = \{(.*?)\};", (ROOT / "render/wall.gdshaderinc").read_text(), re.S)[1]
        self.kiln = np.array([[float(v) for v in m.split(",")] for m in re.findall(r"vec3\((.*?)\)", table)])
        self.keep, self.zones = story()
        self.out = {k: collections.defaultdict(list) for k in sorted(keys)}
        self.taken = []                         # what is placed already: middle, reach
        self.signed = set()                     # houses with a board of the bake's
        self.towers = {}                        # house -> where its stair tower stands along the back wall
        self.piers = {}                         # house -> its faces with buttresses

    def put(self, i, kind, p, yaw, measure=0.0, reach=0.0, pigment=0, seed=None):
        if reach:
            self.taken.append((*p, reach))
        if seed is None:
            seed = int(rnd(i, sum(map(ord, kind)), round(p[1] * 10), round(p[0] * 10)) * 255)
        self.out[self.houses[i]["c"]][kind] += [round(float(v), 2) for v in p] + [round(float(yaw) % math.tau, 3),
            round(float(measure), 2), pigment, seed]

    def clear(self, p, reach):
        return all(math.dist(p, t[:3]) > reach + t[3] for t in self.taken) and all(math.dist(p, k) > reach + 2.0 for k in self.keep)

    def free(self, i, f, x=0.0, s=0):
        """Open metres (0 .. 12) before storey s of face f of house i, x of its width to the right of the middle: 0 is a
        party wall, which rays from the next house's hollow inside would take for a wall on the street."""
        row = self.houses[i]["free"][f]
        return "0123456789abcdefghijklmno".index(row[3 * min(s, len(row) // 3 - 1) + min(2, max(0, round(x * 2.8) + 1))]) * 0.5

    def staged(self, p, *zones):
        """In a place that belongs to the story: the roof she falls on, the way she flies there."""
        return any(z["id"] in zones and math.hypot(p[0] - z["x"], p[2] - z["z"]) < z["r"] and z["y0"] <= p[1] <= z["y1"] for z in self.zones)

    def pigment(self, p):
        """What render/toon.gdshader paints the roof under p with, 0xRRGGBB sRGB: the kiln its number in the frame map picks."""
        m, mat, _ = self.hits.ray(np.add(p, (0, 0.6, 0)), (0, -1, 0), 4.0)
        c = self.tint[self.hits.struck] if mat in self.roof else np.array([0.55, 0.15, 0.07])
        x, z = p[0] + 2560, p[2] + 2560
        i, j = int(x // 256), int(z // 256)
        t = self.frames[j, i * 3:i * 3 + 3, :3]
        a, b = t[:, 0] << 4 | t[:, 1] >> 4, (t[:, 1] & 15) << 8 | t[:, 2]
        u, v = int((x - i * 256 + 4 - a[0] / 2) * 2), int((z - j * 256 + 4 - b[0] / 2) * 2)
        r, g, b_, _ = self.frames[b[1] + self.frames.shape[0] // 2 + v, a[1] + u]
        eave, rise = (r << 3 | g >> 5) - 250, (g & 31) << 1 | b_ >> 7
        k = 52.9829189 * (((eave + 3) * 0.06711056 + (rise + 3) * 0.00583715) % 1.0) % 1.0
        light = float(np.dot(c, (0.2126, 0.7152, 0.0722)))
        if c[0] < c[2] * 1.3:
            c = c * (np.array([0.84, 0.98, 1.10]) + (np.array([1.16, 1.03, 1.06]) - (0.84, 0.98, 1.10)) * (k * 7 % 1))
        elif not self.frames[b[1] + v, a[1] + u, 3] & 127 == 127:
            c = self.kiln[int(k * 7.99)] * min(max(light / 0.21, 0.85), 1.15)
        s = np.clip(np.where(c < 0.0031308, 12.92 * c, 1.055 * np.maximum(c, 1e-9) ** (1 / 2.4) - 0.055), 0, 1)
        return int("".join("%02x" % round(v * 255) for v in s), 16)

    def empty(self, c, size, yaw):
        return not len(self.hits.box(c, size, yaw))


def story():
    """Where people of the story stand (nothing may come within two metres), and the zones that belong to it."""
    out = []

    def walk(o):
        if isinstance(o, dict):
            if isinstance(o.get("x"), (int, float)) and isinstance(o.get("z"), (int, float)):
                y = o.get("y", 0.0)
                out.append((o["x"], y if y > 20 else STREET + y, o["z"]))
            for k, v in o.items():
                if k not in ("roads", "ROADS", "CITY_LIFE"):
                    walk(v)
        elif isinstance(o, list):
            for v in o:
                walk(v)

    for f in (glb.WORLD / "anchors.json", DATA / "story/ep2/places.json", DATA / "gen/story.mages-beats.json", DATA / "gen/journey-map.json"):
        walk(json.loads(f.read_text()))
    zones = json.loads((DATA / "gen/city-life.json").read_text())["CITY_LIFE"]["keepOut"]
    return out, [{"id": "", **z} for z in zones]


class Spot:
    """A house's own axes: x along its street front, y over the street, z out towards the street."""

    def __init__(self, h):
        self.h, self.yaw = h, h["yaw"]
        self.c, self.s = math.cos(self.yaw), math.sin(self.yaw)

    def at(self, x, y, z):
        h = self.h
        return np.array([h["p"][0] + x * self.c + z * self.s, h["y"] + y, h["p"][1] - x * self.s + z * self.c])


def balconies(t):
    for i, h in enumerate(t.houses):
        o = Spot(h)
        for k, (x, y, _, _) in enumerate(h.get("bal", [])):
            z = h["a"][1] / 2 + 0.8
            down = [t.hits.ray(o.at(x + d, y + 0.75, z), (0, -1, 0), 2.0)[0] for d in (-0.5, 0.0, 0.5)]
            floor = y + 0.75 - float(np.median(down))
            far = [t.hits.ray(o.at(x + d, floor + 0.92, z), (o.s, 0, o.c), 2.0)[0] for d in (-0.9, 0.35, 0.9)]
            rail = z + min(far)                          # the inner side of the hand rail
            if not 0.2 < min(far) < 1.7 or abs(floor - y) > 0.35:
                continue
            back = rail - 1.46                           # the wall side of the slab
            if rnd(i, k, 1) < 0.10 or not t.empty(o.at(x, floor + 0.55, back + 1.76), (3.3, 1.0, 0.34), o.yaw):
                continue
            p = o.at(x, floor, back)
            if t.staged(p, "roof", "crash1") or not t.clear(p, 0.5):
                continue
            kind = BALCONY[int(rnd(i, k, 2) * len(BALCONY))]
            if rnd(i, k, 3) < 0.42 and t.empty(o.at(x, floor + 2.42, back + 0.86), (3.3, 0.8, 1.0), o.yaw):
                t.put(i, "awning", p, o.yaw)
            t.put(i, kind, p, o.yaw)


def roofs(t):
    for i, h in enumerate(t.houses):
        o = Spot(h)
        kind, rise = h["roof"]
        b = h["b"] or h["a"]
        w, d, lean = b[0], b[1], h["j"] if h["b"] else 0.0
        top = FLOOR + (h["a"][2] + (h["b"][2] if h["b"] else 0)) * FH
        if t.staged(o.at(0, top, lean), "roof"):
            continue

        def surface(x, z, high=2.5):
            """Height of the open roof there, or None where something else lies on it."""
            m, mat, up = t.hits.ray(o.at(x, top + rise + high, z), (0, -1, 0), rise + high + 1.5)
            return (top + rise + high - m, up) if mat in t.roof else (None, up)

        if kind in ("gable", "side"):
            across, along = (w, d) if kind == "gable" else (d, w)
            place = (lambda a, l: (a, l + lean)) if kind == "gable" else (lambda a, l: (l, a + lean))
            # a chimney beside the ridge
            for k in range(6):
                a, l = (0.10 + 0.14 * rnd(i, k, 10)) * across * (1 if rnd(i, k, 11) < 0.5 else -1), (rnd(i, k, 12) - 0.5) * (along - 2.0)
                x, z = place(a, l)
                y = surface(x, z)[0]
                if y is None:
                    continue
                lift = top + rise - y
                p = o.at(x, y, z)
                if t.empty(p + (0, 1.35 + 0.5 * lift, 0), (1.05, 1.1 + lift, 0.75), o.yaw) and t.clear(p, 0.9):
                    t.put(i, "stack", p, o.yaw + (math.pi / 2 if kind == "gable" else 0), lift, 0.9)
                    break
            # dormers look out over the eaves: to the street, and to the side where the neighbour is lower
            slope = math.atan2(rise, across / 2)
            for side in (1, -1):
                n = max(1, int(along / 3.4))
                for k in range(n):
                    if rnd(i, side + 2, k, 13) < (0.30 if kind == "side" and side > 0 else 0.55):
                        continue
                    a, l = side * across * 0.5 * 0.62, ((k + 0.5) / n - 0.5) * (along - 1.6)
                    x, z = place(a, l)
                    y = surface(x, z)[0]
                    if y is None or rise < 3.6:
                        continue
                    face = o.yaw + (math.pi / 2 * side if kind == "gable" else (0 if side > 0 else math.pi))
                    n_ = (math.sin(face), math.cos(face))
                    p = o.at(x, y, z)
                    q = p + (0.25 * n_[0], 1.0, 0.25 * n_[1])
                    if t.empty(q, (1.7, 1.5, 0.5), face) and t.hits.ray(p + (n_[0] * 0.4, 1.0, n_[1] * 0.4), (n_[0], 0, n_[1]), 6.0)[0] > 3.0 and t.clear(p, 1.1):
                        t.put(i, "dormer", p, face, math.tan(slope), 1.1, t.pigment(p))
            # a vane or a finial over the street gable, or in the middle of the ridge
            x, z = place(0.0, along / 2 + 0.12 if kind == "gable" else 0.0)
            m, mat, _ = t.hits.ray(o.at(x, top + rise + 3.0, z), (0, -1, 0), 4.5)
            p = o.at(x, top + rise + 3.0 - m, z)
            if mat >= 0 and 1.0 < m < 3.6 and t.clear(p, 0.6) and t.empty(p + (0, 1.3, 0), (1.2, 2.2, 1.2), o.yaw):
                t.put(i, "vane" if rnd(i, 14) < 0.45 else "finial", p, rnd(i, 15) * math.tau, reach=0.5)
        elif kind == "hip":
            m, mat, _ = t.hits.ray(o.at(0.0, top + rise + 4.0, lean), (0, -1, 0), 6.0)
            p = o.at(0.0, top + rise + 4.0 - m, lean)
            if mat >= 0 and t.empty(p + (0, 1.3, 0), (1.2, 2.2, 1.2), o.yaw):
                t.put(i, "mast" if rnd(i, 16) < 0.55 else "vane", p, o.yaw + 0.3 * rnd(i, 17), reach=0.5)
        else:
            # a flat roof is somebody's garden
            found = 0
            for k in range(14):
                x, z = (rnd(i, k, 20) - 0.5) * (w - 3.4), (rnd(i, k, 21) - 0.5) * (d - 3.2) + lean
                m, mat, up = t.hits.ray(o.at(x, top + 5.0, z), (0, -1, 0), 6.5)
                p = o.at(x, top + 5.0 - m, z)
                big = found == 0
                size = (3.3, 2.5, 2.7) if big else (1.7, 2.9, 1.7)
                if mat < 0 or up < 0.98 or not t.clear(p, 2.0 if big else 1.2):
                    continue
                if t.empty(p + (0, size[1] / 2 + 0.06, 0), size, o.yaw):
                    t.put(i, "arbour" if big else "loft" if rnd(i, 22) < 0.55 else "scope", p, o.yaw, reach=2.0 if big else 1.2)
                    found += 1
                    if found == 2:
                        break


def lines(t):
    """Washing between houses that look at each other across a lane, over everybody's head."""
    for i, h in enumerate(t.houses):
        o = Spot(h)
        for f in range(4):
            block = h["a"]
            half, wide = (block[1], block[0]) if f % 2 == 0 else (block[0], block[1])
            fy = o.yaw + f * math.pi / 2
            n, r = np.array([math.sin(fy), 0, math.cos(fy)]), np.array([math.cos(fy), 0, -math.sin(fy)])
            for s in range(1, h["a"][2] + 1):
                for part in (0, 1):
                    if rnd(i, f, s, part, 30) > 0.22:
                        continue
                    x = (part - 0.5) * wide * (0.35 + 0.3 * rnd(i, f, s, part, 31))
                    p = o.at(0, FLOOR + (s - 1) * FH + 2.55, 0) + r * x + n * (half / 2 + 0.1)
                    m, mat, on = t.hits.ray(p, n, 9.5)
                    q = p + n * (m / 2)
                    if mat < 0 or m < 3.4 or on < 0.80 or not t.clear(q, 5.4) or t.staged(q, "roof", "crash1", "", "shop"):
                        continue
                    mid = p + n * (m / 2) - (0, 0.85, 0)
                    if t.empty(mid, (0.7, 1.9, m - 0.5), fy) and t.hits.ray(p + (0, 0, 0), -n, 0.5)[1] >= 0:
                        t.put(i, "wash" if rnd(i, f, s, part, 32) < 0.72 else "flags", q, fy + math.pi / 2, math.ceil((m + 0.08) / STEP) * STEP, 2.6)


def walls(t):
    for i, h in enumerate(t.houses):
        o = Spot(h)
        a, b = h["a"], h["b"] or h["a"]
        top = FLOOR + (h["a"][2] + (h["b"][2] if h["b"] else 0)) * FH
        lean = h["j"] if h["b"] else 0.0
        # a rain pipe down one corner of the street front, from the eave to the shop floor's cornice
        for side in ((1, -1) if rnd(i, 40) < 0.5 else (-1, 1)):
            x = side * (min(a[0], b[0]) / 2 - 0.13)
            z = max(a[1] / 2, b[1] / 2 + lean) + 0.21     # before the storeys' beams
            low, high = FLOOR + 0.35, top - 0.35
            if h.get("tur") == side or h["roof"][0] == "gable" and rnd(i, 41) < 0.5:
                continue
            if t.empty(o.at(x, (low + high) / 2, z), (0.17, high - low, 0.15), o.yaw):
                t.put(i, "pipe", o.at(x, low, z), o.yaw, high - low)
                break
        # a hanging sign over a shop that has no board, or beside a craftsman's door
        if i not in t.signed and ("shop" in h or rnd(i, 42) < 0.20 and "door" in h):
            x0, wide = h["shop"][:2] if "shop" in h else (h["door"][0], 1.2)
            for side in (1, -1):
                x, y = x0 + side * (wide / 2 + 0.32), 3.62
                m, mat, on = t.hits.ray(o.at(x, y, a[1] / 2 + 1.4), (-o.s, 0, -o.c), 3.6)
                z = a[1] / 2 + 1.4 - m
                if mat < 0 or on < 0.95 or abs(x) > a[0] / 2 - 0.1:
                    continue
                if t.empty(o.at(x, y - 0.32, z + 0.60), (0.16, 0.95, 1.05), o.yaw):
                    t.put(i, "sign", o.at(x, y, z), o.yaw, seed=h["shop"][2] if "shop" in h else 6 + int(rnd(i, 43) * 9.99))
                    break
        # a turret on a corbel at a free corner, where the bake gave none
        if h["b"] and "tur" not in h and h["roof"][0] != "flat" and rnd(i, 44) < 0.5:
            for side in (1, -1):
                y = top - FH - 0.3
                p = o.at(side * b[0] / 2, y, b[1] / 2 + lean)
                out = np.array([side * o.c + o.s, 0, -side * o.s + o.c]) / math.sqrt(2)
                if t.empty(p + out * 1.15 + (0, 1.6, 0), (1.3, 6.4, 1.0), math.atan2(out[0], out[2])) and t.clear(p, 2.5):
                    x, z = side * (b[0] / 2 - 0.9), b[1] / 2 + lean - 0.9
                    t.put(i, "turret", p, o.yaw + side * math.pi / 4, reach=2.0, pigment=t.pigment(o.at(x, top + 3.0, z)))
                    break


def stairs(t):
    """Round stair towers against the backs of tall houses, from the paving to a lantern room over the eaves: where the wall
    is free from top to bottom, the lane before it stays wide and no broom road runs."""
    life = json.loads((DATA / "gen/city-life.json").read_text())["CITY_LIFE"]
    ways = [(np.array(s, float), 2.6) for s in life["streets"]] + [(np.array(s["pts"], float), s["width"] / 2 + 1.5) for s in life["skyLanes"]]
    trim = json.loads((DATA / "window_trim.json").read_text())
    busy = [(r["centre"][0] + d[0], r["centre"][1] + d[2]) for key, r in t.rows.items()
            for kind in ("doors", "shop_fronts", "book_carts") for d in trim.get(key, {}).get(kind, [])]
    for i, h in enumerate(t.houses):
        b, floors = h["b"] or h["a"], h["a"][2] + (h["b"][2] if h["b"] else 0)
        if floors < 3 or h["roof"][0] == "flat" or rnd(i, 70) < 0.25:
            continue
        o, eave, yaw = Spot(h), FLOOR + floors * FH, h["yaw"] + math.pi
        n, r = np.array([math.sin(yaw), 0, math.cos(yaw)]), np.array([math.cos(yaw), 0, -math.sin(yaw)])
        best = (0.0,)
        for k in range(-2, 3):
            off = k * (b[0] / 2 - 1.3) / 2
            q = o.at(0, 0, 0) + r * off + n * (b[1] / 2 - (h["j"] if h["b"] else 0.0) + 2.4)
            q[1] = STREET
            if min(t.free(i, 2, off / b[0], s) for s in range(floors + 1)) < 3.0:
                continue
            if any(gap(s, q[::2] - n[::2] * 2.2) < w for s, w in ways) or t.hits.ray(q - n * 1.0 + (0, 1.4, 0), n, 9.0)[0] < 3.4:
                continue
            hit = [t.hits.ray(q + r * x + (0, y, 0), -n, 3.6) for x in (-0.95, 0, 0.95) for y in np.arange(0.6, eave - 0.7, 1.45)]
            m = min(v[0] for v in hit)
            if any(v[1] < 0 for v in hit) or max(v[0] for v in hit) - m > 0.80 or m < 1.9:
                continue
            p = q - n * m
            c = p + n * 0.2
            over = t.hits.mat[t.hits.box(p + n * 0.85 + (0, eave + 3.6, 0), (2.9, 5.6, 1.3), yaw)]
            if not np.isin(over, list(t.roof)).all() or not t.empty(p + n * 0.74 + (0, eave / 2 - 0.2, 0), (2.3, eave - 1.2, 1.24), yaw):
                continue
            down = [t.hits.ray(p + r * x + n * z + (0, 1.0, 0), (0, -1, 0), 1.6) for x in (-1.0, 0, 1.0) for z in (0.1, 1.3)]
            low, high = min(v[0] for v in down), max(v[0] for v in down)
            if any(v[2] < 0.99 for v in down) or high - low > 0.06:
                continue
            lane, air = (min(t.hits.ray(p + r * x + n * 1.36 + (0, y, 0), n, 9.0)[0] for x in (-1.1, 0, 1.1) for y in ys)
                         for ys in ((0.4, 1.4, 2.4), np.arange(4.0, eave + 5.0, 1.6)))
            tall = [c + (0, y, 0) for y in np.arange(1.0, eave + 6.0, 1.5)]
            if lane < 3.4 or air < 1.6 or any(math.hypot(d[0] - c[0], d[1] - c[2]) < 2.4 for d in busy) or not all(t.clear(v, 1.4) for v in tall) \
                    or any(t.staged(v, "roof", "crash1", "inn", "shop") for v in tall):
                continue
            best = max(best, (lane + 0.6 * air + 2.0 * rnd(i, k, 71), off, p + (0, 1.0 - high, 0)), key=lambda s: s[0])
        if len(best) > 1:
            _, off, p = best
            t.towers[i] = round(float(off), 2)
            t.put(i, "stair", p, yaw, eave - 0.04, pigment=t.pigment(o.at(-off, eave + 3.0, -b[1] / 2 + (h["j"] if h["b"] else 0.0) + 0.9)))
            t.taken += [(*(p + n * 0.2 + (0, y, 0)), 1.4) for y in np.arange(0.0, eave + 6.0, 1.5)]


def gap(line, p):
    """Metres from a point to a line of points."""
    a, b = line[:-1], line[1:]
    d = b - a
    s = np.clip(((p - a) * d).sum(1) / np.maximum((d * d).sum(1), 1e-9), 0, 1)
    return np.linalg.norm(a + d * s[:, None] - p, axis=1).min()


def street(t):
    """Crates, barrels, tubs of flowers and posters along the walls: on level ground, with a lane left free before them,
    beside and not before doors, windows of shops and carts."""
    busy = []                                    # x, z, half the width to keep, and in front of it
    rows = json.loads((DATA / "window_trim.json").read_text())
    for key, r in t.rows.items():
        cx, cz = r["centre"]
        fit = rows.get(key, {})
        busy += [(cx + d[0], cz + d[2], 1.0) for d in fit.get("doors", [])]
        busy += [(cx + d[0], cz + d[2], 0.75 + d[4] / 2) for d in fit.get("shop_fronts", [])]
        busy += [(cx + d[0], cz + d[2], 1.1) for d in fit.get("book_carts", [])]
        for p in fit.get("panes", []):           # street.gd hangs its flower troughs there
            x, z = np.float32(p[0]), np.float32(p[2])
            if 1.42 < p[1] - STREET < 2.5 and 0.31 <= math.sin(float(x) * 8.1 + float(z) * 5.2) * 417.0 % 1.0 < 0.54:
                busy.append((cx + p[0], cz + p[2], 1.15))
    for i, h in enumerate(t.houses):
        o = Spot(h)
        a = h["a"]
        for f in range(4):
            half, wide = (a[1] / 2, a[0]) if f % 2 == 0 else (a[0] / 2, a[1])
            yaw = o.yaw + f * math.pi / 2
            n, r = np.array([math.sin(yaw), 0, math.cos(yaw)]), np.array([math.cos(yaw), 0, -math.sin(yaw)])
            for k in range(2):
                if rnd(i, f, k, 50) > (0.40, 0.17, 0.08, 0.17)[f]:
                    continue
                paper = rnd(i, f, k, 51) < 0.30
                w = 1.9 if paper else 1.34
                if wide < w + 0.6:
                    continue
                x = (rnd(i, f, k, 52) - 0.5) * (wide - w - 0.3)
                if t.free(i, f, x / wide) < 2.0:
                    continue
                q = o.at(0, 0, 0) + r * x + n * (half + 1.6)
                q[1] = STREET
                hit = [t.hits.ray(q + r * x + (0, y, 0), -n, 2.4) for x in (-w / 2, 0, w / 2) for y in ((0.75, 1.4, 2.4) if paper else (0.12, 0.5, 1.0))]
                m = min(v[0] for v in hit)
                if any(v[1] < 0 or v[2] < 0.995 for v in hit) or max(v[0] for v in hit) - m > (0.02 if paper else 0.16):
                    continue
                p = q + n * ((0.012 if f == 0 or not paper else 0.034) - m)      # facades.gd paints the sides 2.5 cm proud
                near = [b for b in busy if math.hypot(b[0] - p[0], b[1] - p[2]) < b[2] + w / 2]
                if near or not t.clear(p, 1.3 if paper else 1.6) or t.staged(p, "inn"):
                    continue
                if paper:
                    if t.empty(p + n * 0.09 + (0, 1.6, 0), (w, 1.9, 0.12), yaw):
                        t.put(i, "posters", p, yaw, reach=1.0)
                    continue
                down = [t.hits.ray(p + r * x + n * z + (0, 1.0, 0), (0, -1, 0), 1.6) for x in (-0.62, 0, 0.62) for z in (0.08, 0.66)]
                low, high = min(v[0] for v in down), max(v[0] for v in down)
                if any(v[2] < 0.99 for v in down) or high - low > 0.035:
                    continue
                p[1] += 1.0 - low - 0.5 * (high - low)
                lane = min(t.hits.ray(p + r * x + n * 0.75 + (0, y, 0), n, 4.0)[0] for x in (-0.6, 0.6) for y in (0.4, 1.4))
                if lane > 2.6 and t.empty(p + n * 0.38 + (0, 0.62, 0), (1.34, 1.10, 0.66), yaw):
                    t.put(i, ("crates", "barrels", "tubs", "tubs")[int(rnd(i, f, k, 53) * 3.99)], p, yaw, reach=1.2)


def piers(t):
    """Buttresses at both ends of a side or a back that looks into a lane: stepped shoulders in the row of plain walls."""
    doors = [(r["centre"][0] + d[0], r["centre"][1] + d[2]) for key, r in t.rows.items()
             for d in json.loads((DATA / "window_trim.json").read_text()).get(key, {}).get("doors", [])]
    for i, h in enumerate(t.houses):
        o, a = Spot(h), h["a"]
        for f in (1, 2, 3):
            half, wide = (a[1] / 2, a[0]) if f == 2 else (a[0] / 2, a[1])
            lanes = [t.free(i, f, x) for x in (-0.36, 0.0, 0.36)]
            if h["c"].startswith("shell") or wide < 6.0 or min(lanes) < 3.0 or max(lanes) > 8.0 or rnd(i, f, 61) > 0.62:
                continue
            yaw = o.yaw + f * math.pi / 2
            n, r = np.array([math.sin(yaw), 0, math.cos(yaw)]), np.array([math.cos(yaw), 0, -math.sin(yaw)])
            spots = []
            for side in (-1, 1):
                q = o.at(0, 0, 0) + r * side * (wide / 2 - 0.46) + n * (half + 1.6)
                q[1] = STREET
                hit = [t.hits.ray(q + r * x + (0, y, 0), -n, 2.4) for x in (-0.36, 0, 0.36) for y in (0.9, 2.0, 3.3)]
                m = max(v[0] for v in hit)
                if any(v[1] < 0 or v[2] < 0.995 for v in hit) or m - min(v[0] for v in hit) > 0.03:
                    continue
                p = q - n * m
                floor, _, up = t.hits.ray(p + n * 0.45 + (0, 1.0, 0), (0, -1, 0), 1.6)
                p[1] += 1.0 - floor
                lane = min(t.hits.ray(p + r * x + n * 0.75 + (0, y, 0), n, 4.0)[0] for x in (-0.4, 0.4) for y in (0.4, 1.4))
                if up > 0.99 and lane > 2.5 and t.empty(p + n * 0.45 + (0, 1.95, 0), (0.88, 3.4, 0.56), yaw) and t.clear(p + (0, 0.6, 0), 0.75) \
                        and not t.staged(p, "inn") and all(math.hypot(d[0] - p[0], d[1] - p[2]) > 1.4 for d in doors):
                    spots.append(p)
            if len(spots) == 2:
                t.piers.setdefault(i, []).append(f)
                for p in spots:
                    t.put(i, "buttress", p, yaw, reach=0.55, seed=int(rnd(i, 63) * 2.99))


def boards(t):
    """The bake's own shop boards are blank: 0.52 x 0.33 m on an iron arm, found by their size and colour."""
    k = np.nonzero(np.isin(t.hits.mat, list(glb.kinds("paint"))))[0]
    p = t.hits.tri[k]
    tall, run = np.ptp(p[:, :, 1], axis=1), np.hypot(np.ptp(p[:, :, 0], axis=1), np.ptp(p[:, :, 2], axis=1))
    ok = (abs(tall - 0.33) < 0.012) & (abs(run - 0.52) < 0.02) & (t.tint[k].min(1) > 0.55)
    seen = []
    for tri in p[ok]:
        c, n = (tri.min(0) + tri.max(0)) / 2, np.cross(tri[1] - tri[0], tri[2] - tri[0])
        if all(math.dist(c, s) > 0.3 for s in seen):
            seen.append(c)
            n /= np.linalg.norm(n)
            i = min(range(len(t.houses)), key=lambda i: math.hypot(t.houses[i]["p"][0] - c[0], t.houses[i]["p"][1] - c[2]))
            t.put(i, "board", c - n * 0.038, math.atan2(n[0], n[2]), seed=t.houses[i]["shop"][2] if "shop" in t.houses[i] else 6 + i % 10)
            t.signed.add(i)


def orbs(t):
    """The brass that holds the two great orbs at the foot of the steps."""
    for x, y, z in ((-2165.4, 34.0, -555.0), (-2154.6, 34.0, -555.0)):
        key = next(k for k, r in t.rows.items() if abs(r["centre"][0] - x) < 128 and abs(r["centre"][1] - z) < 128)
        t.out[key]["cradle"] += [x, y, z, 0, 0, 0, 0]


def inn(t, first, x, y, z, soil=None):
    """The shop floor of an inn, which the bake left as bare plaster: timber (house_kit.gd _inn), field stones along the foot,
    a climbing rose at the street corners and what stands under the windows, where there is room for it. first: the shell
    of its west wall; then come the back, the east wall and the street front. soil(p): the ground where nothing is paved."""
    for key, yaw, out in ((first + 3, 0.0, 10.74), (first, -math.pi / 2, 8.24), (first + 2, math.pi / 2, 8.24)):
        n, r = np.array([math.sin(yaw), 0.0, math.cos(yaw)]), np.array([math.cos(yaw), 0.0, -math.sin(yaw)])
        wall = np.array([x, y, z]) + n * out
        rows = t.out.setdefault("shell_%d" % key, collections.defaultdict(list))

        def lay(kind, p, measure=0.0, seed=0):
            rows[kind] += [round(float(v), 2) for v in p] + [round(yaw % math.tau, 3), round(measure, 2), 0, seed]

        lay("inn", wall, seed=int(yaw != 0))
        street = -1 if yaw > 0 else 1                    # which way along a side wall the street front lies
        if yaw:
            lay("creeper", wall + r * street * 9.02 + (0, 0.50, 0), 4.0, 1)          # out of the top of the stones
        for a, b in ((-10.4, 10.6),) if yaw else ((-7.95, -2.62), (2.62, 7.95)):
            lay("footing", wall + r * (street if yaw else 1) * (a + b) / 2, b - a, key)
        for off, kind in ((6.72, "bench"), (4.80, "barrels"), (2.90, "crates"), (-6.72, "tubs")) if yaw else ((-5.12, "bench"), (5.12, "bench"), (3.40, "tubs"), (-3.40, "tubs"), (7.0, "barrels")):
            p = wall + r * (street if yaw else 1) * off + n * 0.17
            down = [t.hits.ray(p + r * a + n * b + (0, 1.0, 0), (0, -1, 0), 1.6)[0] for a in (-0.62, 0, 0.62) for b in (0.08, 0.66)]
            p[1] += 1.0 - min(down)
            if soil:
                p[1] = max(p[1], soil(p))
            lane = min(t.hits.ray(p + r * a + n * 0.8 + (0, h, 0), n, 4.0)[0] for a in (-0.6, 0.6) for h in (0.4, 1.4))
            if max(down) - min(down) < 0.05 and lane > 2.4 and t.empty(p + n * 0.36 + (0, 0.62, 0), (1.62, 1.10, 0.66), yaw):
                lay(kind, p, seed=int(rnd(key, round(off * 10), 90) * 255))
            else:
                print("no room for", kind, "at shell", key, off, round(lane, 2))


def main():
    t = Town()
    boards(t)
    stairs(t)
    roofs(t)
    walls(t)
    balconies(t)
    lines(t)
    street(t)
    piers(t)
    orbs(t)
    inn(t, 11, -2119.0, STREET, -515.0)
    count = collections.Counter()
    text = []
    for key, kinds in t.out.items():
        for kind, v in kinds.items():
            count[kind] += len(v) // 7
        text.append('"%s": {%s}' % (key, ", ".join('"%s": %s' % (k, json.dumps([int(x) if float(x).is_integer() else x for x in v], separators=(",", ":"))) for k, v in sorted(kinds.items()))))
    doc = '{"note": "written by tools/world/city_parts.py",\n"towers": %s,\n"piers": %s,\n"chunks": %s,\n"parts": {\n%s\n}}\n' % (json.dumps(t.towers), json.dumps(t.piers),
        json.dumps({k: r["hash"] for k, r in t.rows.items()} | {r["id"]: r["tris"] for r in glb.shells() if r["id"] in t.out}), ",\n".join(text))
    (DATA / "city_parts.json").write_text(doc)
    if "--spots" in sys.argv:                    # where to look: piece, place, the way it faces
        for key, kinds in t.out.items():
            for kind in ("crates", "barrels", "tubs", "posters", "board"):
                v = kinds.get(kind, [])
                for k in range(0, len(v), 7):
                    print(kind, v[k:k + 4], v[k + 6])
    print(sum(count.values()), "parts", dict(count), len(doc) // 1024, "KB")


if __name__ == "__main__":
    main()
