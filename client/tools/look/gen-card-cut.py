#!/usr/bin/env python3
"""The corners that a tree's leaf cards have: data/flora/card_cut.json.

A card is one whole tile of render/tex/canopy_atlas.png, but the painted clump fills only a part of it, and every clear
pixel of a card that stands in front costs as much as a leaf. For each of the 16 tiles this finds three figures inside the tile:
  eye     what the eye may see of the clump on any mip level lies in it: four corners, as many as the whole tile has (a fifth
          one costs more than the clear pixels it saves). For the crowns themselves, but for the close ones: in winter a
          broad-leaved card shows bare twigs instead, and a few of their tips are lost (on the birch's narrow strands it would
          be a quarter of them: that tile's figure holds the twigs too)
  bend    the same for a bough that is bent in the middle of its card: how wide it is at the card's foot, bend and tip
          (left, right, three times). None for the other tiles
  leaves  round everything opaque, on every mip level a shadow map reads: for the shades near by, which show their leaves
  solid   the same figure drawn in to the area that the leaves cover: for the shades farther off, which are thrown without a
          look at the picture and let the same light through
The two for the sun's shadow maps have at most CORNERS corners.
systems/world/tree_kit.gd gives the cards these corners. Run it after tools/look/gen-canopy.mjs:

    python3 tools/look/gen-card-cut.py        (needs numpy and Pillow)
"""
import itertools
import json
import os

import numpy as np
from PIL import Image

CORNERS = 6
CUT = 0.42          # render/crown_body.gdshaderinc cut.x + cut.y: what a shadow map keeps
LEVELS = 5          # mip levels looked at: tiles of 512 to 32 px (nothing falls outside on the smaller ones)
INSET = 0.0048      # of a tile: the cards' own (tools/look/gen-trees.mjs, e)
FAINT = 0.15        # the least alpha of a texel the eye can see (render/crown_body.gdshaderinc: cut.x, softened by MSAA)
BOUGHS = (8, 9)     # the conifers' tiles
BIRCH, TWIGS = 4, 5
SAMPLES = 512       # to a tile, for the eye's figure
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


