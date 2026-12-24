#!/usr/bin/env python3
"""Paints render/tex/signs.png: the hanging signs of the trades (rows 0, 1) and the paper on the City's walls (rows 2, 3),
eight to a row. render/ornament.gdshader samples it for finish 29 (PRINT); systems/world/facade_kit.gd names the cells.
All drawings are this game's own; no letters, only pictures and runes.

  uv run --with numpy --with pillow python tools/look/gen-signs.py"""
import math
from pathlib import Path

import numpy as np
from PIL import Image, ImageDraw, ImageFilter

OUT = Path(__file__).resolve().parents[2] / "render/tex/signs.png"
S, CELL = 768, 192
INK = "#241a26"
GOLD, PALE, CREAM = "#e2a640", "#ffe0a0", "#f6e6c2"


class Sheet:
    """A drawing board from -1 to 1, y up, with a dark outline round every shape."""

    def __init__(self, ground):
        self.im = Image.new("RGB", (S, S), ground)
        self.d = ImageDraw.Draw(self.im)

    def px(self, pts):
        return [((x + 1) * S / 2, (1 - y) * S / 2) for x, y in pts]

    def poly(self, pts, fill, line=0.03):
        p = self.px(pts)
        self.d.polygon(p, fill=fill)
        if line:
            self.d.line([*p, p[0], p[1]], fill=INK, width=int(line * S / 2), joint="curve")

    def path(self, pts, fill, width, line=0.03):
        for w, c in (((width + 2 * line), INK), (width, fill)) if line else ((width, fill),):
            p = self.px(pts)
            self.d.line(p, fill=c, width=int(w * S / 2), joint="curve")
            r = w * S / 4
            for x, y in (p[0], p[-1]):
                self.d.ellipse([x - r, y - r, x + r, y + r], fill=c)

    def oval(self, x, y, rx, ry=None, fill=None, line=0.03, turn=0.0):
        ry = ry or rx
        c, s = math.cos(turn), math.sin(turn)
        self.poly([(x + rx * math.cos(a) * c - ry * math.sin(a) * s, y + rx * math.cos(a) * s + ry * math.sin(a) * c)
                   for a in np.linspace(0, math.tau, 72)[:-1]], fill, line)

    def star(self, x, y, r, fill, n=5, k=0.42, turn=0.0, line=0.02):
        self.poly([(x + r * (1 if i % 2 == 0 else k) * math.sin(math.pi * i / n + turn), y + r * (1 if i % 2 == 0 else k) * math.cos(math.pi * i / n + turn))
                   for i in range(2 * n)], fill, line)

    def moon(self, x, y, r, fill, ground, line=0.02):
        self.oval(x, y, r, fill=fill, line=line)
        self.oval(x + 0.42 * r, y + 0.16 * r, 0.82 * r, fill=ground, line=0)

    def leaf(self, x, y, long, turn, fill, wide=0.32):
        c, s = math.cos(turn), math.sin(turn)
        self.poly([(x + (long * t) * c - side * wide * long * math.sin(math.pi * t ** 0.8) * s, y + (long * t) * s + side * wide * long * math.sin(math.pi * t ** 0.8) * c)
                   for side, ts in ((1, np.linspace(0, 1, 14)), (-1, np.linspace(1, 0, 14))) for t in ts], fill, 0.018)


def arc(x, y, rx, ry, a, b, n=40):
    return [(x + rx * math.cos(t), y + ry * math.sin(t)) for t in np.linspace(a, b, n)]


def broom(b, x, y, turn, long=1.5, straw="#d9a04a"):
    u = (math.cos(turn), math.sin(turn))
    v = (-u[1], u[0])
    at = lambda a, c: (x + u[0] * a + v[0] * c, y + u[1] * a + v[1] * c)
    h = long / 2
    b.path([at(-0.1 * long, 0), at(h, 0)], "#8a5632", 0.07)
    b.poly([at(-0.10 * long, 0.07), at(-0.24 * long, 0.17), at(-0.52 * long, 0.23), at(-0.49 * long, 0.10), at(-0.56 * long, 0.0),
            at(-0.49 * long, -0.10), at(-0.52 * long, -0.23), at(-0.24 * long, -0.17), at(-0.10 * long, -0.07)], straw)
    for c in (-0.10, 0.0, 0.10):
        b.path([at(-0.20 * long, c * 0.8), at(-0.46 * long, c * 1.3)], "#9a6428", 0.018, 0)
    b.path([at(-0.12 * long, 0.10), at(-0.12 * long, -0.10)], "#b03a3c", 0.06, 0.015)


