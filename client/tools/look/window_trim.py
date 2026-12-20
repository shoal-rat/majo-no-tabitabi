"""Extract upright panes, shop fronts, doors and parked carts from the project's GLB bake. Run from repository root.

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


def canopies(position, normal, color, vertices, origin, hems):
    """The leading stripe starts 65 mm behind the warm pane.

    All six trades share the geometry. Read the dye in linear RGB,
    allowing for the baked vertex shading. Return world-space stripe vertices.
    """
    for i in range(vertices):
        x, y, z = position(i)
        if abs(y - 32.71) < 0.0005:
            hems.append((x + origin[0], z + origin[1]))
        if abs(y - 33.42) > 0.0005:
            continue
        _, ny, _ = normal(i)
        if not 0.87 < ny < 1.02:
            continue
        r, g, b, _ = color(i)
        if min(r, g, b) > 30000:
            continue
        if r > g and r > b:
            kind = 0 if g > b else 4   # baker, tailor
        elif b > g:
            kind = 2 if r > g else 3   # broom maker, books
        else:
            kind = 1 if b > r else 5   # apothecary, florist
        yield x + origin[0], z + origin[1], kind


def shop_windows(position, normal, index, count):
    """Only the 1.9 m single quad between the mullions, never a room door."""
    for i in range(0, count - 5, 6):
        j = index(i)[0]
        if abs(position(j)[1] - 30.82) > 0.001:
            continue
        corners = {position(index(k)[0]) for k in range(i, i + 6)}
        if len(corners) != 4:
            continue
        xs, ys, zs = zip(*corners)
        if abs(max(ys) - 32.72) > 0.001 or len(set(ys)) != 2:
            continue
        nx, ny, nz = normal(j)
        width = math.hypot(max(xs) - min(xs), max(zs) - min(zs))
        if width >= 1.199 and abs(ny) < 0.005:
            yield sum(xs) / 4, sum(zs) / 4, math.atan2(nx, nz), width


def join_shops(panes, origin, stripes, hems):
    # A material boundary can put the glass and the cloth in different
    # chunks. Match in world space, keep the transform local to the glass.
    for x, z, yaw, width in panes:
        side = width * 0.5 + 0.35
        u, v = math.cos(yaw), math.sin(yaw)
        sx = origin[0] + x - u * side - v * 0.065
        sz = origin[1] + z + v * side - u * 0.065
        kind = next((k for ax, az, k in stripes if abs(ax - sx) < 0.002 and abs(az - sz) < 0.002), None)
        if kind is not None:
            full = any(abs(ax - sx - 1.25 * v) < 0.002 and abs(az - sz - 1.25 * u) < 0.002
                       for ax, az in hems)
            yield [round(x, 4), 30, round(z, 4), round(yaw, 6), round(width, 4), kind, full]


def street_doors(position, normal, index, count):
    """The panel below a 1.1 m shop or house transom in the street wall.

    The inn and the rooms are separate scenes. Match only the solid
    street batch and its authored, outward-facing leaf, not a portal.
    """
    found = set()
    for i in range(0, count - 2, 3):
        first = index(i)[0]
        y = position(first)[1]
        if min(abs(y - h) for h in (30.32, 31.88, 32.30)) > 0.001:
            continue
        nx, ny, nz = normal(first)
        if abs(ny) > 0.001:
            continue
        a, b, c = (position(index(j)[0]) for j in range(i, i + 3))
        ys = {round(p[1], 3) for p in (a, b, c)}
        if ys not in ({30.32, 31.88}, {30.32, 32.30}):
            continue
        p, q = max(((p, q) for p, q in ((a, b), (b, c), (c, a))), key=lambda pair: math.dist(*pair))
        dx, dz = p[0] - q[0], p[2] - q[2]
        if abs(math.hypot(dx, dz) - 1.1) > 0.001 or abs(dx * nx + dz * nz) > 0.001:
            continue
        mid = (round(0.5 * (p[0] + q[0]), 4), 30, round(0.5 * (p[2] + q[2]), 4), round(math.atan2(nx, nz), 6))
        if mid not in found:
            found.add(mid)
            yield [*mid, 32.30 in ys]


def views(blob, parked, display, origin, dyes, hems, doors):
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
        batch_name = node.get("name", "").partition("_")[0]
        if batch_name not in {"wm10", "wm11", "wm16", "wm40"} or "mesh" not in node:
            continue
        batch = doc["meshes"][node["mesh"]]["primitives"][0]
        attrs = batch["attributes"]
        if "COLOR_0" not in attrs:
            continue
        position, vertices = accessor(attrs["POSITION"])
        normal, _ = accessor(attrs["NORMAL"])
        color, _ = accessor(attrs["COLOR_0"])
        index, count = accessor(batch["indices"])
        if batch_name == "wm11":
            doors.extend(street_doors(position, normal, index, count))
            continue
        if batch_name == "wm10":
            parked.extend(carts(position, index, count))
            dyes.extend(canopies(position, normal, color, vertices, origin, hems))
            continue
        if batch_name == "wm16":
            display.extend(shop_windows(position, normal, index, count))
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
    fronts, dyes, hems = [], [], []
    for row in chunks:
        path = WORLD / row["file"]
        parked, display, doors = [], [], []
        panes = list(views(path.read_bytes(), parked, display, row["centre"], dyes, hems, doors))
        if panes or display or parked or doors:
            key = row["key"]
            rows[key] = {"hash": row["hash"], "panes": panes}
            if doors:
                rows[key]["doors"] = sorted(doors)
            if parked:
                rows[key]["book_carts"] = sorted(parked)
            if display:
                fronts.append((key, row["centre"], display))
    for key, origin, windows in fronts:
        shops = list(join_shops(windows, origin, dyes, hems))
        if shops:
            rows[key]["shop_fronts"] = sorted(shops)
    out = Path("data/window_trim.json")
    out.write_text(json.dumps(rows, separators=(",", ":"), sort_keys=True) + "\n")
    panes = [len(x["panes"]) for x in rows.values() if x["panes"]]
    stores = sum(len(x.get("shop_fronts", [])) for x in rows.values())
    count = sum(len(x.get("doors", [])) for x in rows.values())
    print(f"{sum(panes)} pane faces across {len(panes)} chunks, {stores} shop fronts, {count} doors")


if __name__ == "__main__":
    bake()
