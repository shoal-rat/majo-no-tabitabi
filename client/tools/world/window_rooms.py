#!/usr/bin/env python3
"""The panes of the baked houses, so that systems/world/window_rooms.gd can put a room behind each: every upright piece of
glass-coloured paint that looks into the open, grouped into windows. Writes data/window_rooms.json:

  {chunk or shell: {"hash": the bake's, "w": [[x, floor y, z, yaw, half width, sill, head, [pane outline u, v, ...], ...]]}}

x, z: the window's middle relative to the chunk's centre (a shell: its own origin); the floor lies 0.95 m under the sill, where a
room's floor would be; an outline runs round one pane, u right of the middle and v over that floor.

  uv run --with numpy --with scipy python tools/world/window_rooms.py"""
import json
import math
from pathlib import Path

import numpy as np

import glb
from hits import Hits

OUT = Path(__file__).resolve().parents[2] / "data/window_rooms.json"
PROUD = 0.008          # metres the room stands before the bake's own pane
SILL = 0.95


def hull(p):
    """Convex outline, counter-clockwise (Andrew's chain)."""
    p = sorted(map(tuple, p))
    out = []
    for run in (p, p[::-1]):
        part = []
        for q in run:
            while len(part) > 1 and (part[-1][0] - part[-2][0]) * (q[1] - part[-2][1]) - (part[-1][1] - part[-2][1]) * (q[0] - part[-2][0]) <= 1e-7:
                part.pop()
            part.append(q)
        out += part[:-1]
    return np.array(out)


def panes(surface, paint):
    """Upright glass-coloured polygons: normal, corners in order."""
    if surface["mat"] not in paint or surface["col"] is None:
        return
    idx = surface["idx"]
    c = surface["col"][idx][:, :, :3].mean(1)
    n = np.cross(surface["pos"][idx[:, 1]] - surface["pos"][idx[:, 0]], surface["pos"][idx[:, 2]] - surface["pos"][idx[:, 0]])
    size = np.linalg.norm(n, axis=1)
    ok = (c[:, 2] > 0.10) & (c[:, 2] > 1.32 * c[:, 0]) & (c[:, 2] > 1.06 * c[:, 1]) & (size > 0.004) & (abs(n[:, 1]) < 0.02 * np.maximum(size, 1e-9))
    who = np.flatnonzero(ok)
    if not len(who):
        return
    n = n[who] / size[who, None]
    tri = np.round(surface["pos"][idx[who]], 3)
    # triangles that share a corner and a plane make one polygon
    ids, seen = list(range(len(who))), {}

    def root(a):
        while ids[a] != a:
            ids[a] = ids[ids[a]]
            a = ids[a]
        return a

    for k, t in enumerate(tri):
        for p in t:
            key = (*p, *np.round(n[k], 2) + 0.0)
            if key in seen:
                ids[root(k)] = root(seen[key])
            else:
                seen[key] = k
    group = {}
    for k in range(len(who)):
        group.setdefault(root(k), []).append(k)
    for ks in group.values():
        pts = np.unique(tri[ks].reshape(-1, 3), axis=0)
        nn = n[ks[0]]
        run = np.array([nn[2], 0.0, -nn[0]])
        uv = hull(np.stack([pts @ run, pts[:, 1]], 1))
        if len(uv) < 3 or np.ptp(uv[:, 0]) < 0.10 or np.ptp(uv[:, 1]) < 0.10 or np.ptp(uv[:, 0]) > 4.5 or np.ptp(uv[:, 1]) > 4.5:
            continue
        area = 0.5 * abs(np.dot(uv[:, 0], np.roll(uv[:, 1], -1)) - np.dot(uv[:, 1], np.roll(uv[:, 0], -1)))
        whole = sum(size[who[k]] for k in ks) * 0.5
        if area < 0.75 * whole or area > 1.35 * whole or area < 0.05:      # a ring or a lattice
            continue
        yield nn, float(pts @ nn @ np.ones(len(pts)) / len(pts)), uv


def windows(found):
    """Panes of one plane that lie less than a glazing bar's width apart make a window."""
    left = list(found)
    while left:
        n, d, uv = left.pop()
        group, lo, hi, grew = [uv], uv.min(0), uv.max(0), True
        while grew:
            grew = False
            for k in range(len(left) - 1, -1, -1):
                m, e, v = left[k]
                if np.dot(m, n) > 0.999 and abs(e - d) < 0.03 and (v.min(0) < hi + 0.14).all() and (v.max(0) > lo - 0.14).all():
                    group.append(v)
                    lo, hi, grew = np.minimum(lo, v.min(0)), np.maximum(hi, v.max(0)), True
                    left.pop(k)
        yield n, d, lo, hi, group


def bake():
    paint = glb.kinds("paint")
    out, count = {}, {}
    rows = [(k, r, r["hash"], np.array([r["centre"][0], 0.0, r["centre"][1]])) for k, r in glb.chunks().items()]
    rows += [(r["id"], r, r.get("tris"), np.array([r["transform"][9], 0.0, r["transform"][11]])) for r in glb.shells()]
    for key, row, stamp, origin in rows:
        found, tris = [], []
        for s in glb.surfaces(row):
            found += panes(s, paint)
            tris.append(s["pos"][s["idx"]])
        if not found:
            continue
        hits = Hits(np.concatenate(tris), np.zeros(sum(len(t) for t in tris), int))
        shell = "centre" not in row
        kept = []
        for n, d, lo, hi, group in windows(found):
            run = np.array([n[2], 0.0, -n[0]])
            mid = (lo + hi) * 0.5
            at = run * mid[0] + n * d
            open_ = 0
            for a, b in ((0, 0), (-0.3, -0.3), (0.3, -0.3), (0.3, 0.3), (-0.3, 0.3)):
                q = mid + (hi - lo) * (a, b)
                p = run * q[0] + n * (d + 0.02) + np.array([0, q[1], 0])
                open_ += hits.ray(p, n, 3.0)[0] > (3.0 if shell else 0.45)
            floor = lo[1] - SILL
            spot = at + n * PROUD - origin
            if open_ < 3 or shell and spot @ n < 0:                         # a shell is one wall of a room: only its outside
                continue
            kept.append([round(float(spot[0]), 3), round(float(floor), 3), round(float(spot[2]), 3), round(math.atan2(n[0], n[2]), 4),
                         round(float(hi[0] - lo[0]) / 2, 3), SILL, round(float(hi[1] - floor), 3),
                         [[round(float(v), 3) for p in g for v in (p[0] - mid[0], p[1] - floor)] for g in group]])
        if kept:
            out[key] = {"hash": stamp, "w": sorted(kept, key=lambda w: w[:3])}
            count[key] = len(kept)
    OUT.write_text(json.dumps(out, separators=(",", ":"), sort_keys=True) + "\n")
    print(sum(count.values()), "windows", count, OUT.stat().st_size // 1024, "KB")


if __name__ == "__main__":
    bake()
