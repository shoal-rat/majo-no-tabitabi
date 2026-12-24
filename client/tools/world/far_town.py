#!/usr/bin/env python3
"""The towns as they are needed from further off. Every tile, baluster and quoin of the bake would be drawn into each
split of the sun's shadow and again for the eye at any distance; a town that stands further off only needs its large
faces. Writes data/far_town.json and data/far_town.bin for systems/world/far_town.gd.

  uv run --with numpy --with scipy python tools/world/far_town.py        (after city_houses.py)

shade: walls, floors, balconies as they are, each roof as one solid: the convex hull of its tiles, or slope by slope their
outline, sunk by SINK so that they never shade the tiles themselves. body: sub-mesh by sub-mesh the faces that are more than
a dot from there (SEEN, LATH), each slope of a roof as one painted face in the mean colour of its tiles.

json: chunk key -> its hash, floor = the ground of its town, hand = the sub-meshes both stand for, shade / body = at, size:
their bytes in the bin, raw = the size unpacked. Packed with zlib, in steps of 1/64 m from the chunk's middle and the floor
of its town (so the game takes them over without a loop): shade = triangles as 9 floats; body = n corners as 3 floats, n
normals as 3 floats, n colours as 4 bytes, then the corners of the triangles as whole numbers; of = corners and triangle
corners of each sub-mesh, in the order of hand."""
import collections
import json
import math
import sys
import zlib

import numpy as np
from scipy import sparse
from scipy.spatial import ConvexHull, HalfspaceIntersection, cKDTree

import glb
from village_parts import VILLAGES, Village

DATA = glb.WORLD.parents[1] / "data"
CITY = ["0_7", "0_8", "1_7", "1_8", "2_7", "2_8"]
SINK = 0.13
FACE = {"stone": 0.9, "wood": 1.4, "cloth": 1.4}      # square metres from which a triangle still counts, by surface kind
STAYS = ("plaster", "none", "rock", None)              # few and large, or lights: they stay as they are
SEEN = {"stone": (0.14, 0.15), "wood": (0.14, 0.15)}   # square metres and least height of a face one still sees from afar
BRIGHT = (0.04, 0.12)                                  # the same for awnings, painted shutters and signs, gilt rings
LATH = (1.45, 0.115)                                   # or length and least height: the timbers and string courses of a front


def pieces(s):
    """Connected pieces of a surface: label per triangle, their boxes."""
    p, idx = s["pos"], s["idx"]
    _, inv = np.unique(np.round(p, 3), axis=0, return_inverse=True)
    f = inv.ravel()[idx]
    n = f.max() + 1
    g = sparse.coo_matrix((np.ones(2 * len(f)), (np.r_[f[:, 0], f[:, 1]], np.r_[f[:, 1], f[:, 2]])), shape=(n, n))
    c, lab = sparse.csgraph.connected_components(g, directed=False)
    _, l = np.unique(lab[f[:, 0]], return_inverse=True)
    t = p[idx]
    c = l.max() + 1
    lo, hi = np.full((c, 3), 1e9), np.full((c, 3), -1e9)
    np.minimum.at(lo, l, t.min(1))
    np.maximum.at(hi, l, t.max(1))
    return l, lo, hi


def solid(points, surface, sink):
    """The hull of a roof's corner points, sunk and simple, or None when tiles of it would lie in its shade."""
    try:
        hull = ConvexHull(points)
    except Exception:
        return None
    # its few true planes: facets of nearly one direction count as one
    planes = []
    area = np.linalg.norm(np.cross(points[hull.simplices[:, 1]] - points[hull.simplices[:, 0]], points[hull.simplices[:, 2]] - points[hull.simplices[:, 0]]), axis=1)
    for k in np.argsort(-area):
        n, d = hull.equations[k, :3], hull.equations[k, 3]
        if all(n @ q[0] < 0.94 for q in planes):
            planes.append((n, d))
    a = np.array([[*n, d + (sink if n[1] > -0.5 else 0.0)] for n, d in planes])
    # planes cut off by the rounding: close the solid with its own box
    lo, hi = points.min(0), points.max(0)
    for k in range(3):
        e = np.eye(3)[k]
        a = np.vstack([a, [*e, -hi[k]], [*-e, lo[k]]])
    mid = points.mean(0)
    if (a[:, :3] @ mid + a[:, 3]).max() > -0.02:
        return None
    try:
        v = HalfspaceIntersection(a, mid).intersections
        v = np.unique(v[np.isfinite(v).all(1)].round(3), axis=0)
        out = ConvexHull(v)
    except Exception:
        return None
    deep = (out.equations[:, :3] @ surface.T + out.equations[:, 3:4]).max(0)       # < 0: a tile inside the solid
    if (deep < -0.02).mean() > 0.02:
        return None
    tri = v[out.simplices]
    flip = np.einsum("ij,ij->i", np.cross(tri[:, 1] - tri[:, 0], tri[:, 2] - tri[:, 0]), out.equations[:, :3]) < 0
    tri[flip] = tri[flip][:, ::-1]
    return tri