def hat(b, x, y, s, body, band):
    q = lambda pts: [(x + s * a, y + s * c) for a, c in pts]
    b.poly(q([(-0.42, -0.30), (-0.30, 0.10), (-0.12, 0.42), (0.16, 0.66), (0.52, 0.56), (0.34, 0.48), (0.30, 0.30), (0.40, -0.02), (0.44, -0.30)]), body)
    b.oval(x, y - 0.38 * s, 0.86 * s, 0.20 * s, body)
    b.poly(q([(-0.43, -0.32), (-0.36, -0.10), (0.41, -0.10), (0.44, -0.32), (0.0, -0.39)]), band, 0.02)
    b.poly(q([(-0.10, -0.33), (-0.10, -0.12), (0.12, -0.12), (0.12, -0.33)]), GOLD, 0.018)


def flask(b, x, y, s, juice, light):
    b.poly([(x - 0.13 * s, y + 0.75 * s), (x - 0.13 * s, y + 0.30 * s), *arc(x, y - 0.12 * s, 0.50 * s, 0.50 * s, math.radians(105), math.radians(435)), (x + 0.13 * s, y + 0.30 * s), (x + 0.13 * s, y + 0.75 * s)], "#dff0ee")
    b.poly(arc(x, y - 0.12 * s, 0.43 * s, 0.43 * s, math.radians(168), math.radians(372)) + [(x + 0.2 * s, y + 0.02 * s), (x - 0.1 * s, y - 0.07 * s)], juice, 0)
    b.oval(x - 0.16 * s, y - 0.22 * s, 0.07 * s, fill=light, line=0)
    b.oval(x + 0.14 * s, y - 0.12 * s, 0.05 * s, fill=light, line=0)
    b.oval(x + 0.02 * s, y - 0.38 * s, 0.06 * s, fill=light, line=0)
    b.path([(x - 0.19 * s, y + 0.60 * s), (x + 0.19 * s, y + 0.60 * s)], GOLD, 0.05 * s, 0.015)
    b.poly([(x - 0.12 * s, y + 0.76 * s), (x - 0.15 * s, y + 0.95 * s), (x + 0.15 * s, y + 0.95 * s), (x + 0.12 * s, y + 0.76 * s)], "#a9713d", 0.022)


def cat(b, x, y, s, fur, eyes):
    q = lambda pts: [(x + s * a, y + s * c) for a, c in pts]
    b.path(q(arc(0.44, -0.30, 0.30, 0.34, math.radians(-95), math.radians(80))), fur, 0.11 * s, 0.02)
    b.poly(q([*arc(0.0, -0.42, 0.42, 0.52, math.radians(-10), math.radians(190))]), fur, 0.02)
    b.poly(q([(-0.30, 0.18), (-0.34, 0.66), (-0.14, 0.50), (0.12, 0.50), (0.30, 0.66), (0.28, 0.18), (0.0, 0.02)]), fur, 0.02)
    for e in (-0.13, 0.11):
        b.oval(x + s * e, y + 0.32 * s, 0.055 * s, 0.075 * s, eyes, 0)
        b.oval(x + s * e, y + 0.32 * s, 0.018 * s, 0.065 * s, INK, 0)
    b.poly(q([(-0.035, 0.22), (0.02, 0.22), (-0.008, 0.18)]), "#d98a86", 0)


def board(ground, rim=GOLD):
    b = Sheet(ground)
    b.oval(0, 0, 0.985, fill=INK, line=0)
    b.oval(0, 0, 0.955, fill=rim, line=0)
    b.oval(0, 0, 0.865, fill=INK, line=0)
    b.oval(0, 0, 0.845, fill=ground, line=0)
    for i in range(16):
        a = math.tau * i / 16
        b.oval(0.91 * math.cos(a), 0.91 * math.sin(a), 0.022, fill=PALE, line=0)
    return b


