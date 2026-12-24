#!/usr/bin/env python3
"""What hangs in the air or has sunk into the ground: reads the triangles tools/audit/things.gd --dump wrote.
  python3 -B tools/audit/hanging.py <folder> [--gap=0.15] [--least=0.3] [--out=rows.jsonl] [--only=<regex on places>] [--part=<number of one dump>]   (numpy, scipy)
Triangles that share corners are one piece. A piece whose lowest corner is more than `gap` over the ground needs something it
touches (within `gap`); pieces that touch hang together. A group that nowhere comes down to the ground, or to a piece that does,
hangs. A piece more than two thirds of whose corners lie under the ground has sunk. Pieces smaller than `least` m do not count."""
import glob, json, os, re, sys
import numpy as np
from scipy.sparse import coo_matrix
from scipy.sparse.csgraph import connected_components
from scipy.spatial import cKDTree


def sample(tri, step):
    """Points on the triangles, about `step` apart."""
    a, b, c = tri[:, 0], tri[:, 1], tri[:, 2]
    edge = np.maximum(np.maximum(np.linalg.norm(a - b, axis=1), np.linalg.norm(b - c, axis=1)), np.linalg.norm(c - a, axis=1))
    n = np.clip(np.ceil(edge / step).astype(int), 1, 80)
    out, who = [], []
    for k in np.unique(n):
        idx = np.nonzero(n == k)[0]
        u, v = np.meshgrid(np.arange(k + 1), np.arange(k + 1), indexing="ij")
        keep = (u + v) <= k
        u, v = u[keep] / k, v[keep] / k
        p = a[idx][:, None] + (b[idx] - a[idx])[:, None] * u[None, :, None] + (c[idx] - a[idx])[:, None] * v[None, :, None]
        out.append(p.reshape(-1, 3))
        who.append(np.repeat(idx, len(u)))
    return np.concatenate(out), np.concatenate(who)