def slopes(t):
    """A roof no single solid fits, plane by plane: the outline of all tiles of one slope, under the lowest of them. Gives
    the triangles and which tiles they stand for."""
    n = np.cross(t[:, 1] - t[:, 0], t[:, 2] - t[:, 0])
    area = np.linalg.norm(n, axis=1)
    n = n / np.maximum(area, 1e-9)[:, None]
    n[n[:, 1] < 0] *= -1
    c = t.mean(1)
    left, done, out = area > 1e-6, area <= 1e-6, []
    for _ in range(8):
        if not left.any():
            break
        # the slope most of the rest agrees on: tiles are bent, their mean is not
        w = np.where(left, area, 0.0)
        some = np.argsort(-w)[:24]
        best = n[some[np.argmax([(w * (n @ n[k] > 0.90)).sum() for k in some])]]
        near = left & (n @ best > 0.75)
        axis = (n[near] * area[near][:, None]).sum(0)
        axis /= np.linalg.norm(axis)
        off = c @ axis
        d = np.median(np.repeat(off[near], np.maximum(1, (area[near] / area[near].max() * 20).astype(int))))
        m = left & (n @ axis > 0.6) & (abs(off - d) < 0.3)
        left &= ~m
        if m.sum() < 2:
            left &= ~near
            continue
        r = np.cross(axis, [0, 1, 0]) if abs(axis[1]) < 0.99 else np.array([1.0, 0, 0])
        r /= np.linalg.norm(r)
        u = np.cross(r, axis)
        q = t[m].reshape(-1, 3)
        flat = np.stack([q @ r, q @ u], 1)
        try:
            hull = ConvexHull(flat)
        except Exception:
            continue
        seen = area[m] @ abs(n[m] @ axis) / 2
        if hull.volume > 1.9 * seen or hull.volume < 1.5:        # volume of a flat hull = its area
            continue
        low = (q @ axis).min() - SINK * 0.5
        ring = flat[hull.vertices]
        ring = ring[np.linalg.norm(ring - np.roll(ring, 1, 0), axis=1) > 0.25]
        if len(ring) < 3:
            continue
        p = ring[:, :1] * r + ring[:, 1:] * u + axis * low
        out += [np.stack([p[0], p[k], p[k + 1]]) for k in range(1, len(p) - 1)]
        done |= m
    return out, done