def pretzel(b):
    t = np.linspace(0, 1, 160)
    body = [*arc(0.0, 0.02, 0.60, 0.52, math.radians(-52), math.radians(232), 90)]
    left = [(0.37, -0.39), (0.10, -0.12), (-0.18, 0.10), (-0.36, 0.40)]
    b.path(body, "#c9772e", 0.17)
    b.path([(-0.37, -0.39), (-0.10, -0.14), (0.16, 0.08), (0.38, 0.38)], "#c9772e", 0.16)
    b.path(left, "#c9772e", 0.16)
    b.path([(x * 0.99, y + 0.03) for x, y in body[18:72]], "#eeb163", 0.045, 0)
    for i in range(16):
        x, y = body[4 + i * 5]
        b.oval(x, y + 0.01, 0.018, fill=CREAM, line=0)


def book(b, x, y, s, cover, sign=None):
    q = lambda pts: [(x + s * a, y + s * c) for a, c in pts]
    b.poly(q([(-0.72, -0.34), (-0.66, 0.42), (0.0, 0.28), (0.66, 0.42), (0.72, -0.34), (0.0, -0.50)]), cover)
    for m in (-1, 1):
        b.poly(q([(0.0, -0.42), *[(m * 0.62 * t, -0.42 + 0.17 * math.sin(math.pi * 0.62 * t) + 0.02 * t) for t in np.linspace(0, 1, 12)],
                  *[(m * (0.62 - 0.04), 0.0), ], *[(m * 0.58 * t, 0.26 + 0.20 * math.sin(math.pi * 0.62 * t) + 0.02 * t) for t in np.linspace(1, 0, 12)]]), CREAM, 0.02)
        for k in range(4):
            b.path(q([(m * 0.12, 0.22 - 0.13 * k), (m * 0.32, 0.31 - 0.13 * k), (m * 0.50, 0.33 - 0.13 * k)]), "#a08868", 0.018 * s, 0)
    if sign:
        b.star(x, y + 0.66 * s, 0.20 * s, GOLD)


