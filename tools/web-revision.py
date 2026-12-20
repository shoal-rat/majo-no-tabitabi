#!/usr/bin/env python3
"""Ship one Web revision without replacing the signed multi-platform preview.

Build against the signed browser export. In CI, first produce the original
download and update plans, then install only the new Web files. Neither the
updater nor a returning browser should lose an immutable piece.
"""
import argparse
import gzip
from hashlib import sha256
from io import BytesIO
import json
from pathlib import Path
import re
import runpy
import subprocess
from tempfile import TemporaryDirectory
import zipfile

ROOT = Path(__file__).resolve().parents[1]
PIN = ROOT / "site/web.json"
NAME = "majo-web-revision.zip"
REPO = "shoal-rat/majo-no-tabitabi"
BUILD = re.compile(r'<script id="build" type="application/json">([^<]+)</script>')
MAX_EXTRA = 32_000_000


def digest(b):
    return sha256(b).hexdigest()


def manifest(html):
    return json.loads(BUILD.search(html)[1])


def signed():
    return json.loads((ROOT / "site/release.json").read_text())


def source_pack(folder, spec):
    blob = bytearray()
    for key, n, raw in spec["parts"]:
        if not re.fullmatch("[a-f0-9]{64}", key) or not 0 < n <= raw <= 4194304:
            raise ValueError("Invalid source piece")
        data = (folder / "pieces" / (key + ".bin")).read_bytes()
        if len(data) != n or digest(data) != key:
            raise ValueError("Source piece mismatch")
        if raw != n:
            data = gzip.decompress(data)
        if len(data) != raw:
            raise ValueError("Source length mismatch")
        blob.extend(data)
    if len(blob) != spec["bytes"] or digest(blob) != spec["sha256"]:
        raise ValueError("Corrupt export")
    return bytes(blob)


def map_pieces(parts, old, target, scratch, fraction):
    # Reuse the download builder's sparse matches and bounded literal blocks.
    # Here we can afford a lower reuse threshold because the previous chunks
    # already live in the regular Web cache. Do not change native thresholds.
    algo = runpy.run_path(str(ROOT / "tools/download-pieces.py"))
    offsets = [0]
    sizes = {k: n for k, n, _ in parts}
    for _, _, raw in parts:
        offsets.append(offsets[-1] + raw)
    index = {old[m.start():m.start()+24]: m.start() for m in algo["ANCHOR"].finditer(old)}
    spans = algo["spans"](old, index, target)
    mapped = list(algo["shared"](parts, offsets, spans, min_fraction=fraction))
    extras = {}
    shared = len(mapped)
    for key, raw, _, runs in algo["literals"](target, mapped, scratch):
        b = (scratch / (key + ".bin")).read_bytes()
        z = gzip.compress(b, compresslevel=5, mtime=0)
        data = z if len(z) < len(b) * .99 else b
        h = digest(data)
        if h not in sizes:
            extras["pieces/" + h + ".bin"] = data
        mapped.append([h, len(data), raw, runs])
    print("Web PCK:", shared, "base pieces,", len(extras), "new,",
          sum(row[1] for row in mapped), "bytes cold,", sum(map(len, extras.values())), "after preview")
    return mapped, extras


def build(base, full, out, fraction, revision):
    if not 0 < fraction <= 1 or revision < 1:
        raise ValueError("Invalid revision parameters")
    source = subprocess.check_output(["git", "rev-parse", "HEAD"], cwd=ROOT, text=True).strip()
    release = signed()
    before = manifest((base / "index.html").read_text())
    html = (full / "index.html").read_text()
    after = manifest(html)
    if before["pck"]["sha256"] != release["files"]["windows"]["game"]["majo-client.pck"]:
        raise ValueError("Base must match the signed preview")
    if before["wasm"] != after["wasm"]:
        raise ValueError("Engine changed, use a full preview")
    old = source_pack(base, before["pck"])
    game = source_pack(full, after["pck"])
    with TemporaryDirectory() as tmp:
        rows, assets = map_pieces(before["pck"]["parts"], old, game, Path(tmp), fraction)
    after["pck"]["parts"] = rows
    lo, hi = BUILD.search(html).span(1)
    assets["index.html"] = (html[:lo] + json.dumps(after, separators=(",", ":")) + html[hi:]).encode()
    for dirname in (after["runtime"], "licenses"):
        for path in (full / dirname).iterdir():
            rel = path.relative_to(full)
            data = path.read_bytes()
            if not (base / rel).is_file() or (base / rel).read_bytes() != data:
                assets[rel.as_posix()] = data
    if sum(map(len, assets.values())) > MAX_EXTRA:
        raise ValueError("Too many new Web assets for this preview")
    out.mkdir(parents=True, exist_ok=True)
    with zipfile.ZipFile(out / NAME, "w") as archive:
        for name, data in sorted(assets.items()):
            archive.writestr(zipfile.ZipInfo(name), data)
    bundle = (out / NAME).read_bytes()
    if len(bundle) > MAX_EXTRA:
        raise ValueError("Web archive overhead exceeds budget")
    version = after["version"]
    pin = dict(tag=f"web-v{version}.{revision}", version=version, source=source,
               base=release["files"]["web"]["sha256"], serial=release["serial"],
               preview=before["pck"]["sha256"],
               pck=after["pck"]["sha256"], sha256=digest(bundle), bytes=len(bundle))
    check(bundle, pin, before)
    (out / PIN.name).write_text(json.dumps(pin, indent=2) + "\n")
    print("Browser build", pin["tag"], pin["pck"], "archive", len(bundle))