def planes(t, tile, rng):
    """The slopes of one roof: plane by plane the outline of the tiles that lie in it. tile = the tile a triangle belongs
    to, or a number of its own where one piece runs over the whole roof. Gives triangles, per triangle of t whether a slope
    stands for it, the share of the roof they cover and which triangles look up."""
    n = np.cross(t[:, 1] - t[:, 0], t[:, 2] - t[:, 0])
    size = np.linalg.norm(n, axis=1)
    up = n[:, 1] > 0.12 * size                             # what the sky sees of a tile
    of = np.unique(tile, return_inverse=True)[1].ravel()
    face = np.stack([np.bincount(of, n[:, k] * up) for k in range(3)], 1) / 2       # a round tile counts with what it covers
    area = np.linalg.norm(face, axis=1)
    face /= np.maximum(area, 1e-9)[:, None]
    w = np.bincount(of, size * up)
    mid = np.stack([np.bincount(of, size * up * t[:, :, k].mean(1)) for k in range(3)], 1) / np.maximum(w, 1e-9)[:, None]
    left, out, done, every = area > 1e-4, [], np.zeros(len(t), bool), t.mean(1)
    for _ in range(14):
        a = np.where(left, area, 0.0)
        if a.sum() < 0.04 * area.sum() or left.sum() < 2:
            break
        best, some = 0.0, None
        for i in rng.choice(len(area), 140, p=a / a.sum()):
            near = np.nonzero(left & (face @ face[i] > 0.9))[0]
            q = face[i]
            if len(near) > 8:                              # tiles tip: the plane goes through their middles
                b, c = rng.choice(near, 2, replace=False)
                k = np.cross(mid[b] - mid[i], mid[c] - mid[i])
                if np.linalg.norm(k) > 0.3:
                    k /= np.linalg.norm(k)
                    k = k if k[1] > 0 else -k
                    q = k if k @ face[i] > 0.85 else q
            m = left & (abs((mid - mid[i]) @ q) < 0.08) & (face @ q > 0.8)
            if a[m].sum() > best:
                best, some = a[m].sum(), (m, q)
        m, q = some
        at = (mid[m] * area[m][:, None]).sum(0) / area[m].sum()
        left &= ~m
        r = np.cross(q, [0, 1, 0]) if abs(q[1]) < 0.99 else np.array([1.0, 0, 0])
        r /= np.linalg.norm(r)
        u = np.cross(r, q)
        who = np.nonzero(m[of] & up)[0]                    # the triangles of these tiles, by what hangs together
        near = cKDTree(np.concatenate([every[who], *(t[who, k] * 0.9 + every[who] * 0.1 for k in range(3))]))
        g = near.query_pairs(0.5, output_type="ndarray") % len(who)
        cl = sparse.csgraph.connected_components(sparse.coo_matrix((np.ones(len(g)), (g[:, 0], g[:, 1])), shape=(len(who), len(who))), directed=False)[1]
        for k in range(cl.max() + 1):
            some = who[cl == k]
            pts = t[some].reshape(-1, 3)
            try:
                hull = ConvexHull(np.stack([pts @ r, pts @ u], 1))
            except Exception:
                continue
            if hull.volume > 1.9 * (n[some] @ q).sum() / 2 or hull.volume < 0.4:
                continue
            ring = hull.points[hull.vertices]
            ring = ring[np.linalg.norm(ring - np.roll(ring, 1, 0), axis=1) > 0.15]
            if len(ring) < 3:
                continue
            p = ring[:, :1] * r + ring[:, 1:] * u + q * (at @ q + 0.03)
            f = np.stack([np.stack([p[0], p[j], p[j + 1]]) for j in range(1, len(p) - 1)])
            back = np.cross(f[:, 1] - f[:, 0], f[:, 2] - f[:, 0])[:, 1] < 0
            f[back] = f[back][:, ::-1]
            out.append(f)
            done |= ((hull.equations[:, :2] @ np.stack([every @ r, every @ u]) + hull.equations[:, 2:]).max(0) < 0.12) & (abs((every - at) @ q) < 0.24)
        left &= np.bincount(of, ~done & up) > 0
    return out, done, (size * up * done).sum() / max((size * up).sum(), 1e-9), up


def plans(chunks):
    """Per chunk with a town: the houses as x, z, yaw, half width, half depth, eave."""
    houses = [h for h in json.loads((DATA / "city_houses.json").read_text())["houses"] if not h["c"].startswith("shell")]
    village = Village()
    out = {}
    for key in CITY + [k for k in VILLAGES if k != "18_9"]:
        cx, cz = chunks[key]["centre"]
        out[key] = [(h["p"][0], h["p"][1], h["yaw"], max(h["a"][0], (h["b"] or h["a"])[0]) / 2, max(h["a"][1], (h["b"] or h["a"])[1]) / 2 + h["j"],
                     h["y"] + 3.9 + 3.15 * (h["a"][2] + (h["b"][2] if h["b"] else 0))) for h in houses if abs(h["p"][0] - cx) < 180 and abs(h["p"][1] - cz) < 180] \
            if key in CITY else [((b[0] + b[2]) / 2, (b[1] + b[3]) / 2, 0.0, (b[2] - b[0]) / 2, (b[3] - b[1]) / 2, VILLAGES[key][0] + 4.0) for b in village.homes(key)]
    return out


