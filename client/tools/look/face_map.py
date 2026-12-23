#!/usr/bin/env python3
"""The drawn lines of every face, one map for all heads (render/tex/face_lines.png, read by render/face_paint.gdshaderinc).
The heads share one flat front mapping, so a line stays on the skin it was drawn on while the face speaks or blinks:
  u = (x + 0.12) / 0.24, v = (1.515 - y) / 0.24, metres in the model's rest pose.
Channels: r ink (mouth line, the dark root of the upper lashes, the short line under the iris) · g rose (fold over the
eye, lips) · b lines of a grown face (under the eyes, beside the mouth, one across the forehead) · a lines of an old one.
  python3 tools/look/face_map.py      (needs numpy and PIL)"""
import os
import numpy as np
from PIL import Image

N, W, TOP = 1024, 0.24, 1.515
OUT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "../../render/tex/face_lines.png")
gx = (np.arange(N) + 0.5) / N * W - 0.12
gy = TOP - (np.arange(N) + 0.5) / N * W
X, Y = np.meshgrid(gx, gy)
# the model's eye (her left, mirrored) and mouth, as drawn in the head's source
IN, OUTER, UP, LOW = (0.0145, 1.3946), (0.0535, 1.3931), 0.0153, 0.0111
MOUTH_Y, MOUTH_W = 1.3458, 0.0085


def sm(a, b, x):
    t = np.clip((np.asarray(x, float) - a) / (b - a), 0, 1)
    return t * t * (3 - 2 * t)


def lids(s):
    s = np.clip(s, 0, 1)
    base = IN[1] + (OUTER[1] - IN[1]) * s
    return (base + UP * np.sin(np.pi * s ** 1.01).clip(0) ** 0.68, base - LOW * np.sin(np.pi * s ** 1.04).clip(0) ** 0.87)


def lid_x(s):
    return IN[0] + (OUTER[0] - IN[0]) * s


def stroke(pts, width, soft=0.00018, sides=(1, -1)):
    """A drawn line: pts [(x, y)], width(t) in metres along it, soft = half the edge's fade."""
    pts = np.asarray(pts, float)
    seg = np.hypot(*np.diff(pts, axis=0).T)
    at = np.concatenate([[0], np.cumsum(seg)]) / seg.sum()
    out = np.zeros((N, N))
    for side in sides:
        q = pts * [side, 1]
        best = np.full((N, N), 1.0)
        for i in range(len(q) - 1):
            a, b = q[i], q[i + 1]
            e = b - a
            m = 0.006
            box = np.ix_((gy > min(a[1], b[1]) - m) & (gy < max(a[1], b[1]) + m), (gx > min(a[0], b[0]) - m) & (gx < max(a[0], b[0]) + m))
            x, y = X[box], Y[box]
            if not x.size:
                continue
            t = np.clip(((x - a[0]) * e[0] + (y - a[1]) * e[1]) / max(e @ e, 1e-12), 0, 1)
            d = np.hypot(x - a[0] - e[0] * t, y - a[1] - e[1] * t) - width(at[i] + (at[i + 1] - at[i]) * t) / 2
            best[box] = np.minimum(best[box], d)
        out = np.maximum(out, 1 - sm(-soft, soft, best))
    return out


def curve(*p, n=24):
    """Points on the Bezier curve of the given handles."""
    p = np.asarray(p, float)
    t = np.linspace(0, 1, n)[:, None]
    while len(p) > 1 and p.ndim == 2:
        p = np.repeat(p[:, None, :], n, 1)
    while len(p) > 1:
        p = p[:-1] * (1 - t) + p[1:] * t
    return p[0]


def blob(x, y, rx, ry, soft, sides=(1, -1)):
    out = np.zeros((N, N))
    for side in sides:
        d = (np.hypot((X - side * x) / rx, (Y - y) / ry) - 1) * min(rx, ry)
        out = np.maximum(out, 1 - sm(-soft, soft, d))
    return out


taper = lambda w, a=0.5, b=0.5: (lambda t: w * np.minimum(1, sm(0, a, t)) * np.minimum(1, sm(0, b, 1 - t)))
s = np.linspace(0, 1, 60)
up, low = lids(s)
x = lid_x(s)