def signs():
    out = []
    b = board("#7a2a33"); pretzel(b); out.append(b)                                              # 0 baker
    b = board("#235c4c"); flask(b, 0.0, -0.08, 0.82, "#79c94c", "#d5f3a2")                      # 1 herbs
    b.leaf(-0.50, -0.42, 0.42, 2.0, "#9cc95a"); b.leaf(0.50, -0.42, 0.42, 1.1, "#9cc95a"); out.append(b)
    b = board("#2c3d70"); broom(b, 0.0, 0.0, math.radians(48), 1.45); b.star(-0.40, 0.42, 0.17, PALE); b.star(0.46, -0.38, 0.13, PALE); out.append(b)   # 2
    b = board("#2f5f7c"); book(b, 0.0, -0.10, 0.92, "#8c3440", True); out.append(b)             # 3 books
    b = board("#8a4a68")                                                                         # 4 tailor
    for m in (-1, 1):
        b.path([(m * 0.10, -0.06), (-m * 0.34, 0.58)], "#dfe5ea", 0.11)
        b.path(arc(m * 0.26, -0.40, 0.19, 0.24, 0, math.tau), "#f0b04c", 0.085)
    b.oval(0, -0.02, 0.05, fill=GOLD); b.path([(-0.66, -0.10), (-0.30, 0.02), (0.20, -0.16), (0.66, 0.06)], "#f4c6cf", 0.035, 0.012); out.append(b)
    b = board("#3e6a43")                                                                         # 5 flowers
    b.path([(0.0, -0.66), (0.02, -0.10)], "#8fbb55", 0.06); b.leaf(0.02, -0.46, 0.46, 0.5, "#9cc95a"); b.leaf(0.0, -0.40, 0.44, 2.6, "#9cc95a")
    for r, c in ((0.44, "#e4566a"), (0.32, "#f08a90"), (0.19, "#f8c0bb")):
        for i in range(5):
            a = math.tau * i / 5 + r * 3
            b.oval(0.02 + r * 0.55 * math.cos(a), 0.18 + r * 0.55 * math.sin(a), r * 0.62, fill=c, line=0.02)
    b.oval(0.02, 0.18, 0.09, fill="#c5344f", line=0.015); out.append(b)
    b = board("#c08a35", "#6d3140"); hat(b, -0.02, -0.02, 0.86, "#3a2f58", "#b8435a"); out.append(b)      # 6 hatter
    b = board("#27455f")                                                                         # 7 locksmith
    b.path(arc(0.0, 0.40, 0.21, 0.21, 0, math.tau), "#efb84f", 0.10); b.path([(0.0, 0.16), (0.0, -0.60)], "#efb84f", 0.11)
    b.path([(0.04, -0.54), (0.26, -0.54)], "#efb84f", 0.10); b.path([(0.04, -0.34), (0.20, -0.34)], "#efb84f", 0.09); out.append(b)
    b = board("#5d7a3c", "#c9a05a")                                                              # 8 cobbler
    b.poly([(-0.36, 0.60), (0.12, 0.62), (0.12, 0.02), (0.52, -0.16), (0.60, -0.42), (-0.40, -0.42), (-0.34, -0.02)], "#a4532e")
    b.poly([(-0.42, -0.42), (0.62, -0.42), (0.62, -0.54), (0.0, -0.54), (-0.08, -0.60), (-0.42, -0.60)], "#4c2c22")
    b.poly([(-0.40, 0.44), (0.14, 0.46), (0.14, 0.66), (-0.40, 0.64)], "#e4b878", 0.02)
    for k in range(3):
        b.path([(0.0, 0.30 - 0.15 * k), (0.14, 0.24 - 0.15 * k)], PALE, 0.03, 0)
    out.append(b)
    b = board("#a34d38")                                                                         # 9 tea room
    b.path(arc(0.42, -0.10, 0.22, 0.20, math.radians(-100), math.radians(100)), CREAM, 0.08)
    b.poly([(-0.52, 0.16), (0.44, 0.16), (0.38, -0.20), (0.18, -0.42), (-0.26, -0.42), (-0.46, -0.20)], CREAM)
    b.poly([(-0.49, 0.03), (0.41, 0.03), (0.39, -0.08), (-0.47, -0.08)], "#4f8fa0", 0); b.oval(-0.04, -0.52, 0.56, 0.08, "#e8cf9d")
    for m in (-0.26, 0.0, 0.22):
        b.path([(m, 0.28), (m + 0.06, 0.40), (m - 0.04, 0.50), (m + 0.04, 0.64)], "#f7ddc0", 0.035, 0)
    out.append(b)
    b = board("#33305f")                                                                         # 10 chandler
    b.oval(0.0, 0.34, 0.42, 0.42, "#5a4a80", 0); b.oval(0.0, 0.32, 0.28, 0.30, "#8d6a78", 0)
    b.poly([(0.0, 0.70), (0.13, 0.40), (0.08, 0.22), (-0.08, 0.22), (-0.13, 0.40)], "#ffb23c", 0.015); b.oval(0, 0.33, 0.05, 0.10, "#fff0b8", 0)
    b.poly([(-0.17, 0.16), (0.17, 0.16), (0.17, -0.42), (-0.17, -0.42)], CREAM); b.poly([(-0.17, 0.16), (-0.02, 0.16), (-0.08, -0.10), (-0.17, -0.02)], "#ddc79c", 0)
    b.poly([(-0.46, -0.42), (0.46, -0.42), (0.34, -0.60), (-0.34, -0.60)], "#c98a34"); out.append(b)
    b = board("#2c6f86")                                                                         # 11 fishmonger
    b.poly([(-0.62, 0.0), (-0.30, 0.24), (0.10, 0.24), (0.38, 0.04), (0.64, 0.26), (0.58, 0.0), (0.64, -0.26), (0.38, -0.04), (0.10, -0.24), (-0.30, -0.24)], "#f0b36a")
    for k in range(3):
        b.path(arc(-0.16 + 0.16 * k, 0.0, 0.09, 0.17, math.radians(-70), math.radians(70)), "#c0662f", 0.03, 0)
    b.oval(-0.42, 0.05, 0.05, fill=CREAM, line=0.02); b.path([(-0.55, -0.50), (-0.2, -0.42), (0.15, -0.52), (0.5, -0.42)], "#a9dbe0", 0.045, 0); out.append(b)
    b = board("#6a3d2a", "#d9b25c")                                                              # 12 music
    b.oval(-0.20, -0.22, 0.36, 0.42, "#c97b36", 0.03, 0.7); b.oval(-0.17, -0.18, 0.11, fill=INK, line=0); b.path([(0.02, 0.04), (0.46, 0.54)], "#5b3424", 0.10)
    b.path([(0.36, 0.60), (0.58, 0.44)], "#5b3424", 0.08); b.path([(-0.34, -0.36), (0.44, 0.52)], PALE, 0.018, 0); b.path([(-0.30, -0.40), (0.48, 0.48)], PALE, 0.018, 0); out.append(b)
    b = board("#25525a")                                                                         # 13 clockmaker
    b.star(0, 0, 0.62, "#c98a34", 12, 0.82, 0.0, 0.03); b.oval(0, 0, 0.44, fill=CREAM)
    for i in range(12):
        a = math.tau * i / 12
        b.path([(0.34 * math.cos(a), 0.34 * math.sin(a)), (0.40 * math.cos(a), 0.40 * math.sin(a))], INK, 0.035, 0)
    b.path([(0, 0), (0.0, 0.31)], INK, 0.05, 0); b.path([(0, 0), (0.20, -0.10)], INK, 0.055, 0); b.oval(0, 0, 0.05, fill=GOLD, line=0.012); out.append(b)
    b = board("#472f63")                                                                         # 14 seer
    b.oval(0.0, 0.10, 0.45, fill="#7fb7d8"); b.oval(0.0, 0.10, 0.34, fill="#a9d6e8", line=0); b.star(0.02, 0.10, 0.26, PALE, 4, 0.34, 0.0, 0.0); b.oval(-0.20, 0.28, 0.08, 0.05, "#ffffff", 0, 0.7)
    b.poly([(-0.36, -0.30), (0.36, -0.30), (0.46, -0.56), (-0.46, -0.56)], "#c98a34"); out.append(b)
    b = board("#23305c"); b.oval(0.06, 0.10, 0.60, fill="#f3cd73", line=0.02); cat(b, -0.04, -0.14, 0.86, "#2a2236", "#9fd05a"); out.append(b)      # 15 the inn of the cat
    return out