def owners(l, lo, hi, plan):
    """Which roof each triangle of a tile surface belongs to: a house of the plan, or from 100000 on what hangs together."""
    count = np.bincount(l)
    mid, dim = (lo + hi) / 2, hi - lo
    own, best = np.full(len(mid), -1), np.full(len(mid), 9.0)
    for i, (x, z, yaw, w, d, eave) in enumerate(plan):
        dx, dz = mid[:, 0] - x, mid[:, 2] - z
        u, v = dx * math.cos(yaw) - dz * math.sin(yaw), dx * math.sin(yaw) + dz * math.cos(yaw)
        far = np.maximum(abs(u) - w, abs(v) - d)
        m = (far < np.minimum(best, 0.8)) & (lo[:, 1] > eave - 1.0) & (hi[:, 1] < eave + 11.0)
        own[m], best[m] = i, far[m]
    own[(count > 100) & (np.ptp(dim, axis=1) < 0.8) & (dim[:, 0] < 4.5)] = -1       # the cone of a corner turret
    who = np.nonzero(own < 0)[0]
    if len(who):                                         # towers, halls, gates: what hangs together is one roof
        at = np.concatenate([np.stack(np.meshgrid(*np.linspace(lo[w], hi[w], 3).T, indexing="ij"), -1).reshape(-1, 3) for w in who])
        near = cKDTree(at).query_pairs(0.45, output_type="ndarray") // 27
        g = sparse.coo_matrix((np.ones(len(near)), (near[:, 0], near[:, 1])), shape=(len(who), len(who)))
        own[who] = 100000 + sparse.csgraph.connected_components(g, directed=False)[1]
    return own[l]


def body(s, tile, seen, plan, report):
    """A sub-mesh as one sees it from further off: corners, normals, colours, triangles."""
    t = s["pos"][s["idx"]]
    n = np.cross(t[:, 1] - t[:, 0], t[:, 2] - t[:, 0])
    area = np.linalg.norm(n, axis=1) / 2
    long = np.stack([np.linalg.norm(t[:, i] - t[:, i - 1], axis=1) for i in range(3)]).max(0)
    slim = 2 * area / np.maximum(long, 1e-6)
    keep = (area > seen[0]) & (slim > seen[1]) | (long > LATH[0]) & (slim > LATH[1]) & (not tile)
    slabs, tint = [np.zeros((0, 3, 3))], [np.zeros((0, 4))]
    if tile:
        rng = np.random.default_rng(7)
        l, lo, hi = pieces(s)
        own = owners(l, lo, hi, plan)
        single = np.where((hi - lo).max(1)[l] < 1.2, l, len(lo) + np.arange(len(l)))
        for o in np.unique(own):
            who = np.nonzero(own == o)[0]
            parts, done, share, up = planes(t[who], single[who], rng)
            w = area[who] * up
            if share < 0.75:                             # cones, spires: their tiles stay
                report["roofs in tiles"] += 1
                keep[who[up & (area[who] > 0.012)]] = True
            if parts:
                slabs += parts
                tint.append(np.repeat([(s["col"][s["idx"][who, 0]] * w[:, None]).sum(0) / w.sum()], sum(map(len, parts)), 0))
                keep[who[done]] = False
                report["roofs in slopes"] += 1
    used, at = np.unique(s["idx"][keep], return_inverse=True)
    q, tint = np.concatenate(slabs), np.concatenate(tint)
    m = np.cross(q[:, 1] - q[:, 0], q[:, 2] - q[:, 0])
    m /= np.maximum(np.linalg.norm(m, axis=1), 1e-9)[:, None]
    pos = np.concatenate([s["pos"][used], q.reshape(-1, 3)])
    nrm = np.concatenate([s["nrm"][used], np.repeat(m, 3, 0)])
    col = np.concatenate([s["col"][used], np.repeat(tint, 3, 0)])
    idx = np.concatenate([at.reshape(-1, 3), len(used) + np.arange(3 * len(q)).reshape(-1, 3)])
    if not len(idx):
        return pos, nrm, col, idx
    # corners two triangles share are kept once, in the order they are met
    _, first, back = np.unique(np.concatenate([np.round(pos * 64), np.round(nrm * 32), np.round(col * 255)], 1), axis=0, return_index=True, return_inverse=True)
    order = np.argsort(first)
    rank = np.empty_like(order)
    rank[order] = np.arange(len(order))
    first = first[order]
    return pos[first], nrm[first], col[first], rank[back.ravel()][idx]