# r: ink
ink = stroke(np.c_[x, up][6:], lambda t: 0.0017 * sm(0, 0.12, t))                                # the root of the lashes
ink = np.maximum(ink, 0.75 * stroke(np.c_[x, low][20:41], taper(0.0006, 0.5, 0.5)))              # a short line under the iris
ink = np.maximum(ink, stroke(np.c_[x, low][46:], lambda t: 0.0012 * sm(0, 1, t)))                # it closes at the outer corner
line = lambda a: MOUTH_Y - 0.0001 + 0.0008 * np.minimum(1, a / MOUTH_W) ** 2 - 0.00034 * np.sin(np.pi * np.minimum(1, a / MOUTH_W))
mx = np.linspace(-MOUTH_W, MOUTH_W, 60)
mouth = stroke(np.c_[mx, line(np.abs(mx))], lambda t: 0.00062 + 0.00042 * np.abs(2 * t - 1) ** 3 - 0.0006 * sm(0.93, 1, np.abs(2 * t - 1)), sides=(1,))
ink = np.maximum(ink, mouth)

# g: rose
fold = [(lid_x(q), lids(q)[0] + 0.0046 + 0.0012 * np.sin(np.pi * q)) for q in np.linspace(0.16, 0.88, 40)]
rose = 0.85 * stroke(fold, taper(0.00075, 0.35, 0.4), 0.00022)
rose = np.maximum(rose, 0.5 * stroke(np.c_[x, low - 0.0002][8:52], taper(0.0007, 0.4, 0.4), 0.0004))
rose = np.maximum(rose, 0.55 * blob(0, MOUTH_Y - 0.0036, 0.0044, 0.0007, 0.0011, (1,)))         # the lower lip's shade

# b: a grown face
face = 0.8 * stroke(curve((0.0205, 1.3795), (0.030, 1.3745), (0.042, 1.3765)), taper(0.0007), 0.0003)      # under the eye
face = np.maximum(face, 0.9 * stroke(curve((0.0140, 1.3655), (0.0190, 1.3600), (0.0195, 1.3515)), taper(0.0008, 0.3, 0.6), 0.0003))
face = np.maximum(face, 0.55 * stroke(curve((-0.021, 1.4525), (0.0, 1.4555), (0.021, 1.4525)), taper(0.0006), 0.0003, (1,)))
face = np.maximum(face, 0.6 * stroke(curve((0.0610, 1.3950), (0.0650, 1.3965), (0.0685, 1.3990)), taper(0.0006, 0.2, 0.7), 0.00025))
# a: an old one
old = np.zeros((N, N))
for y0, w0, k in [(1.4600, 0.024, 0.9), (1.4465, 0.019, 0.8)]:
    old = np.maximum(old, k * stroke(curve((-w0, y0 - 0.001), (-w0 * 0.3, y0 + 0.0035), (w0 * 0.4, y0 - 0.0015), (w0, y0 + 0.001)), taper(0.00075), 0.00028, (1,)))
for a, b, c, w0 in [((0.0595, 1.3905), (0.0645, 1.3890), (0.0685, 1.3880), 0.0007), ((0.0590, 1.3870), (0.0630, 1.3838), (0.0660, 1.3805), 0.0006),
        ((0.0215, 1.3760), (0.0330, 1.3695), (0.0470, 1.3735), 0.0008), ((0.0165, 1.3630), (0.0230, 1.3565), (0.0225, 1.3410), 0.0009),
        ((0.0410, 1.3600), (0.0450, 1.3500), (0.0430, 1.3400), 0.0007), ((0.0055, 1.4270), (0.0042, 1.4210), (0.0050, 1.4150), 0.0008)]:
    old = np.maximum(old, 0.9 * stroke(curve(a, b, c), taper(w0, 0.3, 0.5), 0.00028))

img = np.stack([ink, rose, face, old], -1).clip(0, 1)
Image.fromarray((img * 255 + 0.5).astype(np.uint8), "RGBA").save(OUT)
print(OUT, img.shape, [round(float(img[..., c].mean()), 4) for c in range(4)])
