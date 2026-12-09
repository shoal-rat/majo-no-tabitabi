#!/usr/bin/env python3
"""The flower sea's band map (render/tex/flower_sea_bands.png) from the bake's flower sea heads.

The bake lays the sea's clumps in bands of red, blue and yellow, with about one band clump in twenty standing alone
inside another band. render/flower_head.gdshader draws a bed of heads under each band clump, so such a stray showed as
a lone 1.3 m pad of its colour (a yellow disc in the red). This map holds, per 0.625 m texel over the sea, the band
that clearly holds that spot (>= 70 % of the band clumps within 1.6 m; 0 where none or mixed): R8, 0 none, 64 red,
128 blue, 192 yellow. The shader drops the bed of a clump whose band differs from its spot's.

Run after a bake that moves the sea: python3 tools/look/gen-sea-bands.py (reads assets/world/instances*.json).
"""
import json
import math
import os
import struct
import sys
import zlib

ROOT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "..")
WORLD = os.path.join(ROOT, "assets", "world")
OUT = os.path.join(ROOT, "render", "tex", "flower_sea_bands.png")
CENTRE = (-1330.0, 255.0)   # Look.FLOWER_SEA x, z
SIZE = 160.0                # m covered (the sea's 64 m radius and its ragged rim)
N = 256                     # texels per side
R = 1.6                     # m: the neighbourhood a texel's band is read from
SURE = 0.7                  # share of the band clumps the majority needs


def band(r, g, b):
	"""render/flower.gdshaderinc fl_species on the bands: 1 red, 2 blue, 3 yellow, 0 pale / violet (not a band)."""
	mx, mn = max(r, g, b), min(r, g, b)
	if (mx - mn) / max(mx, 1e-4) < 0.42:
		return 0
	if b >= mx:
		return 2
	return 1 if (g - b) / max(r - b, 1e-4) < 0.45 else 3


def heads():
	idx = json.load(open(os.path.join(WORLD, "instances.json")))
	for c in idx["chunks"]:
		for b in c.get("blocks", []):
			if not str(b["proto"]).startswith("im_flowerSea_heads"):
				continue
			n, st, off = int(b["count"]), int(b["stride"]), int(b["offset"])
			with open(os.path.join(WORLD, "instances", c["file"]), "rb") as f:
				f.seek(off)
				raw = f.read(n * st * 4)
			fl = struct.unpack("<%df" % (n * st), raw)
			for i in range(n):
				o = i * st
				yield fl[o + 3], fl[o + 11], band(fl[o + 12], fl[o + 13], fl[o + 14])


def png_r8(path, n, px):
	rows = b"".join(b"\x00" + bytes(px[y * n:(y + 1) * n]) for y in range(n))
	def chunk(t, d):
		return struct.pack(">I", len(d)) + t + d + struct.pack(">I", zlib.crc32(t + d) & 0xFFFFFFFF)
	with open(path, "wb") as f:
		f.write(b"\x89PNG\r\n\x1a\n" + chunk(b"IHDR", struct.pack(">IIBBBBB", n, n, 8, 0, 0, 0, 0))
			+ chunk(b"IDAT", zlib.compress(rows, 9)) + chunk(b"IEND", b""))


def main():
	grid = {}
	count = 0
	for x, z, k in heads():
		count += 1
		if k:
			grid.setdefault((math.floor(x / 2.0), math.floor(z / 2.0)), []).append((x, z, k))
	if count == 0:
		sys.exit("no flower sea heads in the bake")
	x0, z0, cell = CENTRE[0] - SIZE / 2, CENTRE[1] - SIZE / 2, SIZE / N
	px = bytearray(N * N)
	strays = 0
	for j in range(N):
		for i in range(N):
			cx, cz = x0 + (i + 0.5) * cell, z0 + (j + 0.5) * cell
			votes = [0, 0, 0, 0]
			gx, gz = math.floor(cx / 2.0), math.floor(cz / 2.0)
			for dx in (-1, 0, 1):
				for dz in (-1, 0, 1):
					for x, z, k in grid.get((gx + dx, gz + dz), ()):
						if (x - cx) ** 2 + (z - cz) ** 2 < R * R:
							votes[k] += 1
			tot = sum(votes)
			if tot:
				k = max(range(1, 4), key=lambda q: votes[q])
				if votes[k] >= SURE * tot:
					px[j * N + i] = 64 * k
	for cl in grid.values():
		for x, z, k in cl:
			i, j = int((x - x0) / cell), int((z - z0) / cell)
			if 0 <= i < N and 0 <= j < N and px[j * N + i] not in (0, 64 * k):
				strays += 1
	png_r8(OUT, N, px)
	print("flower sea: %d heads, %d band clumps off their spot's band -> %s" % (count, strays, os.path.relpath(OUT, ROOT)))


if __name__ == "__main__":
	main()