def check(bundle, pin, before):
    if before["pck"]["sha256"] != pin["preview"]:
        raise ValueError("Unexpected base Web manifest")
    if len(bundle) != pin["bytes"] or digest(bundle) != pin["sha256"]:
        raise ValueError("Web revision archive mismatch")
    with zipfile.ZipFile(BytesIO(bundle)) as archive:
        names = archive.namelist()
        if len(names) != len(set(names)) or sum(f.file_size for f in archive.infolist()) > MAX_EXTRA:
            raise ValueError("Duplicate or oversized Web revision")
        pack = manifest(archive.read("index.html").decode())
        runtime = pack["runtime"]
        if (not re.fullmatch(r"engine-[0-9a-f]{20}", runtime) or pack["wasm"] != before["wasm"] or
                pack["pck"]["sha256"] != pin["pck"] or pack["version"] != pin["version"]):
            raise ValueError("Unexpected Web build")
        # No filesystem extraction. Restrict names and only write regular files
        # inside play/. In particular, never replace shared content by hash.
        sources = {r[0] for r in before["pck"]["parts"]}
        expected = {"pieces/" + row[0] + ".bin" for row in pack["pck"]["parts"] if row[0] not in sources}
        files = {}
        for name in names:
            data = archive.read(name)
            if name in expected:
                if name != "pieces/" + digest(data) + ".bin":
                    raise ValueError("Invalid Web piece")
                expected.remove(name)
            elif (name != "index.html" and not re.fullmatch(runtime + r"/[a-z.]+\.m?js", name)
                  and not re.fullmatch(r"licenses/[\w.-]+\.(?:md|txt|json)", name)):
                raise ValueError("Unexpected file in Web revision")
            files[name] = data
        if expected:
            raise ValueError("Missing Web pieces")
    return files


def download(pin, tmp):
    tag = pin["tag"]
    meta = json.loads(subprocess.check_output(["gh", "api", f"repos/{REPO}/releases/tags/{tag}"]))
    if (meta["draft"] or meta["target_commitish"] != pin["source"] or meta["tag_name"] != tag or
            not any(a["name"] == NAME and a["state"] == "uploaded" and a["size"] == pin["bytes"]
                    and a["digest"] == "sha256:" + pin["sha256"] for a in meta["assets"])):
        raise ValueError("Unexpected Web release source or asset")
    subprocess.run(["gh", "release", "download", tag, "--repo", REPO, "-p", NAME, "-D", tmp], check=True)
    return (tmp / NAME).read_bytes()


def stage(site, pin_path, archive):
    if not pin_path.exists() and pin_path == PIN:
        return
    pin = json.loads(pin_path.read_text())
    release = signed()
    if release["serial"] > pin["serial"]:
        print("A newer signed preview supersedes", pin["tag"])
        return
    if (release["serial"] != pin["serial"] or release["files"]["web"]["sha256"] != pin["base"] or
            pin["preview"] != release["files"]["windows"]["game"]["majo-client.pck"] or
            not re.fullmatch(r"\d+\.\d+\.\d+", pin["version"]) or
            not re.fullmatch("web-v" + re.escape(pin["version"]) + r"\.[1-9]\d*", pin["tag"]) or
            not re.fullmatch("[a-f0-9]{40}", pin["source"]) or not 0 < pin["bytes"] <= MAX_EXTRA):
        raise ValueError("Invalid Web revision or incompatible preview")
    root = site / "play"
    before = manifest((root / "index.html").read_text())
    with TemporaryDirectory() as tmp:
        bundle = archive.read_bytes() if archive else download(pin, Path(tmp))
    files = check(bundle, pin, before)
    for name in files:
        dest = root / name
        if dest.is_symlink() or dest.parent.is_symlink() or root.is_symlink():
            raise ValueError("Unexpected link in site")
        if name.startswith(("pieces/", "engine-")) and dest.exists():
            raise ValueError("Attempt to overwrite an immutable Web asset")
    for name, data in files.items():
        dest = root / name
        dest.parent.mkdir(exist_ok=True)
        dest.write_bytes(data)
    size = sum(p.stat().st_size for p in site.rglob("*") if p.is_file())
    if size > 970_000_000:
        raise ValueError("Too large for Pages")
    print("Staged Web revision", pin["tag"], "site before landing assets", size, "bytes")


if __name__ == "__main__":
    cli = argparse.ArgumentParser(description=__doc__)
    sub = cli.add_subparsers(dest="action", required=True)
    make = sub.add_parser("build")
    make.add_argument("base", type=Path)
    make.add_argument("full", type=Path)
    make.add_argument("out", type=Path)
    make.add_argument("--fraction", type=float, default=.38)
    make.add_argument("--revision", type=int, default=1)
    install = sub.add_parser("stage")
    install.add_argument("site", type=Path)
    install.add_argument("--pin", type=Path, default=PIN)
    install.add_argument("--archive", type=Path)
    args = cli.parse_args()
    if args.action == "build":
        build(args.base, args.full, args.out, args.fraction, args.revision)
    else:
        stage(args.site, args.pin, args.archive)