def land_at(land, n, mid, x, z):
    u = np.clip((x - mid[0]) / 0.5 + n // 2, 0, n - 1.001)
    v = np.clip((z - mid[1]) / 0.5 + n // 2, 0, n - 1.001)
    i, j = u.astype(int), v.astype(int)
    fu, fv = u - i, v - j
    return (land[j, i] * (1 - fu) + land[j, i + 1] * fu) * (1 - fv) + (land[j + 1, i] * (1 - fu) + land[j + 1, i + 1] * fu) * fv


def place(row, raw, gap, least):
    mid, r = row["mid"], row["r"]
    at, n = row["land"]
    land = np.frombuffer(raw, np.float32, n * n, at).reshape(n, n)
    T, own = [], []
    for k, (name, off, tris) in enumerate(row["parts"]):
        tri = np.frombuffer(raw, np.float32, tris * 9, off).reshape(-1, 3, 3)
        lo, hi = tri.min(1), tri.max(1)
        near = (hi[:, 0] > mid[0] - r) & (lo[:, 0] < mid[0] + r) & (hi[:, 2] > mid[1] - r) & (lo[:, 2] < mid[1] + r)
        if near.any():
            T.append(tri[near])
            own.append(np.full(int(near.sum()), k))
    if not T:
        return []
    T, own = np.concatenate(T).astype(np.float64), np.concatenate(own)
    q = np.round(T.reshape(-1, 3) * 80).astype(np.int64) + (1 << 20)
    _, v = np.unique((q[:, 0] << 42) | (q[:, 1] << 21) | q[:, 2], return_inverse=True)
    v = v.reshape(-1, 3)
    m = v.max() + 1
    e = np.concatenate([v[:, [0, 1]], v[:, [1, 2]]])
    _, lab = connected_components(coo_matrix((np.ones(len(e), np.int8), (e[:, 0], e[:, 1])), shape=(m, m)), directed=False)
    piece = np.unique(lab[v[:, 0]], return_inverse=True)[1]
    many = piece.max() + 1
    lo, hi = np.full((many, 3), 1e9), np.full((many, 3), -1e9)
    np.minimum.at(lo, piece, T.min(1))
    np.maximum.at(hi, piece, T.max(1))
    over = (T[:, :, 1] - land_at(land, n, mid, T[:, :, 0].ravel(), T[:, :, 2].ravel()).reshape(-1, 3))
    low = np.full(many, 1e9)
    np.minimum.at(low, piece, over.min(1))
    # a wide triangle can touch a hump between its corners
    wide = np.nonzero((T.max(1) - T.min(1)).max(1) > 1.5)[0]
    if len(wide):
        p, w = sample(T[wide], 0.7)
        o = p[:, 1] - land_at(land, n, mid, p[:, 0], p[:, 2])
        np.minimum.at(low, piece[wide[w]], o)
    under = np.bincount(piece, weights=(over < 0).mean(1), minlength=many) / np.bincount(piece, minlength=many)
    size = np.linalg.norm(hi - lo, axis=1)
    edge = (lo[:, 0] < mid[0] - r) | (hi[:, 0] > mid[0] + r) | (lo[:, 2] < mid[1] - r) | (hi[:, 2] > mid[1] + r)
    up = (low > gap) & ~edge
    order = np.argsort(piece, kind="stable")
    start = np.searchsorted(piece[order], np.arange(many + 1))
    tlo, thi = T.min(1), T.max(1)
    group = np.arange(many)

    def root(k):
        while group[k] != k:
            group[k] = group[group[k]]
            k = group[k]
        return k

    held = ~up
    todo = np.nonzero(up & (size > 0.12))[0]      # (a petal carries nothing)
    cell = np.floor(tlo[:, [0, 2]] / 4).astype(int)
    span = (thi - tlo).max(1) > 4
    bins = {}
    for i in np.nonzero(~span)[0]:
        bins.setdefault((cell[i, 0], cell[i, 1]), []).append(i)
    bins = {c: np.array(x) for c, x in bins.items()}
    big = np.nonzero(span)[0]
    for k in todo[np.argsort(low[todo])]:
        a, b = lo[k] - gap, hi[k] + gap
        c0, c1 = np.floor(a[[0, 2]] / 4).astype(int) - 1, np.floor(b[[0, 2]] / 4).astype(int)
        near = np.concatenate([bins[c] for c in ((i, j) for i in range(c0[0], c1[0] + 1) for j in range(c0[1], c1[1] + 1)) if c in bins] + [big])
        near = near[(thi[near] > a).all(1) & (tlo[near] < b).all(1)]
        here = root(k)
        others = {o: root(o) for o in np.unique(piece[near])}
        near = near[[others[o] != here for o in piece[near]]] if len(near) else near
        if not len(near):
            continue
        p, _ = sample(T[order[start[k]:start[k + 1]]], 0.10)
        s, w = sample(T[near], 0.10)
        inside = (s > a).all(1) & (s < b).all(1)
        if not inside.any():
            continue
        d, _ = cKDTree(p).query(s[inside], distance_upper_bound=gap)
        for o in np.unique(piece[near[w[inside][np.isfinite(d)]]]):
            x, y = root(k), root(o)
            if x != y:
                group[x] = y
                held[y] |= held[x]
    out = []
    groups = {}
    for k in todo:
        g = root(k)
        if not held[g]:
            groups.setdefault(g, []).append(k)
    names = lambda ks: max(((row["parts"][int(own[order[start[k]]])][0], start[k + 1] - start[k]) for k in ks), key=lambda t: t[1])[0]
    for ks in groups.values():
        a, b = lo[ks].min(0), hi[ks].max(0)
        if np.linalg.norm(b - a) < least:
            continue
        k = ks[int(np.argmin(low[ks]))]
        out.append({"kind": "hangs", "at": [round(float(x), 2) for x in ((a[0] + b[0]) / 2, lo[k][1], (a[2] + b[2]) / 2)], "gap": round(float(low[ks].min()), 2),
                    "size": [round(float(x), 2) for x in b - a], "pieces": len(ks), "by": names(ks), "place": row["name"]})
    for k in np.nonzero((under > 0.66) & (size > 0.6) & ~edge)[0]:
        out.append({"kind": "sunk", "at": [round(float(x), 2) for x in (lo[k] + hi[k]) / 2], "gap": round(float(low[k]), 2), "under": round(float(under[k]), 2),
                    "size": [round(float(x), 2) for x in hi[k] - lo[k]], "pieces": 1, "by": names([k]), "place": row["name"]})
    return out


def main():
    folder = sys.argv[1]
    opt = dict(a[2:].split("=", 1) for a in sys.argv[2:] if a.startswith("--"))
    gap, least = float(opt.get("gap", 0.15)), float(opt.get("least", 0.3))
    only = re.compile(opt.get("only", "."))
    seen, many, places = set(), 0, 0
    out = open(opt["out"], "w") if "out" in opt else sys.stdout
    for f in sorted(glob.glob(os.path.join(folder, "stands_%s.jsonl" % opt.get("part", "*")))):
        raw = np.memmap(f.replace("stands_", "faces_").replace(".jsonl", ".bin"), np.uint8, "r")
        for line in open(f):
            row = json.loads(line)
            if not only.search(row["name"]):
                continue
            places += 1
            for r in place(row, raw, gap, least):
                key = (r["kind"], round(r["at"][0]), round(r["at"][1]), round(r["at"][2]))
                if key not in seen:
                    seen.add(key)
                    many += 1
                    out.write(json.dumps(r) + "\n")
            out.flush()
            if places % 25 == 0:
                print(f"{places} places, {many} rows", file=sys.stderr, flush=True)
    print(f"{places} places, {many} rows", file=sys.stderr)


main()
