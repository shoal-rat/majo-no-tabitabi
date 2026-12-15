"""Extract upright window panes and parked book carts from the project's GLB bake. Run from repository root.

Store local, millimetre-rounded centres, outward facing and aperture sizes.
Only paired triangle faces with a glass tint in an opaque paint batch qualify.
No mesh readback during play. A stale chunk hash suppresses the trim until rebaked.
"""
import json
import math
from pathlib import Path
import struct

WORLD = Path("assets/world")


def carts(position, index, count):
    """Match all seven upright books, including both waves of heights.

    Work from the original cover edges. Their order fixes the positive
    X axis even on an oblique facade. Arcades have no parked cart.
    """
    stacks = {}
    for i in range(0, count - 2, 3):
        a = position(index(i)[0])
        if abs((a[1] % 1) - 0.52) > 0.001 and not 0.719 < (a[1] % 1) < 0.821:
            continue
        b, c = (position(index(k)[0]) for k in (i + 1, i + 2))
        if not a[1] == b[1] == c[1]:
            continue
        edges = sorted((math.dist(p, q), p, q) for p, q in ((a, b), (b, c), (c, a)))
        if abs(edges[0][0] - 0.09) > 0.001 or abs(edges[1][0] - 0.32) > 0.001:
            continue
        _, p, q = edges[2]
        x, z = (p[0] + q[0]) / 2, (p[2] + q[2]) / 2
        _, p, q = edges[0]
        key = (round(x, 3), round(z, 3))
        entry = stacks.setdefault(key, [x, z, (p[0] - q[0]) / 0.09, (p[2] - q[2]) / 0.09, set()])
        entry[4].add(round(a[1], 3))

    for x, z, ux, uz, levels in stacks.values():
        if len(levels) != 2 or abs(max(levels) - min(levels) - 0.20) > 0.001:
            continue
        y = min(levels)
        for s in [-1, 1]:
            dx, dz = ux * s, uz * s
            row = []
            for k in range(7):
                h = round(y + 0.2 + (k % 3) * 0.05, 3)
                match = next(((px, pz) for px, pz, _, _, heights in stacks.values()
                              if y in heights and h in heights
                              and math.hypot(px - x - 0.12 * k * dx, pz - z - 0.12 * k * dz) < 0.001), None)
                if match is None:
                    break
                row.append(match)
            if len(row) == 7:
                yaw = math.atan2(z - row[-1][1], row[-1][0] - x)
                yield [round(x + math.cos(yaw) * 0.38, 4), round(y - 0.52, 4),
                       round(z - math.sin(yaw) * 0.38, 4), round(yaw, 6)]


def views(blob, parked):
    size = struct.unpack_from("<I", blob, 12)[0]
    doc = json.loads(blob[20:20 + size])
    base = 28 + size

    def accessor(index):
        acc = doc["accessors"][index]
        view = doc["bufferViews"][acc["bufferView"]]
        start = base + view.get("byteOffset", 0) + acc.get("byteOffset", 0)
        code = {5126: "f", 5123: "H", 5125: "I", 5121: "B"}[acc["componentType"]]
        width = {"VEC3": 3, "VEC4": 4, "SCALAR": 1}[acc["type"]]
        item = struct.Struct(f"<{width}{code}")
        stride = view.get("byteStride", item.size)
        return lambda i: item.unpack_from(blob, start + i * stride), acc["count"]

    for node in doc["nodes"]:
        if node.get("name") not in {"wm10", "wm16", "wm40"} or "mesh" not in node:
            continue
        batch = doc["meshes"][node["mesh"]]["primitives"][0]
        attrs = batch["attributes"]
        if "COLOR_0" not in attrs:
            continue
        position, _ = accessor(attrs["POSITION"])
        normal, _ = accessor(attrs["NORMAL"])
        color, _ = accessor(attrs["COLOR_0"])
        index, count = accessor(batch["indices"])
        if node["name"] == "wm10":
            parked.extend(carts(position, index, count))
            continue
        for i in range(0, count - 5, 6):
            j = index(i)[0]
            r, g, b, _ = color(j)
            if b < 7450 or b < 1.32 * r or b < 1.06 * g:
                continue
            nx, ny, nz = normal(j)
            if abs(ny) > 0.015 or math.hypot(nx, nz) < 0.99:
                continue
            corners = {position(index(k)[0]) for k in range(i, i + 6)}
            if len(corners) != 4:
                continue
            xs, ys, zs = zip(*corners)
            dx, dy, dz = [max(col) - min(col) for col in (xs, ys, zs)]
            width = math.hypot(dx, dz)
            if not (0.78 < width < 1.82 and 0.85 < dy < 2.25):
                continue
            if len(set(ys)) != 2 or abs(dx * abs(nx) - dz * abs(nz)) > 0.012:
                continue
            yield [round(sum(col) / 4, 3) for col in (xs, ys, zs)] + [
                round(math.atan2(nx, nz), 5), round(width, 3), round(dy, 3)]


def bake():
    rows = {}
    chunks = json.loads((WORLD / "chunks.json").read_text())["chunks"]
    for row in chunks:
        path = WORLD / row["file"]
        parked = []
        panes = list(views(path.read_bytes(), parked))
        if panes:
            rows[row["key"]] = {"hash": row["hash"], "panes": panes}
            if parked:
                rows[row["key"]]["book_carts"] = sorted(parked)
    out = Path("data/window_trim.json")
    out.write_text(json.dumps(rows, separators=(",", ":"), sort_keys=True) + "\n")
    print(f"{sum(len(x['panes']) for x in rows.values())} pane faces across {len(rows)} chunks")


if __name__ == "__main__":
    bake()