def paper(ground):
    b = Sheet(ground)
    b.poly([(-0.985, -0.985), (0.985, -0.985), (0.985, 0.985), (-0.985, 0.985)], ground, 0)
    return b


def runes(b, y, x0, x1, size, col, rng):
    x = x0
    while x < x1:
        if rng.random() > 0.16:
            s = size
            for _ in range(2):
                a, c = rng.choice([(0, 1), (0, -1), (0.5, 0.2), (0.5, -0.6), (0.0, 0.0)]), rng.choice([(0.5, 0.8), (0.5, 0), (0, -1), (0.5, -1), (0, 1)])
                b.path([(x + a[0] * s, y + a[1] * s * 0.6), (x + c[0] * s, y + c[1] * s * 0.6)], col, 0.022, 0)
            b.path([(x, y + 0.6 * s), (x, y - 0.6 * s)], col, 0.024, 0)
        x += size * 1.05


def frame(b, col, w=0.035, at=0.90):
    b.path([(-at, -at), (at, -at), (at, at), (-at, at), (-at, -at)], col, w, 0)


def posters():
    rng = np.random.default_rng(26)
    out = []
    b = paper("#e0713a")                                                                         # 16 the broom race
    for i in range(12):
        a = math.tau * i / 12
        b.poly([(0.0, -0.1), (2 * math.cos(a), 2 * math.sin(a) - 0.1), (2 * math.cos(a + 0.26), 2 * math.sin(a + 0.26) - 0.1)], "#f2a24b", 0)
    b.oval(0.0, 0.16, 0.50, fill=PALE, line=0.02); broom(b, 0.02, 0.14, math.radians(24), 1.75, "#7f3a2e"); b.poly([(-1, -0.52), (1, -0.62), (1, -1), (-1, -1)], "#234f66", 0)
    runes(b, -0.80, -0.80, 0.80, 0.15, CREAM, rng); frame(b, CREAM); out.append(b)
    b = paper("#2f5f5c")                                                                         # 17 the potion fair
    for x, y, s, c, l in ((-0.50, -0.05, 0.62, "#d6503e", "#f3a58e"), (0.50, -0.05, 0.62, "#5f8fd0", "#c0dcf2"), (0.0, -0.12, 0.86, "#e0a834", "#fbe5a3")):
        flask(b, x, y, s, c, l)
    runes(b, 0.80, -0.62, 0.70, 0.17, PALE, rng); runes(b, -0.80, -0.80, 0.80, 0.12, "#a9cdb9", rng); frame(b, PALE); out.append(b)
    b = paper("#25305f")                                                                         # 18 the moon festival
    b.moon(0.0, 0.26, 0.52, "#f7d681", "#25305f", 0)
    b.path([(-1, 0.02), (-0.4, -0.16), (0.3, -0.14), (1, 0.06)], "#8fa4d8", 0.018, 0)
    for x, y, c in ((-0.62, -0.26, "#e8703c"), (-0.10, -0.34, "#f2b042"), (0.44, -0.30, "#d8485a")):
        b.path([(x, y + 0.17), (x, y + 0.26)], "#8fa4d8", 0.018, 0); b.oval(x, y, 0.15, 0.18, c, 0.018); b.path([(x - 0.07, y + 0.17), (x + 0.07, y + 0.17)], GOLD, 0.04, 0)
    for i in range(18):
        b.star(rng.uniform(-0.85, 0.85), rng.uniform(0.1, 0.88), rng.uniform(0.02, 0.05), CREAM, 4, 0.3, 0, 0)
    runes(b, -0.74, -0.66, 0.70, 0.17, PALE, rng); frame(b, "#c9973e"); out.append(b)
    b = paper("#ead9b0"); cat(b, 0.02, 0.22, 0.74, "#38313d", "#7fae4c")                          # 19 a lost cat
    runes(b, 0.84, -0.5, 0.55, 0.14, "#a0352f", rng)
    for y in (-0.44, -0.58):
        runes(b, y, -0.75, 0.75, 0.10, "#5a4336", rng)
    for k in range(7):
        b.path([(-0.84 + 0.28 * k, -0.98), (-0.84 + 0.28 * k, -0.74)], "#8a745a", 0.016, 0)
    out.append(b)
    b = paper("#7c2f4a")                                                                         # 20 the concert
    for r in (0.80, 0.62, 0.44):
        b.oval(0.0, 0.10, r, fill="#a3475c" if r != 0.62 else "#7c2f4a", line=0)
    b.oval(-0.12, -0.10, 0.32, 0.38, "#e2a640", 0.03, 0.7); b.oval(-0.10, -0.06, 0.10, fill=INK, line=0); b.path([(0.06, 0.14), (0.44, 0.58)], "#4a2a24", 0.09)
    for x, y in ((-0.55, 0.52), (0.62, 0.02), (-0.66, -0.12)):
        b.oval(x, y, 0.07, 0.055, PALE, 0, 0.4); b.path([(x + 0.06, y), (x + 0.06, y + 0.24), (x + 0.16, y + 0.18)], PALE, 0.025, 0)
    runes(b, -0.76, -0.72, 0.72, 0.16, PALE, rng); frame(b, GOLD); out.append(b)
    b = paper("#8cc3d6")                                                                         # 21 the balloon flight
    b.poly([(-1, -0.45), (-0.5, -0.25), (0.0, -0.5), (0.55, -0.22), (1, -0.42), (1, -1), (-1, -1)], "#4f8a52", 0); b.poly([(-1, -0.7), (-0.2, -0.55), (1, -0.75), (1, -1), (-1, -1)], "#2f6246", 0)
    b.oval(0.0, 0.30, 0.46, 0.50, "#d84a3e")
    for m in (-1, 1):
        b.poly([(m * 0.08, 0.80), *[(m * (0.08 + 0.17 * math.sin(math.pi * t)), 0.80 - 1.0 * t) for t in np.linspace(0, 1, 16)], (m * 0.04, -0.2)], CREAM, 0)
    b.path([(-0.28, -0.08), (-0.10, -0.38)], INK, 0.02, 0); b.path([(0.28, -0.08), (0.10, -0.38)], INK, 0.02, 0); b.poly([(-0.12, -0.38), (0.12, -0.38), (0.10, -0.55), (-0.10, -0.55)], "#a4682f", 0.02)
    runes(b, -0.82, -0.70, 0.70, 0.13, CREAM, rng); frame(b, CREAM); out.append(b)
    b = paper("#f0c25a")                                                                         # 22 the harvest market
    b.oval(0.0, -0.02, 0.56, 0.44, "#d96a24"); b.oval(0.0, -0.02, 0.30, 0.44, "#ee8a36", 0.02); b.path([(0.0, 0.42), (0.05, 0.62), (0.16, 0.68)], "#5c7a34", 0.09); b.leaf(0.06, 0.50, 0.42, 0.2, "#6f9a3e")
    b.oval(-0.62, -0.36, 0.17, fill="#b03038", line=0.02); b.oval(0.62, -0.36, 0.17, fill="#7f9c38", line=0.02)
    runes(b, -0.76, -0.80, 0.80, 0.16, "#6a2f2a", rng); runes(b, 0.84, -0.66, 0.66, 0.12, "#6a2f2a", rng); frame(b, "#a4532e"); out.append(b)
    b = paper("#352a55"); hat(b, 0.0, 0.18, 0.92, "#c94f62", PALE); b.star(-0.62, 0.62, 0.15, GOLD); b.star(0.66, 0.36, 0.11, GOLD)      # 23 the school
    runes(b, -0.52, -0.72, 0.72, 0.17, PALE, rng); runes(b, -0.76, -0.80, 0.80, 0.11, "#a99ad0", rng); frame(b, "#a99ad0"); out.append(b)
    for k, ground in enumerate(("#ecdcb4", "#e2cfa6", "#f0e4c4", "#d9c8a4", "#e8d4a0", "#ecdfc0", "#dcc79a", "#efe0ba")):      # 24 .. 31 notices, some torn
        b = paper(ground)
        runes(b, 0.72, -0.60, 0.62, 0.20, "#8a2f30" if k % 2 else "#2c3a5c", rng)
        for j in range(6 - k % 3):
            runes(b, 0.40 - 0.17 * j, -0.78, 0.78 if j % 3 != 2 else 0.2, 0.11, "#4d3c34", rng)
        if k % 3 == 0:
            b.oval(0.52, -0.70, 0.17, fill="#a8323a", line=0.02); b.star(0.52, -0.70, 0.09, "#d9767a", 5, 0.45, 0, 0)
        elif k % 3 == 1:
            b.star(0.0, -0.66, 0.22, "#c08a35", 8, 0.5, 0, 0.0)
        else:
            frame(b, "#a08256", 0.03, 0.88)
        out.append(b)
    return out