def smooth(alpha, t):
    """One tile of a mip level as the filter shows it, SAMPLES x SAMPLES."""
    n = alpha.shape[0] // 4
    c = (np.arange(SAMPLES) + 0.5) / SAMPLES * n - 0.5
    i, f = np.floor(c).astype(int), c - np.floor(c)

    def at(o):
        return np.clip(o * n + i, 0, alpha.shape[0] - 1), np.clip(o * n + i + 1, 0, alpha.shape[0] - 1)
    (y0, y1), (x0, x1) = at(t // 4), at(t % 4)
    a = alpha[np.ix_(y0, x0)] * (1 - f) + alpha[np.ix_(y0, x1)] * f
    b = alpha[np.ix_(y1, x0)] * (1 - f) + alpha[np.ix_(y1, x1)] * f
    return a * (1 - f)[:, None] + b * f[:, None]


def cut_off(poly, a, b):
    """What of a convex figure lies on the inner side of the line a -> b."""
    out = []
    for i in range(len(poly)):
        p, q = poly[i], poly[(i + 1) % len(poly)]
        sp, sq = cross(b - a, p - a), cross(b - a, q - a)
        if sp >= -1e-9:
            out.append(p)
        if (sp > 1e-9 and sq < -1e-9) or (sp < -1e-9 and sq > 1e-9):
            out.append(p + (q - p) * sp / (sp - sq))
    return [p for i, p in enumerate(out) if np.abs(p - out[i - 1]).max() > 1e-4]


def shown(levels, t):
    """The samples of a tile where the eye may see something on any level."""
    seen = np.zeros((SAMPLES, SAMPLES), bool)
    for tile in (t, TWIGS) if t == BIRCH else (t,):
        for k, alpha in enumerate(levels):
            seen |= smooth(alpha, tile) >= (FAINT if k < 5 else 0.25)   # (the smallest level spreads thin over the whole tile)
    return seen


def bend(seen):
    """The narrowest strip round all that is seen, with corners at the top, the middle and the bottom of the tile."""
    y = np.nonzero(seen.any(axis=1))[0]
    sides = []
    for left in (True, False):
        # how far in the side may stand at the height of each row's two edges, 0 = the tile's own side
        room = np.array([np.nonzero(r if left else r[::-1])[0][0] for r in seen[y]]) / SAMPLES
        at, room = np.concatenate([y, y + 1]) / SAMPLES, np.concatenate([room, room])
        up, down = at < 0.5, at > 0.5
        best = None
        for mid in np.arange(INSET, room[np.abs(at - 0.5) < 0.004].min(), 0.002):
            foot = min(((room[up] - mid * at[up] * 2) / (1 - at[up] * 2)).min(), 0.5)
            tip = min(((room[down] - mid * (2 - at[down] * 2)) / (at[down] * 2 - 1)).min(), 0.5)
            if min(foot, tip) >= INSET and (best is None or foot + 2 * mid + tip > sum(best) + best[1]):
                best = (foot, mid, tip)
        best = best or (INSET, INSET, INSET)
        sides.append([v if left else 1.0 - v for v in best])
    return [v for row in zip(*sides) for v in row]


def eye(seen, corners):
    """The smallest figure of so many corners round all that is seen: the tile, cut along some of the hull's longest sides."""
    points = []
    for y in range(SAMPLES):
        x = np.nonzero(seen[y])[0]
        if len(x):
            points += [(px / SAMPLES, py / SAMPLES) for px in (x[0] - 0.25, x[-1] + 1.25) for py in (y - 0.25, y + 1.25)]   # (a breath more: the corners are rounded)
    h = hull(np.clip(np.array(points), INSET, 1.0 - INSET))
    sides = sorted(((h[i], h[(i + 1) % len(h)]) for i in range(len(h))), key=lambda s: -np.linalg.norm(s[1] - s[0]))[:13]
    a, b = INSET, 1.0 - INSET
    whole = [np.array(p) for p in ((a, a), (b, a), (b, b), (a, b))]
    best = whole
    for k in range(1, corners + 2):
        for some in itertools.combinations(sides, k):
            p = whole
            for side in some:
                p = cut_off(p, *side)
            if len(p) <= corners and area(p) < area(best):
                best = p
    return best


def main():
    strip = np.asarray(Image.open(os.path.join(ROOT, "render/tex/canopy_atlas.png")).convert("RGBA"))[:, :, 3] / 255.0
    levels, y, n = [], 0, strip.shape[1]
    for _ in range(LEVELS + 1):
        levels.append(strip[y:y + n, :n])
        y += n
        n //= 2
    see = [shown(levels, t) for t in range(16)]
    seen = [eye(see[t], 4) for t in range(16)]
    bent = [bend(see[t]) if t in BOUGHS else [] for t in range(16)]
    leaves = [fewer(hull(rim(levels[:LEVELS], t % 4, t // 4))) for t in range(16)]
    solid = [drawn_in(h, levels[1], t % 4, t // 4) for t, h in enumerate(leaves)]
    with open(os.path.join(ROOT, "data/flora/card_cut.json"), "w") as f:
        f.write('{"about": "tools/look/gen-card-cut.py: x, y of the corners of each atlas tile\'s three figures, in tiles"')
        for name, tiles in (("eye", seen), ("leaves", leaves), ("solid", solid)):
            rows = [json.dumps([round(float(v), 4) for p in h for v in p]) for h in tiles]
            f.write(',\n"%s": [\n\t%s\n]' % (name, ",\n\t".join(rows)))
        f.write(',\n"bend": %s' % json.dumps([[round(float(v), 4) for v in row] for row in bent]))
        f.write("}\n")
    for name, tiles in (("eye", seen), ("leaves", leaves), ("solid", solid)):
        print("%s: corners %s, %.2f of the tiles' area" % (name, [len(h) for h in tiles], sum(area(h) for h in tiles) / 16.0))
    print("bend:", [(t, "%.2f" % ((b[1] - b[0] + 2 * (b[3] - b[2]) + b[5] - b[4]) / 4)) for t, b in enumerate(bent) if b])


if __name__ == "__main__":
    main()
