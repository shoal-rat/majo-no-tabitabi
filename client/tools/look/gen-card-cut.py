#!/usr/bin/env python3
"""The corners that a tree's leaf cards have in the sun's shadow maps: data/flora/card_cut.json.

A card is one whole tile of render/tex/canopy_atlas.png, but the painted clump fills only a part of it. For each of the 16
tiles this finds two figures of at most CORNERS corners inside the tile:
  leaves  round everything opaque, on every mip level a shadow map reads: for the shades near by, which show their leaves
  solid   the same figure drawn in to the area that the leaves cover: for the shades farther off, which are thrown without a
          look at the picture and let the same light through
systems/world/tree_kit.gd gives the shade's cards these corners. Run it after tools/look/gen-canopy.mjs:

    python3 tools/look/gen-card-cut.py        (needs numpy and Pillow)
"""
import json
import os

import numpy as np
from PIL import Image

CORNERS = 6
CUT = 0.42          # render/crown.gdshader cut.x + cut.y: what a shadow map keeps
LEVELS = 5          # mip levels looked at: tiles of 512 to 32 px (nothing falls outside on the smaller ones)
INSET = 0.0048      # of a tile: the cards' own (tools/look/gen-trees.mjs, e)
HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.join(HERE, "..", "..")


def cross(a, b):
    return a[0] * b[1] - a[1] * b[0]


def rim(levels, tx, ty):
    """The outer edges of the opaque texels, half a texel out for the filter."""
    out = []
    for alpha in levels:
        n = alpha.shape[0] // 4
        tile = alpha[ty * n:(ty + 1) * n, tx * n:(tx + 1) * n] >= CUT
        for y in range(n):
            x = np.nonzero(tile[y])[0]
            if len(x):
                out += [(px / n, py / n) for px in (x[0] - 0.5, x[-1] + 1.5) for py in (y - 0.5, y + 1.5)]
    return np.clip(np.array(out), INSET, 1.0 - INSET)


def hull(points):
    points = sorted(set(map(tuple, points)))

    def half(row):
        h = []
        for p in row:
            while len(h) > 1 and cross(np.subtract(h[-1], h[-2]), np.subtract(p, h[-2])) <= 1e-12:
                h.pop()
            h.append(p)
        return h
    return [np.array(p) for p in half(points)[:-1] + half(points[::-1])[:-1]]


def fewer(h):
    """Edges go, the cheapest first: the lines before and after one meet in a corner that must stay inside the tile."""
    while len(h) > CORNERS:
        best = None
        n = len(h)
        for i in range(n):
            a, b, c, d = h[i - 1], h[i], h[(i + 1) % n], h[(i + 2) % n]
            u, v = b - a, c - d
            det = cross(u, v)
            if abs(det) < 1e-9 or cross(c - b, v) / det <= 0.0 or cross(c - b, u) / det < 0.0:
                continue
            p = b + u * cross(c - b, v) / det
            if p.min() < INSET - 1e-9 or p.max() > 1.0 - INSET + 1e-9:
                continue
            more = abs(cross(c - b, p - b))
            if best is None or more < best[0]:
                best = (more, i, p)
        if best is None:
            break
        h[best[1]] = best[2]
        del h[(best[1] + 1) % n]
    return h


def drawn_in(h, alpha, tx, ty):
    """The figure, smaller about the middle of its leaves, until it covers as much as they do."""
    n = alpha.shape[0] // 4
    y, x = np.nonzero(alpha[ty * n:(ty + 1) * n, tx * n:(tx + 1) * n] >= CUT)
    mid = np.array([x.mean() + 0.5, y.mean() + 0.5]) / n
    k = (len(x) / float(n * n) / area(h)) ** 0.5
    return [mid + (p - mid) * k for p in h]


def area(h):
    return 0.5 * abs(sum(cross(h[i], h[(i + 1) % len(h)]) for i in range(len(h))))


def main():
    strip = np.asarray(Image.open(os.path.join(ROOT, "render/tex/canopy_atlas.png")).convert("RGBA"))[:, :, 3] / 255.0
    levels, y, n = [], 0, strip.shape[1]
    for _ in range(LEVELS):
        levels.append(strip[y:y + n, :n])
        y += n
        n //= 2
    leaves = [fewer(hull(rim(levels, t % 4, t // 4))) for t in range(16)]
    solid = [drawn_in(h, levels[1], t % 4, t // 4) for t, h in enumerate(leaves)]
    with open(os.path.join(ROOT, "data/flora/card_cut.json"), "w") as f:
        f.write('{"about": "tools/look/gen-card-cut.py: x, y of the corners of each atlas tile\'s two figures, in tiles"')
        for name, tiles in (("leaves", leaves), ("solid", solid)):
            rows = [json.dumps([round(float(v), 4) for p in h for v in p]) for h in tiles]
            f.write(',\n"%s": [\n\t%s\n]' % (name, ",\n\t".join(rows)))
        f.write("}\n")
    for name, tiles in (("leaves", leaves), ("solid", solid)):
        print("%s: corners %s, %.2f of the tiles' area" % (name, [len(h) for h in tiles], sum(area(h) for h in tiles) / 16.0))


if __name__ == "__main__":
    main()
