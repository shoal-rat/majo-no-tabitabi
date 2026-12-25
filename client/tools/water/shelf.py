#!/usr/bin/env python3
"""Bakes systems/water/shelf.png: how far every point of the sea lies from the nearest land, for the water's colour.
   640 x 640 over the world square [-2560, 2560] m (8 m a texel), the ground layer of water.gd's flow map: rg = 128 (no
   current), b = 255 on waters closed in by land (ponds, plunge pools: fresh, no surf), a = 255 sqrt(metres / 250), 0 on
   land.
   Reads the live heights: assets/world/terrain/height_f32.bin with the landform patch (data/map) laid over it, in either
   of its formats (tiles of the whole island, or one block a region).
   Run after a change of the coast or of a lake: python3 tools/water/shelf.py  (numpy, scipy, pillow); tests/test_water.gd
   compares it with the running world."""
import json
import os
import zlib
import numpy as np
from PIL import Image
from scipy import ndimage as nd

ROOT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "../..")
N, STEP, REACH = 2561, 2.0, 250.0


def heights():
    h = np.fromfile(os.path.join(ROOT, "assets/world/terrain/height_f32.bin"), "<f4").reshape(N, N).copy()
    rows = json.load(open(os.path.join(ROOT, "data/map/landforms.json")))
    raw = zlib.decompress(open(os.path.join(ROOT, "data/map/patch.bin"), "rb").read())
    if "cells" in rows.get("patch", {}):
        # a head of 4 bytes a tile (i, j, unit in cm, 0), then its cells, each less its left and upper neighbours' sum
        n, c = rows["patch"]["tiles"], rows["patch"]["cells"]
        d = np.frombuffer(raw, "<i2", n * c * c, n * 4).reshape(n, c, c).astype(np.int32).cumsum(1).cumsum(2)
        for t in range(n):
            i0, j0, unit = raw[t * 4] * c, raw[t * 4 + 1] * c, raw[t * 4 + 2] / 100
            h[j0:j0 + c, i0:i0 + c] += d[t] * unit
        return h
    for r in rows["regions"]:
        nz, nx = r["nz"], r["nx"]
        a = np.frombuffer(raw, "<i4" if r["stride"] == 4 else "<i2", nz * nx, r["offset"]).reshape(nz, nx)
        h[r["j0"]:r["j0"] + nz, r["i0"]:r["i0"] + nx] += a * 0.01
    return h


h = heights()
# islets of a few cells (rocks awash) carry no shelf of their own
land = nd.binary_opening(h > 0.0, iterations=2)
d = nd.distance_transform_edt(~land) * STEP
d = nd.gaussian_filter(d, 5.0 / STEP) * (d > 0)
u = (np.arange(640) + 0.5) * 8.0 / STEP                      # texel centres in samples
v, w = np.meshgrid(u, u, indexing="ij")
s = nd.map_coordinates(nd.uniform_filter(d, 3), [v, w], order=1)
out = np.round(255 * np.sqrt(np.clip(s / REACH, 0, 1))).astype(np.uint8)
path = os.path.join(ROOT, "systems/water/shelf.png")
flat = np.full_like(out, 128)
body, n = nd.label(h < 0.0, np.ones((3, 3)))
sea = np.argmax(np.bincount(body.ravel())[1:]) + 1
closed = nd.binary_dilation((body > 0) & (body != sea), iterations=5) & (body != sea)
fresh = np.where(nd.map_coordinates(closed.astype(np.float32), [v, w], order=1) > 0.05, 255, 0).astype(np.uint8)
Image.fromarray(np.dstack([flat, flat, fresh, out]), "RGBA").save(path, optimize=True)
print("wrote systems/water/shelf.png", os.path.getsize(path), "bytes; furthest", float(d.max()), "m;", n - 1, "closed waters")