def main():
    chunks = glb.chunks()
    tiles = glb.kinds("tile", "thatch")
    kind = {r["id"]: (r.get("userData") or {}).get("surface") for r in glb.rows("materials.json")["materials"]}
    hand, roofs, bodies, report = {}, {}, {}, collections.Counter()
    for key, plan in plans(chunks).items():
        row = chunks[key]
        names, out, far = [], [], {}
        for s in glb.surfaces(row):
            l, lo, hi = pieces(s)
            size = np.sort(hi - lo, axis=1)
            name = s["node"]
            if s["mat"] in tiles:
                t = s["pos"][s["idx"]]
                own = owners(l, lo, hi, plan)
                lost, before = 0, len(out)
                for o in np.unique(own):
                    m = own == o
                    if np.ptp(t[m].reshape(-1, 3), axis=0).min() < 0.5:
                        report["flat"] += 1
                        lost += m.sum()
                        continue
                    for least, sink in ((0.0, SINK), (1.2, SINK), (0.0, 0.25), (1.2, 0.25), (2.0, 0.4)):
                        q = t[m][size[l[m]][:, 2] > least]
                        r = solid(q.reshape(-1, 3), q.mean(1), sink) if len(q) > 3 else None
                        if r is not None:
                            break
                    if r is None:
                        parts, done = slopes(t[m])
                        report["by slope"] += 1
                        out += [np.stack(parts)] if parts else []
                        lost += (~done).sum()
                        if (~done).mean() < 0.2:
                            continue
                        if "--misfits" in sys.argv:
                            print("   misfit", key, name, o if o >= 100000 else plan[o][:2], m.sum(), np.ptp(t[m].reshape(-1, 3), axis=0).round(1))
                        continue
                    report["roof"] += 1
                    out.append(r)
                print(key, name, len(t), "tiles without a solid", lost)
                if lost < 0.17 * len(t):
                    names.append(name)
                else:
                    out = out[:before]
            elif kind.get(s["mat"]) not in STAYS:
                t = s["pos"][s["idx"]]
                n = np.cross(t[:, 1] - t[:, 0], t[:, 2] - t[:, 0])
                size = np.linalg.norm(n, axis=1)
                m = (size / 2 > FACE.get(kind.get(s["mat"]), 1.4)) & (n[:, 1] > -0.3 * size)
                out.append(t[m])
                names.append(name)
            if name in names and s["col"] is not None:
                far[name] = body(s, s["mat"] in tiles, SEEN.get(kind.get(s["mat"]), BRIGHT), plan, report)
                report["triangles near"] += len(s["idx"])
                report["triangles far"] += len(far[name][3])
        hand[key] = names
        bodies[key] = [far[n] for n in names]
        r = np.concatenate(out) if out else np.zeros((0, 3, 3))
        n = np.cross(r[:, 1] - r[:, 0], r[:, 2] - r[:, 0])
        roofs[key] = r[n[:, 1] > -0.3 * np.linalg.norm(n, axis=1)]
        print(key, len(roofs[key]), "triangles stand in for", names)
    print(dict(report))
    index, blob = {}, b""

    def pack(raw):
        nonlocal blob
        small = zlib.compress(raw, 9)
        blob += small
        return {"at": len(blob) - len(small), "size": len(small), "raw": len(raw)}

    for k, v in roofs.items():
        middle = np.array([chunks[k]["centre"][0], VILLAGES.get(k, (30.0,))[0], chunks[k]["centre"][1]])
        shade = pack((np.round((v - middle) * 64) / 64).astype("<f4").tobytes())
        far = [b"".join(np.ascontiguousarray(a).tobytes() for a in part) for part in (
            [(np.round((b[0] - middle) * 64) / 64).astype("<f4") for b in bodies[k]], [(np.round(b[1] * 32) / 32).astype("<f4") for b in bodies[k]],
            [np.round(b[2].clip(0, 1) * 255).astype("u1") for b in bodies[k]], [b[3].astype("<i4") for b in bodies[k]])]
        index[k] = {"hash": chunks[k]["hash"], "floor": middle[1], "hand": hand[k], "shade": shade,
                    "body": pack(b"".join(far)) | {"n": len(far[2]) // 4, "of": [[len(b[0]), b[3].size] for b in bodies[k]]}}
    (DATA / "far_town.bin").write_bytes(blob)
    (DATA / "far_town.json").write_text('{"note": "written by tools/world/far_town.py",\n"chunks": {\n%s\n}}\n' % ",\n".join('"%s": %s' % (k, json.dumps(v)) for k, v in index.items()))
    print(len(blob) // 1024, "KB")


if __name__ == "__main__":
    main()