def main():
    rng = np.random.default_rng(7)
    sheet = np.zeros((CELL * 4, CELL * 8, 3), np.float32)
    for i, b in enumerate(signs() + posters()):
        im = b.im.filter(ImageFilter.GaussianBlur(1.6)).resize((CELL, CELL), Image.LANCZOS)
        a = np.asarray(im, np.float32) / 255
        # brush, sun and rain: broad strokes of value, worn high spots, edges darker than the middle
        big = np.asarray(Image.fromarray((rng.random((7, 7)) * 255).astype("u1")).resize((CELL, CELL), Image.BICUBIC), np.float32) / 255 - 0.5
        fine = np.asarray(Image.fromarray((rng.random((48, 16)) * 255).astype("u1")).resize((CELL, CELL), Image.BICUBIC), np.float32) / 255 - 0.5
        a = a * (1 + 0.20 * big + 0.12 * fine)[..., None]
        y, x = np.mgrid[-1:1:CELL * 1j, -1:1:CELL * 1j]
        if i >= 16:                                   # sheets of paper: a pasted edge, creases, a bleached patch
            rim = np.clip((np.maximum(abs(x), abs(y)) - 0.93) / 0.07, 0, 1)
            a *= (1 - 0.30 * rim)[..., None]
            for c in (rng.uniform(-0.5, 0.5), rng.uniform(-0.4, 0.4)):
                a *= (1 - 0.10 * np.exp(-((x - c + 0.05 * y) / 0.02) ** 2))[..., None]
            grey = a.mean(-1, keepdims=True)
            a = a + (grey * np.array([1.08, 1.02, 0.90]) - a) * (0.10 + 0.22 * np.clip(big + 0.3, 0, 1))[..., None]
        r, c = divmod(i, 8)
        sheet[r * CELL:(r + 1) * CELL, c * CELL:(c + 1) * CELL] = a
    Image.fromarray((np.clip(sheet, 0, 1) * 255).astype("u1")).save(OUT, optimize=True)
    print(OUT.name, OUT.stat().st_size // 1024, "KB")


if __name__ == "__main__":
    main()
