#!/usr/bin/env python3
"""What hangs in the air or has sunk into the ground: reads the triangles tools/audit/things.gd --dump wrote.
  python3 -B tools/audit/hanging.py <folder> [--gap=0.15] [--out=rows.jsonl]      (needs numpy and scipy)
Every place is cut into cells of 1/8 m; cells that touch are one thing. A thing none of whose cells comes within `gap` of
the ground, the water or a wall that does so hangs; one that is more than two thirds under the ground has sunk."""
import glob, json, os, sys
import numpy as np
from scipy import ndimage

CELL = 0.125
UP, DOWN = 34.0, 3.0


def points(tri):
    """Points on the triangles, close enough together that none skips a cell."""
    a, b, c = tri[:, 0], tri[:, 1], tri[:, 2]
    edge = np.maximum(np.maximum(np.linalg.norm(a - b, axis=1), np.linalg.norm(b - c, axis=1)), np.linalg.norm(c - a, axis=1))
    n = np.clip(np.ceil(edge / (CELL * 0.8)).astype(int), 1, 600)
    out, who = [], []
    for k in np.unique(n):
        idx = np.nonzero(n == k)[0]
        u, v = np.meshgrid(np.arange(k + 1), np.arange(k + 1), indexing="ij")
        keep = (u + v) <= k
        u = (u[keep] / k).astype(np.float32)
        v = (v[keep] / k).astype(np.float32)
        step = max(1, 4_000_000 // len(u))
        for s in range(0, len(idx), step):
            q = idx[s:s + step]
            p = a[q][:, None] + (b[q] - a[q])[:, None] * u[None, :, None] + (c[q] - a[q])[:, None] * v[None, :, None]
            out.append(p.reshape(-1, 3))
            who.append(np.repeat(q, len(u)))
    return np.concatenate(out), np.concatenate(who)


def land_at(land, n, mid, x, z):
    u = np.clip((x - mid[0]) / 0.5 + n // 2, 0, n - 1.001)
    v = np.clip((z - mid[1]) / 0.5 + n // 2, 0, n - 1.001)
    i, j = u.astype(int), v.astype(int)
    fu, fv = u - i, v - j
    return (land[j, i] * (1 - fu) + land[j, i + 1] * fu) * (1 - fv) + (land[j + 1, i] * (1 - fu) + land[j + 1, i + 1] * fu) * fv


def place(row, raw, gap):
    mid, r = row["mid"], row["r"]
    at, n = row["land"]
    land = np.frombuffer(raw, np.float32, n * n, at).reshape(n, n)
    size = int(2 * r / CELL)
    base = float(land.min()) - DOWN
    high = int((float(land.max()) + UP - base) / CELL)
    if high > 900:
        high = 900
    full = np.zeros((size, high, size), np.uint8)
    owner = {}
    pts, own = [], []
    for k, (name, off, tris) in enumerate(row["parts"]):
        tri = np.frombuffer(raw, np.float32, tris * 9, off).reshape(-1, 3, 3)
        lo, hi = tri.min(1), tri.max(1)
        near = (hi[:, 0] > mid[0] - r) & (lo[:, 0] < mid[0] + r) & (hi[:, 2] > mid[1] - r) & (lo[:, 2] < mid[1] + r)
        tri = tri[near]
        if not len(tri):
            continue
        p, _ = points(tri)
        i = np.floor((p[:, 0] - mid[0] + r) / CELL).astype(int)
        j = np.floor((p[:, 1] - base) / CELL).astype(int)
        l = np.floor((p[:, 2] - mid[1] + r) / CELL).astype(int)
        ok = (i >= 0) & (i < size) & (j >= 0) & (j < high) & (l >= 0) & (l < size)
        cells = np.unique(np.stack([i[ok], j[ok], l[ok]], 1), axis=0)
        full[cells[:, 0], cells[:, 1], cells[:, 2]] = 1
        pts.append(cells)
        own.append(np.full(len(cells), k))
    if not pts:
        return []
    cells, own = np.concatenate(pts), np.concatenate(own)
    lab, many = ndimage.label(full, np.ones((3, 3, 3)))
    x = mid[0] - r + (cells[:, 0] + 0.5) * CELL
    y = base + (cells[:, 1] + 0.5) * CELL
    z = mid[1] - r + (cells[:, 2] + 0.5) * CELL
    over = y - land_at(land, n, mid, x, z)
    which = lab[cells[:, 0], cells[:, 1], cells[:, 2]]
    lowest = ndimage.minimum(over, which, np.arange(many + 1))
    count = np.bincount(which, minlength=many + 1)
    under = np.bincount(which, weights=over < 0, minlength=many + 1)
    border = np.zeros(many + 1, bool)
    edge = (cells[:, 0] < 2) | (cells[:, 0] >= size - 2) | (cells[:, 2] < 2) | (cells[:, 2] >= size - 2) | (cells[:, 1] >= high - 2)
    border[np.unique(which[edge])] = True
    out = []
    for w in np.nonzero(count > 2)[0]:
        if w == 0:
            continue
        hangs = lowest[w] > gap + CELL * 0.5 and not border[w]
        sunk = under[w] / count[w] > 0.66 and count[w] > 40 and not border[w]
        if not hangs and not sunk:
            continue
        m = which == w
        low = np.argmin(np.where(m, over, 1e9))
        parts = {}
        for k, c in zip(*np.unique(own[m], return_counts=True)):
            parts[row["parts"][k][0]] = int(c)
        ext = [float(np.ptp(v[m])) + CELL for v in (x, y, z)]
        out.append({"kind": "hangs" if hangs else "sunk", "at": [round(float(np.mean(x[m])), 2), round(float(y[low]), 2), round(float(np.mean(z[m])), 2)],
                    "gap": round(float(lowest[w]), 2), "under": round(float(under[w] / count[w]), 2), "size": [round(e, 2) for e in ext], "cells": int(count[w]),
                    "by": max(parts, key=parts.get), "place": row["name"]})
    return out


def main():
    folder = sys.argv[1]
    opt = dict(a[2:].split("=", 1) for a in sys.argv[2:] if a.startswith("--"))
    gap = float(opt.get("gap", 0.15))
    rows, seen = [], set()
    for f in sorted(glob.glob(os.path.join(folder, "stands_*.jsonl"))):
        raw = np.memmap(f.replace("stands_", "faces_").replace(".jsonl", ".bin"), np.uint8, "r")
        for line in open(f):
            row = json.loads(line)
            for r in place(row, raw, gap):
                key = (r["kind"], round(r["at"][0]), round(r["at"][1]), round(r["at"][2]))
                if key not in seen:
                    seen.add(key)
                    rows.append(r)
    rows.sort(key=lambda r: -r["cells"])
    text = "\n".join(json.dumps(r) for r in rows)
    if "out" in opt:
        open(opt["out"], "w").write(text + "\n")
    else:
        print(text)
    print(f"{len(rows)} rows", file=sys.stderr)


main()
