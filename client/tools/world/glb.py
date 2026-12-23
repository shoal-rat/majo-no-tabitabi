"""Read the world bake's GLB chunks as numpy arrays (world metres). Shared by the tools in this folder."""
import json
import struct
from pathlib import Path

import numpy as np

WORLD = Path(__file__).resolve().parents[2] / "assets/world"
KINDS = {5126: "<f4", 5123: "<u2", 5125: "<u4", 5121: "u1"}
WIDTH = {"SCALAR": 1, "VEC2": 2, "VEC3": 3, "VEC4": 4}


def rows(name):
    return json.loads((WORLD / name).read_text())


def chunks():
    return {r["key"]: r for r in rows("chunks.json")["chunks"]}


def shells():
    """The walls and roofs of the rooms she can walk into, kept apart from the chunks (parts.json)."""
    return [r for r in rows("parts.json")["parts"] if r["cat"] == "shell"]


def surfaces(row, want=None):
    """Every surface of a chunk or a shell: dict(mat = web material id, node, pos (world), nrm, col, uv, idx = triangles
    x 3)."""
    blob = (WORLD / row["file"]).read_bytes()
    size = struct.unpack_from("<I", blob, 12)[0]
    doc = json.loads(blob[20:20 + size])
    base = 28 + size

    def read(i):
        a = doc["accessors"][i]
        v = doc["bufferViews"][a["bufferView"]]
        kind = np.dtype(KINDS[a["componentType"]])
        w = WIDTH[a["type"]]
        at = base + v.get("byteOffset", 0) + a.get("byteOffset", 0)
        step = v.get("byteStride", kind.itemsize * w)
        if step == kind.itemsize * w:
            out = np.frombuffer(blob, kind, a["count"] * w, at).reshape(-1, w)
        else:
            out = np.ndarray((a["count"], w), kind, blob, at, (step, kind.itemsize)).copy()
        if a.get("normalized"):
            out = out.astype("f4") / np.iinfo(kind).max
        return out

    if "centre" in row:
        turn, shift = np.eye(3), np.array([row["centre"][0], 0.0, row["centre"][1]])
    else:
        turn, shift = np.array(row["transform"][:9]).reshape(3, 3), np.array(row["transform"][9:])
    for node in doc["nodes"]:
        if "mesh" not in node:
            continue
        for p in doc["meshes"][node["mesh"]]["primitives"]:
            name = doc["materials"][p["material"]]["name"]
            wm = int(name[2:])
            if want is not None and wm not in want:
                continue
            at = p["attributes"]
            pos = read(at["POSITION"]).astype("f8") @ turn + shift
            idx = read(p["indices"])[:, 0].reshape(-1, 3) if "indices" in p else np.arange(len(pos)).reshape(-1, 3)
            yield {"mat": wm, "node": node.get("name", ""), "pos": pos, "nrm": read(at["NORMAL"]) @ turn,
                   "col": read(at["COLOR_0"]) if "COLOR_0" in at else None,
                   "uv": read(at["TEXCOORD_0"]) if "TEXCOORD_0" in at else None, "idx": idx.astype("i8")}


def kinds(*names):
    """Web material ids whose surface kind (userData.surface) is one of names."""
    out = set()
    for r in rows("materials.json")["materials"]:
        if (r.get("userData") or {}).get("surface") in names:
            out.add(r["id"])
    return out
