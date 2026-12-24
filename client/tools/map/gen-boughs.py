#!/usr/bin/env python3
"""Trees whose low boughs hang across a footpath, to be left out: data/map/boughs.json (docs/systems/woods.md).

    python3 tools/map/gen-boughs.py          after gen-trails.mjs, gen-woods.mjs or tools/look/gen-trees.mjs; no packages

A fir's boughs reach the ground. Where one stands so near a path that they come within WALK m of its middle, lower than
she is tall, one would walk through needles. The list holds such trees of the old bake and of the woods' plan;
systems/world/trails.gd counts their ground as the path's own, so drawing, colliders and the map agree on every stem.
"""
import json, math, struct, zlib
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
WALK, TALL = 0.5, 1.9        # m from the middle of the way; her height with the hat
HALF, TILE = 2560.0, 256.0
BUSH = {"flora_bush1", "flora_bush3", "flora_bushBerry"}


def read(name):
    return json.loads((ROOT / name).read_text())


def main():
    kinds = {k: v for k, v in read("data/flora/trees.json")["species"].items() if k}
    body = (ROOT / "data/flora/trees.bin").read_bytes()
    reach = {}                                 # species -> how far out its boughs hang below 0.25, 0.5, .. m
    for name, row in kinds.items():
        at = row["mesh"].get("near")
        if not at:
            continue
        low = sorted((y, math.hypot(x, z)) for x, y, z in struct.iter_unpack("<3f", body[at[0]:at[0] + at[1] * 12]) if y < 6.0)
        steps = []
        for i in range(1, 25):
            r = sorted(q[1] for q in low if q[0] < 0.25 * i)
            steps.append(r[int(len(r) * 0.95)] if len(r) > 12 else 0.0)
        reach[name] = steps

    lines, near = [], {}
    for t in read("data/map/trails.json")["trails"]:
        for a, b in zip(t["pts"], t["pts"][1:]):
            n = int(max(abs(b[0] - a[0]), abs(b[1] - a[1])) / 16) + 1
            for q in range(n + 1):
                cx, cz = int((a[0] + (b[0] - a[0]) * q / n) // 16), int((a[1] + (b[1] - a[1]) * q / n) // 16)
                for u in (-1, 0, 1):
                    for v in (-1, 0, 1):
                        near.setdefault((cx + u, cz + v), set()).add(len(lines))
            lines.append((a[0], a[1], b[0], b[1]))

    ground = (ROOT / "assets/world/terrain/data_rgba16f.bin").read_bytes()      # half floats: height, way, river, shade

    def height(x, z):
        return struct.unpack_from("<e", ground, (int((z + HALF) / 2) * 2560 + int((x + HALF) / 2)) * 8)[0]

    def hangs(kind, x, z, size):
        best = (99.0, 0.0, 0.0)
        for i in near.get((int(x // 16), int(z // 16)), ()):
            ax, az, bx, bz = lines[i]
            dx, dz = bx - ax, bz - az
            t = min(max(((x - ax) * dx + (z - az) * dz) / (dx * dx + dz * dz + 1e-9), 0.0), 1.0)
            best = min(best, (math.hypot(x - ax - t * dx, z - az - t * dz), ax + t * dx, az + t * dz))
        if best[0] > 14.0:
            return False
        up = (TALL + height(best[1], best[2]) - height(x, z)) / size
        return up > 0.3 and reach[kind][min(int(up / 0.25), 24) - 1] * size > best[0] - WALK

    plan = read("data/flora/woods.json")
    raw = zlib.decompress((ROOT / "data/flora/woods.bin").read_bytes())
    n, cell = plan["n"], plan["cell"]
    own = {(round(t[0], 1), round(t[1], 1)) for r in read("data/regions.json").values() if isinstance(r, dict) for t in r.get("trees", [])}

    def gone(x, z, bush):
        i, j = int((round(x, 3) + HALF) / cell), int((round(z, 3) + HALF) / cell)
        k = j * n + i
        return raw[(n * n // 8 if bush else 0) + (k >> 3)] >> (k & 7) & 1 == 1

    out, by = set(), {}
    for chunk in read("assets/world/instances.json")["chunks"]:
        rows = (ROOT / "assets/world/instances" / chunk["file"]).read_bytes()
        for block in chunk["blocks"]:
            kind = block["proto"].removeprefix("flora_")
            if kind not in reach:
                continue
            for i in range(block["count"]):
                q = struct.unpack_from("<12f", rows, block["offset"] + i * block["stride"] * 4)
                x, z = q[3], q[11]
                if not gone(x, z, block["proto"] in BUSH) and hangs(kind, x, z, math.sqrt(q[0] ** 2 + q[4] ** 2 + q[8] ** 2)):
                    out.add((round(x, 2), round(z, 2)))
                    by[kind] = by.get(kind, 0) + 1
    for key, rows in plan["chunks"].items():
        x0, z0 = (int(v) * TILE - HALF for v in key.split("_"))
        for proto, first, count in rows:
            kind = proto.removeprefix("flora_")
            for i in range(count if kind in reach else 0):
                u, v, s = struct.unpack_from("<3H", raw, plan["plants"] + (first + i) * 8)
                x, z = x0 + u * 0.005, z0 + v * 0.005
                stand = 0.95 + 0.21 * math.sin(x * 0.071 + 1.7 * math.sin(z * 0.043)) * math.cos(z * 0.067 + 1.3 * math.sin(x * 0.037))      # woods.gd _stand
                if (round(x, 1), round(z, 1)) not in own and hangs(kind, x, z, s * 0.001 * stand):
                    out.add((round(x, 2), round(z, 2)))
                    by[kind] = by.get(kind, 0) + 1
    text = ",\n".join(f"[{x}, {z}]" for x, z in sorted(out))
    (ROOT / "data/map/boughs.json").write_text('{"note": "tools/map/gen-boughs.py: x, z of trees that would hang their boughs across a footpath",\n"at": [\n' + text + "\n]}\n")
    print(len(out), "trees", by)


main()
